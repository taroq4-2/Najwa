package org.najwa.core

import java.time.DayOfWeek
import java.time.Instant
import java.time.temporal.TemporalAdjusters

const val DEFAULT_FRIDAY_LEAD_MINUTES = 30
enum class PrayerAction { SILENCE, ADHAN, IQAMA, FRIDAY, PRE_ADHAN, LIVE, REMINDER,
    /** Nothing to say: the plan is only made again, when all that is coming lies further than a day ahead. */
    RENEW }
data class ScheduledPrayer(val event: PrayerEvent, val action: PrayerAction, val at: Instant, val reminder: Reminder? = null) {
    /** Belongs to the day, not to a minute of it: it may arrive a little later, together with other work of the phone. */
    val flexible get() = action==PrayerAction.RENEW || reminder in FLEXIBLE_REMINDERS
    val id get() = "${action.name}${reminder?.let {":"+it.name} ?: ""}:${event.id}:${at.toEpochMilli()}"
}

private val FLEXIBLE_REMINDERS = setOf(Reminder.KAHF,Reminder.FASTING,Reminder.WIRD,Reminder.WEEKLY,Reminder.RAMADAN,Reminder.ZAKAT,Reminder.FITR,
    Reminder.SHAWWAL,Reminder.MEMO,Reminder.CIRCLE,Reminder.DAY_HARVEST,Reminder.QUIZ)

/** Notifications are independent of the prayers selected for automatic silence. [rests]: no automatic silence while it holds. */
fun prayerSchedule(events: List<PrayerEvent>, p: Preferences, rests: Boolean = false): List<ScheduledPrayer> =
    (events.filter { it.prayer.isPrayer }.flatMap { event -> buildList {
        if(p.autoSilent && event.prayer in p.enabled && !rests && !p.silencePaused(event.time)) add(ScheduledPrayer(event,PrayerAction.SILENCE,event.time.plusSeconds(20)))
        if(p.preAdhanReminder && event.prayer in p.adhanPrayers) add(ScheduledPrayer(event,PrayerAction.PRE_ADHAN,event.time.minusSeconds(p.preAdhanMinutes*60L)))
        if(p.adhanNotifications && event.prayer in p.adhanPrayers) add(ScheduledPrayer(event,PrayerAction.ADHAN,event.time))
        // The live timer is drawn again at each of its stages. The adhan's own alert brings the stage that begins with it; and
        // someone who uses no alerts at all has the timer only by asking for it.
        if(p.timerAdhan || p.adhanNotifications || p.iqamaNotifications) p.timerFor(event)?.moments()?.forEach {at->
            if(at != event.time || !(p.adhanNotifications && event.prayer in p.adhanPrayers)) add(ScheduledPrayer(event,PrayerAction.LIVE,at))
        }
        // On Friday the khutbah comes after the adhan: no iqama alert in its middle.
        if(p.iqamaNotifications && event.prayer in p.iqamaPrayers && !p.isJumuah(event)) add(ScheduledPrayer(event,PrayerAction.IQAMA,p.iqamaAt(event)))
    } } + fridayReminders(events,p)).sortedBy { it.at }

private fun fridayReminders(events: List<PrayerEvent>, p: Preferences): List<ScheduledPrayer> {
    if(!p.fridayReminder)return emptyList()
    val zone=p.city.zoneId
    return events.mapNotNull {event->
        if(event.prayer!=Prayer.DHUHR || event.time.atZone(zone).dayOfWeek!=DayOfWeek.FRIDAY)return@mapNotNull null
        val at=event.time.minusSeconds(p.fridayLeadMinutes*60L)
        if(at.atZone(zone).dayOfWeek==DayOfWeek.FRIDAY)ScheduledPrayer(event,PrayerAction.FRIDAY,at) else null
    }
}

/** A Friday-only setup still needs an alarm beyond the regular two-day lookahead. */
fun upcomingPrayerSchedule(calculator: PrayerCalculator, now: Instant, p: Preferences, rests: Boolean = false): List<ScheduledPrayer> {
    val days=calculator.around(now,p)
    val regular=(prayerSchedule(days.filter {it.complete}.flatMap {it.events},p,rests)+reminderSchedule(days,p)).sortedBy {it.at}
    if(!p.fridayReminder)return regular
    val nextFriday=now.atZone(p.city.zoneId).toLocalDate().with(TemporalAdjusters.next(DayOfWeek.FRIDAY))
    if(days.any {it.date==nextFriday})return regular
    val friday=calculator.calculate(nextFriday,p)
    return (regular+fridayReminders(friday.events,p)).sortedBy {it.at}
}

/** Only recover work that was already scheduled; enabling a feature never rings retrospectively. */
fun duePrayers(saved: List<ScheduledPrayer>, current: List<ScheduledPrayer>, now: Instant, durationMinutes: Int): List<ScheduledPrayer> {
    return duePrayers(saved,current,now,NOTIFICATION_GRACE_MS) {_: PrayerEvent->durationMinutes}
}
/** A notification more than this late is dropped; inexact alarms (no exact-alarm access) get [INEXACT_GRACE_MS]. */
const val NOTIFICATION_GRACE_MS = 120_000L
const val INEXACT_GRACE_MS = 15*60_000L
/** A phone left alone keeps these until it is picked up; after this long they are no longer worth saying. */
const val FLEXIBLE_GRACE_MS = 2*3_600_000L
fun duePrayers(saved: List<ScheduledPrayer>, current: List<ScheduledPrayer>, now: Instant, grace: Long=NOTIFICATION_GRACE_MS, duration: (PrayerEvent)->Int): List<ScheduledPrayer> {
    val valid=current.map { it.id }.toSet()
    return saved.filter { task ->
        val late=now.toEpochMilli()-task.at.toEpochMilli()
        task.id in valid && late>=0 && when(task.action) {
            PrayerAction.SILENCE -> now.toEpochMilli()-task.event.time.toEpochMilli() < duration(task.event)*60_000L
            // A reminder before adhan is useless once adhan has passed.
            PrayerAction.PRE_ADHAN -> late <= grace && now < task.event.time
            else -> late <= if(task.flexible) maxOf(grace,FLEXIBLE_GRACE_MS) else grace
        }
    }
}

/**
 * When everything coming is more than a day away (a reminder on Friday, on the white days, or once a year; a silence that rests),
 * the plan is made again tomorrow, or that alarm would never be set. Null when something is due sooner, or nothing is on at all.
 */
fun planRenewal(planned: List<ScheduledPrayer>, now: Instant, p: Preferences): ScheduledPrayer? {
    if(planned.any {it.at <= now.plusSeconds(86_400)} || planned.isEmpty() && !p.anyOn) return null
    val at = now.atZone(p.city.zoneId).toLocalDate().plusDays(1).atTime(3,10).atZone(p.city.zoneId).toInstant()
    return ScheduledPrayer(PrayerEvent(Prayer.FAJR,at),PrayerAction.RENEW,at)
}
/** Something is on that rings, reminds or silences on some day. */
val Preferences.anyOn: Boolean get() = autoSilent && enabled.isNotEmpty() || adhanNotifications || iqamaNotifications || preAdhanReminder || fridayReminder ||
    alarmAdhan || alarmIqama || wakeAlarm || suhoorReminder || taraweehReminder || sunriseReminder || duhaReminder || qiyamReminder || lastTenQiyam || rawatibReminder ||
    adhkarReminders || kahfReminder || fastingReminders || fastPlanned != null || fitrReminder || memoReminder || circleReminder || zakatHawl != 0 || sleepReminder ||
    wirdReminder || afterPrayerCard || logCheckIn || weeklySummary || quizReminder

fun nextPrayers(schedule: List<ScheduledPrayer>, now: Instant): List<ScheduledPrayer> {
    val next=schedule.filter { it.at > now }.minOfOrNull { it.at } ?: return emptyList()
    return schedule.filter { it.at == next }
}
