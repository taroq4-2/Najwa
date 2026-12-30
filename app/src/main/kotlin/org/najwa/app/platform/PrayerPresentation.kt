package org.najwa.app.platform

import android.content.Context
import android.content.res.Configuration
import org.najwa.app.appLanguage
import org.najwa.app.R
import org.najwa.core.DayIssue
import org.najwa.core.Prayer
import org.najwa.core.PrayerEvent
import org.najwa.core.Preferences
import org.najwa.core.displayTime
import org.najwa.core.isJumuah
import java.time.temporal.ChronoUnit
import java.time.Instant
import java.time.LocalDate
import java.time.chrono.HijrahDate
import java.time.chrono.HijrahChronology
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoField
import java.util.Locale

internal fun Context.prayerLanguage(): Context {
    val locale=Locale.forLanguageTag(appLanguage(this))
    val current=resources.configuration
    if(current.locales[0]==locale)return this
    // Android makes a whole set of resources for this each time, and an alert asks for its words one by one.
    speaking?.takeIf {it.from.get()===this && it.locale==locale && it.made.diff(current)==0}?.let {return it.words}
    // Android's layout preview bridge can return null for a configuration context.
    val localized: Context?=createConfigurationContext(Configuration(current).apply {setLocale(locale)})
    if(localized!=null && this===applicationContext)speaking=Speaking(java.lang.ref.WeakReference(this),locale,Configuration(current),localized)
    return localized ?: this
}
/** The app's own context in the chosen language, as last made. Only the app's: a page's context goes with the page. */
private class Speaking(val from: java.lang.ref.WeakReference<Context>,val locale: Locale,val made: Configuration,val words: Context)
@Volatile private var speaking: Speaking?=null

/** A text outside the pages (a notification, a widget, a shared line) with its digits of one kind, as [org.najwa.app.ui.stringResource] writes them inside. */
internal fun Context.say(id: Int,vararg values: Any): String = Counts.digits(this,filled(id,*values))
private val PLAIN_NUMBER=Regex("%(\\d+\\$)?d")
/** The text with its values in their places. A number already written out, in its own digits, stands where the text expects a number. */
internal fun Context.filled(id: Int,vararg values: Any): String =
    if(values.isEmpty()) getString(id) else getString(id).replace(PLAIN_NUMBER) {"%${it.groupValues[1]}s"}.format(resources.configuration.locales[0],*values)

internal val Context.usesArabic get() = resources.configuration.locales[0].language=="ar"

internal val Context.prayerLayoutDirection get() =
    android.text.TextUtils.getLayoutDirectionFromLocale(resources.configuration.locales[0])

internal fun prayerNameResource(prayer: Prayer): Int = when(prayer) {
    Prayer.FAJR -> R.string.en_prayer_fajr
    Prayer.SUNRISE -> R.string.en_prayer_sunrise
    Prayer.DHUHR -> R.string.en_prayer_dhuhr
    Prayer.ASR -> R.string.en_prayer_asr
    Prayer.MAGHRIB -> R.string.en_prayer_maghrib
    Prayer.ISHA -> R.string.en_prayer_isha
}

internal fun Context.prayerName(prayer: Prayer): String = getString(prayerNameResource(prayer))
/** Dhuhr on a Friday reads "Jumu'ah" when that mode is on. */
internal fun Context.prayerName(event: PrayerEvent,preferences: Preferences): String =
    if(preferences.isJumuah(event))getString(R.string.prayer_jumuah) else prayerName(event.prayer)

internal fun dayIssueResource(issue: DayIssue?): Int = when(issue) {
    DayIssue.ZONE_DATE -> R.string.issue_zone_date
    DayIssue.NO_SUN -> R.string.issue_no_sun
    DayIssue.NIGHT_LENGTH -> R.string.issue_night_length
    DayIssue.HIJRI_RANGE -> R.string.issue_hijri_range
    DayIssue.ASR -> R.string.issue_asr
    DayIssue.ORDER -> R.string.issue_order
    DayIssue.POLAR_ESTIMATE -> R.string.polar_note_23
    null -> R.string.en_home_next_unavailable
}

internal fun Context.prayerTime(date: Instant, preferences: Preferences): String {
    return prayerTime(date,preferences,resources.configuration.locales[0])
}

internal fun prayerTime(date: Instant, preferences: Preferences, locale: Locale): String =
    if(locale.language=="ar" || preferences.hour24)displayTime(date,preferences)
    else preferences.digits.render(date.atZone(preferences.city.zoneId).format(DateTimeFormatter.ofPattern("h:mm a",locale)))

private val hijriMonths=listOf("محرم","صفر","ربيع الأول","ربيع الآخر","جمادى الأولى","جمادى الآخرة",
    "رجب","شعبان","رمضان","شوال","ذو القعدة","ذو الحجة")

/** The names of the Hijri months, in the language of the app. */
internal val HIJRI_MONTHS=listOf(R.string.z22_hm_1,R.string.z22_hm_2,R.string.z22_hm_3,R.string.z22_hm_4,R.string.z22_hm_5,R.string.z22_hm_6,
    R.string.z22_hm_7,R.string.z22_hm_8,R.string.z22_hm_9,R.string.z22_hm_10,R.string.z22_hm_11,R.string.z22_hm_12)

private fun arabicHijriLabel(date: LocalDate,offset: Int): String = try {
    val hijri=HijrahDate.from(date).plus(offset.toLong(),ChronoUnit.DAYS)
    val day=hijri.get(ChronoField.DAY_OF_MONTH)
    val month=hijri.get(ChronoField.MONTH_OF_YEAR)
    val year=hijri.get(ChronoField.YEAR)
    val text="$day ${hijriMonths[month-1]} $year هـ"
    text.map {if(it in '0'..'9') '٠'+(it-'0') else it}.joinToString("")
} catch(_: java.time.DateTimeException) { "التاريخ الهجري غير متاح" }

/** [offset] days are added to the Umm al-Qura date (local moon-sighting correction). */
/** The Hijri date, in the digits chosen in Appearance. */
internal fun Context.hijriLabel(date: LocalDate,offset: Int=0): String=WorshipDay.preferences(this).digits.render(hijriText(date,offset))

private fun Context.hijriText(date: LocalDate,offset: Int): String {
    if(usesArabic)return arabicHijriLabel(date,offset)
    return try {
        val dateText=DateTimeFormatter.ofPattern("d/M/yyyy",resources.configuration.locales[0])
            .format(HijrahDate.from(date).plus(offset.toLong(),ChronoUnit.DAYS))
        getString(R.string.system_hijri_format,dateText)
    } catch(_: java.time.DateTimeException) { getString(R.string.en_home_hijri_unavailable) }
}

internal fun prayerMessage(prayer: Prayer, adhan: Boolean): String = if(adhan) when(prayer) {
    Prayer.FAJR -> "ابدأ يومك بصلاة الفجر."
    Prayer.DHUHR -> "توقّف قليلًا في منتصف يومك، فقد دخل وقت الظهر."
    Prayer.ASR -> "حان وقت العصر؛ اجعل للصلاة موعدًا في بقية يومك."
    Prayer.MAGHRIB -> "غربت الشمس ودخل وقت المغرب."
    Prayer.ISHA -> "حان وقت العشاء؛ اختم يومك بالصلاة."
    else -> ""
} else when(prayer) {
    Prayer.FAJR -> "«من صلى البردين دخل الجنة» · البخاري ٥٧٤. البردان: الفجر والعصر."
    Prayer.DHUHR -> "من معاني الحديث: فضل التبكير إلى صلاة الظهر · البخاري ٦١٥."
    Prayer.ASR -> "«من صلى البردين دخل الجنة» · البخاري ٥٧٤. البردان: الفجر والعصر."
    Prayer.MAGHRIB -> "من هدي النبي ﷺ صلاة ركعتين بعد المغرب في بيته · البخاري ١١٨٠."
    Prayer.ISHA -> "من صلى العشاء في جماعة فكأنما قام نصف الليل · مسلم ٦٥٦."
    else -> ""
}
