package org.najwa.app.platform

import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.graphics.drawable.Icon
import android.os.Build
import androidx.compose.ui.graphics.toArgb
import androidx.core.app.NotificationCompat
import org.najwa.app.MainActivity
import org.najwa.app.R
import org.najwa.app.ui.shades
import org.najwa.core.*
import java.time.Instant

/** What the live timer shows at a moment: one card that goes through four stages. */
enum class TimerStage {TO_ADHAN,ADHAN,TO_IQAMA,PRAYER}

/** Text and colour of the timer, shared by the notification and its picture in the settings. */
data class TimerFace(val stage: TimerStage,val name: String,val label: String,val color: Int,val icon: Int,/** What it counts to; null when nothing is left to count. */val counts: Instant?,/** The card goes by itself then. */val ends: Instant)

object PrayerTimers {
    const val DEMO_ID=498
    fun id(prayer: Prayer)=520+prayer.ordinal

    fun face(context: Context,t: PrayerTimer,p: Preferences,now: Instant): TimerFace? {
        val phase=t.phase(now) ?: return null
        val strings=context.prayerLanguage()
        val name=if(t.jumuah) strings.say(R.string.prayer_jumuah) else strings.prayerName(t.event,p)
        val accent=p.accent
        // The wait for the adhan has the person's own colour, unless it is the very colour of a later stage.
        val wait=if(accent==Accent.GOLD || accent==Accent.SKY) 0xFF1F9E74.toInt() else accent.shades.light.toArgb()
        val time=strings.prayerTime(t.event.time,p)
        val ramadan=p.ramadanMode && isRamadan(t.event.time.atZone(p.city.zoneId).toLocalDate(),p)
        return when(phase) {
            CountdownPhase.ADHAN -> TimerFace(TimerStage.TO_ADHAN,name,when {
                ramadan && t.event.prayer==Prayer.MAGHRIB -> strings.say(R.string.ramadan_iftar,time)
                ramadan && t.event.prayer==Prayer.FAJR -> strings.say(R.string.ramadan_suhoor,time)
                else -> strings.say(R.string.timer_to_adhan)
            },wait,R.drawable.ic_status_adhan,t.event.time,if(t.until>t.event.time) t.event.time.plusSeconds(90) else t.event.time.plusSeconds(60))
            CountdownPhase.IQAMA -> if(now<t.resume) TimerFace(TimerStage.ADHAN,name,strings.say(R.string.timer_adhan_now),0xFFD9705A.toInt(),R.drawable.ic_status_adhan,null,t.event.time.plusSeconds(60))
                else TimerFace(TimerStage.TO_IQAMA,name,strings.say(R.string.timer_to_iqama),0xFFB9852F.toInt(),R.drawable.ic_status_iqama,t.iqama,if(t.until>t.iqama) t.iqama.plusSeconds(90) else t.iqama)
            // Friday's adhan opens the khutbah: nothing there is an iqama.
            CountdownPhase.PRAYER -> TimerFace(TimerStage.PRAYER,name,strings.say(if(t.jumuah) R.string.stage_jumuah_23 else R.string.timer_praying),0xFF3E8FBF.toInt(),R.drawable.ic_shortcut_silence,null,t.until)
        }
    }

    /** Writes the timer that is on show again, after a change of what it may say. */
    fun again(n: PrayerNotifications,p: Preferences,now: Instant) {
        val at=widgetPrayer(now,p) ?: return
        if(n.appContext.getSystemService(NotificationManager::class.java).activeNotifications.any {it.id==id(at.prayer)}){
            // The adhan itself: what the countdown started from is the iqama while the prayer is on.
            val events=PrayerCalculator().around(now,p).flatMap {it.events}.filter {it.prayer==at.prayer}
            (if(at.phase==CountdownPhase.ADHAN) events.firstOrNull {it.time==at.time} else events.filter {it.time<=now}.maxByOrNull {it.time})?.let {show(n,it,p,now)}
        }
    }

    /** Shows the timer of [event] as it is at [now], or takes it away when it has nothing to show. */
    fun show(n: PrayerNotifications,event: PrayerEvent,p: Preferences,now: Instant=Instant.now(),demo: PrayerTimer?=null,sound: Boolean=false): NotificationDelivery {
        val context=n.appContext
        val manager=context.getSystemService(NotificationManager::class.java)
        val id=if(demo!=null) DEMO_ID else id(event.prayer)
        val t=demo ?: p.timerFor(event)
        val face=t?.let {face(context,it,p,now)}
        // Nothing is blocked when the timer has simply run out.
        if(t==null || face==null) {manager.cancel(id);return NotificationDelivery.ALREADY_POSTED}
        val channel=if(sound && p.timerAlert && !p.adhanMuted(now) && n.enabled(PrayerNotifications.TIMER_SOUND)) PrayerNotifications.TIMER_SOUND else PrayerNotifications.LIVE
        if(!n.enabled(channel))return NotificationDelivery.BLOCKED
        val notification=build(context,t,face,p,now,channel,demo!=null)
        if(demo==null && p.timerLook!=TimerLook.MINIMAL)follow(context,event,now,face.ends,face.counts)
        return runCatching {manager.notify(id,notification);NotificationDelivery.POSTED}.getOrDefault(NotificationDelivery.BLOCKED)
    }

    private fun build(context: Context,t: PrayerTimer,f: TimerFace,p: Preferences,now: Instant,channel: String,demo: Boolean): Notification {
        val strings=context.prayerLanguage()
        val open=PendingIntent.getActivity(context,205,Intent(context,MainActivity::class.java).putExtra("open_home",true)
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val adhan=strings.say(R.string.system_adhan)+" "+strings.prayerTime(t.event.time,p)
        val times=if(t.jumuah) adhan else adhan+" · "+strings.say(R.string.system_iqama)+" "+strings.prayerTime(t.iqama,p)
        val hidden=NotificationCompat.Builder(context,channel).setSmallIcon(R.drawable.ic_notification).setContentTitle(strings.say(R.string.system_brand)).setShowWhen(false).build()
        val b=NotificationCompat.Builder(context,channel).setSmallIcon(f.icon).setColor(f.color)
            .setContentTitle(if(p.timerLook==TimerLook.MINIMAL) f.label else "${f.name} · ${f.label}")
            .setOngoing(true).setOnlyAlertOnce(true).setCategory(NotificationCompat.CATEGORY_PROGRESS)
            .setTimeoutAfter((f.ends.toEpochMilli()-now.toEpochMilli()).coerceAtLeast(1_000L)).setContentIntent(open)
            .setVisibility(if(p.lockDetails || p.hideDetails)NotificationCompat.VISIBILITY_PUBLIC else NotificationCompat.VISIBILITY_PRIVATE).setPublicVersion(hidden)
        if(channel==PrayerNotifications.LIVE)b.setSilent(true)
        // What is left is also written: some makers' lock screens leave the running clock of a card out.
        val left=f.counts?.let {minutesTo(it,now)}?.takeIf {it>0}?.let {strings.say(R.string.next_left,strings.say(R.string.minutes_23,it))}
        if(p.timerLook!=TimerLook.MINIMAL)b.setContentText(listOfNotNull(left,times,p.city.shown(context)).joinToString(" · ")) else if(left!=null)b.setContentText(left)
        if(f.counts!=null)b.setWhen(f.counts.toEpochMilli()).setShowWhen(true).setUsesChronometer(true).setChronometerCountDown(true) else b.setShowWhen(false)
        if(!demo) {
            val task=ScheduledPrayer(t.event,PrayerAction.LIVE,now)
            if(p.prayerLog && f.stage!=TimerStage.TO_ADHAN && !PrayerLogStore(context).read().excusedNow(WorshipDay.today(context)))b.addAction(prayedAction(context,task,id(t.event.prayer)))
            // Silence from the timer: from the adhan on, for whoever begins it by hand.
            if(f.stage!=TimerStage.TO_ADHAN && silenceByHand(context,t.event,p,now))b.addAction(silenceAction(context,t.event,id(t.event.prayer),R.string.timer_silence))
        }
        b.veiled(context,p)
        if(p.timerLook!=TimerLook.MINIMAL && Build.VERSION.SDK_INT<36)span(t,f).let {(a,z)->b.setProgress(seconds(a,z).coerceAtLeast(1),passed(a,z,now),false)}
        val made=b.build()
        return if(Build.VERSION.SDK_INT>=36) promoted(context,made,t,f,p,now) else made
    }

    /**
     * Android 16 and later: a Live Update, on the lock screen, in the status bar and in the maker's own bar.
     * Called by name, so that the app still builds with an older SDK; the card stays an ordinary one where any of it is missing.
     */
    private fun promoted(context: Context,made: Notification,t: PrayerTimer,f: TimerFace,p: Preferences,now: Instant): Notification = runCatching {
        val b=Notification.Builder.recoverBuilder(context,made)
        // The asking is an extra in the first Android 16, and a method of its own only in the next.
        b.extras.putBoolean("android.requestPromotedOngoing",true)
        // Without a text of its own the small chip shows the countdown; with the name chosen, it shows the prayer.
        if(p.timerLook==TimerLook.BAR && p.lockDetails)runCatching {b.javaClass.getMethod("setShortCriticalText",String::class.java).invoke(b,f.name)}
        if(p.timerLook!=TimerLook.MINIMAL)runCatching {
            val int=Int::class.javaPrimitiveType
            val style=Class.forName("android.app.Notification\$ProgressStyle");val segment=Class.forName("android.app.Notification\$ProgressStyle\$Segment")
            val s=style.getConstructor().newInstance()
            val (a,z)=span(t,f);val part=segment.getConstructor(int).newInstance(seconds(a,z).coerceAtLeast(1))
            segment.getMethod("setColor",int).invoke(part,f.color);style.getMethod("addProgressSegment",segment).invoke(s,part)
            style.getMethod("setProgress",int).invoke(s,passed(a,z,now))
            style.getMethod("setProgressTrackerIcon",Icon::class.java).invoke(s,Icon.createWithResource(context,f.icon).setTint(f.color))
            b.setStyle(s as Notification.Style)
        }
        b.build()
    }.getOrDefault(made)
    /** The wait the card is in, and no other: its line is as full as the time that has gone, as the bar inside Najwa is. */
    private fun span(t: PrayerTimer,f: TimerFace): Pair<Instant,Instant> = when(f.stage) {
        TimerStage.TO_ADHAN->t.from to t.event.time
        TimerStage.ADHAN,TimerStage.TO_IQAMA->t.event.time to t.iqama
        TimerStage.PRAYER->maxOf(t.iqama,t.event.time) to t.until
    }
    private fun passed(a: Instant,z: Instant,now: Instant)=seconds(a,now).coerceIn(0,seconds(a,z).coerceAtLeast(1))
    /** Whole minutes left, as the running clock counts them. */
    private fun minutesTo(at: Instant,now: Instant)=((at.toEpochMilli()-now.toEpochMilli()+999)/60_000).toInt()
    private fun seconds(a: Instant,b: Instant)=(b.epochSecond-a.epochSecond).toInt()

    /**
     * The line of the card moves on once a minute, and only while the phone is awake: the alarm wakes nothing, and one that fell due in the night
     * of the screen comes when it is lit. The clock itself is drawn by the system, and needs none of this.
     */
    private fun follow(context: Context,event: PrayerEvent,now: Instant,ends: Instant,counts: Instant?) {
        // With the minutes of the running clock, not with the moment the card was first drawn.
        val left=counts?.let {it.epochSecond-now.epochSecond}?.takeIf {it>0}
        val next=now.plusSeconds(left?.let {((it-1)%60)+1} ?: 60);if(next>=ends)return
        val alarms=context.getSystemService(android.app.AlarmManager::class.java)
        val tick=PendingIntent.getBroadcast(context,id(event.prayer),Intent(context,NotificationActionReceiver::class.java).setAction(TICK).putExtra("prayer",event.prayer.name).putExtra("eventAt",event.time.toEpochMilli()),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        runCatching {
            if(Build.VERSION.SDK_INT<31 || alarms.canScheduleExactAlarms())alarms.setExact(android.app.AlarmManager.RTC,next.toEpochMilli(),tick) else alarms.set(android.app.AlarmManager.RTC,next.toEpochMilli(),tick)
        }
    }
    const val TICK="org.najwa.TIMER_TICK"
    /** Draws the card again where it still stands; one the person swept away stays away. */
    fun tick(n: PrayerNotifications,event: PrayerEvent,p: Preferences,now: Instant) {
        val standing=runCatching {n.appContext.getSystemService(NotificationManager::class.java).activeNotifications.any {it.id==id(event.prayer)}}.getOrDefault(false)
        if(standing)show(n,event,p,now)
    }

    /** The timer tried at once: half a minute to the adhan, half a minute to the iqama, then the prayer. */
    fun demo(n: PrayerNotifications,p: Preferences,prayer: Prayer): Boolean {
        val start=Instant.now();val event=PrayerEvent(prayer,start.plusSeconds(30))
        val t=PrayerTimer(event,start.plusSeconds(60),start.plusSeconds(80),start,if(p.timerPrayer) start.plusSeconds(80) else start.plusSeconds(60),false)
        val shown=show(n,event,p,start,t,true)==NotificationDelivery.POSTED
        if(shown) {
            val handler=android.os.Handler(android.os.Looper.getMainLooper())
            listOf(30L,60L).forEach {s->handler.postDelayed({runCatching {show(n,event,p,start.plusSeconds(s).plusMillis(50),t)}},s*1000+50)}
        }
        return shown
    }
}

/** Whether a silence button has something to offer now: the person wants it, the phone allows it, and nothing silences this prayer by itself. */
internal fun silenceByHand(context: Context,event: PrayerEvent,p: Preferences,now: Instant): Boolean =
    p.silenceButton && !(p.autoSilent && event.prayer in p.enabled && !p.silencePaused(now)) &&
        event.time.plusSeconds(p.silenceFor(event)*60L)>now &&
        runCatching {AndroidAudio(context).capable()}.getOrDefault(false)

internal fun silenceAction(context: Context,event: PrayerEvent,id: Int,label: Int): NotificationCompat.Action {
    val quiet=Intent(context,NotificationActionReceiver::class.java).setAction(PrayerNotifications.SILENCE_PRAYER).putExtra("notification",id).putExtra("prayer",event.prayer.name).putExtra("eventAt",event.time.toEpochMilli())
    return NotificationCompat.Action(R.drawable.ic_shortcut_silence,context.prayerLanguage().getString(label),PendingIntent.getBroadcast(context,1200+id,quiet,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
}
