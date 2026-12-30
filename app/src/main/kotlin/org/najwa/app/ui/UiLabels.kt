package org.najwa.app.ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import org.najwa.app.R
import org.najwa.app.platform.say
import org.najwa.app.platform.hijriLabel
import org.najwa.core.Method
import org.najwa.core.Prayer
import org.najwa.core.Preferences
import org.najwa.core.PrayerEvent
import org.najwa.core.isJumuah
import org.najwa.app.platform.prayerNameResource
import org.najwa.app.platform.prayerTime
import java.time.Instant
import java.time.LocalDate
import java.time.format.DateTimeFormatter

@Composable
fun localizedPrayerName(prayer: Prayer): String = stringResource(prayerNameResource(prayer))

/** Shows Dhuhr as Jumu'ah on Fridays (when enabled); [at] is the prayer's adhan time. */
@Composable
fun localizedPrayerName(prayer: Prayer,at: Instant,p: Preferences): String =
    if(p.isJumuah(PrayerEvent(prayer,at)))stringResource(R.string.prayer_jumuah) else localizedPrayerName(prayer)

@Composable
fun localizedMethodName(method: Method): String = stringResource(when (method) {
    Method.UMM_AL_QURA -> R.string.en_method_umm_al_qura
    Method.MWL -> R.string.en_method_mwl
    Method.EGYPTIAN -> R.string.en_method_egyptian
    Method.ISNA -> R.string.en_method_isna
    Method.KARACHI -> R.string.en_method_karachi
    Method.DUBAI -> R.string.method_dubai
    Method.KUWAIT -> R.string.method_kuwait
    Method.QATAR -> R.string.method_qatar
    Method.SINGAPORE -> R.string.method_singapore
    Method.INDONESIA -> R.string.method_indonesia
    Method.TURKEY -> R.string.method_turkey
    Method.FRANCE -> R.string.method_france
    Method.MOONSIGHTING -> R.string.method_moonsighting
    Method.TEHRAN -> R.string.method_tehran
    Method.JAFARI -> R.string.method_jafari
    Method.MOROCCO -> R.string.method_morocco
    Method.TUNISIA -> R.string.method_tunisia
    Method.MALAYSIA -> R.string.method_malaysia
    Method.CUSTOM -> R.string.en_method_custom
})

@Composable
internal fun localizedUiTime(time: Instant, preferences: Preferences): String =
    prayerTime(time,preferences,LocalConfiguration.current.locales[0])

@Composable
internal fun localizedUiDate(date: LocalDate): String {
    val locale=LocalConfiguration.current.locales[0]
    return org.najwa.app.platform.Counts.digits(LocalContext.current,date.format(DateTimeFormatter.ofPattern(if(locale.language=="ar")"EEEE، d MMMM" else "EEEE, d MMMM",locale)))
}

/** A day with its year, for what lasts: a certificate, a finishing date. */
internal fun localizedUiDateIn(context: android.content.Context,date: LocalDate): String =
    org.najwa.app.platform.Counts.digits(context,date.format(DateTimeFormatter.ofPattern("d MMMM yyyy",context.resources.configuration.locales[0])))

@Composable
internal fun localizedUiHijriDate(date: LocalDate,offset: Int=0): String = LocalContext.current.hijriLabel(date,offset)

/**
 * Every text of the pages, with its digits in the style chosen in Appearance and what is counted agreeing with its number.
 * It stands in this package for Compose's own of the same name, so no page can write a second kind of digits by oversight.
 */
@Composable
@androidx.compose.runtime.ReadOnlyComposable
internal fun stringResource(id: Int): String = org.najwa.app.platform.Counts.digits(LocalContext.current,androidx.compose.ui.res.stringResource(id))
@Composable
@androidx.compose.runtime.ReadOnlyComposable
internal fun stringResource(id: Int,vararg values: Any): String {
    androidx.compose.ui.platform.LocalConfiguration.current
    val context=LocalContext.current
    return context.say(id,*values)
}
@Composable
@androidx.compose.runtime.ReadOnlyComposable
internal fun pluralStringResource(id: Int,count: Int,vararg values: Any): String = org.najwa.app.platform.Counts.digits(LocalContext.current,androidx.compose.ui.res.pluralStringResource(id,count,*values))
@Composable
internal fun numberText(id: Int,vararg values: Any): String = stringResource(id,*values)

/** The city as the language of Najwa writes it. */
@Composable internal fun org.najwa.core.City.shown(): String {
    val context=LocalContext.current
    return androidx.compose.runtime.remember(this,context) {org.najwa.app.platform.CityNames.shown(context,this)}
}
