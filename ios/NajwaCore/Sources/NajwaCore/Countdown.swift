import Foundation

/// ADHAN: waiting for the next adhan. IQAMA: adhan called, waiting for iqama.
/// PRAYER (widget): iqama reached, prayer in progress until the prayer window ends.
public enum CountdownPhase: String, Codable, Sendable { case adhan, iqama, prayer }

/// Visual stage, adding the "last 10 minutes before adhan" alert to the phases.
public enum Stage: String, Codable, Sendable { case adhan, soon, iqama, prayer }

public struct Countdown: Equatable, Sendable {
    public let prayer: Prayer
    /// The moment the countdown reaches zero (adhan, iqama or end of prayer).
    public let target: Date
    public let phase: CountdownPhase
    /// Start of the current waiting period, for progress.
    public let start: Date?
    /// The next prayer's iqama time, while waiting for its adhan.
    public let upcomingIqama: Date?

    public static let soonInterval: TimeInterval = 10 * 60

    public func stage(at now: Date) -> Stage {
        switch phase {
        case .iqama: .iqama
        case .prayer: .prayer
        case .adhan: target.timeIntervalSince(now) <= Self.soonInterval ? .soon : .adhan
        }
    }

    /// 0 → 1 as the target approaches (fills up, as on Android).
    public func progress(at now: Date) -> Double {
        guard let start, start < target else { return 0 }
        return min(max(now.timeIntervalSince(start) / target.timeIntervalSince(start), 0), 1)
    }
}

/// Kotlin `prayerCountdown`. `includePrayer` enables the "prayer has begun" phase (widgets).
/// `skip`: a prayer already prayed has no iqama or prayer time to count down to.
public func prayerCountdown(_ events: [PrayerEvent], now: Date, prefs: Preferences, includePrayer: Bool = false, skip: (PrayerEvent) -> Bool = { _ in false }) -> Countdown? {
    let prayers = events.filter { $0.prayer.isPrayer }.sorted { $0.time < $1.time }
    let previous = prayers.last { $0.time <= now }
    if prefs.showIqamaCountdown, let previous, !skip(previous) {
        let iqama = previous.time.addingTimeInterval(TimeInterval(prefs.iqama(previous) * 60))
        if now < iqama {
            return Countdown(prayer: previous.prayer, target: iqama, phase: .iqama, start: previous.time, upcomingIqama: nil)
        }
        let end = previous.time.addingTimeInterval(TimeInterval(prefs.window(previous) * 60))
        if includePrayer && now < end {
            return Countdown(prayer: previous.prayer, target: end, phase: .prayer, start: iqama, upcomingIqama: nil)
        }
    }
    guard let next = prayers.first(where: { $0.time > now }) else { return nil }
    return Countdown(prayer: next.prayer, target: next.time, phase: .adhan, start: previous?.time,
                     upcomingIqama: prefs.showIqamaCountdown && !prefs.isJumuah(next) ? next.time.addingTimeInterval(TimeInterval(prefs.iqama(next) * 60)) : nil)
}

/// `log`: a prayer recorded in it is over, so the next adhan is counted down to, as at home.
public func widgetCountdown(_ now: Date, _ prefs: Preferences, log: PrayerLog? = nil, calculator: PrayerCalculator = PrayerCalculator()) -> Countdown? {
    prayerCountdown(calculator.around(now, prefs).flatMap(\.events), now: now, prefs: prefs, includePrayer: true) { e in
        guard prefs.prayerLog, let log else { return false }
        return log.prayed(WorshipDay.of(e.prayer, at: e.time, prefs, calculator: calculator), e.prayer)
    }
}

/// Every instant at which the widget must re-render (stage boundaries), within `horizon`.
public func stageBoundaries(from now: Date, prefs: Preferences, horizon: TimeInterval = 24 * 3600,
                            calculator: PrayerCalculator = PrayerCalculator()) -> [Date] {
    let end = now.addingTimeInterval(horizon)
    var points: [Date] = []
    for event in calculator.around(now, prefs).flatMap(\.events) where event.prayer.isPrayer {
        let adhan = event.time
        points += [adhan.addingTimeInterval(-Countdown.soonInterval), adhan,
                   adhan.addingTimeInterval(TimeInterval(prefs.iqama(event) * 60)),
                   adhan.addingTimeInterval(TimeInterval(prefs.window(event) * 60))]
    }
    // The sky and the bar move on between the stages too.
    for event in calculator.around(now, prefs).flatMap(\.events) where event.prayer == .sunrise { points.append(event.time) }
    var hour = now.addingTimeInterval(1800)
    while hour < end { points.append(hour); hour = hour.addingTimeInterval(1800) }
    // The coming midnight of the city, right on the days its clocks change.
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = prefs.city.timeZone
    if let midnight = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) { points.append(midnight) }
    return Array(Set(points.filter { $0 > now && $0 <= end })).sorted()
}

/// What a timer counts down to.
public enum TimerKind: String, Codable, Sendable, Hashable { case adhan, iqama }

/// One Dynamic Island / lock-screen timer. An adhan timer flows into its iqama wait and the prayer itself.
public struct TimerWindow: Equatable, Sendable, Identifiable {
    public let kind: TimerKind
    public let prayer: Prayer
    public let adhan: Date
    public let iqama: Date
    /// End of the prayer window ("the prayer has begun" until here).
    public let end: Date
    /// When the timer appears.
    public let showFrom: Date
    public var target: Date { kind == .adhan ? adhan : iqama }
    public var id: String { "\(kind.rawValue):\(prayer.rawValue):\(Int(adhan.timeIntervalSince1970))" }
    /// Changes with anything the alarm itself depends on.
    public func alarmKey(_ sound: AdhanSound) -> String { "\(id):\(Int(target.timeIntervalSince1970)):\(sound.rawValue)" }
}

/// Upcoming (or running) timers, soonest first: `timerAdhanLead` minutes before adhan and `timerIqamaLead` before iqama.
/// An iqama timer never starts before its adhan; a lead of 0 means from the adhan itself.
public func timerWindows(from now: Date, prefs: Preferences, horizon: TimeInterval = 36 * 3600,
                         calculator: PrayerCalculator = PrayerCalculator()) -> [TimerWindow] {
    var windows: [TimerWindow] = []
    for event in calculator.around(now, prefs).flatMap(\.events) where event.prayer.isPrayer && prefs.timerPrayers.contains(event.prayer) {
        let iqama = event.time.addingTimeInterval(TimeInterval(prefs.iqama(event) * 60))
        let end = max(iqama, event.time.addingTimeInterval(TimeInterval(prefs.window(event) * 60)))
        if prefs.timerAdhan {
            let from = event.time.addingTimeInterval(-TimeInterval(max(prefs.timerAdhanLead, 1) * 60))
            if event.time > now && from <= now.addingTimeInterval(horizon) {
                windows.append(TimerWindow(kind: .adhan, prayer: event.prayer, adhan: event.time, iqama: iqama, end: end, showFrom: from))
            }
        }
        // On Friday there is no iqama to wait for: the adhan's timer goes straight to the prayer.
        if prefs.timerIqama && !prefs.isJumuah(event) {
            let lead = TimeInterval(prefs.timerIqamaLead * 60)
            let from = prefs.timerIqamaLead <= 0 ? event.time : max(event.time, iqama.addingTimeInterval(-lead))
            if iqama > now && from <= now.addingTimeInterval(horizon) {
                windows.append(TimerWindow(kind: .iqama, prayer: event.prayer, adhan: event.time, iqama: iqama, end: end, showFrom: from))
            }
        }
    }
    return windows.sorted { $0.showFrom < $1.showFrom }
}

/// The Live Activities to schedule. With `timerContinuous`, a prayer's adhan timer also covers its iqama wait,
/// so one activity per prayer is enough (iOS keeps only a handful of scheduled activities per app).
public func liveTimers(from now: Date, prefs: Preferences, calculator: PrayerCalculator = PrayerCalculator()) -> [TimerWindow] {
    let all = timerWindows(from: now, prefs: prefs, calculator: calculator)
    guard prefs.timerContinuous && prefs.timerAdhan && prefs.timerIqama else { return all }
    let covered = Set(all.filter { $0.kind == .adhan }.map(\.adhan))
    return all.filter { $0.kind == .adhan || !covered.contains($0.adhan) }
}

/// When the waking alarm rings in the coming week.
public func wakeMoments(from now: Date, prefs p: Preferences, calculator: PrayerCalculator = PrayerCalculator()) -> [Date] {
    guard p.wakeAlarm else { return [] }
    let today = CivilDate(now, in: p.city.timeZone)
    return (0...7).compactMap { calculator.calculate(today.adding(days: $0), p).time(p.wakeBefore)?.addingTimeInterval(-TimeInterval(p.wakeMinutes * 60)) }.filter { $0 > now.addingTimeInterval(5) }
}

/// Moments for the system alarm, soonest first.
/// `prayed`: an iqama already prayed rings no alarm.
public func alarmMoments(from now: Date, prefs: Preferences, limit: Int = 28, calculator: PrayerCalculator = PrayerCalculator(), prayed: (Prayer, Date) -> Bool = { _, _ in false }) -> [TimerWindow] {
    guard prefs.alarmAdhan || prefs.alarmIqama else { return [] }
    var out: [TimerWindow] = []
    let today = CivilDate(now, in: prefs.city.timeZone)
    for event in (-1...7).flatMap({ calculator.calculate(today.adding(days: $0), prefs).events }) where event.prayer.isPrayer && prefs.alarmPrayers.contains(event.prayer) {
        let iqama = event.time.addingTimeInterval(TimeInterval(prefs.iqama(event) * 60))
        if prefs.alarmAdhan && event.time > now { out.append(TimerWindow(kind: .adhan, prayer: event.prayer, adhan: event.time, iqama: iqama, end: iqama, showFrom: event.time)) }
        if prefs.alarmIqama && iqama > now && !prefs.isJumuah(event) && !prayed(event.prayer, event.time) { out.append(TimerWindow(kind: .iqama, prayer: event.prayer, adhan: event.time, iqama: iqama, end: iqama, showFrom: iqama)) }
    }
    return Array(out.sorted { $0.target < $1.target }.prefix(limit))
}
