import Foundation

// What the prayer's own time means to the rest of Najwa: the Lock Screen's designs, the changing adhkar and the challenge.
// Everything here is worked out from the times and the settings alone, so a widget says the same for any moment ahead.

/// The prayer whose time it is: from its adhan, through the wait for the iqama, until its time ends as the person set it.
public struct PrayerNow: Equatable, Sendable {
    public let event: PrayerEvent, iqama: Date, end: Date
    public init(_ e: PrayerEvent, _ p: Preferences) {
        event = e
        iqama = e.time.addingTimeInterval(Double(p.iqama(e)) * 60)
        end = max(iqama, e.time.addingTimeInterval(Double(p.window(e)) * 60))
    }
    /// None once the prayer is recorded, nor for who is excused from it.
    public static func at(_ now: Date, _ p: Preferences, events: [PrayerEvent]? = nil, log: PrayerLog? = nil, calculator: PrayerCalculator = PrayerCalculator()) -> PrayerNow? {
        let all = events ?? calculator.around(now, p).flatMap(\.events)
        guard let e = all.filter({ $0.prayer.isPrayer && $0.time <= now }).max(by: { $0.time < $1.time }) else { return nil }
        let found = PrayerNow(e, p)
        guard now < found.end else { return nil }
        if p.prayerLog, let log, log.prayed(WorshipDay.of(e.prayer, at: e.time, p, calculator: calculator), e.prayer) || log.excusedNow(WorshipDay.today(now, p, calculator: calculator)) { return nil }
        return found
    }
}

// MARK: Silence, told and never touched

/// What is known about the phone's silence. Read from what the silence itself leaves behind; nothing here starts, plans or ends it.
public struct SilenceState: Equatable, Sendable {
    /// The end the silence was last given.
    public var until: Date?
    /// The automation answers the alerts of the adhan.
    public var automatic: Bool
    /// When it last did.
    public var answered: Date?
    /// No automatic silence for now, for a reason that is the person's own.
    public var rests: Bool
    public init(until: Date? = nil, automatic: Bool = false, answered: Date? = nil, rests: Bool = false) { self.until = until; self.automatic = automatic; self.answered = answered; self.rests = rests }
}

/// What can honestly be said about the silence at a moment.
public enum SilenceFact: Equatable, Sendable {
    /// The phone was given silence until then.
    case on(Date)
    /// The quiet time of a prayer has come by the clock, and nothing has said yet that the phone went silent.
    case due(Date)
    /// Begins by itself with this adhan.
    case next(PrayerEvent)
    /// Put off by the person until then.
    case paused(Date)
    /// Nothing begins by itself.
    case off

    /// The automation waits for the adhan's alert: a prayer without one, or kept out of the silence, starts none.
    static func answers(_ e: PrayerEvent, _ p: Preferences) -> Bool { e.prayer.isPrayer && p.silencePrayers.contains(e.prayer) && p.adhanNotifications && p.adhanPrayers.contains(e.prayer) }

    public static func at(_ date: Date, _ p: Preferences, _ s: SilenceState, calculator: PrayerCalculator = PrayerCalculator()) -> SilenceFact {
        if let end = s.until, end > date { return .on(end) }
        guard s.automatic, !s.rests else { return .off }
        if p.silencePaused(date) { return .paused(Date(timeIntervalSince1970: p.silencePausedUntil)) }
        let all = calculator.around(date, p).flatMap(\.events).filter { answers($0, p) && !p.silencePaused($0.time) }.sorted { $0.time < $1.time }
        if let e = all.last(where: { $0.time <= date }) {
            let end = e.time.addingTimeInterval(Double(p.silence(e)) * 60)
            // Answered already and no longer silent: the person ended it early.
            if end > date, (s.answered ?? .distantPast) < e.time.addingTimeInterval(-30) { return .due(end) }
        }
        return all.first { $0.time > date }.map(SilenceFact.next) ?? .off
    }
    /// The moments at which the answer changes.
    public static func moments(from now: Date, to end: Date, _ p: Preferences, _ s: SilenceState, calculator: PrayerCalculator = PrayerCalculator()) -> [Date] {
        var out = [s.until, p.silencePausedUntil > 0 ? Date(timeIntervalSince1970: p.silencePausedUntil) : nil].compactMap { $0 }
        for e in calculator.around(now, p).flatMap(\.events) where answers(e, p) { out += [e.time, e.time.addingTimeInterval(Double(p.silence(e)) * 60)] }
        return Array(Set(out.filter { $0 > now && $0 <= end })).sorted()
    }
}

// MARK: A design that knows the prayer

public extension LockDesign {
    /// Around the prayer, the prayer takes the design's place: a countdown before the adhan (`wearing`), then as in `facing`.
    var turns: Bool {
        get { moments.contains(.prayer) }
        set { if newValue { moments.insert(.prayer) } else { moments.remove(.prayer) } }
    }
    /// How it stands at this stage: after the adhan the wait for the iqama, then the prayer alone with nothing that counts,
    /// and after it the design as it was made. The face, weight, size and mark stay the person's own.
    func facing(_ phase: CountdownPhase?, silent: Bool = false) -> LockDesign {
        guard turns, let phase, phase != .adhan else { return self }
        var d = self
        d.rect = .hero
        if phase == .iqama {
            d.slots = [.prayer, .countdown, .adhan, .iqama]; d.bar = true
            if d.round == .mark || d.round == .stack { d.round = .ring }
            d.roundSlots = [.countdown, .prayer]; d.inline = [.prayer, .countdown]
        } else {
            // The silence is spoken of only while the phone has it.
            d.slots = [.prayer, .none, silent ? .silence : .none, .none]; d.bar = false
            d.round = .mark; d.roundSlots = [.prayer, .none]; d.inline = [.prayer, silent ? .silence : .none]
        }
        return d
    }
}

// MARK: The adhkar of the prayer

/// Whose adhkar come now: the morning's or the evening's among the day's own, or those of a prayer from the moment they are due.
public struct DhikrMoment: Equatable, Sendable {
    public let category: AdhkarCategory
    /// Set for a prayer's adhkar alone: when they begin, and when they give way.
    public var from: Date?, to: Date?
    /// The prayer they belong to: their count begins again with each.
    public var prayer: Prayer?
    public init(_ category: AdhkarCategory, from: Date? = nil, to: Date? = nil, prayer: Prayer? = nil) { self.category = category; self.from = from; self.to = to; self.prayer = prayer }
    public static let morning = DhikrMoment(.morning), evening = DhikrMoment(.evening), sleep = DhikrMoment(.sleep)
    /// The morning, the evening or the time before sleep; nil around a prayer.
    public var hour: AdhkarCategory? { from == nil ? category : nil }
}

public extension DhikrPlan {
    /// The adhkar of the prayer come in their time. Until it is chosen, it goes with those of the morning and evening:
    /// who wanted only the day's own keeps only them.
    var aroundPrayer: Bool { get { around ?? moment } set { around = newValue } }
}

/// What is said after the adhan until the iqama, and after the prayer once its time ends, from Najwa's own adhkar.
public enum DhikrPrayer {
    /// How long those after the prayer stay.
    public static let stay: TimeInterval = 20 * 60
    /// Each gives way after five minutes at most, or a short wait for the iqama would pass with one.
    static func pace(_ plan: DhikrPlan) -> TimeInterval { Double(min(max(plan.minutes, 1), 5)) * 60 }
    /// Words to say only: not what the listener is told to do, nor what no widget has room for.
    public static func items(_ c: AdhkarCategory, _ plan: DhikrPlan = DhikrPlan()) -> [Dhikr] { Adhkar.items(c).filter { $0.guide == nil && $0.text.count < 260 && !plan.hidden.contains($0.text) } }

    private typealias Span = (category: AdhkarCategory, from: Date, to: Date, prayer: Prayer)
    private static func spans(_ now: Date, _ p: Preferences, _ calculator: PrayerCalculator) -> [Span] {
        let list = calculator.around(now, p).flatMap(\.events).filter(\.prayer.isPrayer).sorted { $0.time < $1.time }
        return list.enumerated().flatMap { i, e -> [Span] in
            let t = PrayerNow(e, p), next = list.indices.contains(i + 1) ? list[i + 1].time : .distantFuture
            // On Friday the khutbah follows the adhan: nothing comes between them.
            return [(.adhan, e.time, min(t.iqama, next), e.prayer), (.after, t.end, min(t.end.addingTimeInterval(stay), next), e.prayer)].filter { $0.1 < $0.2 }
        }
    }
    /// `excused`: no adhkar after a prayer that is not prayed.
    public static func moment(_ date: Date, _ p: Preferences, excused: Bool = false, calculator: PrayerCalculator = PrayerCalculator()) -> DhikrMoment? {
        guard p.dhikr.aroundPrayer, let s = spans(date, p, calculator).last(where: { $0.from <= date && date < $0.to }), !(excused && s.category == .after), !items(s.category, p.dhikr).isEmpty else { return nil }
        return DhikrMoment(s.category, from: s.from, to: s.to, prayer: s.prayer)
    }
    /// The moments at which another one comes, or they give way.
    public static func moments(from now: Date, to end: Date, _ p: Preferences, calculator: PrayerCalculator = PrayerCalculator()) -> [Date] {
        guard p.dhikr.aroundPrayer else { return [] }
        let all = spans(now, p, calculator).flatMap { s in Array(stride(from: s.from, to: s.to, by: pace(p.dhikr))) + [s.to] }
        return Array(Set(all.filter { $0 > now && $0 <= end })).sorted()
    }
    /// All of them first, in their order; then one of the day's own between each two. Nil where the day's own has its turn.
    /// Where nothing of theirs fits a shape, the day's own stands there.
    public static func at(_ date: Date, _ m: DhikrMoment, _ plan: DhikrPlan, skip: Int, fits: ((Dhikr) -> Bool)? = nil) -> Dhikr? {
        guard let from = m.from else { return nil }
        let all = items(m.category, plan).filter { fits?($0) ?? true }, turn = Int(max(date.timeIntervalSince(from), 0) / pace(plan))
        guard !all.isEmpty else { return nil }
        if turn < all.count { return all[(turn + skip) % all.count] }
        let late = turn - all.count
        return late % 2 == 0 ? nil : all[(late / 2 + skip) % all.count]
    }
}
