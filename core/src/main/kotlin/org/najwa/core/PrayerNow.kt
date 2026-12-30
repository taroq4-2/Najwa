package org.najwa.core

import java.time.Instant
import java.time.LocalDate

// What the prayer's own time means to the rest of Najwa: the lock designs, the changing adhkar and the challenge. Everything here
// is worked out from the times and the settings alone, so a widget says the same for any moment ahead.

/** The worship day runs from Fajr to Fajr: before it, the evening before still counts. */
fun worshipDay(now: Instant, p: Preferences, calculator: PrayerCalculator = PrayerCalculator()): LocalDate {
    val date = now.atZone(p.city.zoneId).toLocalDate()
    val fajr = calculator.calculate(date,p).time(Prayer.FAJR)
    return if(fajr != null && now < fajr) date.minusDays(1) else date
}

/** The day a prayer's own adhan belongs to, even when it falls after midnight or at the next Fajr. */
fun prayerDate(e: PrayerEvent, p: Preferences, calculator: PrayerCalculator = PrayerCalculator()): LocalDate =
    calculator.around(e.time,p).firstOrNull {it.time(e.prayer) == e.time}?.date ?: worshipDay(e.time,p,calculator)

/** The prayer whose time it is: from its adhan, through the wait for the iqama, until its time ends as the person set it. */
data class PrayerNow(val event: PrayerEvent, val iqama: Instant, val end: Instant) {
    companion object {
        fun of(e: PrayerEvent, p: Preferences): PrayerNow { val iqama = p.iqamaAt(e); return PrayerNow(e,iqama,maxOf(iqama,e.time.plusSeconds(p.windowFor(e)*60L))) }
        /** None once the prayer is recorded, nor for who is excused from it. */
        fun at(now: Instant, p: Preferences, events: List<PrayerEvent>? = null, log: PrayerLog? = null, calculator: PrayerCalculator = PrayerCalculator()): PrayerNow? {
            val all = events ?: calculator.around(now,p).flatMap {it.events}
            val e = all.filter {it.prayer.isPrayer && it.time <= now}.maxByOrNull {it.time} ?: return null
            val found = of(e,p)
            if(now >= found.end) return null
            if(p.prayerLog && log != null && (log.prayed(prayerDate(e,p,calculator),e.prayer) || log.excusedNow(worshipDay(now,p,calculator)))) return null
            return found
        }
    }
}

/** What is known about the phone's silence. Read from what the silence itself leaves behind; nothing here starts, plans or ends it. */
data class SilenceState(
    /** The end the silence was last given. */
    val until: Instant? = null,
    /** The silence begins by itself with the adhan, and has what it needs from the phone. */
    val automatic: Boolean = false,
    /** When it last did. */
    val answered: Instant? = null,
    /** No automatic silence for now, for a reason that is the person's own. */
    val rests: Boolean = false)

/** What can honestly be said about the silence at a moment. */
sealed interface SilenceFact {
    /** The phone was given silence until then. */
    data class On(val until: Instant): SilenceFact
    /** The quiet time of a prayer has come by the clock, and nothing has said yet that the phone went silent. */
    data class Due(val until: Instant): SilenceFact
    /** Begins by itself with this adhan. */
    data class Next(val event: PrayerEvent): SilenceFact
    /** Put off by the person until then. */
    data class Paused(val until: Instant): SilenceFact
    /** Nothing begins by itself. */
    data object Off: SilenceFact

    companion object {
        private fun answers(e: PrayerEvent, p: Preferences) = e.prayer.isPrayer && e.prayer in p.enabled
        fun at(now: Instant, p: Preferences, s: SilenceState, calculator: PrayerCalculator = PrayerCalculator()): SilenceFact {
            s.until?.let {if(it > now) return On(it)}
            if(!s.automatic || s.rests) return Off
            if(p.silencePaused(now)) return Paused(Instant.ofEpochSecond(p.silencePausedUntil))
            val all = calculator.around(now,p).flatMap {it.events}.filter {answers(it,p) && !p.silencePaused(it.time)}.sortedBy {it.time}
            all.lastOrNull {it.time <= now}?.let {e->
                val end = e.time.plusSeconds(p.silenceFor(e)*60L)
                // Answered already and no longer silent: the person ended it early.
                if(end > now && (s.answered ?: Instant.MIN) < e.time.minusSeconds(30)) return Due(end)
            }
            return all.firstOrNull {it.time > now}?.let(::Next) ?: Off
        }
        /** The moments at which the answer changes. */
        fun moments(from: Instant, to: Instant, p: Preferences, s: SilenceState, calculator: PrayerCalculator = PrayerCalculator()): List<Instant> =
            (listOfNotNull(s.until,p.silencePausedUntil.takeIf {it > 0}?.let(Instant::ofEpochSecond))+
                calculator.around(from,p).flatMap {it.events}.filter {answers(it,p)}.flatMap {listOf(it.time,it.time.plusSeconds(p.silenceFor(it)*60L))})
                .filter {it > from && it <= to}.distinct().sorted()
    }
}

/**
 * The last chosen adhan at which the phone should have gone silent by itself and did not; null when there is none.
 * [since]: when the automatic silence was last turned on or changed, so nothing earlier is held against it.
 * [answered]: the last adhan it did answer (or that found the phone silent already).
 */
fun missedSilence(now: Instant, p: Preferences, since: Instant, answered: Instant?, calculator: PrayerCalculator = PrayerCalculator()): PrayerEvent? {
    if(!p.autoSilent || p.enabled.isEmpty()) return null
    val last = calculator.around(now,p).flatMap {it.events}.filter {it.prayer.isPrayer && it.prayer in p.enabled && !p.silencePaused(it.time) && it.time.plusSeconds(180) <= now}.maxByOrNull {it.time} ?: return null
    return last.takeIf {it.time > since && (answered == null || answered < it.time.minusSeconds(30))}
}
/** The next adhan arrives without its sound, and its iqama with it; then the sound returns by itself. */
fun Preferences.mutingNext(events: List<PrayerEvent>, now: Instant): Preferences {
    val next = events.filter {it.prayer.isPrayer && it.time > now}.minByOrNull {it.time} ?: return this
    return copy(adhanMutedUntil = iqamaAt(next).epochSecond+60)
}
