package org.najwa.app.platform

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import org.najwa.app.NajwaApplication
import org.najwa.app.prayerExecutor

internal fun BroadcastReceiver.runPrayerWork(block: ()->Unit) {
    val pending=goAsync()
    prayerExecutor.execute {
        try { block() } finally { pending.finish() }
    }
}

class AlarmReceiver: BroadcastReceiver() {
    override fun onReceive(context: Context,intent: Intent) {
        val runtime=(context.applicationContext as NajwaApplication).runtime
        runCatching {MakerLaunch.arrived(context)}
        if(android.os.Build.VERSION.SDK_INT>=37) {
            try {
                context.startForegroundService(Intent(context,PrayerExecutionService::class.java).setAction(intent.action).putExtras(intent))
            } catch(_: IllegalStateException) {
                runPrayerWork { runtime.receive(intent.action,intent.getStringExtra("id") ?: "",intent.getLongExtra("at",0),allowRinger=false) }
            } catch(_: SecurityException) {
                runPrayerWork { runtime.receive(intent.action,intent.getStringExtra("id") ?: "",intent.getLongExtra("at",0),allowRinger=false) }
            }
        } else runPrayerWork { runtime.receive(intent.action,intent.getStringExtra("id") ?: "",intent.getLongExtra("at",0)) }
    }
}
class SystemReceiver: BroadcastReceiver() {
    override fun onReceive(context: Context,intent: Intent) {
        when (intent.action) {
            Intent.ACTION_TIMEZONE_CHANGED -> runPrayerWork {
                val runtime=(context.applicationContext as NajwaApplication).runtime
                runtime.reconcile(refreshAlarms=true)
                PrayerWidget.updateAll(context)
                // Travel: the phone now keeps a different clock from the chosen city.
                val city=runtime.preferences.city
                val zone=java.util.TimeZone.getDefault().id
                val now=java.time.Instant.now()
                val phone=java.time.ZoneId.of(zone).rules.getOffset(now)
                val home=runtime.preferences.homeCity ?: TravelHome.read(context)
                val back=home!=null && home!=city && phone==home.zoneId.rules.getOffset(now)
                if(back && phone!=city.zoneId.rules.getOffset(now)) runtime.notifications.showHomeAgain(context,home!!.shown(context))
                else if(phone!=city.zoneId.rules.getOffset(now)) {
                    // Leaving: remember the home city (once) and say so.
                    runtime.notifications.showTravel(context,zone,city.shown(context),runtime.preferences.secondCity?.takeIf {it!=city && it.zone==zone})
                } else if(back) {
                    runtime.notifications.showHomeAgain(context,home!!.shown(context))
                }
            }
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            "android.app.action.SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED",
            "android.app.action.NOTIFICATION_POLICY_ACCESS_GRANTED_CHANGED" ->
                runPrayerWork {
                    val runtime=(context.applicationContext as NajwaApplication).runtime
                    runtime.reconcile(refreshAlarms=true)
                    if(intent.action==Intent.ACTION_BOOT_COMPLETED)BeforeUnlock.handOver(context)
                    PrayerWidget.updateAll(context)
                    runtime.checkHealthInBackground()
                }
        }
    }
}

/** Handles buttons on prayer notifications (currently "Stop adhan"). */
class NotificationActionReceiver: BroadcastReceiver() {
    override fun onReceive(context: Context,intent: Intent) {
        val runtime=(context.applicationContext as NajwaApplication).runtime
        when(intent.action) {
            PrayerNotifications.STOP_ADHAN -> runPrayerWork { runtime.notifications.stopAdhan(intent,runtime.preferences) }
            PrayerNotifications.SILENCE_PRAYER -> runPrayerWork {
                val prayer=runCatching {org.najwa.core.Prayer.valueOf(intent.getStringExtra("prayer") ?: "")}.getOrNull() ?: return@runPrayerWork
                val at=intent.getLongExtra("eventAt",0).takeIf {it>0} ?: return@runPrayerWork
                val card=intent.getIntExtra("notification",-1)
                val done=runtime.silencePrayer(org.najwa.core.PrayerEvent(prayer,java.time.Instant.ofEpochMilli(at)))
                AdhanPlayer.stop(context,done=if(done!=null) listOf(card) else emptyList())
                val manager=context.getSystemService(android.app.NotificationManager::class.java)
                if(done!=null && card>=0)manager.cancel(card)
            }
            PrayerTimers.TICK -> runPrayerWork {
                val prayer=runCatching {org.najwa.core.Prayer.valueOf(intent.getStringExtra("prayer") ?: "")}.getOrNull() ?: return@runPrayerWork
                PrayerTimers.tick(runtime.notifications,org.najwa.core.PrayerEvent(prayer,java.time.Instant.ofEpochMilli(intent.getLongExtra("eventAt",0))),runtime.preferences,runtime.now())
            }
            PrayerAlarms.RING -> runPrayerWork {PrayerAlarms.ring(context,intent.getStringExtra("key") ?: "")}
            PrayerAlarms.STOP -> PrayerAlarms.stop(context,intent.getStringExtra("key"))
            PrayerAlarms.SNOOZE -> runPrayerWork {PrayerAlarms.snooze(context,intent.getStringExtra("key"))}
            PrayerNotifications.SNOOZE_WIRD -> runtime.notifications.snoozeWird()
            PrayerFollow.REMIND,PrayerFollow.REMINDED -> runPrayerWork {
                val prayer=runCatching {org.najwa.core.Prayer.valueOf(intent.getStringExtra("prayer") ?: "")}.getOrNull() ?: return@runPrayerWork
                val event=org.najwa.core.PrayerEvent(prayer,java.time.Instant.ofEpochMilli(intent.getLongExtra("eventAt",0).takeIf {it>0} ?: return@runPrayerWork))
                if(intent.action==PrayerFollow.REMINDED)PrayerFollow.reminded(context,event) else {
                    val card=intent.getIntExtra("notification",-1)
                    AdhanPlayer.stop(context,done=listOf(card));PrayerFollow.remind(context,event)
                    context.getSystemService(android.app.NotificationManager::class.java).cancel(card)
                }
            }
            PrayerNotifications.MARK_RATIBA -> runPrayerWork {
                val ratiba=runCatching {org.najwa.core.Ratiba.valueOf(intent.getStringExtra("ratiba") ?: "")}.getOrNull() ?: return@runPrayerWork
                val date=runCatching {java.time.LocalDate.parse(intent.getStringExtra("date"))}.getOrNull() ?: return@runPrayerWork
                runtime.setRatiba(date,ratiba,true)
            }
            PrayerNotifications.RETURN_HOME -> runPrayerWork {
                (runtime.preferences.homeCity ?: TravelHome.read(context))?.let {home->runtime.chooseCity(home);TravelHome.clear(context)}
                PrayerWidget.updateAll(context)
            }
            PrayerNotifications.USE_SECOND -> runPrayerWork {
                runtime.preferences.secondCity?.let {second->runtime.chooseCity(second,travelling=true)}
                context.getSystemService(android.app.NotificationManager::class.java).cancel(470)
                PrayerWidget.updateAll(context)
            }
            PrayerNotifications.WIRD_AGAIN -> runPrayerWork {runtime.notifications.showWird(runtime.preferences,again=true)}
            PrayerNotifications.ENABLE_RAMADAN -> runPrayerWork {runtime.notifications.enableRamadan(runtime)}
            PrayerNotifications.MARK_PRAYED -> runPrayerWork {
                val prayer=runCatching {org.najwa.core.Prayer.valueOf(intent.getStringExtra("prayer") ?: "")}.getOrNull() ?: return@runPrayerWork
                val at=java.time.Instant.ofEpochMilli(intent.getLongExtra("eventAt",System.currentTimeMillis()))
                // The day the prayer belongs to: a late isha after midnight is still last night's.
                val date=org.najwa.core.prayerDate(org.najwa.core.PrayerEvent(prayer,at),runtime.preferences,runtime.calculator)
                // "Prayed in congregation" from the after-prayer card; otherwise simply prayed.
                val status=runCatching {org.najwa.core.PrayerStatus.valueOf(intent.getStringExtra("status") ?: "")}.getOrNull()
                if(status!=null)runtime.setStatus(date,prayer,status) else runtime.setPrayed(date,prayer,true)
                val card=intent.getIntExtra("notification",-1)
                AdhanPlayer.stop(context,done=listOf(card))
                val manager=context.getSystemService(android.app.NotificationManager::class.java)
                if(card>=0)manager.cancel(card)
                manager.cancel(520+prayer.ordinal);manager.cancel(LOG_CHECK_ID+prayer.ordinal);manager.cancel(AFTER_PRAYER_ID+prayer.ordinal)
                DayWidget.update(context)
                PrayerWidget.updateAll(context)
            }
        }
    }
}
