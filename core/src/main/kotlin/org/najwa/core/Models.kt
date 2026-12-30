package org.najwa.core

import java.time.*
import java.time.format.DateTimeFormatter
import java.util.Locale

enum class Prayer(val label: String) { FAJR("الفجر"), SUNRISE("الشروق"), DHUHR("الظهر"), ASR("العصر"), MAGHRIB("المغرب"), ISHA("العشاء"); val isPrayer get() = this != SUNRISE }
/** [ishaInterval]: fixed minutes after maghrib instead of an angle. [adjustments]: the
 * authority's published minute corrections per time (adhan library conventions). */
/** [maghribAngle]: maghrib when the sun is this far below the horizon (Shia methods) instead of sunset.
 * [seasonal]: the Moonsighting Committee's seasonal twilight limits. */
enum class Method(val label: String, val fajr: Double, val isha: Double, val ishaInterval: Int = 0, val adjustments: Map<Prayer,Int> = emptyMap(),
                  val maghribAngle: Double = 0.0, val seasonal: Boolean = false) {
    UMM_AL_QURA("أم القرى",18.5,0.0,90), MWL("رابطة العالم الإسلامي",18.0,17.0), EGYPTIAN("الهيئة المصرية",19.5,17.5),
    ISNA("أمريكا الشمالية (ISNA)",15.0,15.0), KARACHI("كراتشي",18.0,18.0),
    DUBAI("دبي",18.2,18.2,0,mapOf(Prayer.SUNRISE to -3,Prayer.DHUHR to 3,Prayer.ASR to 3,Prayer.MAGHRIB to 3)),
    KUWAIT("الكويت",18.0,17.5), QATAR("قطر",18.0,0.0,90),
    SINGAPORE("سنغافورة",20.0,18.0,0,mapOf(Prayer.DHUHR to 1)),
    TURKEY("تركيا (ديانت)",18.0,17.0,0,mapOf(Prayer.SUNRISE to -7,Prayer.DHUHR to 5,Prayer.ASR to 4,Prayer.MAGHRIB to 7)),
    FRANCE("فرنسا (UOIF)",12.0,12.0),
    MOONSIGHTING("لجنة رؤية الهلال",18.0,18.0,0,mapOf(Prayer.DHUHR to 5,Prayer.MAGHRIB to 3),seasonal=true),
    TEHRAN("طهران",17.7,14.0,maghribAngle=4.5),
    JAFARI("الجعفري (قم)",16.0,14.0,maghribAngle=4.0),
    // Compared with the timetables of the Habous ministry, Tunisia's weather institute and JAKIM (December 2026).
    MOROCCO("المغرب",19.0,17.0,0,mapOf(Prayer.DHUHR to 5,Prayer.MAGHRIB to 5)),
    TUNISIA("تونس",18.0,18.0,0,mapOf(Prayer.DHUHR to 7,Prayer.MAGHRIB to 3)),
    MALAYSIA("ماليزيا (JAKIM)",18.0,18.0,0,mapOf(Prayer.FAJR to 2,Prayer.DHUHR to 2,Prayer.ASR to 1,Prayer.MAGHRIB to 1,Prayer.ISHA to 1)),
    // Compared with the published timetable that names the Indonesian ministry as its source (Jakarta and Surabaya; March, June, December 2026).
    INDONESIA("إندونيسيا",20.0,18.0,0,mapOf(Prayer.FAJR to 3,Prayer.SUNRISE to -3,Prayer.DHUHR to 4,Prayer.ASR to 3,Prayer.MAGHRIB to 4,Prayer.ISHA to 3)),
    CUSTOM("زوايا مخصصة",18.0,17.0) }
enum class HighLatitude(val label: String) { MIDDLE("منتصف الليل"), SEVENTH("سُبع الليل"), ANGLE("نسبة زاوية الشفق") }
enum class ThemeChoice(val label: String) { SYSTEM("النظام"), DARK("داكن"), LIGHT("فاتح") }
enum class WidgetTheme(val label: String) { AUTO("تلقائي"), DARK("داكن"), LIGHT("فاتح") }
/** The colour of Najwa's accents, chosen by the person. */
enum class Accent { JADE, SKY, GOLD, VIOLET, ROSE }
/** How strongly a count is felt under the finger. */
enum class TouchStrength { LIGHT, MEDIUM, STRONG }
/** How many pages the settings keep at their top. */
const val PINNED_SETTINGS = 3
/** The look of the live prayer timer: a ring, a bar with the prayer's name, or the numbers alone. */
enum class TimerLook { RING, BAR, MINIMAL }
/** The iqama of every install before 1.13, and of any settings file that has none: never changed under someone who already uses Najwa. */
fun defaultIqamaMinutes() = mapOf(Prayer.FAJR to 20,Prayer.DHUHR to 15,Prayer.ASR to 15,Prayer.MAGHRIB to 5,Prayer.ISHA to 15)
/** What a new install begins with. */
fun freshIqamaMinutes() = mapOf(Prayer.FAJR to 25,Prayer.DHUHR to 20,Prayer.ASR to 20,Prayer.MAGHRIB to 10,Prayer.ISHA to 20)
fun defaultSilenceMinutes() = mapOf(Prayer.FAJR to 35,Prayer.DHUHR to 30,Prayer.ASR to 30,Prayer.MAGHRIB to 20,Prayer.ISHA to 30)
val dailyPrayers: Set<Prayer> = Prayer.entries.filter {it.isPrayer}.toSet()
data class City(val name: String, val latitude: Double, val longitude: Double, val zone: String,
                val countryCode: String? = null, val catalogId: String? = null) {
    init { require(latitude.isFinite() && latitude in -90.0..90.0); require(longitude.isFinite() && longitude in -180.0..180.0); ZoneId.of(zone) }
    val zoneId get() = ZoneId.of(zone)
}
data class Preferences(
    val city: City = Cities.all.first(), val method: Method = Method.UMM_AL_QURA,
    val hanafi: Boolean = false, val highLatitude: HighLatitude = HighLatitude.MIDDLE,
    val customFajr: Double = 18.0, val customIsha: Double = 17.0,
    val theme: ThemeChoice = ThemeChoice.SYSTEM, val hour24: Boolean = false,
    val autoSilent: Boolean = false, val enabled: Set<Prayer> = Prayer.entries.filter { it.isPrayer }.toSet(),
    val durationMinutes: Int = 15, val mode: Ringer = Ringer.SILENT,
    val adhanNotifications: Boolean = false, val iqamaNotifications: Boolean = false,
    val iqamaMinutes: Map<Prayer,Int> = defaultIqamaMinutes(),
    val silenceMinutes: Map<Prayer,Int> = defaultSilenceMinutes(),
    val showIqamaCountdown: Boolean = true,
    val widgetTheme: WidgetTheme = WidgetTheme.AUTO,
    val widgetOpacity: Int = 85,
    val fridayReminder: Boolean = false,
    val fridayLeadMinutes: Int = DEFAULT_FRIDAY_LEAD_MINUTES,
    val showLockScreenDetails: Boolean = false,
    /** Outside the app only «Najwa» is said: no prayer, no city, nothing of what was recorded or written. */
    val hideDetails: Boolean = false,
    val adhanPrayers: Set<Prayer> = dailyPrayers,
    val iqamaPrayers: Set<Prayer> = dailyPrayers,
    /** Manual minute corrections per time (including sunrise), to match a local mosque or calendar. */
    val offsets: Map<Prayer,Int> = emptyMap(),
    /** Days added to the Umm al-Qura Hijri date where the local month starts differently. */
    val hijriOffset: Int = 0,
    val preAdhanReminder: Boolean = false,
    val preAdhanMinutes: Int = DEFAULT_PRE_ADHAN_MINUTES,
    /** On Fridays Dhuhr is shown as Jumu'ah and uses its own (longer) silence window. */
    val jumuah: Boolean = true,
    val fridaySilenceMinutes: Int = DEFAULT_FRIDAY_SILENCE_MINUTES,
    val dynamicColor: Boolean = false,
    /** Height above sea level in metres; lowers the apparent horizon for sunrise and sunset. */
    val elevation: Int = 0,
    val showExtraTimes: Boolean = false,
    /** Ramadan: iftar countdown at home, optional suhoor and taraweeh reminders. */
    val ramadanMode: Boolean = true,
    val suhoorReminder: Boolean = false, val suhoorMinutes: Int = 45,
    val taraweehReminder: Boolean = false, val taraweehMinutes: Int = 20,
    val sunriseReminder: Boolean = false, val sunriseLeadMinutes: Int = 15,
    val duhaReminder: Boolean = false, val qiyamReminder: Boolean = false,
    /** Reminders for the twelve rak'at of the confirmed sunnah prayers (see [Ratiba]). */
    val rawatibReminder: Boolean = false,
    val adhkarReminders: Boolean = false, val kahfReminder: Boolean = false, val fastingReminders: Boolean = false,
    /** The day the zakat year comes round, as Hijri month*100+day (0: no reminder). */
    val zakatHawl: Int = 0,
    /** Ongoing iqama countdown (Live Updates / Now Bar on Android 16+). */
    val liveIqama: Boolean = true,
    /** Najwa plays the adhan itself: fade-in, flip or volume key to stop, quiet during calls. */
    val enhancedAdhan: Boolean = false, val adhanFadeIn: Boolean = true, val flipToStop: Boolean = true,
    val headphonesOnly: Boolean = false, val quietDuringCalls: Boolean = true,
    val announceAdhan: Boolean = false, val flashAlert: Boolean = false,
    val prayerLog: Boolean = true, val largeDisplay: Boolean = false,
    /** A short Quranic or prophetic dua on the home screen, changing daily. */
    val dailyDua: Boolean = true,
    /** Prayer log: a gentle "Have you prayed?" before a prayer's time runs out, when it is not marked yet. */
    val logCheckIn: Boolean = false,
    val secondCity: City? = null,
    /** Broadcast prayer events for automation apps such as Tasker. */
    val broadcastEvents: Boolean = false,
    /** Id of the mosque profile whose iqama times are in use. */
    val activeMosque: String? = null,
    /** A reminder of the day's Quran portion, 30 minutes after [wirdReminderAfter] (Fajr, Asr or Isha), only while pages remain. */
    val wirdReminder: Boolean = false,
    val wirdReminderAfter: Prayer = Prayer.ISHA,
    /** When a prayer's silence ends: "May Allah accept it", with prayed / prayed in congregation / after-prayer adhkar. */
    val afterPrayerCard: Boolean = false,
    /** Digits for counts in the worship pages, widget and reminders. */
    val digits: Digits = Digits.AUTO,
    /** Sleep adhkar reminder, [sleepReminderMinutes] after Isha. */
    val sleepReminder: Boolean = false,
    val sleepReminderMinutes: Int = 90,
    /** The week in one gentle line after Jumu'ah. */
    val weeklySummary: Boolean = false,
    /** An iqama at the same hour every day (minutes from midnight in the city), in place of minutes after the adhan. */
    val iqamaClock: Map<Prayer,Int> = emptyMap(),
    /** Home keeps to the next prayer, the day's times and the tools, written large. */
    val simpleMode: Boolean = false,
    /** The parts of home in the person's order (any missing part follows, in its place), and those they hid. */
    val homeOrder: List<HomeBlock> = HomeBlock.entries,
    val homeHidden: Set<HomeBlock> = emptySet(),
    /** The card of the next prayer at the head of home. */
    val homeHero: HeroStyle = HeroStyle.FULL,
    // ── Place ──
    /** The home city, kept while travelling. */
    val homeCity: City? = null,
    /** The cities chosen last, the newest first: one tap to go back. */
    val recentCities: List<City> = emptyList(),
    /** Phone time zone for which the travel card was dismissed. */
    val travelSeen: String? = null,
    /** The phone's own time zone when the city was chosen: two countries may share the same clock. */
    val phoneZone: String? = null,
    /** Where the sun does not rise or set for weeks: the times of the nearest latitude where it does. An estimate, chosen by the person. */
    val polarEstimate: Boolean = false,
    /** What belongs to a place (its mosque, fixed iqama hours, corrections, height), kept for when the person comes back to it. */
    val placeSetups: Map<String,PlaceSetup> = emptyMap(),
    // ── Look ──
    val accent: Accent = Accent.JADE,
    /** A picture of the prayer beside its alert. */
    val alertPicture: Boolean = false,
    // ── Gentle reminders ──
    /** The suhoor reminder on the days of voluntary fasting as well. */
    val fastingSuhoor: Boolean = false,
    /** One day the person means to fast (a made-up day, or any other), for its suhoor alone. */
    val fastPlanned: java.time.LocalDate? = null,
    /** The last third of the night, in the last ten nights of Ramadan only. */
    val lastTenQiyam: Boolean = false,
    /** Zakat al-fitr, on the 28th of Ramadan. */
    val fitrReminder: Boolean = false,
    /** The memorised pages whose review is due, after a chosen prayer. */
    val memoReminder: Boolean = false, val memoReminderAfter: Prayer = Prayer.ASR,
    /** The home hifz circle, on days with something to hear. */
    val circleReminder: Boolean = false, val circleReminderAfter: Prayer = Prayer.ASR,
    /** The day the zakat year began, as days since 1970, when a date was picked; 0 when only its Hijri day is known. */
    val zakatSince: Int = 0,
    /** The question of the day, at a minute of the city's own day. */
    val quizReminder: Boolean = false, val quizReminderAt: Int = 17*60,
    /** Hijri year in which the Ramadan card was answered. */
    val ramadanAsked: Int = 0,
    // ── The live timer ([liveIqama] is its iqama part) ──
    val timerAdhan: Boolean = false, val timerAdhanLead: Int = 5,
    /** Minutes before the iqama at which its timer comes; 0: from the adhan itself, as before 1.13. */
    val timerIqamaLead: Int = 0,
    /** After the iqama, keep "the prayer has begun" until the prayer's time ends. */
    val timerPrayer: Boolean = false,
    val timerPrayers: Set<Prayer> = dailyPrayers,
    /** One timer per prayer: after the adhan it goes on counting to the iqama. */
    val timerContinuous: Boolean = true,
    val timerLook: TimerLook = TimerLook.BAR,
    /** A sound when the timer reaches its moment. */
    val timerAlert: Boolean = false,
    // ── Real alarms, which ring in silence too ──
    val alarmAdhan: Boolean = false, val alarmIqama: Boolean = false, val alarmPrayers: Set<Prayer> = setOf(Prayer.FAJR),
    /** An alarm to wake up, so many minutes before Fajr (for suhoor or the night prayer) or before sunrise. */
    val wakeAlarm: Boolean = false, val wakeBefore: Prayer = Prayer.FAJR, val wakeMinutes: Int = 30,
    // ── Silence ──
    /** A «silence» button in the adhan's own alert. */
    val silenceButton: Boolean = false,
    /** In Ramadan the silence of Isha lasts through tarawih. */
    val taraweehSilence: Boolean = false, val taraweehSilenceMinutes: Int = 90,
    /** The automatic silence rests until then (seconds since 1970); 0 when it does not. */
    val silencePausedUntil: Long = 0,
    /** No automatic silence while a day of excuse is open in the log. */
    val silenceRestsExcused: Boolean = false,
    /** The adhan and iqama arrive without sound until then (seconds since 1970). */
    val adhanMutedUntil: Long = 0,
    // ── Widgets ──
    /** Designs the person made for the Lock Screen and the «your design» widget, after Najwa's own. */
    val lockDesigns: List<LockDesign> = emptyList(),
    /** The adhkar that change on the widgets. */
    val dhikr: DhikrPlan = DhikrPlan(),
    // ── The person's own way through Najwa ──
    /** The section of the bar Najwa opens on: home, the mushaf, the adhkar or Basira. */
    val startTab: Int = 0,
    /** How strongly a counted dhikr is felt, in the app and on the widgets. */
    val touch: TouchStrength = TouchStrength.MEDIUM,
    /** The pages kept at the top of the settings, by name; none: the usual ones. */
    val pinnedSettings: List<String> = emptyList(),
) {
    /** Every part of home once, in the chosen order. */
    val homeBlocks: List<HomeBlock> get()=(homeOrder+HomeBlock.entries).distinct()
 init {
    require(iqamaClock.all {it.key.isPrayer && it.value in 0..1439})
    require(durationMinutes in 5..120); require(customFajr in 1.0..30.0 && customIsha in 1.0..30.0)
    require(mode != Ringer.NORMAL); require(enabled.none { !it.isPrayer })
    require(iqamaMinutes.keys == Prayer.entries.filter { it.isPrayer }.toSet())
    require(iqamaMinutes.values.all { it in 1..120 })
    require(silenceMinutes.keys == iqamaMinutes.keys && silenceMinutes.values.all {it in 5..120})
    require(widgetOpacity in 0..100 && startTab in 0..3 && pinnedSettings.size<=PINNED_SETTINGS)
    require(fridayLeadMinutes in 1..120)
    require(adhanPrayers.all {it.isPrayer} && iqamaPrayers.all {it.isPrayer})
    require(offsets.values.all {it in -MAX_OFFSET_MINUTES..MAX_OFFSET_MINUTES})
    require(hijriOffset in -2..2)
    require(preAdhanMinutes in 1..60)
    require(fridaySilenceMinutes in 5..120)
    require(wakeMinutes in 0..180 && (wakeBefore==Prayer.FAJR || wakeBefore==Prayer.SUNRISE))
    require(taraweehSilenceMinutes in 30..240 && quizReminderAt in 0..1439)
    require(timerAdhanLead in 1..30 && timerIqamaLead in 0..60)
    require(memoReminderAfter.isPrayer && circleReminderAfter.isPrayer && timerPrayers.all {it.isPrayer} && alarmPrayers.all {it.isPrayer})
    require(elevation in 0..6000)
    require(suhoorMinutes in 10..180 && taraweehMinutes in 0..120 && sunriseLeadMinutes in 5..60)
} }
/** What a file may hold; the slider offers half of it either way. */
const val MAX_OFFSET_MINUTES = 60
/** The longest silence: tarawih after Isha. */
const val MAX_SILENCE_MINUTES = 240
const val DEFAULT_PRE_ADHAN_MINUTES = 10
const val DEFAULT_FRIDAY_SILENCE_MINUTES = 60
/** Gap kept between iqama and the end of silence so the ringer never returns before the prayer. */
const val SILENCE_AFTER_IQAMA_MINUTES = 5
fun Preferences.offset(prayer: Prayer) = offsets[prayer] ?: 0
fun Preferences.isFriday(event: PrayerEvent) = event.time.atZone(city.zoneId).dayOfWeek==DayOfWeek.FRIDAY
/** Dhuhr on Friday, when Jumu'ah mode is on. */
fun Preferences.isJumuah(event: PrayerEvent) = jumuah && event.prayer==Prayer.DHUHR && isFriday(event)
/** The prayer window of [event] from its adhan, never shorter than its iqama plus a small gap. Friday has no iqama: its minutes are as chosen. */
fun Preferences.windowFor(event: PrayerEvent): Int = if(isJumuah(event)) fridaySilenceMinutes
    else maxOf(silenceMinutes.getValue(event.prayer),iqamaFor(event)+SILENCE_AFTER_IQAMA_MINUTES)
/** How long the phone is silent from this adhan: the prayer window, and tarawih after it on the nights of Ramadan. */
fun Preferences.silenceFor(event: PrayerEvent): Int {
    if(!taraweehSilence || !ramadanMode || event.prayer!=Prayer.ISHA) return windowFor(event)
    // An Isha after midnight belongs to the evening before, and the night of Ramadan to the day after it.
    val evening=event.time.minusSeconds(6*3600L).atZone(city.zoneId).toLocalDate()
    return if(isRamadan(evening.plusDays(1),this)) maxOf(windowFor(event),taraweehSilenceMinutes) else windowFor(event)
}
fun Preferences.silencePaused(at: Instant) = silencePausedUntil>at.epochSecond
fun Preferences.adhanMuted(at: Instant) = adhanMutedUntil>=at.epochSecond
/** Minutes from this adhan to the fixed hour of its iqama; null when none is set, or when the adhan has moved past it
 * or more than two hours before it: then the usual minutes hold. */
fun Preferences.clockIqama(event: PrayerEvent): Int? {
    val clock=iqamaClock[event.prayer] ?: return null
    val local=event.time.atZone(city.zoneId)
    // An Isha before midnight may have its iqama after it.
    return (clock-local.hour*60-local.minute+1440).mod(1440).takeIf {it in 1..120}
}
/** Minutes from this very adhan to its iqama: none on Friday, when the khutbah follows the adhan. */
fun Preferences.iqamaFor(event: PrayerEvent): Int = if(isJumuah(event)) 0 else clockIqama(event) ?: iqamaMinutes.getValue(event.prayer)
fun Preferences.iqamaAt(event: PrayerEvent): Instant = event.time.plusSeconds(iqamaFor(event)*60L)
/** Smallest silence that still covers the iqama of [prayer]. */
fun Preferences.minimumSilence(prayer: Prayer) = (iqamaMinutes.getValue(prayer)+SILENCE_AFTER_IQAMA_MINUTES).coerceIn(5,120)
/** Silence windows are extended (never shortened) so the ringer cannot return before iqama. Friday has no iqama: its minutes stay as chosen. */
fun Preferences.normalized(): Preferences {
    val silence=silenceMinutes.mapValues {(prayer,minutes)->maxOf(minutes,minimumSilence(prayer))}
    return if(silence==silenceMinutes) this else copy(silenceMinutes=silence)
}
data class PrayerEvent(val prayer: Prayer, val time: Instant) { val id get() = "${prayer.name}:${time.toEpochMilli()}" }
/** Why a day could not be calculated; the app shows a localized explanation. */
enum class DayIssue { ZONE_DATE, NO_SUN, NIGHT_LENGTH, HIJRI_RANGE, ASR, ORDER, POLAR_ESTIMATE }
data class PrayerDay(val date: LocalDate, val events: List<PrayerEvent>, val issue: DayIssue? = null) {
    val complete get() = events.size == 6
    val warning get() = issue?.name
    val prayers get() = events.filter {it.prayer.isPrayer}
    fun time(prayer: Prayer): Instant? = events.firstOrNull {it.prayer==prayer}?.time
}
data class Timeline(val previous: PrayerEvent, val next: PrayerEvent, val now: Instant) {
    val remainingSeconds get() = Duration.between(now,next.time).seconds.coerceAtLeast(0)
    val progress get() = (Duration.between(previous.time,now).toMillis().toDouble() / Duration.between(previous.time,next.time).toMillis().coerceAtLeast(1)).coerceIn(0.0,1.0)
}
fun timeline(events: List<PrayerEvent>, now: Instant): Timeline? {
    val prayers = events.filter { it.prayer.isPrayer }.sortedBy { it.time }
    val next = prayers.firstOrNull { it.time > now } ?: return null
    val previous = prayers.lastOrNull { it.time <= now } ?: return null
    return Timeline(previous,next,now)
}
fun displayTime(time: Instant, prefs: Preferences): String {
    val local = time.atZone(prefs.city.zoneId)
    val text = if (prefs.hour24) local.format(DateTimeFormatter.ofPattern("HH:mm",Locale.US))
    else "${if(local.hour % 12 == 0) 12 else local.hour % 12}:${local.minute.toString().padStart(2,'0')} ${if(local.hour < 12) "ص" else "م"}"
    return prefs.digits.render(text)
}
fun countdown(seconds: Long): String = "%02d:%02d:%02d".format(Locale.US, seconds/3600,seconds%3600/60,seconds%60)

/** The Kaaba, for the qibla bearing. */
const val KAABA_LATITUDE = 21.422487
const val KAABA_LONGITUDE = 39.826206
/** Initial great-circle bearing from [city] to the Kaaba, degrees clockwise from true north. */
fun qiblaBearing(city: City): Double {
    val lat1=Math.toRadians(city.latitude); val lat2=Math.toRadians(KAABA_LATITUDE)
    val dLon=Math.toRadians(KAABA_LONGITUDE-city.longitude)
    val y=Math.sin(dLon)*Math.cos(lat2)
    val x=Math.cos(lat1)*Math.sin(lat2)-Math.sin(lat1)*Math.cos(lat2)*Math.cos(dLon)
    return (Math.toDegrees(Math.atan2(y,x))+360)%360
}
/** Great-circle distance to the Kaaba in kilometres. */
fun qiblaDistanceKm(city: City): Double = distanceKm(city.latitude,city.longitude,KAABA_LATITUDE,KAABA_LONGITUDE)
/** What can honestly be said of the qibla from a place that is known only so well. */
enum class QiblaTrust {
    /** The direction can be followed. */ SURE,
    /** So close to the Haram that the Kaaba itself is faced, not a needle. */ BESIDE,
    /** The place is too uncertain for its distance: no direction is claimed. */ UNKNOWN
}
/**
 * How far off the bearing itself may be: a hundred metres of doubt is nothing in Riyadh and many degrees beside the Haram.
 * [accuracy] is the doubt in metres about where the phone is, null when only the city's centre is known.
 */
fun qiblaTrust(distanceKm: Double, accuracy: Double?): QiblaTrust {
    val metres=distanceKm*1000
    return when {
        accuracy==null -> if(metres<30_000) QiblaTrust.UNKNOWN else QiblaTrust.SURE
        metres<500 && accuracy<=500 -> QiblaTrust.BESIDE
        accuracy>metres*.1 -> QiblaTrust.UNKNOWN
        else -> QiblaTrust.SURE
    }
}
fun distanceKm(lat1: Double,lon1: Double,lat2: Double,lon2: Double): Double {
    val a=Math.sin(Math.toRadians(lat2-lat1)/2).let {it*it}+
        Math.cos(Math.toRadians(lat1))*Math.cos(Math.toRadians(lat2))*Math.sin(Math.toRadians(lon2-lon1)/2).let {it*it}
    return 6371.0*2*Math.atan2(Math.sqrt(a),Math.sqrt(1-a))
}

/** How counts are written: Arabic-Indic digits (١٢٣), Western digits (123), or by the app language. */
enum class Digits { AUTO, ARABIC, LATIN;
    /** Rewrites digits in the chosen style; AUTO follows the app's language, and leaves the text as it is where none is known. */
    fun render(text: String): String = if(this == AUTO && language == null) text else Phrases.render(text,this,language ?: "")
    companion object {
        /** The app's language, told by the app when it starts and when it changes. */
        @Volatile var language: String? = null
    }
}

/** The next prayer at the head of home: its whole card, a line of it, or nothing. */
enum class HeroStyle {FULL,SHORT,HIDDEN}
/** The parts of the home screen that can be moved or hidden; the next prayer, when it is shown, always stays first. */
enum class HomeBlock {TOOLS,MANASIK,RAMADAN,KAHF,DAY,TIMES,EXTRAS,SECOND,DUA,RAWATIB,QUIZ}
/** The order a new install begins with. An order already saved, or the one of an older version, stays as it is. */
val freshHomeOrder=listOf(HomeBlock.TOOLS,HomeBlock.RAMADAN,HomeBlock.KAHF,HomeBlock.DAY,HomeBlock.TIMES,HomeBlock.MANASIK,HomeBlock.EXTRAS,HomeBlock.SECOND,HomeBlock.DUA,HomeBlock.RAWATIB,HomeBlock.QUIZ)

/** Whether the locked screen may show what an alert says. */
val Preferences.lockDetails get() = showLockScreenDetails && !hideDetails
/** The settings of a new install. [Preferences]' own defaults are what every version before 1.13 did, for files that lack a value. */
fun freshPreferences()=Preferences(showLockScreenDetails=true,iqamaMinutes=freshIqamaMinutes(),homeOrder=freshHomeOrder,alertPicture=true,
    timerAdhan=true,timerIqamaLead=5,timerPrayer=true,timerAlert=true)
