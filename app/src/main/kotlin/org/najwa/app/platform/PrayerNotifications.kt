package org.najwa.app.platform

import android.Manifest
import android.app.*
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import android.graphics.Bitmap
import android.graphics.Color
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONException
import org.json.JSONObject
import org.najwa.app.MainActivity
import org.najwa.app.R
import org.najwa.core.*
import androidx.compose.ui.graphics.toArgb
import org.najwa.app.ui.shades
import java.time.Instant

enum class NotificationDelivery { POSTED, POSTED_HISTORY_UNAVAILABLE, BLOCKED, ALREADY_POSTED }

class PrayerNotifications(
    private val context: Context,
    private val clock: ()->Instant=Instant::now,
    private val post: (NotificationManager,Int,Notification)->Unit={manager,id,notification->manager.notify(id,notification)}
) {
    companion object {
        const val ADHAN="adhan_sound_v1"
        const val IQAMA="iqama_visual_v1"
        const val FRIDAY="friday_reminder_v1"
        /** Quiet card shown after the user stops the adhan sound; keeps the iqama countdown. */
        const val STATUS="prayer_status_v1"
        const val PRE_ADHAN="pre_adhan_v1"
        /** Gentle reminders: Ramadan, sunnah, adhkar. */
        const val REMINDERS="reminders_v1"
        /** Ongoing iqama countdown, promoted to Live Updates / Samsung Now Bar on Android 16+. */
        const val LIVE="iqama_live_v1"
        const val TIMER_SOUND="timer_sound_v1"
        const val ALARM="alarm_ring_v1"
        /** Silent heads-up card while Najwa plays the adhan itself (enhanced playback). */
        const val ADHAN_VISUAL="adhan_visual_v1"
        const val MARK_PRAYED="org.najwa.notification.MARK_PRAYED"
        const val SNOOZE_WIRD="org.najwa.notification.SNOOZE_WIRD"
        const val MARK_RATIBA="org.najwa.notification.MARK_RATIBA"
        const val WIRD_AGAIN="org.najwa.notification.WIRD_AGAIN"
        const val ENABLE_RAMADAN="org.najwa.notification.ENABLE_RAMADAN"
        const val RETURN_HOME="org.najwa.notification.RETURN_HOME"
        const val USE_SECOND="org.najwa.notification.USE_SECOND"
        const val HEALTH_ID=560
        const val STOP_ADHAN="org.najwa.notification.STOP_ADHAN"
        const val SILENCE_PRAYER="org.najwa.notification.SILENCE_PRAYER"
        private const val TEST_ID=499
    }
    private val manager=context.getSystemService(NotificationManager::class.java)
    internal val appContext: Context get()=context
    private val history=JsonFile(context,"notification-history.json")
    val sounds=AdhanSounds(context)
    val fajrSounds=AdhanSounds(context,slot="fajr")
    /** Each prayer may have an adhan of its own; without one it sounds like the rest. */
    private val own=dailyPrayers.associateWith {if(it==Prayer.FAJR) fajrSounds else AdhanSounds(context,slot=it.name.lowercase())}
    fun soundsFor(prayer: Prayer): AdhanSounds = own[prayer] ?: sounds
    private fun choiceFor(prayer: Prayer)=soundsFor(prayer).let {if(it.hasOwn()) it else sounds}
    /** A sound for the iqama, when one was chosen; the iqama is a silent card otherwise. */
    val iqamaSounds=AdhanSounds(context,slot="iqama")
    fun iqamaChannel()=if(iqamaSounds.hasOwn()) iqamaSounds.selected().channelId else IQAMA
    val adhanChannel get()=sounds.selected().channelId
    /** Fajr has its own channel once a separate Fajr adhan is chosen. */
    fun adhanChannelFor(prayer: Prayer): String = choiceFor(prayer).selected().channelId
    /** The sound the selected adhan channel plays, for Najwa's own player. */
    fun adhanSoundUri(prayer: Prayer): android.net.Uri {
        val choice=choiceFor(prayer).selected()
        return choice.uri?.let {android.net.Uri.parse(it)}
            ?: manager.getNotificationChannel(choice.channelId)?.sound
            ?: AdhanSounds.builtInUri(context,2)
    }
    fun cancelTest() {manager.cancel(TEST_ID)}
    /** Everything on show was written with its details: gone at once. What still runs is written again without them. */
    fun hideWritten(p: Preferences,now: java.time.Instant) {
        manager.activeNotifications.filter {it.notification.flags and Notification.FLAG_ONGOING_EVENT==0}.forEach {manager.cancel(it.tag,it.id)}
        PrayerTimers.again(this,p,now)
    }
    fun hidePreviouslyPublicAlerts() {
        manager.activeNotifications.filter {it.notification.visibility==Notification.VISIBILITY_PUBLIC}
            .forEach {manager.cancel(it.tag,it.id)}
    }
    val granted get() = runCatching {(Build.VERSION.SDK_INT<33 || context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)==PackageManager.PERMISSION_GRANTED) && manager.areNotificationsEnabled()}.getOrDefault(false)
    fun enabled(channel: String): Boolean {
        if(!granted)return false
        val current=manager.getNotificationChannel(if(channel==ADHAN)adhanChannel else channel) ?: return false
        return current.importance!=NotificationManager.IMPORTANCE_NONE
    }
    init { updateChannels(updateSelection=false) }
    fun updateChannels(updateSelection: Boolean=true) {
        val strings=context.prayerLanguage()
        // Re-creating an existing channel only updates its name and description;
        // user-chosen importance, sound and vibration are preserved by Android.
        manager.createNotificationChannel(NotificationChannel(ADHAN,strings.say(R.string.system_adhan),NotificationManager.IMPORTANCE_HIGH).apply {
            // New installs start with the full bundled adhan; Android keeps an existing
            // channel's sound, so people upgrading keep what they already hear.
            setSound(AdhanSounds.builtInUri(context,2),AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ALARM).setContentType(AudioAttributes.CONTENT_TYPE_MUSIC).build())
            enableVibration(false)
            description=strings.say(R.string.channel_adhan_description)
        })
        manager.createNotificationChannel(NotificationChannel(IQAMA,strings.say(R.string.system_iqama),NotificationManager.IMPORTANCE_HIGH).apply {
            setSound(null,null);enableVibration(false)
            description=strings.say(R.string.channel_iqama_description)
        })
        manager.createNotificationChannel(NotificationChannel(FRIDAY,strings.say(R.string.system_friday_title),NotificationManager.IMPORTANCE_DEFAULT).apply {
            description=strings.say(R.string.channel_friday_description)
        })
        manager.createNotificationChannel(NotificationChannel(PRE_ADHAN,strings.say(R.string.channel_pre_adhan_name),NotificationManager.IMPORTANCE_DEFAULT).apply {
            description=strings.say(R.string.channel_pre_adhan_description)
        })
        manager.createNotificationChannel(NotificationChannel(REMINDERS,strings.say(R.string.channel_reminders_name),NotificationManager.IMPORTANCE_DEFAULT).apply {
            description=strings.say(R.string.channel_reminders_description)
        })
        // One channel per kind of reminder, so each can be silenced on its own.
        listOf(ReminderChannels.ADHKAR to R.string.channel_adhkar_name,ReminderChannels.QURAN to R.string.channel_quran_name,
            ReminderChannels.SEASON to R.string.channel_season_name,ReminderChannels.SUNNAH to R.string.channel_sunnah_name,
            ReminderChannels.PRAYER to R.string.channel_prayer_cards_name,ReminderChannels.QUIZ to R.string.channel_quiz).forEach {(id,name)->
            manager.createNotificationChannel(NotificationChannel(id,strings.say(name),NotificationManager.IMPORTANCE_DEFAULT).apply {
                description=strings.say(R.string.channel_reminders_description)
            })
        }
        manager.createNotificationChannel(NotificationChannel(LIVE,strings.say(R.string.channel_live_name),NotificationManager.IMPORTANCE_DEFAULT).apply {
            setSound(null,null);enableVibration(false);setShowBadge(false)
            description=strings.say(R.string.channel_live_description)
        })
        manager.createNotificationChannel(NotificationChannel(TIMER_SOUND,strings.say(R.string.channel_timer_sound),NotificationManager.IMPORTANCE_DEFAULT).apply {
            setShowBadge(false);description=strings.say(R.string.channel_live_description)
        })
        // The alarm's sound is played by Najwa on the phone's alarm volume, so it is heard in silence too.
        manager.createNotificationChannel(NotificationChannel(ALARM,strings.say(R.string.channel_alarm),NotificationManager.IMPORTANCE_HIGH).apply {
            setSound(null,null);enableVibration(true);vibrationPattern=longArrayOf(0,600,400,600);setBypassDnd(true);lockscreenVisibility=Notification.VISIBILITY_PUBLIC
            description=strings.say(R.string.channel_alarm_help)
        })
        manager.createNotificationChannel(NotificationChannel(ADHAN_VISUAL,strings.say(R.string.channel_adhan_visual_name),NotificationManager.IMPORTANCE_HIGH).apply {
            setSound(null,null);enableVibration(false)
            description=strings.say(R.string.channel_adhan_visual_description)
        })
        manager.createNotificationChannel(NotificationChannel(STATUS,strings.say(R.string.channel_status_name),NotificationManager.IMPORTANCE_LOW).apply {
            setSound(null,null);enableVibration(false);setShowBadge(false)
            description=strings.say(R.string.channel_status_description)
        })
        val selected=if(updateSelection)adhanChannel else ADHAN
        if(selected!=ADHAN) manager.getNotificationChannel(selected)?.let {channel->
            channel.name=strings.say(R.string.system_adhan)
            channel.description=strings.say(R.string.channel_adhan_description)
            manager.createNotificationChannel(channel)
        }
    }
    fun show(task: ScheduledPrayer,p: Preferences,test: Boolean=false): NotificationDelivery {
        val adhan=task.action==PrayerAction.ADHAN
        // Muted for a while: the card arrives in its time, without its sound.
        // The same when an alarm of the phone calls this adhan: one adhan is heard, not two.
        val muted=!test && (p.adhanMuted(task.at) && (adhan || task.action==PrayerAction.IQAMA) || adhan && PrayerAlarms.callsAdhan(context,task.event))
        val channel=when(task.action) {
            PrayerAction.ADHAN -> if(muted) ADHAN_VISUAL else adhanChannelFor(task.event.prayer)
            PrayerAction.IQAMA -> if(muted) IQAMA else iqamaChannel()
            PrayerAction.FRIDAY -> FRIDAY
            PrayerAction.PRE_ADHAN -> PRE_ADHAN
            PrayerAction.LIVE -> return PrayerTimers.show(this,task.event,p,maxOf(task.at,clock()),if(test) p.timerFor(task.event) else null,sound=task.at!=task.event.time)
            PrayerAction.REMINDER -> return showReminder(task,p)
            PrayerAction.SILENCE,PrayerAction.RENEW -> return NotificationDelivery.BLOCKED
        }
        if(!enabled(channel))return NotificationDelivery.BLOCKED
        // Prayed and recorded before the iqama: nothing calls to it again.
        if(!test && task.action==PrayerAction.IQAMA && p.prayerLog && runCatching {
            PrayerLogStore(context).read().status(prayerDate(task.event,p),task.event.prayer)!=null}.getOrDefault(false))return NotificationDelivery.ALREADY_POSTED
        val ids=if(test)emptyList() else {
            val entries=try {history.read()?.optJSONArray("delivered")} catch(_: JSONException) {null}
            if(entries==null)emptyList() else (0 until entries.length()).mapNotNull {entries.opt(it) as? String}
        }
        if(task.id in ids || !test && BeforeUnlock.delivered(context,task.id))return NotificationDelivery.ALREADY_POSTED
        val now=clock()
        val notificationId=notificationId(task,test)
        // Enhanced playback: a silent heads-up card while Najwa's own player sounds the adhan.
        // If the player cannot start (background limits), the channel's sound is used as before.
        // The iqama has a sound only when one was chosen for it; it stops in the same ways.
        val iqamaSound=if(task.action==PrayerAction.IQAMA && iqamaSounds.hasOwn()) iqamaSounds.selected().let {s->s.uri?.let(android.net.Uri::parse) ?: manager.getNotificationChannel(s.channelId)?.sound} else null
        val visual=if(adhan) ADHAN_VISUAL else IQAMA
        val played=(adhan || iqamaSound!=null) && !muted && p.enhancedAdhan && enabled(visual) && runCatching {
            AdhanPlayer.start(context,iqamaSound ?: adhanSoundUri(task.event.prayer),notificationId,build(task,p,test,visual,now,stoppable=true),p,
                if(adhan) spokenAnnouncement(task,p) else null)
        }.getOrDefault(false)
        if(!played) {
            val notification=build(task,p,test,channel,now,stoppable=adhan && !muted)
            try {
                post(manager,notificationId,notification)
            } catch(_: RuntimeException) {
                if(!enabled(channel))return NotificationDelivery.BLOCKED
                post(manager,notificationId,notification)
            }
        }
        if(adhan)runCatching {PrayerTimers.show(this,task.event,p,maxOf(task.event.time,now),if(test) p.timerFor(task.event) else null)}
        val historySaved=test || runCatching {
            history.write(JSONObject().put("delivered",JSONArray((ids+task.id).takeLast(128))))
        }.isSuccess
        if(task.action==PrayerAction.IQAMA && !test)runCatching {manager.cancel(300+task.event.prayer.ordinal*2)}
        return if(historySaved)NotificationDelivery.POSTED else NotificationDelivery.POSTED_HISTORY_UNAVAILABLE
    }

    /** "Stop adhan" action: cancelling the sounding notification ends its audio. The same
     * card is then re-posted on the quiet status channel so the iqama countdown stays. */
    fun stopAdhan(intent: Intent,p: Preferences) {
        val id=intent.getIntExtra("notification",-1)
        if(id<0)return
        val stays=quietCard(intent,p)
        AdhanPlayer.stop(context,done=if(stays==null) listOf(id) else emptyList())
        manager.cancel(id)
        if(stays!=null)runCatching {post(manager,id,stays)}
    }
    /** What the adhan's card becomes once its sound is stopped; null when nothing is left for it to say. */
    private fun quietCard(intent: Intent,p: Preferences): Notification? {
        if(intent.getBooleanExtra("iqama",false))return null
        // The live countdown card already shows the time left until iqama.
        if(p.liveIqama && p.showIqamaCountdown && manager.activeNotifications.any {it.notification.channelId==LIVE})return null
        val prayer=runCatching {Prayer.valueOf(intent.getStringExtra("prayer") ?: "")}.getOrNull() ?: return null
        val eventAt=intent.getLongExtra("eventAt",0L)
        val at=intent.getLongExtra("at",0L)
        if(eventAt<=0 || at<=0)return null
        val task=ScheduledPrayer(PrayerEvent(prayer,Instant.ofEpochMilli(eventAt)),PrayerAction.ADHAN,Instant.ofEpochMilli(at))
        val now=clock()
        if(iqamaDeadline(task,p)<=now.toEpochMilli() || !enabled(STATUS))return null
        return runCatching {build(task,p,intent.getBooleanExtra("test",false),STATUS,now,stoppable=false)}.getOrNull()
    }

    private fun notificationId(task: ScheduledPrayer,test: Boolean)=when {
        test -> TEST_ID
        task.action==PrayerAction.FRIDAY -> 490
        task.action==PrayerAction.PRE_ADHAN -> 480+task.event.prayer.ordinal
        task.action==PrayerAction.LIVE -> 520+task.event.prayer.ordinal
        task.action==PrayerAction.REMINDER -> task.reminder?.let(::reminderId) ?: 540
        else -> 300+task.event.prayer.ordinal*2+if(task.action==PrayerAction.ADHAN)0 else 1
    }

    /** A card for a phone that restarted and is not unlocked yet: its words are written beforehand, and it has no buttons. */
    data class Plain(val number: Int,val channel: String,val title: String,val text: String,val until: Long,val adhan: Boolean,val shown: Boolean)
    fun plain(task: ScheduledPrayer,p: Preferences): Plain? {
        val adhan=task.action==PrayerAction.ADHAN
        val muted=p.adhanMuted(task.at) || adhan && PrayerAlarms.callsAdhan(context,task.event)
        // A sound file of the person's own cannot be opened before the unlock: Najwa's adhan stands in for it.
        fun open(sounds: AdhanSounds,own: String,usual: String)=if(sounds.selected().uri?.startsWith("content:")==true) usual else own
        val channel=when(task.action) {
            PrayerAction.ADHAN -> if(muted) ADHAN_VISUAL else open(choiceFor(task.event.prayer),adhanChannelFor(task.event.prayer),ADHAN)
            PrayerAction.IQAMA -> if(muted) IQAMA else open(iqamaSounds,iqamaChannel(),IQAMA)
            PrayerAction.FRIDAY -> FRIDAY
            PrayerAction.PRE_ADHAN -> PRE_ADHAN
            else -> return null
        }
        if(!enabled(channel))return null
        val strings=context.prayerLanguage();val at=task.event.time.toEpochMilli()
        val (title,text)=if(p.hideDetails) strings.say(R.string.system_brand) to strings.say(R.string.system_private_alert) else words(task,p,false)
        return Plain(notificationId(task,false),channel,title,text,if(adhan) iqamaDeadline(task,p) else if(task.action==PrayerAction.IQAMA) task.at.toEpochMilli()+15*60_000L else at,adhan,p.lockDetails || p.hideDetails)
    }
    private fun words(task: ScheduledPrayer,p: Preferences,test: Boolean): Pair<String,String> {
        val adhan=task.action==PrayerAction.ADHAN
        val friday=task.action==PrayerAction.FRIDAY
        val before=task.action==PrayerAction.PRE_ADHAN
        val strings=context.prayerLanguage()
        val prayer=strings.prayerName(task.event,p)
        val time=strings.prayerTime(task.event.time,p)
        // On Friday the khutbah follows the adhan: no iqama hour is promised.
        val jumuah=p.isJumuah(task.event)
        val minutesLeft=((task.event.time.toEpochMilli()-task.at.toEpochMilli())/60_000L).toInt().coerceAtLeast(1)
        val title=when {
            friday -> strings.say(R.string.system_friday_title)
            before -> strings.resources.getQuantityString(R.plurals.pre_adhan_title,minutesLeft,minutesLeft,prayer)
            test -> strings.say(if(adhan)R.string.system_adhan_test else R.string.system_iqama_test)
            adhan -> strings.say(R.string.system_adhan_title,prayer)
            else -> strings.say(R.string.system_iqama_title,prayer)
        }
        val iqamaAt=Instant.ofEpochMilli(iqamaDeadline(task,p))
        val iqamaTime=strings.prayerTime(iqamaAt,p)
        val adhanLabel=strings.say(R.string.system_adhan)
        val iqamaLabel=strings.say(R.string.system_iqama)
        // Native template: fills the whole card, follows the phone's light/dark theme,
        // and the collapsed line always carries the essential information.
        val text=when {
            friday -> "${strings.say(R.string.prayer_jumuah)} ≈ $time · ${p.city.shown(context)}"
            before -> "$adhanLabel $time · ${p.city.shown(context)}"
            adhan -> if(jumuah) "$adhanLabel $time" else "$adhanLabel $time · $iqamaLabel $iqamaTime"
            else -> "$iqamaLabel ${strings.prayerTime(task.at,p)} · ${p.city.shown(context)}"
        }
        return title to text
    }
    private fun build(task: ScheduledPrayer,p: Preferences,test: Boolean,channel: String,now: Instant,stoppable: Boolean): Notification {
        val adhan=task.action==PrayerAction.ADHAN
        val friday=task.action==PrayerAction.FRIDAY
        val before=task.action==PrayerAction.PRE_ADHAN
        val strings=context.prayerLanguage()
        val (title,text)=words(task,p,test)
        // On Friday the khutbah follows the adhan: no iqama hour is promised.
        val jumuah=p.isJumuah(task.event)
        val iqamaAt=Instant.ofEpochMilli(iqamaDeadline(task,p))
        val adhanLabel=strings.say(R.string.system_adhan)
        val iqamaLabel=strings.say(R.string.system_iqama)
        val message=when {
            friday -> strings.say(R.string.system_friday_detail)
            before -> ""
            strings.usesArabic -> prayerMessage(task.event.prayer,adhan)
            else -> ""
        }
        val details=buildList {
            add(text)
            if(adhan)add(p.city.shown(context))
            if(!friday && !adhan && !before)add(strings.say(R.string.system_iqama_detail))
            if(message.isNotBlank()) {add("");add(message)}
        }.joinToString("\n")
        val remaining=iqamaAt.toEpochMilli()-now.toEpochMilli()
        val countdown=adhan && !jumuah && remaining>0
        // The adhan's alert opens what is said with it; the others, the home.
        val open=PendingIntent.getActivity(context,if(adhan && !before) 211 else 201,Intent(context,MainActivity::class.java).apply {
            if(adhan && !before)setAction(ACTION_ADHKAR).putExtra("adhkar",DhikrCategory.ADHAN.ordinal) else putExtra("open_home",true)}.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        val icon=if(adhan)R.drawable.ic_status_adhan else R.drawable.ic_status_iqama
        val publicVersion=NotificationCompat.Builder(context,channel)
            .setSmallIcon(icon).setContentTitle(strings.say(R.string.system_brand)).setContentText(strings.say(R.string.system_private_alert))
            .setShowWhen(false).build()
        val builder=NotificationCompat.Builder(context,channel).setSmallIcon(icon)
                .setContentTitle(title).setContentText(text)
                .setStyle(NotificationCompat.BigTextStyle().setBigContentTitle(title).bigText(details))
                .setColor(Color.parseColor(when {
                    adhan || before -> "#1F9E74"
                    friday -> "#9F7535"
                    else -> "#126D53"
                })).setSubText(when {
                    countdown -> strings.say(R.string.system_to_iqama)
                    friday -> strings.say(R.string.system_friday)
                    before -> strings.say(R.string.system_to_adhan)
                    adhan -> adhanLabel
                    else -> iqamaLabel
                })
                .setContentIntent(open).setAutoCancel(true).setCategory(if(adhan)NotificationCompat.CATEGORY_ALARM else NotificationCompat.CATEGORY_REMINDER)
                .setVisibility(if(p.lockDetails || p.hideDetails)NotificationCompat.VISIBILITY_PUBLIC else NotificationCompat.VISIBILITY_PRIVATE)
                .setPublicVersion(publicVersion)
                .setOnlyAlertOnce(true).setShowWhen(true)
                // Live countdown to iqama in the header while waiting; otherwise the alert time.
                .setWhen(when {countdown->iqamaAt.toEpochMilli();before->task.event.time.toEpochMilli();else->task.at.toEpochMilli()})
                .setUsesChronometer(countdown || before).setChronometerCountDown(countdown || before)
                .setTimeoutAfter(when {
                    friday || before -> (task.event.time.toEpochMilli()-now.toEpochMilli()).coerceAtLeast(60_000L)
                    adhan -> (iqamaDeadline(task,p)-now.toEpochMilli()).let {if(it>0)it else 60_000L}
                    else -> 15*60_000L
                })
        // Three buttons at most, the most pressing first: stop the sound, silence the phone, "I prayed".
        val id=notificationId(task,test)
        if(stoppable) {
            val stop=Intent(context,NotificationActionReceiver::class.java).setAction(STOP_ADHAN).putExtra("iqama",!adhan)
                .putExtra("notification",id).putExtra("prayer",task.event.prayer.name)
                .putExtra("eventAt",task.event.time.toEpochMilli()).putExtra("at",task.at.toEpochMilli()).putExtra("test",test)
            val pending=PendingIntent.getBroadcast(context,600+id,stop,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
            builder.addAction(R.drawable.ic_status_adhan,strings.say(if(adhan) R.string.notification_stop_adhan else R.string.sound_stop_23),pending)
            // Filled while it sounds: Android folds an app's cards into one, and only a filled card of something playing keeps its button in sight.
            builder.setColor(p.accent.shades.light.toArgb()).setColorized(true)
        }
        if(adhan && !test && silenceByHand(context,task.event,p,now))builder.addAction(silenceAction(context,task.event,id,R.string.silence_button_short))
        if(p.prayerLog && !test && !friday && !before && !runCatching {PrayerLogStore(context).read().excusedNow(WorshipDay.today(context,now))}.getOrDefault(false) && (adhan || task.action==PrayerAction.IQAMA))builder.addAction(prayedAction(context,task,id))
        // Three buttons fit: while the adhan sounds, stopping it comes first.
        if(!test && !friday && !before && (adhan || task.action==PrayerAction.IQAMA) && (builder.build().actions?.size ?: 0)<3)builder.addAction(PrayerFollow.action(context,task.event,id))
        if(p.alertPicture && (adhan || task.action==PrayerAction.IQAMA))runCatching {builder.setLargeIcon(AlertArt.bitmap(context,task.event.prayer,!adhan,p.accent))}
        return builder.veiled(context,p).build()
    }
}

/** Reminder channels, one per kind, so each can be silenced on its own in the system settings. */
object ReminderChannels {
    const val ADHKAR="reminders_adhkar_v1"
    const val QURAN="reminders_quran_v1"
    const val SEASON="reminders_season_v1"
    const val SUNNAH="reminders_sunnah_v1"
    const val PRAYER="reminders_prayer_v1"
    const val QUIZ="quiz_daily_v1"
    const val GROUP="org.najwa.reminders"
    const val SUMMARY_ID=599
    fun of(r: Reminder)=when(r) {
        Reminder.MORNING_ADHKAR,Reminder.EVENING_ADHKAR,Reminder.SLEEP_ADHKAR -> ADHKAR
        Reminder.WIRD,Reminder.KAHF,Reminder.MEMO,Reminder.CIRCLE -> QURAN
        Reminder.SUHOOR,Reminder.TARAWEEH,Reminder.FASTING,Reminder.RAMADAN,Reminder.ZAKAT,Reminder.FITR,Reminder.SHAWWAL -> SEASON
        Reminder.SUNRISE,Reminder.DUHA,Reminder.QIYAM,Reminder.RAWATIB_BEFORE,Reminder.RAWATIB_AFTER,Reminder.DAY_HARVEST -> SUNNAH
        Reminder.LOG_CHECK,Reminder.AFTER_PRAYER,Reminder.WEEKLY -> PRAYER
        Reminder.QUIZ -> QUIZ
    }
}

/** The first eighteen kinds keep the numbers they always had; the later ones have a range of their own, clear of the other alerts. */
fun reminderId(r: Reminder)=if(r.ordinal<18) 540+r.ordinal else 660+r.ordinal

/** Posts a reminder in the reminders bundle: two or more at the same time arrive as one group. */
/** With «hide details» on, an alert says «Najwa» and that something waits: no prayer, no city, nothing that was recorded. Its buttons stay. */
internal fun NotificationCompat.Builder.veiled(context: Context,p: Preferences): NotificationCompat.Builder {
    if(!p.hideDetails)return this
    val strings=context.prayerLanguage()
    return setContentTitle(strings.say(R.string.system_brand)).setContentText(strings.say(R.string.system_private_alert)).setStyle(null).setSubText(null).setTicker(null).setLargeIcon(null as Bitmap?)
}
private fun PrayerNotifications.postReminder(id: Int,builder: NotificationCompat.Builder): NotificationDelivery {
    val context=appContext
    builder.veiled(context,WorshipDay.preferences(context))
    builder.setGroup(ReminderChannels.GROUP)
    return runCatching {
        val nm=context.getSystemService(NotificationManager::class.java)
        nm.notify(id,builder.build())
        val active=nm.activeNotifications.count {it.notification.group==ReminderChannels.GROUP && it.id!=ReminderChannels.SUMMARY_ID}
        if(active>=2) nm.notify(ReminderChannels.SUMMARY_ID,NotificationCompat.Builder(context,PrayerNotifications.REMINDERS)
            .setSmallIcon(R.drawable.ic_notification).setColor(Color.parseColor("#9F7535"))
            .setContentTitle(context.prayerLanguage().getString(R.string.reminder_bundle_title))
            .setGroup(ReminderChannels.GROUP).setGroupSummary(true).setAutoCancel(true).build())
        NotificationDelivery.POSTED
    }.getOrDefault(NotificationDelivery.BLOCKED)
}

private fun PrayerNotifications.openApp(code: Int,action: String?,extras: Intent.()->Unit={})=PendingIntent.getActivity(appContext,code,
    Intent(appContext,MainActivity::class.java).apply {if(action!=null)setAction(action) else putExtra("open_home",true);extras()}
        .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

/** A page by its own address, as a link from anywhere opens it. */
private fun PrayerNotifications.openLink(code: Int,link: String)=PendingIntent.getActivity(appContext,code,
    Intent(appContext,MainActivity::class.java).setAction(Intent.ACTION_VIEW).setData(android.net.Uri.parse(link))
        .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)

private fun PrayerNotifications.reminderBuilder(channel: String,title: String,text: String,open: PendingIntent,p: Preferences)=
    NotificationCompat.Builder(appContext,channel).setSmallIcon(R.drawable.ic_notification)
        .setContentTitle(title).setContentText(text).setStyle(NotificationCompat.BigTextStyle().bigText(text))
        .setColor(Color.parseColor("#9F7535")).setCategory(NotificationCompat.CATEGORY_REMINDER)
        .setContentIntent(open).setAutoCancel(true).setTimeoutAfter(3*3600_000L)
        .setVisibility(if(p.lockDetails || p.hideDetails)NotificationCompat.VISIBILITY_PUBLIC else NotificationCompat.VISIBILITY_PRIVATE)

/** Ramadan, sunnah, adhkar, Quran and prayer reminders, each on its own channel and checked against the day's records. */
fun PrayerNotifications.showReminder(task: ScheduledPrayer,p: Preferences): NotificationDelivery {
    val context=appContext
    val reminder=task.reminder ?: return NotificationDelivery.BLOCKED
    if(!enabled(ReminderChannels.of(reminder)))return NotificationDelivery.BLOCKED
    val strings=context.prayerLanguage()
    val zone=p.city.zoneId
    val day=prayerDate(task.event,p)
    val log=if(p.prayerLog) PrayerLogStore(context).read() else PrayerLog()
    // On days of excuse no prayer or fast is asked for.
    if(reminder in EXCUSED_REMINDERS && log.excusedNow(WorshipDay.today(context)))return NotificationDelivery.ALREADY_POSTED
    when(reminder) {
        Reminder.LOG_CHECK -> return showLogCheck(task,p)
        Reminder.AFTER_PRAYER -> return showAfterPrayer(task,p)
        Reminder.WIRD -> return showWird(p)
        Reminder.RAMADAN -> return showRamadan(task,p)
        Reminder.WEEKLY -> return showWeekly(p)
        Reminder.RAWATIB_BEFORE,Reminder.RAWATIB_AFTER -> return showRatiba(task,p)
        Reminder.DAY_HARVEST -> return showHarvest(day,log,p)
        else -> {}
    }
    // Adhkar reminders ask the day's records first: nothing to remind once a routine is done.
    val adhkarKey=when(reminder) {Reminder.MORNING_ADHKAR->"morning";Reminder.EVENING_ADHKAR->"evening";Reminder.SLEEP_ADHKAR->"sleep";else->null}
    val adhkarSize=when(reminder) {
        Reminder.MORNING_ADHKAR->org.najwa.app.ui.Adhkar.morning.size
        Reminder.EVENING_ADHKAR->org.najwa.app.ui.Adhkar.evening.size
        Reminder.SLEEP_ADHKAR->org.najwa.app.ui.Adhkar.sleep.size
        else->0
    }
    val adhkarLeft=adhkarKey?.let {AdhkarProgressStore.remaining(context,it,adhkarSize)?.count {n->n>0} ?: adhkarSize} ?: 0
    if(adhkarKey!=null && adhkarLeft==0)return NotificationDelivery.ALREADY_POSTED
    // Al-Kahf already read today (all its pages confirmed): no reminder.
    if(reminder==Reminder.KAHF && (KAHF_PAGE..KAHF_LAST_PAGE).all {it in QuranStore.readToday(context)})return NotificationDelivery.ALREADY_POSTED
    fun adhkarText()=if(adhkarLeft<adhkarSize) strings.say(R.string.next_left,Counts.adhkar(context,adhkarLeft)) else strings.say(R.string.reminder_adhkar_text)
    val (title,text)=when(reminder) {
        Reminder.SUHOOR -> strings.say(R.string.reminder_suhoor_title) to Counts.digits(context,strings.say(R.string.reminder_suhoor_text,p.suhoorMinutes))+
            // The first of Ramadan is reckoned: a country may begin a day later.
            if(isRamadan(day,p) && hijriDay(day,p)==1) "\n"+strings.say(R.string.ramadan_confirm_23) else ""
        Reminder.FITR -> strings.say(R.string.fitr_reminder_title_23) to strings.say(R.string.fitr_reminder_text_23)
        Reminder.SHAWWAL -> strings.say(R.string.shawwal_title_23) to strings.say(R.string.shawwal_text_23)
        Reminder.MEMO -> {
            // Counted for the day it arrives; reviewed since, it has nothing to say.
            val due=AyahMarks.memoDue(context).size
            if(due==0)return NotificationDelivery.ALREADY_POSTED
            strings.say(R.string.memo_title_23) to strings.say(R.string.memo_reminder_text_23,Counts.format(context,due.toLong()))
        }
        Reminder.CIRCLE -> {
            // The circle switched off: its reminder rests with it.
            if(!org.najwa.app.ui.TahfizPrefs.enabled(context))return NotificationDelivery.ALREADY_POSTED
            val tasks=TahfizStore.students(context).sumOf {s->s.due(day).size+if(s.wantsNew(day)) 1 else 0}
            if(tasks==0)return NotificationDelivery.ALREADY_POSTED
            strings.say(R.string.circle_reminder_title_23) to strings.say(R.string.circle_reminder_text_23,Counts.format(context,tasks.toLong()))
        }
        Reminder.TARAWEEH -> strings.say(R.string.reminder_taraweeh_title) to strings.say(R.string.reminder_taraweeh_text)
        Reminder.SUNRISE -> Counts.digits(context,strings.say(R.string.reminder_sunrise_title,p.sunriseLeadMinutes)) to strings.say(R.string.reminder_sunrise_text)
        Reminder.DUHA -> strings.say(R.string.reminder_duha_title) to strings.say(R.string.reminder_duha_text)
        Reminder.QIYAM -> strings.say(R.string.reminder_qiyam_title) to strings.say(R.string.reminder_qiyam_text)
        Reminder.MORNING_ADHKAR -> strings.say(R.string.reminder_morning_title) to adhkarText()
        Reminder.EVENING_ADHKAR -> strings.say(R.string.reminder_evening_title) to adhkarText()
        Reminder.SLEEP_ADHKAR -> strings.say(R.string.sleep_adhkar_title) to adhkarText()
        Reminder.KAHF -> strings.say(R.string.reminder_kahf_title) to strings.say(R.string.reminder_kahf_text)
        Reminder.ZAKAT -> strings.say(R.string.z22_reminder_title) to strings.say(R.string.z22_reminder_text)
        Reminder.FASTING -> {
            val tomorrow=day.plusDays(1)
            val reason=fastingReason(tomorrow,p) ?: return NotificationDelivery.BLOCKED
            strings.say(R.string.reminder_fasting_title) to strings.say(when(reason) {
                FastReason.ARAFAH -> R.string.fast_arafah
                FastReason.TASUA -> R.string.fast_tasua
                FastReason.ASHURA -> R.string.fast_ashura
                FastReason.WHITE_DAYS -> R.string.fast_white_days
                FastReason.MONDAY -> R.string.fast_monday
                FastReason.THURSDAY -> R.string.fast_thursday
            })+
                // The date is reckoned, and no one fasts the days of Eid.
                "\n"+strings.say(R.string.fast_confirm)
        }
        Reminder.QUIZ -> strings.say(R.string.quiz_daily_title) to (QuizReminder.words(context,day,p) ?: return NotificationDelivery.ALREADY_POSTED)
        else -> return NotificationDelivery.BLOCKED
    }
    // Every reminder opens its own place: the adhkar tab, or the mushaf at Al-Kahf.
    val open=when(reminder) {
        Reminder.MORNING_ADHKAR,Reminder.EVENING_ADHKAR,Reminder.SLEEP_ADHKAR -> openApp(206+reminder.ordinal,ACTION_ADHKAR) {
            putExtra("adhkar",when(reminder) {Reminder.EVENING_ADHKAR->1;Reminder.SLEEP_ADHKAR->3;else->0})}
        Reminder.KAHF -> openApp(206+reminder.ordinal,ACTION_QURAN) {putExtra("page",KAHF_PAGE)}
        Reminder.ZAKAT -> openApp(206+reminder.ordinal,ACTION_ZAKAT)
        Reminder.QUIZ -> openLink(206+reminder.ordinal,"najwa://quiz/daily")
        Reminder.MEMO -> openLink(206+reminder.ordinal,"najwa://memo")
        Reminder.CIRCLE -> openLink(206+reminder.ordinal,"najwa://hifz")
        else -> openApp(206+reminder.ordinal,null)
    }
    val card=reminderBuilder(ReminderChannels.of(reminder),title,text,open,p)
    // «Fajr in 40 minutes» is untrue once Fajr has come: these two go when what they wait for arrives.
    if(reminder==Reminder.SUHOOR || reminder==Reminder.SUNRISE)card.setTimeoutAfter((task.event.time.toEpochMilli()-System.currentTimeMillis()).coerceIn(1_000L,3*3600_000L))
    return postReminder(reminderId(reminder),card)
}

private val EXCUSED_REMINDERS=setOf(Reminder.TARAWEEH,Reminder.DUHA,Reminder.QIYAM,Reminder.FASTING,Reminder.SHAWWAL,Reminder.DAY_HARVEST)

/** The day's harvest, after the isha prayer and its sunnah: the hasanat hoped for, the prayers, and the house of the twelve rak'at. */
private fun PrayerNotifications.showHarvest(day: java.time.LocalDate,log: PrayerLog,p: Preferences): NotificationDelivery {
    val context=appContext
    val strings=context.prayerLanguage()
    fun n(value: Int)=Counts.format(context,value.toLong())
    val rakahs=log.rawatibRakahs(day);val houses=log.rawatibDays(day,365)
    val left=Ratiba.entries.toSet()-log.rawatib[day].orEmpty()
    // On Friday Dhuhr is not prayed, so its rawatib are not asked for: the count alone.
    val friday=p.jumuah && day.dayOfWeek==java.time.DayOfWeek.FRIDAY && left.all {it.prayer==Prayer.DHUHR}
    val house=when {
        rakahs>=Ratiba.DAY_RAKAHS -> strings.say(R.string.harvest_house)
        friday -> Counts.digits(context,strings.say(R.string.r20_ring,rakahs,Ratiba.DAY_RAKAHS))
        left==setOf(Ratiba.ISHA_AFTER) -> strings.say(R.string.harvest_house_left)
        rakahs>0 -> strings.say(R.string.harvest_house_rest,n(rakahs),n(Ratiba.DAY_RAKAHS))
        else -> strings.say(R.string.harvest_house_start)
    }
    val settings=WorshipSettingsStore.read(context)
    val summary=if(settings.enabled) runCatching {WorshipSummary.build(context,settings)}.getOrNull() else null
    val lines=listOfNotNull(
        // Only what the person keeps in Najwa is counted.
        listOfNotNull(summary?.virtues?.hasanat?.let {strings.say(R.string.harvest_hasanat,Counts.format(context,it))},
            if(p.prayerLog) strings.say(R.string.harvest_prayers,n(dailyPrayers.count {log.prayed(day,it)})) else null).joinToString(" · ").ifEmpty {null},
        house,if(houses>0) strings.say(R.string.harvest_houses,n(houses)) else null)
    return postReminder(reminderId(Reminder.DAY_HARVEST),reminderBuilder(ReminderChannels.SUNNAH,strings.say(R.string.harvest_title),lines.joinToString("\n"),
        openApp(206+Reminder.DAY_HARVEST.ordinal,null),p).setSilent(true))
}

/** First and last pages of Surat Al-Kahf in the Madinah mushaf. */
const val KAHF_PAGE=293
const val KAHF_LAST_PAGE=304

/**
 * The day's Quran portion, while pages remain: what is left and when the khatma ends, a snooze of one hour, and
 * gentler words after three days without reading.
 */
fun PrayerNotifications.showWird(p: Preferences,again: Boolean=false): NotificationDelivery {
    val context=appContext
    // Put off for an hour, then turned off: it does not come back.
    if(again && !p.wirdReminder)return NotificationDelivery.ALREADY_POSTED
    if(!enabled(ReminderChannels.QURAN))return NotificationDelivery.BLOCKED
    val wird=QuranStore.wird(context)
    if(wird.done)return NotificationDelivery.ALREADY_POSTED
    val strings=context.prayerLanguage()
    val today=WorshipDay.today(context)
    val days=QuranStore.days(context)
    val quiet=(1L..3L).all {(days[today.minusDays(it)] ?: 0)==0}
    val text=if(quiet) strings.say(R.string.reminder_wird_gentle)
        else strings.say(R.string.reminder_wird_text,Counts.pages(context,wird.left),
            QuranStore.finishDate(context).format(java.time.format.DateTimeFormatter.ofLocalizedDate(java.time.format.FormatStyle.LONG)
                .withLocale(strings.resources.configuration.locales[0])))
    val page=(QuranStore.read(context).page+1).coerceIn(1,QuranStore.PAGES)
    val open=openApp(206+Reminder.WIRD.ordinal,ACTION_QURAN) {putExtra("page",page)}
    val snooze=PendingIntent.getBroadcast(context,760,Intent(context,NotificationActionReceiver::class.java).setAction(PrayerNotifications.SNOOZE_WIRD),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    val builder=reminderBuilder(ReminderChannels.QURAN,strings.say(R.string.reminder_wird_title),text,open,p)
        .addAction(NotificationCompat.Action.Builder(R.drawable.ic_notification,strings.say(R.string.reminder_wird_open),open).build())
        .addAction(NotificationCompat.Action.Builder(R.drawable.ic_notification,strings.say(R.string.reminder_snooze_hour),snooze).build())
    if(again)builder.setOnlyAlertOnce(true)
    return postReminder(WIRD_ID,builder)
}
const val WIRD_ID=550
/** Its own number: 552 is the sleep reminder's. */
const val RAMADAN_ID=559

/** Snooze: the wird reminder again in an hour (an inexact alarm; no extra permission). */
fun PrayerNotifications.snoozeWird() {
    val context=appContext
    context.getSystemService(NotificationManager::class.java).cancel(WIRD_ID)
    val again=PendingIntent.getBroadcast(context,761,Intent(context,NotificationActionReceiver::class.java).setAction(PrayerNotifications.WIRD_AGAIN),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    context.getSystemService(android.app.AlarmManager::class.java)
        .setAndAllowWhileIdle(android.app.AlarmManager.RTC_WAKEUP,System.currentTimeMillis()+3600_000L,again)
}

/**
 * Ramadan: the evening before it starts and on its first days, one card that turns on Ramadan mode with suhoor and
 * taraweeh reminders and a khatma in thirty days. Asked once per Hijri year.
 */
private fun PrayerNotifications.showRamadan(task: ScheduledPrayer,p: Preferences): NotificationDelivery {
    val context=appContext
    // The mode alone, which starts on, is not an answer: the reminders are what is offered.
    if(p.ramadanMode && (p.suhoorReminder || p.taraweehReminder))return NotificationDelivery.ALREADY_POSTED
    val year=hijriDate(task.event.time.atZone(p.city.zoneId).toLocalDate().plusDays(1),p)?.get(java.time.temporal.ChronoField.YEAR)
    if(year!=null && p.ramadanAsked==year)return NotificationDelivery.ALREADY_POSTED
    val strings=context.prayerLanguage()
    val enable=PendingIntent.getBroadcast(context,762,Intent(context,NotificationActionReceiver::class.java).setAction(PrayerNotifications.ENABLE_RAMADAN),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    val builder=reminderBuilder(ReminderChannels.SEASON,strings.say(R.string.ramadan_prompt_title),strings.say(R.string.ramadan_prompt_text)+"\n"+strings.say(R.string.ramadan_confirm_23),
        openApp(206+Reminder.RAMADAN.ordinal,null),p)
        .addAction(NotificationCompat.Action.Builder(R.drawable.ic_notification,strings.say(R.string.ramadan_prompt_enable),enable).build())
    return postReminder(RAMADAN_ID,builder)
}

/** Turns on Ramadan mode, its reminders and a thirty-day khatma plan (from the Ramadan card). */
fun PrayerNotifications.enableRamadan(runtime: org.najwa.app.NajwaRuntime) {
    val p=runtime.preferences
    val year=hijriDate(java.time.LocalDate.now(p.city.zoneId).plusDays(1),p)?.get(java.time.temporal.ChronoField.YEAR) ?: 0
    runtime.update(p.copy(ramadanMode=true,suhoorReminder=true,taraweehReminder=true,ramadanAsked=year))
    QuranStore.setPlan(appContext,30)
    appContext.getSystemService(NotificationManager::class.java).cancel(RAMADAN_ID)
    DayWidget.update(appContext)
}

/** After Jumu'ah: the week in one gentle line (prayers recorded, pages, adhkar days, khatma). */
private fun PrayerNotifications.showWeekly(p: Preferences): NotificationDelivery {
    val context=appContext
    if(!p.weeklySummary)return NotificationDelivery.ALREADY_POSTED
    val w=WeeklySummary.build(context)
    val strings=context.prayerLanguage()
    val text=strings.say(R.string.weekly_text,Counts.format(context,w.prayers.toLong()),Counts.format(context,w.possible.toLong()),
        Counts.pages(context,w.pages),Counts.format(context,w.adhkarDays.toLong()),Counts.format(context,w.khatmaPercent.toLong()))+
        (org.najwa.app.ui.quizWeekText(strings,QuizStore.load(context),java.time.LocalDate.now(p.city.zoneId),p)?.let {"\n"+it}.orEmpty())
    return postReminder(553,reminderBuilder(ReminderChannels.PRAYER,strings.say(R.string.weekly_title),text,openApp(206+Reminder.WEEKLY.ordinal,null),p))
}

/**
 * "May Allah accept it": as a prayer's silence ends (or after the iqama when silence is off), one card to record it,
 * alone or in congregation, and go on to the after-prayer adhkar. Not posted when the prayer is already marked.
 */
private fun PrayerNotifications.showAfterPrayer(task: ScheduledPrayer,p: Preferences): NotificationDelivery {
    val context=appContext
    val date=prayerDate(task.event,p)
    if(!p.prayerLog || !p.afterPrayerCard || PrayerLogStore(context).read().let {it.status(date,task.event.prayer)!=null || it.excusedNow(date)})return NotificationDelivery.ALREADY_POSTED
    val strings=context.prayerLanguage()
    val name=strings.prayerName(task.event,p)
    val id=AFTER_PRAYER_ID+task.event.prayer.ordinal
    // Opening the adhkar from the card also closes the card.
    val adhkar=openApp(240+task.event.prayer.ordinal,ACTION_ADHKAR) {putExtra("adhkar",2);putExtra("cancel_notification",id);putExtra(LaunchToken.EXTRA,LaunchToken.get(context))}
    val text=strings.say(R.string.after_prayer_text)
    val builder=NotificationCompat.Builder(context,ReminderChannels.PRAYER).setSmallIcon(R.drawable.ic_notification)
        .setContentTitle(strings.say(R.string.after_prayer_title,name)).setContentText(text).setStyle(NotificationCompat.BigTextStyle().bigText(text))
        .setColor(alertColor(p)).setCategory(NotificationCompat.CATEGORY_REMINDER)
        .setContentIntent(adhkar).setAutoCancel(true).setTimeoutAfter(60*60_000L)
        .addAction(prayedAction(context,task,id,org.najwa.core.PrayerStatus.JAMAAH))
        .addAction(prayedAction(context,task,id))
        .addAction(NotificationCompat.Action.Builder(R.drawable.ic_notification,strings.say(R.string.action_after_adhkar),adhkar).build())
        .setVisibility(if(p.lockDetails || p.hideDetails)NotificationCompat.VISIBILITY_PUBLIC else NotificationCompat.VISIBILITY_PRIVATE)
    return postReminder(id,builder)
}
const val AFTER_PRAYER_ID=580
const val LOG_CHECK_ID=600

/** "Have you prayed Asr?" shortly before its time ends, only while the prayer is still unmarked; it replaces that prayer's "May Allah accept it" card. */
private fun PrayerNotifications.showLogCheck(task: ScheduledPrayer,p: Preferences): NotificationDelivery {
    val context=appContext
    val date=prayerDate(task.event,p)
    if(!p.prayerLog || PrayerLogStore(context).read().let {it.status(date,task.event.prayer)!=null || it.excusedNow(date)})return NotificationDelivery.ALREADY_POSTED
    val strings=context.prayerLanguage()
    val name=strings.prayerName(task.event,p)
    val id=LOG_CHECK_ID+task.event.prayer.ordinal
    context.getSystemService(NotificationManager::class.java).cancel(AFTER_PRAYER_ID+task.event.prayer.ordinal)
    val open=openApp(230+task.event.prayer.ordinal,ACTION_PRAYER_LOG)
    val text=strings.say(if(task.event.prayer==Prayer.FAJR) R.string.log_check_fajr_text else R.string.log_check_text,name)
    val builder=NotificationCompat.Builder(context,ReminderChannels.PRAYER).setSmallIcon(R.drawable.ic_notification)
        .setContentTitle(strings.say(R.string.log_check_title,name)).setContentText(text).setStyle(NotificationCompat.BigTextStyle().bigText(text))
        .setColor(alertColor(p)).setCategory(NotificationCompat.CATEGORY_REMINDER)
        .setContentIntent(open).setAutoCancel(true).setTimeoutAfter(40*60_000L)
        .addAction(prayedAction(context,task,id))
        .setVisibility(if(p.lockDetails || p.hideDetails)NotificationCompat.VISIBILITY_PUBLIC else NotificationCompat.VISIBILITY_PRIVATE)
    return postReminder(id,builder)
}

/** "I prayed" button: records the prayer in the private log and dismisses the card. */
internal fun prayedAction(context: Context,task: ScheduledPrayer,notificationId: Int,status: org.najwa.core.PrayerStatus?=null): NotificationCompat.Action {
    val date=task.event.time.atZone(java.time.ZoneId.systemDefault()).toLocalDate()
    val intent=Intent(context,NotificationActionReceiver::class.java).setAction(PrayerNotifications.MARK_PRAYED)
        .putExtra("prayer",task.event.prayer.name).putExtra("eventAt",task.event.time.toEpochMilli()).putExtra("notification",notificationId)
        .apply {if(status!=null)putExtra("status",status.name)}
        .setData(android.net.Uri.parse("najwa://prayed/${task.event.prayer.name}/$date${if(status!=null)"/"+status.name else ""}"))
    val pending=PendingIntent.getBroadcast(context,700+notificationId+(if(status!=null)50 else 0),intent,PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    val label=context.prayerLanguage().getString(if(status==org.najwa.core.PrayerStatus.JAMAAH)R.string.action_prayed_jamaah else R.string.action_prayed)
    return NotificationCompat.Action.Builder(R.drawable.ic_status_iqama,label,pending).build()
}

/** "It is now time for the Asr adhan", spoken before the adhan when enabled. */
private fun PrayerNotifications.spokenAnnouncement(task: ScheduledPrayer,p: Preferences): String? =
    if(!p.announceAdhan) null else appContext.prayerLanguage().let {it.getString(R.string.announce_adhan,it.prayerName(task.event,p))}

/** Posted when the phone's time zone no longer matches the chosen city (travel). */
fun PrayerNotifications.showTravel(context: Context,zone: String,city: String,second: org.najwa.core.City?=null) {
    val strings=context.prayerLanguage();val p=WorshipDay.preferences(context)
    if(!enabled(PrayerNotifications.STATUS))return
    val open=PendingIntent.getActivity(context,203,Intent(context,MainActivity::class.java).setAction(ACTION_CHOOSE_CITY)
        .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    val notification=NotificationCompat.Builder(context,PrayerNotifications.STATUS).setSmallIcon(R.drawable.ic_notification)
        .setContentTitle(strings.say(R.string.travel_title))
        .setContentText(strings.say(R.string.travel_text,city,zone))
        // The traveller's concession, pointed out without ruling on it.
        .setStyle(NotificationCompat.BigTextStyle().bigText(strings.say(R.string.travel_text,city,zone)+"\n"+strings.say(R.string.travel_rukhsa)))
        .setContentIntent(open).setAutoCancel(true).apply {
            // The second city keeps this clock: one tap moves the prayer times there.
            if(second!=null && !p.hideDetails)addAction(0,strings.say(R.string.travel_use_second,second.name),PendingIntent.getBroadcast(context,473,
                Intent(context,NotificationActionReceiver::class.java).setAction(PrayerNotifications.USE_SECOND),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        }.setVisibility(NotificationCompat.VISIBILITY_PRIVATE).veiled(context,p).build()
    runCatching {context.getSystemService(NotificationManager::class.java).notify(470,notification)}
}

/** Back home: the phone's clock matches the home city again while another city is chosen; one tap switches back. */
fun PrayerNotifications.showHomeAgain(context: Context,home: String) {
    val strings=context.prayerLanguage()
    if(!enabled(PrayerNotifications.STATUS))return
    val back=PendingIntent.getBroadcast(context,471,Intent(context,NotificationActionReceiver::class.java).setAction(PrayerNotifications.RETURN_HOME),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    val notification=NotificationCompat.Builder(context,PrayerNotifications.STATUS).setSmallIcon(R.drawable.ic_notification)
        .setContentTitle(strings.say(R.string.travel_home_title,home)).setContentText(strings.say(R.string.travel_home_text))
        .setContentIntent(back).setAutoCancel(true).setVisibility(NotificationCompat.VISIBILITY_PRIVATE).veiled(context,WorshipDay.preferences(context)).build()
    runCatching {context.getSystemService(NotificationManager::class.java).notify(472,notification)}
}
/** The colour chosen for Najwa, on its alerts too. */
internal fun alertColor(p: Preferences)=p.accent.shades.fill.toArgb()
const val ACTION_CHOOSE_CITY="org.najwa.action.CHOOSE_CITY"
const val ACTION_SILENCE_NOW="org.najwa.action.SILENCE_NOW"
const val ACTION_QIBLA="org.najwa.action.QIBLA"
const val ACTION_ZAKAT="org.najwa.action.ZAKAT"
const val ACTION_ADHKAR="org.najwa.action.ADHKAR"
const val ACTION_HEALTH="org.najwa.action.HEALTH"
const val ACTION_PRAYER_LOG="org.najwa.action.PRAYER_LOG"
const val ACTION_TASBEEH="org.najwa.action.TASBEEH"
const val ACTION_QURAN="org.najwa.action.QURAN"
const val ACTION_RAWATIB="org.najwa.action.RAWATIB"

private fun iqamaDeadline(task: ScheduledPrayer,p: Preferences) =
    p.iqamaAt(task.event).toEpochMilli()


/** The confirmed sunnah prayers' notifications: one id each, so marking one clears its card. */
const val RAWATIB_NOTIFICATION=640

/**
 * The sunnah before or after a prayer, with its virtue in one line and a button that marks it prayed (and so feeds
 * the prayer log and the day's counter). Nothing is posted once it is marked, or on a day of excuse.
 */
fun PrayerNotifications.showRatiba(task: ScheduledPrayer,p: Preferences): NotificationDelivery {
    val context=appContext
    val reminder=task.reminder ?: return NotificationDelivery.BLOCKED
    val ratiba=org.najwa.core.Ratiba.of(task.event.prayer,reminder==Reminder.RAWATIB_BEFORE) ?: return NotificationDelivery.BLOCKED
    val runtime=(context.applicationContext as org.najwa.app.NajwaApplication).runtime
    val date=prayerDate(task.event,p)
    val log=runtime.log()
    if(ratiba in log.rawatib[date].orEmpty() || org.najwa.core.SunnahPrayer.RAWATIB in log.sunnah[date].orEmpty() || log.excusedNow(date))
        return NotificationDelivery.ALREADY_POSTED
    val strings=context.prayerLanguage()
    val title=strings.say(org.najwa.app.ui.ratibaTitle(ratiba,p.isJumuah(task.event)))
    val left=org.najwa.core.Ratiba.DAY_RAKAHS-log.rawatibRakahs(date)
    val text=Counts.digits(context,strings.say(org.najwa.app.ui.ratibaVirtue(ratiba))+"\n"+strings.say(R.string.r20_left_today,left,org.najwa.core.Ratiba.DAY_RAKAHS))
    val open=openApp(230+ratiba.ordinal,ACTION_RAWATIB)
    val mark=PendingIntent.getBroadcast(context,770+ratiba.ordinal,Intent(context,NotificationActionReceiver::class.java).setAction(PrayerNotifications.MARK_RATIBA)
        .putExtra("ratiba",ratiba.name).putExtra("date",date.toString()),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    val builder=reminderBuilder(ReminderChannels.SUNNAH,title,text,open,p)
        .addAction(NotificationCompat.Action.Builder(R.drawable.ic_notification,strings.say(R.string.r20_mark_prayed),mark).build())
        .setTimeoutAfter(if(ratiba.before) 40*60_000L else 2*3600_000L)
    return postReminder(RAWATIB_NOTIFICATION+ratiba.ordinal,builder)
}
