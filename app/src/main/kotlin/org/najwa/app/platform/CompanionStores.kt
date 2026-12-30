package org.najwa.app.platform

import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.core.app.NotificationCompat
import org.json.JSONArray
import org.json.JSONObject
import org.najwa.app.MainActivity
import org.najwa.app.R
import org.najwa.core.*
import java.time.LocalDate

/** Mosque profiles: each keeps its own iqama times. */
class MosqueStore(context: Context) {
    private val file=JsonFile(context,"mosques.json")
    fun all(): List<Mosque> = runCatching {
        val a=file.read()?.optJSONArray("mosques") ?: return emptyList()
        (0 until a.length()).mapNotNull {i->runCatching {
            val o=a.getJSONObject(i)
            val minutes=o.getJSONObject("iqama")
            Mosque(o.getString("id"),o.getString("name"),dailyPrayers.associateWith {minutes.getInt(it.name)},
                o.optInt("jumuahSilence",0).takeIf {it in 5..120})
        }.getOrNull()}.take(MOST)
    }.getOrDefault(emptyList())
    fun save(list: List<Mosque>) {
        file.write(JSONObject().put("mosques",JSONArray(list.map {m->
            JSONObject().put("id",m.id).put("name",m.name).put("jumuahSilence",m.jumuahSilence ?: 0)
                .put("iqama",JSONObject().apply {m.iqamaMinutes.forEach {(prayer,minutes)->put(prayer.name,minutes)}})
        })))
    }
    /** A mosque already here keeps its place. */
    fun upsert(m: Mosque) {
        val list=all()
        if(list.any {it.id==m.id}) save(list.map {if(it.id==m.id) m else it}) else if(list.size<MOST) save(list+m)
    }
    fun delete(id: String) = save(all().filterNot {it.id==id})
    companion object {const val MOST=50}
}

/** The private prayer log, kept only on this phone. */
class PrayerLogStore(context: Context) {
    private val file=JsonFile(context,"prayer-log.json")
    fun read(): PrayerLog = runCatching {
        val j=file.read() ?: return PrayerLog()
        val days=j.optJSONObject("days") ?: JSONObject()
        val detail=j.optJSONObject("detail") ?: JSONObject()
        val sunnah=j.optJSONObject("sunnah") ?: JSONObject()
        PrayerLog(days.keys().asSequence().mapNotNull {key->
            runCatching {
                val a=days.getJSONArray(key)
                LocalDate.parse(key) to (0 until a.length()).map {Prayer.valueOf(a.getString(it))}.filter {it.isPrayer}.toSet()
            }.getOrNull()
        }.toMap(),j.optInt("qada",0).coerceIn(0,100_000),
        detail.keys().asSequence().mapNotNull {key->
            runCatching {
                val o=detail.getJSONObject(key)
                LocalDate.parse(key) to o.keys().asSequence().mapNotNull {k->runCatching {Prayer.valueOf(k) to PrayerStatus.valueOf(o.getString(k))}.getOrNull()}
                    .filter {it.first.isPrayer}.toMap()
            }.getOrNull()
        }.toMap(),
        sunnah.keys().asSequence().mapNotNull {key->
            runCatching {
                val a=sunnah.getJSONArray(key)
                LocalDate.parse(key) to (0 until a.length()).mapNotNull {runCatching {SunnahPrayer.valueOf(a.getString(it))}.getOrNull()}.toSet()
            }.getOrNull()
        }.toMap(),
        j.optJSONArray("excused")?.let {a->(0 until a.length()).mapNotNull {day(a.optString(it))}.toSet()} ?: emptySet(),
        day(j.optString("excusedSince")),day(j.optString("resumed")),
        j.optJSONObject("owed")?.let {o->o.keys().asSequence().associateWith {o.optBoolean(it,false)}} ?: emptyMap(),
        j.optJSONObject("rawatib")?.let {o->o.keys().asSequence().mapNotNull {key->
            runCatching {
                val a=o.getJSONArray(key)
                LocalDate.parse(key) to (0 until a.length()).mapNotNull {runCatching {org.najwa.core.Ratiba.valueOf(a.getString(it))}.getOrNull()}.toSet()
            }.getOrNull()
        }.toMap()} ?: emptyMap())
    }.getOrDefault(PrayerLog())
    private fun day(text: String)=runCatching {LocalDate.parse(text)}.getOrNull()
    fun write(log: PrayerLog) {
        file.write(JSONObject().put("qada",log.qada).put("days",JSONObject().apply {
            log.days.forEach {(date,prayers)->put(date.toString(),JSONArray(prayers.map {it.name}))}
        }).put("detail",JSONObject().apply {
            log.detail.forEach {(date,marks)->put(date.toString(),JSONObject().apply {marks.forEach {(prayer,status)->put(prayer.name,status.name)}})}
        }).put("sunnah",JSONObject().apply {
            log.sunnah.forEach {(date,done)->put(date.toString(),JSONArray(done.map {it.name}))}
        }).put("excused",JSONArray(log.excused.map {it.toString()})).put("excusedSince",log.excusedSince?.toString() ?: "")
            .put("resumed",log.resumed?.toString() ?: "").put("owed",JSONObject().apply {log.owed.forEach {(key,open)->put(key,open)}})
            .put("rawatib",JSONObject().apply {log.rawatib.forEach {(date,done)->put(date.toString(),JSONArray(done.map {it.name}))}}))
    }
}

/** A way of calculating picked by hand is not changed by the city chosen after it. */
object MethodChoice {
    private fun store(context: Context)=context.getSharedPreferences("method-choice",Context.MODE_PRIVATE)
    fun byHand(context: Context)=store(context).getBoolean("byHand",false)
    fun keep(context: Context)=store(context).edit().putBoolean("byHand",true).apply()
}

/** What can stop Najwa's alerts from arriving, in order of importance. */
enum class HealthIssue { NOTIFICATIONS, CHANNELS, EXACT_ALARMS, RINGER_ACCESS, BATTERY, SOUND, LAUNCH }

/**
 * Whether the phone lets Najwa be woken at the prayers. Exact alarms come on time under the ordinary "optimised" battery setting, so
 * that is not asked to change: only a phone that was told to hold Najwa back is spoken of. The makers with a page of their own are
 * asked about by [MakerLaunch].
 */
fun worksInBackground(context: Context): Boolean = runCatching {
    if(android.os.Build.VERSION.SDK_INT>=28 && context.getSystemService(android.app.ActivityManager::class.java).isBackgroundRestricted)return@runCatching false
    !(android.os.Build.VERSION.SDK_INT>=30 && context.getSystemService(android.app.usage.UsageStatsManager::class.java).appStandbyBucket==android.app.usage.UsageStatsManager.STANDBY_BUCKET_RESTRICTED)
}.getOrDefault(true)

fun healthIssues(context: Context,runtime: org.najwa.app.NajwaRuntime): List<HealthIssue> {
    val p=runtime.preferences
    val alerts=p.adhanNotifications || p.iqamaNotifications || p.fridayReminder || p.preAdhanReminder || p.wakeAlarm || p.alarmAdhan || p.alarmIqama
    return buildList {
        if(alerts && !runtime.notifications.granted) add(HealthIssue.NOTIFICATIONS)
        if(alerts && runtime.notifications.granted && listOfNotNull(
                PrayerNotifications.ADHAN.takeIf {p.adhanNotifications},PrayerNotifications.IQAMA.takeIf {p.iqamaNotifications},
                PrayerNotifications.FRIDAY.takeIf {p.fridayReminder},PrayerNotifications.PRE_ADHAN.takeIf {p.preAdhanReminder}
            ).any {!runtime.notifications.enabled(it)}) add(HealthIssue.CHANNELS)
        if((alerts || p.autoSilent) && !runtime.alarms.exactAccess) add(HealthIssue.EXACT_ALARMS)
        if(p.autoSilent && !runtime.audio.capable()) add(HealthIssue.RINGER_ACCESS)
        if((alerts || p.autoSilent) && MakerLaunch.needed(context)) add(HealthIssue.LAUNCH)
        // Where the maker's own page decides, Android's battery list changes nothing.
        if((alerts || p.autoSilent) && MakerLaunch.maker()?.batteryToo!=false && !worksInBackground(context))
            add(HealthIssue.BATTERY)
        if(p.adhanNotifications && runtime.notifications.sounds.selected().error!=null) add(HealthIssue.SOUND)
    }
}
/** 100 when nothing stands in the way; battery optimisation weighs least. */
fun healthScore(issues: List<HealthIssue>) = issues.fold(100) {acc,it->acc-(if(it==HealthIssue.BATTERY) 10 else if(it==HealthIssue.SOUND) 15 else 25)}.coerceAtLeast(0)

/** Once a day at most: tells the person when a newly broken permission would silence their alerts.
 * [stillSilent]: the access was taken away during a silence, so the phone stays silent after the prayer and only the person can end it. */
fun notifyHealthProblem(context: Context,issues: List<HealthIssue>,stillSilent: Boolean=false) {
    val serious=issues.filter {it!=HealthIssue.BATTERY && it!=HealthIssue.NOTIFICATIONS && it!=HealthIssue.LAUNCH}
    val state=context.getSharedPreferences("health",Context.MODE_PRIVATE)
    val key=(serious.map {it.name}+listOfNotNull("STILL_SILENT".takeIf {stillSilent})).joinToString(",")
    // The sound is back: a notice that says the phone is still silent must not stay.
    if(!stillSilent && state.getString("last","").orEmpty().endsWith("STILL_SILENT"))
        runCatching {context.getSystemService(NotificationManager::class.java).cancel(PrayerNotifications.HEALTH_ID)}
    if(key.isEmpty()) {state.edit().remove("last").apply();return}
    val now=System.currentTimeMillis()
    if(state.getString("last","")==key && now-state.getLong("at",0)<24*3600_000L)return
    val strings=context.prayerLanguage()
    val open=PendingIntent.getActivity(context,209,Intent(context,MainActivity::class.java).setAction(ACTION_HEALTH)
        .addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP),PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    val words=strings.say(if(stillSilent) R.string.health_silent_text_23 else R.string.health_alert_text)
    val notification=NotificationCompat.Builder(context,PrayerNotifications.STATUS).setSmallIcon(R.drawable.ic_notification)
        .setContentTitle(strings.say(if(stillSilent) R.string.health_silent_title_23 else R.string.health_alert_title)).setContentText(words)
        .setStyle(NotificationCompat.BigTextStyle().bigText(words))
        .setContentIntent(open).setAutoCancel(true).build()
    runCatching {context.getSystemService(NotificationManager::class.java).notify(PrayerNotifications.HEALTH_ID,notification)}
    state.edit().putString("last",key).putLong("at",now).apply()
}

/** Automation (Tasker and similar): "org.najwa.action.PRAYER_EVENT" with prayer and stage extras. */
const val ACTION_PRAYER_EVENT="org.najwa.action.PRAYER_EVENT"
fun broadcastPrayerEvent(context: Context,task: ScheduledPrayer) {
    val stage=when(task.action) {
        PrayerAction.ADHAN -> "adhan"
        // The timer goes through every stage: only the one at the adhan is the adhan.
        PrayerAction.LIVE -> if(task.at==task.event.time) "adhan" else return
        PrayerAction.IQAMA -> "iqama"
        PrayerAction.SILENCE -> "silence"
        PrayerAction.PRE_ADHAN -> "before_adhan"
        else -> return
    }
    context.sendBroadcast(Intent(ACTION_PRAYER_EVENT).putExtra("prayer",task.event.prayer.name.lowercase())
        .putExtra("stage",stage).putExtra("time",task.event.time.toEpochMilli()))
}
