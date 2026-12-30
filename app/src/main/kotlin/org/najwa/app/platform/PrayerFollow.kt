package org.najwa.app.platform

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import org.najwa.app.NajwaApplication
import org.najwa.app.R
import org.najwa.core.*
import java.time.Instant
import java.time.LocalDate

/** What an alert leaves behind it: «in ten minutes», and what is taken away once the prayer is recorded. */
object PrayerFollow {
    const val REMIND="org.najwa.notification.REMIND"
    const val REMINDED="org.najwa.notification.REMINDED"
    const val MINUTES=10
    private fun manager(context: Context)=context.getSystemService(NotificationManager::class.java)
    private fun intent(context: Context,action: String,prayer: Prayer)=Intent(context,NotificationActionReceiver::class.java).setAction(action).setData(android.net.Uri.parse("najwa://remind/${prayer.name}"))
    private fun later(context: Context,prayer: Prayer,at: Long,flags: Int)=PendingIntent.getBroadcast(context,770+prayer.ordinal,intent(context,REMINDED,prayer).putExtra("prayer",prayer.name).putExtra("eventAt",at),flags or PendingIntent.FLAG_IMMUTABLE)

    /** The button on the adhan's and the iqama's alert. */
    fun action(context: Context,event: PrayerEvent,notification: Int): NotificationCompat.Action {
        val i=intent(context,REMIND,event.prayer).putExtra("prayer",event.prayer.name).putExtra("eventAt",event.time.toEpochMilli()).putExtra("notification",notification)
        return NotificationCompat.Action.Builder(R.drawable.ic_notification,context.prayerLanguage().let {Counts.digits(it,it.getString(R.string.notify_remind10_23))},
            PendingIntent.getBroadcast(context,780+notification,i,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)).build()
    }
    /** The person asked for this minute: it comes on time where the phone allows it. */
    fun remind(context: Context,event: PrayerEvent,now: Instant=Instant.now()) {
        val alarms=context.getSystemService(AlarmManager::class.java);val at=now.toEpochMilli()+MINUTES*60_000L;val i=later(context,event.prayer,event.time.toEpochMilli(),PendingIntent.FLAG_UPDATE_CURRENT)
        val exact=android.os.Build.VERSION.SDK_INT<31 || alarms.canScheduleExactAlarms()
        runCatching {if(exact)alarms.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,i) else alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,i)}
            .onFailure {alarms.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,i)}
    }
    fun forget(context: Context,prayer: Prayer) {later(context,prayer,0,PendingIntent.FLAG_NO_CREATE)?.let {context.getSystemService(AlarmManager::class.java).cancel(it);it.cancel()}}

    /** Ten minutes later: said once, and only while the prayer is not recorded. */
    fun reminded(context: Context,event: PrayerEvent) {
        val runtime=(context.applicationContext as NajwaApplication).runtime;val p=runtime.preferences
        val day=prayerDate(event,p,runtime.calculator);val log=runtime.log()
        if(p.prayerLog && (log.status(day,event.prayer)!=null || log.excusedNow(day)))return
        if(!runtime.notifications.enabled(ReminderChannels.PRAYER))return
        val strings=context.prayerLanguage();val id=LOG_CHECK_ID+event.prayer.ordinal
        val text=if(p.prayerLog) strings.say(R.string.next_prayer_detail) else "${strings.say(R.string.system_adhan)} ${strings.prayerTime(event.time,p)}"
        val open=PendingIntent.getActivity(context,230+event.prayer.ordinal,Intent(context,org.najwa.app.MainActivity::class.java).apply {if(p.prayerLog)setAction(ACTION_PRAYER_LOG) else putExtra("open_home",true)}
            .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val b=NotificationCompat.Builder(context,ReminderChannels.PRAYER).setSmallIcon(R.drawable.ic_notification).setContentTitle(strings.say(R.string.notify_remind_title_23,strings.prayerName(event,p))).setContentText(text)
            .setColor(alertColor(p)).setCategory(NotificationCompat.CATEGORY_REMINDER).setContentIntent(open).setAutoCancel(true).setTimeoutAfter(40*60_000L)
            .setVisibility(if(p.lockDetails || p.hideDetails)NotificationCompat.VISIBILITY_PUBLIC else NotificationCompat.VISIBILITY_PRIVATE)
        if(p.prayerLog)b.addAction(prayedAction(context,ScheduledPrayer(event,PrayerAction.ADHAN,event.time),id))
        runCatching {manager(context).notify(id,b.veiled(context,p).build())}
    }

    /** Recorded: no alert, timer or reminder of this prayer has anything left to say. An older day leaves today's alone. */
    fun settled(context: Context,date: LocalDate,prayer: Prayer) {
        if(date!=WorshipDay.today(context))return
        forget(context,prayer);cards(prayer).forEach {id->runCatching {manager(context).cancel(id)}}
        if(prayer==WorshipDay.currentPrayer(context))AdhanPlayer.stop(context,done=cards(prayer))
    }
    /** The days of excuse begin: nothing asks about a prayer any more. */
    fun rested(context: Context) = dailyPrayers.forEach {q->forget(context,q);listOf(LOG_CHECK_ID,AFTER_PRAYER_ID).forEach {id->runCatching {manager(context).cancel(id+q.ordinal)}}}
    private fun cards(q: Prayer)=listOf(300+q.ordinal*2,301+q.ordinal*2,480+q.ordinal,520+q.ordinal,LOG_CHECK_ID+q.ordinal,AFTER_PRAYER_ID+q.ordinal)
}
