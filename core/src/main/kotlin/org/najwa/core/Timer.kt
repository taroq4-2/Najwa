package org.najwa.core

import java.time.Instant
import java.time.LocalDate
import java.time.LocalTime

// ───────────────────────────── The stages of a prayer ─────────────────────────────

/** Visual stage of a countdown, adding "the last ten minutes before the adhan" to [CountdownPhase]. */
enum class Stage { ADHAN, SOON, IQAMA, PRAYER }
const val SOON_MINUTES = 10
fun WidgetPrayer.stage(now: Instant): Stage = when(phase) {
    CountdownPhase.IQAMA -> Stage.IQAMA
    CountdownPhase.PRAYER -> Stage.PRAYER
    CountdownPhase.ADHAN -> if(time <= now.plusSeconds(SOON_MINUTES*60L)) Stage.SOON else Stage.ADHAN
}

/** The live timer of one prayer: before its adhan, the wait for its iqama, then the prayer itself. */
data class PrayerTimer(val event: PrayerEvent, val iqama: Instant, val end: Instant, val from: Instant, val until: Instant, val jumuah: Boolean,
    /** Later than the adhan only when the two timers are apart: the iqama's own comes then, and a minute after the adhan nothing is shown until it does. */
    val resume: Instant = event.time) {
    /** ADHAN before it, IQAMA while waiting, PRAYER after; null outside the timer's own time. */
    fun phase(now: Instant): CountdownPhase? = when {
        now < from || now >= until -> null
        now >= event.time.plusSeconds(60) && now < resume -> null
        now < event.time -> CountdownPhase.ADHAN
        now < iqama -> CountdownPhase.IQAMA
        else -> CountdownPhase.PRAYER
    }
    /** The moments at which it must be drawn again. */
    fun moments(): List<Instant> = listOf(from,event.time,resume,iqama).filter {it >= from && it < until}.distinct()
}

/**
 * The timer of [event], by the person's own choices: how long before the adhan it comes, whether it goes on to the iqama and
 * through the prayer. On Friday there is no iqama to wait for: the adhan's timer goes straight to the prayer. Null when nothing of it is on.
 */
fun Preferences.timerFor(event: PrayerEvent): PrayerTimer? {
    if(event.prayer !in timerPrayers) return null
    val friday = isJumuah(event)
    val iqama = iqamaAt(event)
    val end = maxOf(iqama,event.time.plusSeconds(windowFor(event)*60L))
    val waits = liveIqama && showIqamaCountdown && !friday
    if(!timerAdhan && !waits) return null
    val lead = if(timerIqamaLead <= 0) event.time else maxOf(event.time,iqama.minusSeconds(timerIqamaLead*60L))
    // Between the adhan and a later start of the iqama's own timer the one before the adhan simply goes on.
    val from = if(timerAdhan) event.time.minusSeconds(timerAdhanLead*60L) else lead
    val until = when {
        timerPrayer && (waits || friday) -> end
        waits -> iqama
        else -> event.time
    }
    return PrayerTimer(event,iqama,end,from,until,friday,if(!timerContinuous && timerAdhan && waits) lead else event.time)
}

// ───────────────────────────── Alarms ─────────────────────────────

/** A real alarm, which rings even in silence. */
enum class AlarmKind { ADHAN, IQAMA, WAKE }

/** The day's alarms. An iqama already prayed rings none ([prayed]). */
fun alarmsOf(day: PrayerDay, p: Preferences, prayed: (LocalDate,Prayer)->Boolean = {_,_->false}): List<Triple<AlarmKind,PrayerEvent,Instant>> = buildList {
    if(!day.complete) return@buildList
    day.prayers.filter {it.prayer in p.alarmPrayers}.forEach {e->
        if(p.alarmAdhan) add(Triple(AlarmKind.ADHAN,e,e.time))
        if(p.alarmIqama && !p.isJumuah(e) && !prayed(day.date,e.prayer)) add(Triple(AlarmKind.IQAMA,e,p.iqamaAt(e)))
    }
    if(p.wakeAlarm) day.events.first {it.prayer==p.wakeBefore}.let {add(Triple(AlarmKind.WAKE,it,it.time.minusSeconds(p.wakeMinutes*60L)))}
}

// ───────────────────────────── The question of the day ─────────────────────────────

/** The question of the day comes at the chosen minute. Near a prayer, or while its silence lasts, it waits until five minutes after. */
fun quizMoment(day: LocalDate, prayers: List<PrayerEvent>, p: Preferences): Instant? {
    val zone = p.city.zoneId
    var at = day.atTime(LocalTime.ofSecondOfDay(p.quizReminderAt.coerceIn(0,1439)*60L)).atZone(zone).toInstant()
    // Sunrise is a time of the day and not a prayer: nothing is silent for it.
    val spans = prayers.filter {it.prayer.isPrayer}.sortedBy {it.time}.map {it.time.minusSeconds(600) to it.time.plusSeconds(maxOf(p.silenceFor(it),1)*60L)}
    fun Pair<Instant,Instant>.holds(x: Instant) = x >= first && x < second
    var before: Instant? = null
    for(s in spans) if(s.holds(at)) { before = before ?: s.first.minusSeconds(300); at = s.second.plusSeconds(300) }
    if(at.atZone(zone).toLocalDate()==day) return at
    // After midnight it would be another day's question: then a little before that prayer, or not at all.
    return before?.takeIf {b->b.atZone(zone).toLocalDate()==day && spans.none {it.holds(b)}}
}
