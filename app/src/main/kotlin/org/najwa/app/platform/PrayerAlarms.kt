package org.najwa.app.platform

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.RingtoneManager
import android.net.Uri
import androidx.core.app.NotificationCompat
import org.najwa.app.MainActivity
import org.najwa.app.NajwaApplication
import org.najwa.app.R
import org.najwa.core.*
import java.time.Instant

/** One alarm that is set: what for, which prayer, its own time, and when it rings (later than its time after a snooze). */
data class RealAlarm(val kind: AlarmKind,val prayer: Prayer,val event: Instant,val at: Instant,val snoozed: Boolean=false) {
    val key get()="${kind.name}:${prayer.name}:${event.toEpochMilli()}:${at.toEpochMilli()}:$snoozed"
    /** Its own number, so that stopping one leaves the others alone. */
    val id get()=when(kind) {AlarmKind.WAKE->BASE;AlarmKind.ADHAN->BASE+1+prayer.ordinal;AlarmKind.IQAMA->BASE+11+prayer.ordinal}
    companion object {
        const val BASE=700
        fun of(key: String): RealAlarm? = runCatching {key.split(":").let {RealAlarm(AlarmKind.valueOf(it[0]),Prayer.valueOf(it[1]),Instant.ofEpochMilli(it[2].toLong()),Instant.ofEpochMilli(it[3].toLong()),it[4].toBoolean())}}.getOrNull()
    }
}

/** Real alarms: they ring with the alarm sound though the phone is silent, by the phone's own alarm clock. */
object PrayerAlarms {
    const val RING="org.najwa.ring"
    const val STOP="org.najwa.ring.STOP"
    const val SNOOZE="org.najwa.ring.SNOOZE"
    const val SNOOZE_MINUTES=10
    /** An alarm this late (the phone was off) no longer rings. */
    private const val LATE_MS=5*60_000L
    private fun store(context: Context)=context.getSharedPreferences("alarms",Context.MODE_PRIVATE)
    fun planned(context: Context): List<RealAlarm> = store(context).getStringSet("set",null).orEmpty().mapNotNull(RealAlarm::of).sortedBy {it.at}
    private fun save(context: Context,all: Collection<RealAlarm>)=store(context).edit().putStringSet("set",all.map {it.key}.toSet()).apply()

    private fun pending(context: Context,a: RealAlarm)=PendingIntent.getBroadcast(context,a.id,Intent(context,NotificationActionReceiver::class.java).setAction(RING)
        .setData(Uri.parse("najwa://scheduled/ring/${a.key}")).putExtra("key",a.key),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    private fun set(context: Context,a: RealAlarm) {
        val show=PendingIntent.getActivity(context,202,Intent(context,MainActivity::class.java),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        context.getSystemService(AlarmManager::class.java).setAlarmClock(AlarmManager.AlarmClockInfo(a.at.toEpochMilli(),show),pending(context,a))
    }
    private fun cancel(context: Context,a: RealAlarm)=context.getSystemService(AlarmManager::class.java).cancel(pending(context,a))

    /** The alarms the settings ask for in the next two days; the plan is made again after each one and every day. */
    fun wanted(p: Preferences,now: Instant,calculator: PrayerCalculator,log: PrayerLog): List<RealAlarm> =
        calculator.around(now,p).flatMap {alarmsOf(it,p,log::prayed)}.map {(kind,e,at)->RealAlarm(kind,e.prayer,e.time,at)}.filter {it.at>now && it.at<=now.plusSeconds(2*86_400L)}.distinct()

    /** Sets what is wanted and takes away what is not. A snoozed alarm stays until it rings or its alarm is turned off. */
    fun sync(context: Context,p: Preferences,now: Instant,calculator: PrayerCalculator,log: PrayerLog,exact: Boolean) {
        val held=planned(context)
        val wanted=if(exact) wanted(p,now,calculator,log) else emptyList()
        val snoozed=held.filter {it.snoozed && it.at>now && exact && on(p,it)}+
            // One whose moment has just come rings yet: the prayer's own work at that moment runs first, and must not take it away.
            held.filter {it.at<=now && it.at.toEpochMilli()>=now.toEpochMilli()-LATE_MS && exact && on(p,it)}
        held.filter {it !in wanted && it !in snoozed}.forEach {cancel(context,it)}
        (wanted+snoozed).forEach {set(context,it)}
        save(context,wanted+snoozed)
    }
    private fun on(p: Preferences,a: RealAlarm)=when(a.kind) {AlarmKind.WAKE->p.wakeAlarm;AlarmKind.ADHAN->p.alarmAdhan && a.prayer in p.alarmPrayers;AlarmKind.IQAMA->p.alarmIqama && a.prayer in p.alarmPrayers}

    /** Whether the adhan of this prayer is called by an alarm: its alert then arrives without a sound of its own. */
    fun callsAdhan(context: Context,event: PrayerEvent)=planned(context).any {it.kind==AlarmKind.ADHAN && it.event==event.time} || store(context).getLong("adhan",0)==event.time.toEpochMilli()

    fun title(context: Context,a: RealAlarm,p: Preferences): String {
        val strings=context.prayerLanguage()
        val name=strings.prayerName(PrayerEvent(a.prayer,a.event),p)
        return when(a.kind) {
            AlarmKind.ADHAN->strings.say(R.string.alarm_adhan,name)
            AlarmKind.IQAMA->strings.say(R.string.alarm_iqama,name)
            AlarmKind.WAKE->strings.say(if(a.prayer==Prayer.FAJR) R.string.wake_title_fajr_23 else R.string.wake_title_sunrise_23,strings.prayerTime(a.event,p))
        }
    }

    /** Its time has come. */
    fun ring(context: Context,key: String) {
        val runtime=(context.applicationContext as NajwaApplication).runtime
        val now=runtime.now()
        val a=planned(context).firstOrNull {it.key==key} ?: return
        save(context,planned(context)-a)
        val p=runtime.preferences
        val late=now.toEpochMilli()-a.at.toEpochMilli()
        // Rung already, after a restart and before the phone was unlocked.
        if(BeforeUnlock.delivered(context,a.key)) {runtime.syncAlarms();return}
        // The iqama of a prayer already prayed calls no one.
        val prayed=a.kind==AlarmKind.IQAMA && runtime.log().prayed(prayerDate(PrayerEvent(a.prayer,a.event),p,runtime.calculator),a.prayer)
        if(late in 0..LATE_MS && on(p,a) && !prayed) {
            if(a.kind==AlarmKind.ADHAN)store(context).edit().putLong("adhan",a.event.toEpochMilli()).apply()
            sound(context,a,p,runtime.notifications)
        }
        runtime.syncAlarms()
    }
    private fun action(context: Context,a: RealAlarm,action: String,code: Int)=PendingIntent.getBroadcast(context,code+a.id,Intent(context,NotificationActionReceiver::class.java).setAction(action)
        .putExtra("key",a.key).putExtra("notification",a.id),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

    /** Filled with its colour: Android folds an app's cards into one, and only a filled card of something playing keeps its buttons in sight. */
    fun notification(context: Context,a: RealAlarm,p: Preferences): android.app.Notification {
        val strings=context.prayerLanguage()
        val open=PendingIntent.getActivity(context,207,Intent(context,MainActivity::class.java).putExtra("open_home",true).addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        fun card(title: String,text: String?)=NotificationCompat.Builder(context,PrayerNotifications.ALARM).setSmallIcon(if(a.kind==AlarmKind.IQAMA) R.drawable.ic_status_iqama else R.drawable.ic_status_adhan)
            .setContentTitle(title).setContentText(text).setColor(0xFF126D53.toInt()).setColorized(true)
            .setCategory(NotificationCompat.CATEGORY_ALARM).setPriority(NotificationCompat.PRIORITY_MAX).setOngoing(true).setOnlyAlertOnce(true).setShowWhen(false)
            .setContentIntent(open).setDeleteIntent(action(context,a,STOP,1400))
            .addAction(R.drawable.ic_status_adhan,strings.say(R.string.sound_stop_23),action(context,a,STOP,1400))
            .addAction(R.drawable.ic_notification,strings.say(R.string.alarm_snooze),action(context,a,SNOOZE,1500))
        val whole=if(p.hideDetails) card(strings.say(R.string.system_brand),strings.say(R.string.system_private_alert)) else card(title(context,a,p),strings.prayerTime(a.at,p))
        // With the details hidden, the locked screen says only that there is an alert, with the same two buttons.
        return (if(p.lockDetails) whole.setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            else whole.setVisibility(NotificationCompat.VISIBILITY_PRIVATE).setPublicVersion(card(strings.say(R.string.system_private_alert),null).build())).build()
    }
    private fun sound(context: Context,a: RealAlarm,p: Preferences,n: PrayerNotifications) {
        val tone=RingtoneManager.getActualDefaultRingtoneUri(context,RingtoneManager.TYPE_ALARM) ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM) ?: AdhanSounds.builtInUri(context,1)
        val shown=notification(context,a,p)
        // The adhan's alarm calls the whole adhan of that prayer; the others ring until they are answered.
        val started=runCatching {AdhanPlayer.ring(context,if(a.kind==AlarmKind.ADHAN) n.adhanSoundUri(a.prayer) else tone,a.id,shown,p,loop=a.kind!=AlarmKind.ADHAN)}.getOrDefault(false)
        if(!started)runCatching {context.getSystemService(NotificationManager::class.java).notify(a.id,shown)}
    }

    fun stop(context: Context,key: String?) {
        val a=key?.let(RealAlarm::of) ?: return
        AdhanPlayer.stop(context,a.id)
        context.getSystemService(NotificationManager::class.java).cancel(a.id)
    }
    /** Ten minutes more of rest: this alarm alone rings again. */
    fun snooze(context: Context,key: String?) {
        val now=(context.applicationContext as NajwaApplication).runtime.now()
        val a=key?.let(RealAlarm::of) ?: return
        stop(context,key)
        val later=a.copy(at=now.plusSeconds(SNOOZE_MINUTES*60L),snoozed=true)
        runCatching {set(context,later);save(context,planned(context).filterNot {it.snoozed && it.id==a.id}+later)}
    }
    /** Put off before the phone was unlocked. */
    fun adopt(context: Context,put: List<RealAlarm>)=put.filter {it.at.toEpochMilli()>System.currentTimeMillis()-LATE_MS}.forEach {a->
        runCatching {set(context,a);save(context,planned(context).filterNot {it.snoozed && it.id==a.id}+a)}
    }
    /** The alarms tried from the settings: rings at once. */
    fun demo(context: Context,p: Preferences,n: PrayerNotifications,now: Instant=Instant.now())=sound(context,RealAlarm(AlarmKind.WAKE,p.wakeBefore,now.plusSeconds(p.wakeMinutes*60L),now),p,n)
}
