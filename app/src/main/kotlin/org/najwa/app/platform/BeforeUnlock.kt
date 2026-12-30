package org.najwa.app.platform

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.net.Uri
import android.os.Build
import android.os.UserManager
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import org.najwa.app.MainActivity
import org.najwa.app.NajwaApplication
import org.najwa.app.R
import org.najwa.app.prayerExecutor
import org.najwa.core.*
import java.util.Locale

/**
 * A phone restarted and not yet unlocked keeps an app's files shut: until the person enters their code, Najwa's settings and
 * records cannot be read. So the little that must not wait is written beforehand in the part of the phone that opens by itself:
 * the coming silences, the adhan and iqama cards, and the alarms. It holds hours and the names of prayers, nothing recorded.
 */
object BeforeUnlock {
    const val WORK="org.najwa.locked.WORK"
    const val RESTORE="org.najwa.locked.RESTORE"
    const val STOP="org.najwa.locked.STOP"
    const val SNOOZE="org.najwa.locked.SNOOZE"
    private const val RING_LATE_MS=5*60_000L
    private const val HORIZON_MS=3*86_400_000L
    private const val KEPT=96

    fun unlocked(context: Context)=runCatching {context.getSystemService(UserManager::class.java)?.isUserUnlocked}.getOrNull()!=false
    /** The storage that opens with the phone, before any code is entered. */
    fun storage(context: Context): Context=context.createDeviceProtectedStorageContext() ?: context
    private fun plan(context: Context)=JsonFile(storage(context),"before-unlock.json")
    private fun marks(context: Context)=JsonFile(storage(context),"before-unlock-done.json")
    private fun JSONArray?.strings()=if(this==null) emptyList() else (0 until length()).map {getString(it)}
    private fun JSONArray?.objects()=if(this==null) emptyList() else (0 until length()).map {getJSONObject(it)}

    // ── Written while the phone is open ──
    /** [tasks]: all that is still to come. Nothing already delivered is in it, so nothing is delivered twice. */
    fun keep(context: Context,tasks: List<ScheduledPrayer>,p: Preferences,notifications: PrayerNotifications,alarms: List<RealAlarm>,now: Long) {
        val until=now+HORIZON_MS
        val silences=tasks.filter {it.action==PrayerAction.SILENCE && it.at.toEpochMilli()<until}.map {t->
            JSONObject().put("id",t.event.id).put("event",t.event.time.toEpochMilli()).put("at",t.at.toEpochMilli()).put("minutes",p.silenceFor(t.event))}
        val cards=tasks.filter {it.at.toEpochMilli()<until}.mapNotNull {t->notifications.plain(t,p)?.let {c->
            JSONObject().put("id",t.id).put("at",t.at.toEpochMilli()).put("number",c.number).put("channel",c.channel).put("title",c.title).put("text",c.text).put("until",c.until).put("adhan",c.adhan).put("open",c.shown)}}
        val rings=alarms.filter {it.at.toEpochMilli() in now..until}.map {ring(context,it,p,notifications)}
        val whole=JSONObject().put("language",org.najwa.app.appLanguage(context)).put("mode",p.mode.name).put("silences",JSONArray(silences)).put("cards",JSONArray(cards)).put("rings",JSONArray(rings))
        val file=plan(context)
        if(runCatching {file.read()?.toString()}.getOrNull()!=whole.toString())file.write(whole)
    }
    private fun ring(context: Context,a: RealAlarm,p: Preferences,n: PrayerNotifications): JSONObject {
        val strings=context.prayerLanguage()
        return JSONObject().put("key",a.key).put("at",a.at.toEpochMilli()).put("open",p.lockDetails || p.hideDetails)
            .put("title",if(p.hideDetails) strings.say(R.string.system_brand) else PrayerAlarms.title(context,a,p))
            .put("text",if(p.hideDetails) strings.say(R.string.system_private_alert) else strings.prayerTime(a.at,p))
            // A sound file of the person's own cannot be opened yet: Najwa's adhan stands in for it.
            .put("sound",if(a.kind==AlarmKind.ADHAN) builtIn(context,n.adhanSoundUri(a.prayer)).toString() else "")
            .put("flip",p.flipToStop).put("flash",p.flashAlert).put("stop",strings.say(R.string.sound_stop_23)).put("snooze",strings.say(R.string.alarm_snooze))
    }
    private fun builtIn(context: Context,uri: Uri)=if(uri.scheme=="android.resource") uri else AdhanSounds.builtInUri(context,2)

    // ── Read once it is unlocked ──
    /** What was already shown or rung before the phone was unlocked. */
    fun delivered(context: Context,id: String)=runCatching {id in marks(context).read()?.optJSONArray("done").strings()}.getOrDefault(false)
    /** Najwa's own work takes over: these alarms go, and an alarm put off before the unlock still rings. */
    fun handOver(context: Context) {
        val manager=context.getSystemService(AlarmManager::class.java)
        manager.cancel(pending(context,WORK));LockedRestore(context).cancel()
        val j=runCatching {marks(context).read()}.getOrNull() ?: return
        val put=j.optJSONArray("snoozed").strings().mapNotNull(RealAlarm::of)
        if(put.isEmpty())return
        PrayerAlarms.adopt(context,put)
        marks(context).write(j.put("snoozed",JSONArray()))
    }

    // ── While it is locked ──
    private fun pending(context: Context,action: String,key: String="",code: Int=0,id: String="",at: Long=0)=PendingIntent.getBroadcast(context,910+code,
        Intent(context,LockedReceiver::class.java).setAction(action).putExtra("key",key).putExtra("id",id).putExtra("at",at),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    private class LockedRestore(private val context: Context): RestoreAlarm {
        private val manager=context.getSystemService(AlarmManager::class.java)
        override fun schedule(id: String,deadline: Long) {
            check(Build.VERSION.SDK_INT<31 || manager.canScheduleExactAlarms()) {"exact_access_unavailable"}
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,deadline+120_000L,pending(context,RESTORE,code=2,id=id,at=deadline))
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,deadline,pending(context,RESTORE,code=1,id=id,at=deadline))
        }
        override fun cancel() {manager.cancel(pending(context,RESTORE,code=1));manager.cancel(pending(context,RESTORE,code=2))}
    }
    private fun sessions(context: Context,now: ()->Long)=SilenceSessionManager(AndroidJournal(context),AndroidAudio(context),LockedRestore(context),now)

    /** The phone has just started, or a moment written in the plan has come: the sound is settled first, then what is due is done. */
    @Synchronized fun work(context: Context,restore: String?=null,clock: ()->Long=System::currentTimeMillis) {
        val sessions=sessions(context,clock)
        runCatching {if(restore!=null) sessions.restore(restore) else sessions.reconcile()}.onFailure {Log.w(TAG,"locked sound",it)}
        val j=runCatching {plan(context).read()}.getOrNull() ?: return
        val now=clock()
        val mode=runCatching {Ringer.valueOf(j.getString("mode"))}.getOrDefault(Ringer.SILENT)
        val silences=j.optJSONArray("silences").objects();val cards=j.optJSONArray("cards").objects();val rings=j.optJSONArray("rings").objects()+snoozed(context)
        silences.filter {now>=it.getLong("at") && now<it.getLong("event")+it.getInt("minutes")*60_000L}.forEach {s->
            runCatching {sessions.start(s.getString("id"),s.getLong("event"),s.getInt("minutes"),mode,wait=true)}.onFailure {Log.w(TAG,"locked silence",it)}}
        val again=runCatching {sessions.recheck(mode) {id->silences.any {it.getString("id")==id}}}.getOrNull()
        val strings=strings(context)
        cards.filter {now-it.getLong("at") in 0..NOTIFICATION_GRACE_MS && !delivered(context,it.getString("id"))}.forEach {c->
            done(context,c.getString("id"));runCatching {card(context,strings,c,now)}.onFailure {Log.w(TAG,"locked card",it)}}
        rings.filter {now-it.getLong("at") in 0..RING_LATE_MS && !delivered(context,it.getString("key"))}.forEach {r->
            done(context,r.getString("key"));runCatching {sound(context,strings,r)}.onFailure {Log.w(TAG,"locked ring",it)}}
        val loud=(silences+rings).map {it.getLong("at")}.filter {it>now}.minOrNull()
        val next=listOfNotNull(loud,again,cards.map {it.getLong("at")}.filter {it>now}.minOrNull()).minOrNull()
        if(next!=null)arm(context,next,next==loud)
    }
    private fun arm(context: Context,at: Long,critical: Boolean) {
        val manager=context.getSystemService(AlarmManager::class.java);val intent=pending(context,WORK,at=at)
        runCatching {when {
            Build.VERSION.SDK_INT>=31 && !manager.canScheduleExactAlarms() -> manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,intent)
            critical -> manager.setAlarmClock(AlarmManager.AlarmClockInfo(at,PendingIntent.getActivity(context,202,Intent(context,MainActivity::class.java),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)),intent)
            else -> manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,intent)
        }}.onFailure {Log.w(TAG,"locked alarm",it)}
    }
    /** Najwa's words in the chosen language, whether or not the choice itself can be read yet. */
    fun strings(context: Context)=if(unlocked(context)) context.prayerLanguage() else language(context,runCatching {plan(context).read()?.optString("language")}.getOrNull().orEmpty().ifEmpty {"ar"})
    private fun language(context: Context,tag: String)=context.createConfigurationContext(Configuration(context.resources.configuration).apply {setLocale(Locale.forLanguageTag(tag))}) ?: context
    private fun done(context: Context,id: String) {
        val j=runCatching {marks(context).read()}.getOrNull() ?: JSONObject()
        runCatching {marks(context).write(j.put("done",JSONArray((j.optJSONArray("done").strings()+id).takeLast(KEPT))))}
    }
    private fun open(context: Context)=PendingIntent.getActivity(context,201,Intent(context,MainActivity::class.java).putExtra("open_home",true)
        .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    private fun NotificationCompat.Builder.asChosen(context: Context,strings: Context,channel: String,icon: Int,shown: Boolean)=
        if(shown) setVisibility(NotificationCompat.VISIBILITY_PUBLIC) else setVisibility(NotificationCompat.VISIBILITY_PRIVATE).setPublicVersion(
            NotificationCompat.Builder(context,channel).setSmallIcon(icon).setContentTitle(strings.getString(R.string.system_brand)).setContentText(strings.getString(R.string.system_private_alert)).build())
    private fun card(context: Context,strings: Context,c: JSONObject,now: Long) {
        val channel=c.getString("channel");val icon=if(c.optBoolean("adhan")) R.drawable.ic_status_adhan else R.drawable.ic_status_iqama
        context.getSystemService(NotificationManager::class.java).notify(c.getInt("number"),NotificationCompat.Builder(context,channel).setSmallIcon(icon)
            .setContentTitle(c.getString("title")).setContentText(c.getString("text")).setColor(0xFF1F9E74.toInt()).setContentIntent(open(context)).setAutoCancel(true)
            .setCategory(if(c.optBoolean("adhan")) NotificationCompat.CATEGORY_ALARM else NotificationCompat.CATEGORY_REMINDER).setWhen(c.getLong("at")).setShowWhen(true)
            .setTimeoutAfter((c.getLong("until")-now).coerceAtLeast(60_000L)).asChosen(context,strings,channel,icon,c.optBoolean("open")).build())
    }
    private fun sound(context: Context,strings: Context,r: JSONObject) {
        val a=RealAlarm.of(r.getString("key")) ?: return
        val channel=PrayerNotifications.ALARM;val icon=if(a.kind==AlarmKind.IQAMA) R.drawable.ic_status_iqama else R.drawable.ic_status_adhan
        val shown=NotificationCompat.Builder(context,channel).setSmallIcon(icon).setContentTitle(r.getString("title")).setContentText(r.getString("text")).setColor(0xFF126D53.toInt()).setColorized(true)
            .setCategory(NotificationCompat.CATEGORY_ALARM).setPriority(NotificationCompat.PRIORITY_MAX).setOngoing(true).setOnlyAlertOnce(true).setShowWhen(false).setContentIntent(open(context))
            .addAction(R.drawable.ic_status_adhan,r.getString("stop"),pending(context,STOP,a.key,10+a.id))
            .addAction(R.drawable.ic_notification,r.getString("snooze"),pending(context,SNOOZE,a.key,110+a.id))
            .asChosen(context,strings,channel,icon,r.optBoolean("open")).build()
        // The phone keeps a copy of its alarm tone for just this time; where it does not, Najwa's own sound rings.
        val tone=Settings.System.DEFAULT_ALARM_ALERT_URI.takeIf {runCatching {context.contentResolver.openAssetFileDescriptor(it,"r")!!.close()}.isSuccess} ?: AdhanSounds.builtInUri(context,1)
        val uri=r.optString("sound").takeIf {it.isNotEmpty()}?.let(Uri::parse) ?: tone
        val settings=Preferences(flipToStop=r.optBoolean("flip",true),flashAlert=r.optBoolean("flash"))
        val started=runCatching {AdhanPlayer.ring(context,uri,a.id,shown,settings,loop=a.kind!=AlarmKind.ADHAN)}.getOrDefault(false)
        if(!started)context.getSystemService(NotificationManager::class.java).notify(a.id,shown)
    }
    /** Alarms put off before the unlock, in the plan's own form. */
    private fun snoozed(context: Context): List<JSONObject> {
        val rings=runCatching {plan(context).read()?.optJSONArray("rings").objects()}.getOrDefault(emptyList())
        return runCatching {marks(context).read()?.optJSONArray("snoozed").strings()}.getOrDefault(emptyList()).mapNotNull {key->
            val a=RealAlarm.of(key) ?: return@mapNotNull null
            val like=rings.firstOrNull {r->RealAlarm.of(r.getString("key"))?.let {it.kind==a.kind && it.event==a.event}==true} ?: return@mapNotNull null
            JSONObject(like.toString()).put("key",key).put("at",a.at.toEpochMilli())
        }
    }
    internal fun stop(context: Context,key: String) {
        val a=RealAlarm.of(key) ?: return
        AdhanPlayer.stop(context,a.id)
        context.getSystemService(NotificationManager::class.java).cancel(a.id)
    }
    internal fun snooze(context: Context,key: String,now: Long=System.currentTimeMillis()) {
        val a=RealAlarm.of(key) ?: return
        val later=a.copy(at=java.time.Instant.ofEpochMilli(now+PrayerAlarms.SNOOZE_MINUTES*60_000L),snoozed=true)
        val j=runCatching {marks(context).read()}.getOrNull() ?: JSONObject()
        marks(context).write(j.put("snoozed",JSONArray(j.optJSONArray("snoozed").strings().filter {RealAlarm.of(it)?.id!=a.id}+later.key)))
        work(context)
    }
    private const val TAG="Najwa"
}

/** Awake before the phone is unlocked. Once it is, everything that reaches it is given to Najwa's own work. */
class LockedReceiver: BroadcastReceiver() {
    override fun onReceive(context: Context,intent: Intent) {
        val key=intent.getStringExtra("key").orEmpty();val id=intent.getStringExtra("id").orEmpty();val at=intent.getLongExtra("at",0)
        val waiting=goAsync()
        prayerExecutor.execute {
            try {
                if(intent.action==BeforeUnlock.STOP || intent.action==BeforeUnlock.SNOOZE)BeforeUnlock.stop(context,key)
                if(!BeforeUnlock.unlocked(context)) when(intent.action) {
                    Intent.ACTION_LOCKED_BOOT_COMPLETED,BeforeUnlock.WORK -> BeforeUnlock.work(context)
                    BeforeUnlock.RESTORE -> BeforeUnlock.work(context,id)
                    BeforeUnlock.SNOOZE -> BeforeUnlock.snooze(context,key)
                } else {
                    val runtime by lazy {(context.applicationContext as NajwaApplication).runtime}
                    when(intent.action) {
                        BeforeUnlock.WORK -> runtime.receive("org.najwa.prayer","",at)
                        BeforeUnlock.RESTORE -> runtime.receive("org.najwa.restore",id,at)
                        BeforeUnlock.SNOOZE -> PrayerAlarms.snooze(context,key)
                    }
                }
            } finally {waiting.finish()}
        }
    }
}
