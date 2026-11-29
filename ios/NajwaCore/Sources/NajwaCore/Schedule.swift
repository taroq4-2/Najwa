import Foundation

public enum AlertKind: String, Codable, Sendable {
    case adhan, iqama, friday, preAdhan, suhoor, taraweeh, sunrise, duha, qiyam, morningAdhkar, eveningAdhkar, kahf, fasting, sleepAdhkar, wird, afterPrayer
    /// Prayer alerts come first when iOS's limit of 64 pending notifications is reached.
    public var essential: Bool { [.adhan, .iqama, .friday, .preAdhan].contains(self) }
}

public struct ScheduledAlert: Equatable, Sendable {
    public let kind: AlertKind
    public let event: PrayerEvent
    public let at: Date
    public init(kind: AlertKind, event: PrayerEvent, at: Date) { self.kind = kind; self.event = event; self.at = at }
    /// Stable identifier, so rescheduling replaces rather than duplicates.
    public var id: String { "\(kind.rawValue):\(event.prayer.rawValue):\(Int(event.time.timeIntervalSince1970))" }
}

/// iOS keeps at most 64 pending local notifications per app.
public let maxPendingNotifications = 60

/// Alerts and gentle reminders for the coming days, soonest first. When they do not all fit in iOS's limit,
/// prayer alerts are kept for as many days as possible and reminders fill what is left.
public func upcomingAlerts(from now: Date, prefs p: Preferences, days: Int = 7, limit: Int = maxPendingNotifications,
                           calculator: PrayerCalculator = PrayerCalculator()) -> [ScheduledAlert] {
    let today = CivilDate(now, in: p.city.timeZone)
    let list = (-1..<days + 1).map { calculator.calculate(today.adding(days: $0), p) }
    var alerts: [ScheduledAlert] = []
    for (i, day) in list.enumerated() where day.complete && i < list.count - 1 {
        func event(_ q: Prayer) -> PrayerEvent { day.events.first { $0.prayer == q }! }
        func add(_ kind: AlertKind, _ q: Prayer, _ at: Date) { alerts.append(ScheduledAlert(kind: kind, event: event(q), at: at)) }
        for e in day.prayers {
            if p.adhanNotifications && p.adhanPrayers.contains(e.prayer) { add(.adhan, e.prayer, e.time) }
            if p.iqamaNotifications && p.iqamaPrayers.contains(e.prayer) { add(.iqama, e.prayer, e.time.addingTimeInterval(TimeInterval(p.iqama(e.prayer) * 60))) }
            if p.preAdhanReminder && p.adhanPrayers.contains(e.prayer) { add(.preAdhan, e.prayer, e.time.addingTimeInterval(-TimeInterval(p.preAdhanMinutes * 60))) }
            if p.prayerLog && p.afterPrayerCard { add(.afterPrayer, e.prayer, e.time.addingTimeInterval(TimeInterval((p.iqama(e.prayer) + 10) * 60))) }
        }
        let friday = day.date.isoWeekday == 5
        let fajr = event(.fajr).time, sunrise = event(.sunrise).time, dhuhr = event(.dhuhr).time
        let asr = event(.asr).time, maghrib = event(.maghrib).time, isha = event(.isha).time
        if p.fridayReminder && friday { add(.friday, .dhuhr, dhuhr.addingTimeInterval(-TimeInterval(p.fridayLeadMinutes * 60))) }
        if p.ramadanMode && p.suhoorReminder && Hijri.isRamadan(day.date, p) { add(.suhoor, .fajr, fajr.addingTimeInterval(-TimeInterval(p.suhoorMinutes * 60))) }
        if p.ramadanMode && p.taraweehReminder && Hijri.isRamadan(day.date.adding(days: 1), p) { add(.taraweeh, .isha, isha.addingTimeInterval(TimeInterval(p.taraweehMinutes * 60))) }
        if p.sunriseReminder { add(.sunrise, .sunrise, sunrise.addingTimeInterval(-TimeInterval(p.sunriseLeadMinutes * 60))) }
        if p.duhaReminder { add(.duha, .sunrise, sunrise.addingTimeInterval(900)) }
        if p.qiyamReminder, let extra = extraTimes(day, list[i + 1]) { add(.qiyam, .isha, extra.lastThird) }
        if p.adhkarReminders {
            let morning = fajr.addingTimeInterval(1800) >= sunrise ? sunrise.addingTimeInterval(-600) : fajr.addingTimeInterval(1800)
            if morning > fajr { add(.morningAdhkar, .fajr, morning) }
            if asr.addingTimeInterval(1800) < maghrib { add(.eveningAdhkar, .asr, asr.addingTimeInterval(1800)) }
        }
        if p.kahfReminder && friday { add(.kahf, .sunrise, sunrise.addingTimeInterval(7200)) }
        if p.fastingReminders && fastingReason(day.date.adding(days: 1), p) != nil { add(.fasting, .isha, isha.addingTimeInterval(1800)) }
        if p.wirdReminder { add(.wird, p.wirdReminderAfter, event(p.wirdReminderAfter).time.addingTimeInterval(2700)) }
        if p.sleepReminder { add(.sleepAdhkar, .isha, isha.addingTimeInterval(TimeInterval(p.sleepReminderMinutes * 60))) }
    }
    let future = alerts.filter { $0.at > now }.sorted { $0.at < $1.at }
    guard future.count > limit else { return future }
    // Reminders only within the span the prayer alerts still cover.
    var kept: [ScheduledAlert] = []
    let reminderBudget = limit / 3
    var reminders = 0
    for alert in future {
        if kept.count >= limit { break }
        if alert.kind.essential { kept.append(alert) } else if reminders < reminderBudget { kept.append(alert); reminders += 1 }
    }
    return kept
}
