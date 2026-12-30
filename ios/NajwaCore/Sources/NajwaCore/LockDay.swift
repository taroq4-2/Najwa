import Foundation

// A Lock Screen design that changes by itself during the day, a tasteful one drawn by lot, and tonight's moon.

/// A time of the day at which a design gives its place to what is needed then, and takes it back after. The first that holds is shown.
public enum LockMoment: String, CaseIterable, Codable, Sendable, Identifiable {
    /// From half an hour before the adhan until the prayer ends: the countdown, and in the prayer nothing that counts (`facing`). In the morning and the evening: a dhikr. On Friday: Al-Kahf. From the end of Isha until Fajr: the night in thirds.
    case prayer = "PRAYER", adhkar = "ADHKAR", friday = "FRIDAY", night = "NIGHT"
    public var id: String { rawValue }
}

/// When each moment of the day begins and ends, to the second. Worked out once for a whole timeline.
public struct LockDay: Sendable {
    public struct Span: Equatable, Sendable { public let moment: LockMoment, start: Date, end: Date }
    /// How long before the adhan the countdown comes.
    public static let lead: TimeInterval = 1800
    public let spans: [Span]

    /// `log`: a prayer recorded in it is over, as in the countdown itself.
    public init(_ on: Set<LockMoment>, around now: Date, _ p: Preferences, log: PrayerLog? = nil, calculator: PrayerCalculator = PrayerCalculator()) {
        var out: [Span] = []
        let days = on.isEmpty ? [] : calculator.around(now, p)
        func add(_ m: LockMoment, _ from: Date?, _ to: Date?) { if on.contains(m), let from, let to, from < to { out.append(Span(moment: m, start: from, end: to)) } }
        /// The end of the prayer itself, where Najwa counts it.
        func over(_ e: PrayerEvent) -> Date { p.showIqamaCountdown ? e.time.addingTimeInterval(TimeInterval(p.window(e) * 60)) : e.time }
        for (i, day) in days.enumerated() {
            for e in day.prayers {
                let done = p.prayerLog && log?.prayed(day.date, e.prayer) == true
                add(.prayer, e.time.addingTimeInterval(-Self.lead), done ? e.time : over(e))
            }
            // As the changing adhkar themselves: a little past sunrise, and past Maghrib.
            add(.adhkar, day.time(.fajr), day.time(.sunrise)?.addingTimeInterval(3600))
            add(.adhkar, day.time(.asr), day.time(.maghrib)?.addingTimeInterval(3600))
            if day.date.isoWeekday == 5 { add(.friday, day.time(.sunrise), day.time(.maghrib)) }
            if i + 1 < days.count, let isha = day.prayers.first(where: { $0.prayer == .isha }) { add(.night, over(isha), days[i + 1].time(.fajr)) }
        }
        spans = out
    }
    public func moment(at date: Date) -> LockMoment? {
        LockMoment.allCases.first { m in spans.contains { $0.moment == m && $0.start <= date && date < $0.end } }
    }
    /// Every instant at which another moment takes its place, for the widget to be drawn exactly then.
    public func changes(after now: Date, until end: Date) -> [Date] {
        Set(spans.flatMap { [$0.start, $0.end] }).filter { $0 > now && $0 <= end && moment(at: $0) != moment(at: $0.addingTimeInterval(-1)) }.sorted()
    }
    /// The next time this moment is seen, well inside it: to show the person how their design will look then.
    public static func sample(_ m: LockMoment, on: Set<LockMoment>, after now: Date, _ p: Preferences) -> Date? {
        for turn in 0..<5 {
            let at = now.addingTimeInterval(Double(turn) * 2 * 86_400), day = LockDay(on.union([m]), around: at, p)
            for s in day.spans.filter({ $0.moment == m && $0.end > now }).sorted(by: { $0.start < $1.start }) {
                let inside = m == .prayer ? [0.0] : [0.4, 0.5, 0.25, 0.75, 0.1, 0.9]
                if let seen = inside.map({ s.start.addingTimeInterval(max(s.end.timeIntervalSince(s.start) * $0, 600)) }).first(where: { $0 > now && day.moment(at: $0) == m }) { return seen }
            }
        }
        return nil
    }
}

extension LockDesign {
    /// The same look with what this moment needs in it. `hidden`: with «hide details» the round place keeps its own, for the adhkar said are no one else's matter.
    public func wearing(_ m: LockMoment, hidden: Bool = false) -> LockDesign {
        var d = self
        switch m {
        case .prayer:
            // One that counts to the prayer already goes on as it is.
            if rect == .hero, slots.starts(with: [.prayer, .countdown]) { return self }
            (d.rect, d.slots, d.round, d.roundSlots, d.inline, d.bar) = (.hero, [.prayer, .countdown, .adhan, .iqama], .ring, [.countdown, .prayer], [.prayer, .countdown], true)
        case .adhkar:
            (d.rect, d.slots, d.inline, d.bar) = (.words, [.dhikr, .none, .none, .none], [.dhikr, .none], false)
            if !hidden { d.round = .ring; d.roundSlots = [.adhkar, .none] }
        case .friday: (d.rect, d.slots, d.round, d.roundSlots, d.inline) = (.solo, [.kahf, .adhan, .none, .none], .ring, [.kahf, .none], [.kahf, .none])
        case .night: (d.rect, d.slots, d.round, d.roundSlots, d.inline, d.bar) = (.night, [.lastThird, .none, .none, .none], .night, [.lastThird, .none], [.lastThird, .none], true)
        }
        return d
    }
}

/// The night the vault shows: the one being lived, or by day the one that is coming.
public struct LockNight: Equatable, Sendable {
    public let maghrib: Date, fajr: Date
    public init?(at date: Date, _ p: Preferences, calculator: PrayerCalculator = PrayerCalculator()) {
        let days = calculator.around(date, p)
        let nights = zip(days, days.dropFirst()).compactMap { a, b in a.time(.maghrib).flatMap { m in b.time(.fajr).flatMap { f in m < f ? (m, f) : nil } } }
        guard let n = nights.first(where: { $0.1 > date }) else { return nil }
        (maghrib, fajr) = n
    }
    public var lastThird: Date { maghrib.addingTimeInterval(fajr.timeIntervalSince(maghrib) * 2 / 3) }
    /// 0…1 from Maghrib to Fajr; nil by day.
    public func share(at date: Date) -> Double? { date < maghrib ? nil : min(date.timeIntervalSince(maghrib) / fajr.timeIntervalSince(maghrib), 1) }
}

/// The moon as it stands in its month, near enough to draw it.
public enum Moon {
    /// 0 new, 0.25 half and growing, 0.5 full, 0.75 half and waning.
    public static func phase(_ date: Date) -> Double {
        // Mean months since the new moon of 6 January 2000, 18:14 UTC.
        let months = (date.timeIntervalSince1970 - 947_182_440) / (29.530588853 * 86_400)
        return months - months.rounded(.down)
    }
}

// MARK: Another shape

extension LockRect {
    /// What shows each shape at its best.
    public var start: [LockSlot] {
        switch self {
        case .hero: [.prayer, .countdown, .adhan, .iqama]; case .columns: [.adhan, .iqama, .after, .none]; case .lines: [.hijri, .weekday, .city, .none]; case .times: [.hijri, .none, .none, .none]
        case .arc: [.prayer, .countdown, .none, .none]; case .words: [.dhikr, .none, .none, .none]; case .solo: [.countdown, .prayer, .none, .none]; case .date: [.weekday, .none, .none, .none]
        case .night: [.lastThird, .none, .none, .none]; case .week: [.prayed, .none, .none, .none]
        }
    }
}
extension LockRound {
    public var start: [LockSlot] { switch self { case .mark: [.none, .none]; case .moon: [.hijri, .none]; case .night: [.lastThird, .none]; default: [.adhan, .prayer] } }
}
extension LockDesign {
    /// Another shape: while the old one still holds what it began with, the new one begins with its own; what the person chose stays.
    public mutating func lay(_ r: LockRect) { if slots == rect.start { slots = r.start }; rect = r }
    public mutating func lay(_ r: LockRound) { if roundSlots == round.start { roundSlots = r.start }; round = r }
}

// MARK: By lot

/// «Surprise me»: designs whose three places go together, never the shape one has already.
public enum LockSurprise {
    private struct Theme { let wide: [(LockRect, [LockSlot])], round: [(LockRound, [LockSlot])], line: [[LockSlot]] }
    private static let themes = [
        // The prayer itself: the line says something else than what stands under the clock.
        Theme(wide: [(.hero, [.prayer, .countdown, .adhan, .iqama]), (.solo, [.countdown, .prayer]), (.arc, [.prayer, .countdown]), (.lines, [.adhan, .iqama, .after]), (.columns, [.adhan, .iqama, .after]), (.times, [.hijri])],
              round: [(.orbit, [.adhan, .prayer]), (.ring, [.countdown, .prayer]), (.dial, [.adhan, .prayer]), (.solid, [.adhan, .prayer]), (.moon, [.hijri, .none])], line: [[.hijri, .none], [.weekday, .none], [.weekday, .hijri]]),
        // The date and the place.
        Theme(wide: [(.date, [.weekday, .none]), (.date, [.weekday, .city]), (.lines, [.hijri, .weekday, .city]), (.hero, [.hijri, .none, .weekday, .none])],
              round: [(.moon, [.hijri, .none]), (.orbit, [.adhan, .prayer]), (.dial, [.countdown, .prayer]), (.moon, [.none, .none])], line: [[.prayer, .adhan], [.prayer, .countdown]]),
        // The night.
        Theme(wide: [(.night, [.lastThird]), (.solo, [.lastThird, .adhan]), (.lines, [.lastThird, .adhan, .after])],
              round: [(.night, [.lastThird, .none]), (.moon, [.hijri, .none]), (.orbit, [.adhan, .prayer])], line: [[.hijri, .none], [.prayer, .adhan]]),
        // The day's worship.
        Theme(wide: [(.week, [.prayed]), (.week, [.streak]), (.columns, [.prayed, .hasanat, .pages]), (.lines, [.prayed, .pages, .adhkar]), (.solo, [.pages, .adhkar])],
              round: [(.ring, [.prayed, .none]), (.dial, [.pages, .none]), (.stack, [.streak, .none]), (.solid, [.adhkar, .none])], line: [[.prayer, .adhan], [.prayer, .countdown], [.hijri, .none]]),
        // Words, and quiet round them.
        Theme(wide: [(.words, [.dhikr]), (.arc, [.dhikr, .prayer]), (.words, [.text])],
              round: [(.mark, [.none, .none]), (.moon, [.none, .none]), (.orbit, [.adhan, .prayer]), (.mark, [.hijri, .none])], line: [[.hijri, .none], [.prayer, .adhan]]),
    ]
    /// `allow`: what may fill a place on this phone. `arabic`: the page is written in Arabic letters, for which most of the faces are drawn.
    public static func design(from old: LockDesign, seed: UInt64, arabic: Bool, allow: (LockSlot) -> Bool) -> LockDesign {
        var rng = SeededRandom(seed), d = old
        func fits(_ s: [LockSlot]) -> Bool { s.allSatisfy { $0 == .none || allow($0) } }
        let open = themes.compactMap { t -> Theme? in
            let w = t.wide.filter { $0.0 != old.rect && fits($0.1) }, r = t.round.filter { fits($0.1) }, l = t.line.filter(fits)
            return w.isEmpty || r.isEmpty || l.isEmpty ? nil : Theme(wide: w, round: r, line: l)
        }
        guard let theme = open.randomElement(using: &rng), let wide = theme.wide.randomElement(using: &rng), let round = theme.round.randomElement(using: &rng), let line = theme.line.randomElement(using: &rng) else { return old }
        d.rect = wide.0; d.slots = wide.1; d.round = round.0; d.roundSlots = round.1; d.inline = line
        let words = wide.1.contains(.dhikr), centred: Set<LockRect> = [.hero, .words, .arc, .lines]
        let faces: [LockFont] = words ? [.naskh, .naskh, .nile, .geeza] : arabic ? [.rounded, .rounded, .plain, .serif, .naskh, .geeza, .damascus] : [.rounded, .rounded, .plain, .serif]
        d.font = faces.randomElement(using: &rng) ?? .rounded
        // A thin face is lost over a photograph unless it is large.
        let weights: [LockWeight] = [.solo, .date, .words].contains(wide.0) ? [.regular, .bold, .light] : [.regular, .regular, .bold]
        d.weight = weights.randomElement(using: &rng) ?? .regular
        d.align = words || centred.contains(wide.0) && Int.random(in: 0..<3, using: &rng) == 0 ? .center : .leading
        d.scale = 1; d.mark = !words && Int.random(in: 0..<4, using: &rng) > 0
        d.bar = [.hero, .arc, .night].contains(wide.0) || !words && Int.random(in: 0..<2, using: &rng) == 0
        d.ground = ![.arc, .night].contains(wide.0) && Int.random(in: 0..<4, using: &rng) == 0
        return d.sanitized()
    }
}
