package org.najwa.core

import java.time.Instant
import java.time.LocalDate

/**
 * The twelve rak'at of the confirmed sunnah prayers, as the hadith of Umm Habibah details them (al-Tirmidhi 415,
 * from Muslim 728): two before Fajr, four before Dhuhr and two after it, two after Maghrib and two after Isha.
 */
enum class Ratiba(val prayer: Prayer, val before: Boolean, val rakahs: Int) {
    FAJR_BEFORE(Prayer.FAJR, true, 2),
    DHUHR_BEFORE(Prayer.DHUHR, true, 4),
    DHUHR_AFTER(Prayer.DHUHR, false, 2),
    MAGHRIB_AFTER(Prayer.MAGHRIB, false, 2),
    ISHA_AFTER(Prayer.ISHA, false, 2);

    companion object {
        const val DAY_RAKAHS = 12
        fun of(prayer: Prayer, before: Boolean) = entries.firstOrNull {it.prayer == prayer && it.before == before}
    }
}

/** Rak'at of the rawatib marked on [date]. */
fun PrayerLog.rawatibRakahs(date: LocalDate) = rawatib[date].orEmpty().sumOf {it.rakahs}

/** One ratiba marked or cleared; all five together also mark the day's sunnah rawatib, and taking one away clears it. */
fun PrayerLog.withRatiba(date: LocalDate, ratiba: Ratiba, done: Boolean): PrayerLog {
    val set = rawatib[date].orEmpty().let {if(done) it + ratiba else it - ratiba}
    val kept = copy(rawatib = (if(set.isEmpty()) rawatib - date else rawatib + (date to set)).filterKeys {it > date.minusDays(400)})
    val whole = set.size == Ratiba.entries.size
    return if(whole != (SunnahPrayer.RAWATIB in sunnah[date].orEmpty())) kept.withSunnah(date, SunnahPrayer.RAWATIB, whole) else kept
}

/** The whole day's rawatib from the sunnah pill: all five marked, or all cleared. */
fun PrayerLog.withAllRawatib(date: LocalDate, done: Boolean): PrayerLog =
    Ratiba.entries.fold(this) {log, r -> log.withRatiba(date, r, done)}.withSunnah(date, SunnahPrayer.RAWATIB, done)

/** Days in the last [count] (ending today) on which all twelve rak'at were prayed: each a house hoped for in Paradise. */
fun PrayerLog.rawatibDays(today: LocalDate, count: Int = 400) =
    (0 until count).count {i -> today.minusDays(i.toLong()).let {d -> rawatib[d]?.size == Ratiba.entries.size || SunnahPrayer.RAWATIB in sunnah[d].orEmpty()}}

/** Consecutive complete days ending today or yesterday. */
fun PrayerLog.rawatibStreak(today: LocalDate, jumuah: Boolean = false): Int {
    // [jumuah]: on a Friday prayed as Jumu'ah, the two sunnahs of Dhuhr left unmarked do not break the run.
    fun whole(d: LocalDate) = rawatib[d]?.size == Ratiba.entries.size || SunnahPrayer.RAWATIB in sunnah[d].orEmpty() ||
        jumuah && d.dayOfWeek == java.time.DayOfWeek.FRIDAY && rawatib[d].orEmpty().containsAll(Ratiba.entries.filter {it.prayer != Prayer.DHUHR})
    var day = if(whole(today)) today else today.minusDays(1)
    var n = 0
    repeat(400) {
        if(whole(day)) n++ else if(!isExcused(day)) return n
        day = day.minusDays(1)
    }
    return n
}

/**
 * When the reminder for a ratiba comes: a sunnah before the prayer a minute after its adhan (there is time before the
 * iqama), a sunnah after it fifteen minutes after the iqama. On Friday there is none before Jumu'ah, and the one after it
 * comes when the prayer's time ends.
 */
fun Preferences.ratibaReminderAt(ratiba: Ratiba, event: PrayerEvent): Instant? {
    if(ratiba.prayer == Prayer.DHUHR && isJumuah(event)) return if(ratiba.before) null else event.time.plusSeconds(windowFor(event) * 60L)
    return if(ratiba.before) event.time.plusSeconds(60) else iqamaAt(event).plusSeconds(RAWATIB_AFTER_MINUTES * 60L)
}

const val RAWATIB_AFTER_MINUTES = 15
