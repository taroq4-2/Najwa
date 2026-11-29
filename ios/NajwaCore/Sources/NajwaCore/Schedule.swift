import Foundation

public enum AlertKind: String, Codable, Sendable {
    case adhan, iqama, friday, preAdhan, suhoor, taraweeh, sunrise, duha, qiyam, morningAdhkar, eveningAdhkar, kahf, fasting, sleepAdhkar, wird, afterPrayer, logCheck, weekly, ramadan, renew
    /// Prayer alerts come first when iOS's limit of 64 pending notifications is reached.
    public var essential: Bool { [.adhan, .iqama, .friday, .preAdhan, .renew].contains(self) }
    var tier: Int { switch self { case .adhan, .friday, .renew: 0; case .iqama: 1; case .preAdhan: 2; default: 3 } }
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
            if p.prayerLog && p.logCheckIn, let end = checkEnd(e.prayer, day, list[i + 1]) {
                let at = end.addingTimeInterval(e.prayer == .isha ? -1800 : -1200)
                if at > e.time.addingTimeInterval(600) { add(.logCheck, e.prayer, at) }
            }
            if p.prayerLog && p.afterPrayerCard { add(.afterPrayer, e.prayer, e.time.addingTimeInterval(TimeInterval((p.iqama(e.prayer) + 10) * 60))) }
        }
        let friday = day.date.isoWeekday == 5
        let fajr = event(.fajr).time, sunrise = event(.sunrise).time, dhuhr = event(.dhuhr).time
        let asr = event(.asr).time, maghrib = event(.maghrib).time, isha = event(.isha).time
        if p.fridayReminder && friday { add(.friday, .dhuhr, dhuhr.addingTimeInterval(-TimeInterval(p.fridayLeadMinutes * 60))) }
        if p.weeklySummary && friday { add(.weekly, .dhuhr, dhuhr.addingTimeInterval(7200)) }
        if !p.ramadanMode, let y = Hijri.components(day.date.adding(days: 1), offset: p.hijriOffset).year, p.ramadanAsked != y {
            if Hijri.isRamadan(day.date.adding(days: 1), p) && !Hijri.isRamadan(day.date, p) { add(.ramadan, .maghrib, maghrib.addingTimeInterval(1800)) }
            if Hijri.isRamadan(day.date, p) && Hijri.day(day.date, offset: p.hijriOffset) == 1 { add(.ramadan, .sunrise, sunrise.addingTimeInterval(3600)) }
        }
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
    if future.count < limit {
        // Everything fits: after the last alert, ask to open Najwa.
        guard let last = future.last(where: { $0.kind.essential }) ?? future.last else { return [] }
        return (future + [ScheduledAlert(kind: .renew, event: last.event, at: last.at.addingTimeInterval(60))]).sorted { $0.at < $1.at }
    }
    // Every adhan of the week first, then iqama, the alert before adhan and the reminders, each as far as they fit.
    // Reminders keep a share, and the last place asks to open Najwa before the alerts run out.
    let room = limit - 1
    var kept: [ScheduledAlert] = []
    let reminders = future.filter { $0.kind.tier == 3 }
    let share = min(reminders.count, room / 4)
    for tier in 0...2 {
        let left = room - share - kept.count
        if left > 0 { kept += future.filter { $0.kind.tier == tier }.prefix(left) }
    }
    // What comes once a week or a month is not pushed out by what comes every day.
    let rare = reminders.filter { [.weekly, .kahf, .fasting, .ramadan].contains($0.kind) }, daily = reminders.filter { ![.weekly, .kahf, .fasting, .ramadan].contains($0.kind) }
    kept += (rare.prefix(5) + daily + rare.dropFirst(5)).prefix(room - kept.count)
    kept.sort { $0.at < $1.at }
    // Alerts of a kind that had to be cut end here: say so a little before.
    let cut = (0...2).compactMap { tier -> Date? in
        let all = future.filter { $0.kind.tier == tier }, have = kept.filter { $0.kind.tier == tier }
        return have.count < all.count ? have.last?.at : nil
    }.min()
    if let end = cut ?? kept.last?.at, let last = kept.last(where: { $0.at <= end }) {
        kept.append(ScheduledAlert(kind: .renew, event: last.event, at: last.at.addingTimeInterval(60)))
    }
    return kept.sorted { $0.at < $1.at }
}

/// When a prayer's time runs out for the check-in: Isha's by the middle of the night.
private func checkEnd(_ p: Prayer, _ day: PrayerDay, _ next: PrayerDay) -> Date? {
    switch p {
    case .fajr: day.time(.sunrise)
    case .dhuhr: day.time(.asr)
    case .asr: day.time(.maghrib)
    case .maghrib: day.time(.isha)
    case .isha: extraTimes(day, next)?.midnight
    case .sunrise: nil
    }
}
