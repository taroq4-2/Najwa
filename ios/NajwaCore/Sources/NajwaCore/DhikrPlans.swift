import Foundation

// The changing adhkar beyond the plain list: plans ready at a touch, the ones the person loved, the walk through a day, and counting from the widget.

extension Adhkar {
    /// Every dhikr Najwa holds, by its words. What only tells the reader what to do is no dhikr to keep.
    public static let known: [String: Dhikr] = {
        let all = quranDuas + sunnahDuas + shortDhikr + AdhkarCategory.allCases.flatMap(items)
        return Dictionary(all.filter { $0.guide == nil }.map { ($0.text, $0) }, uniquingKeysWith: { a, _ in a })
    }()
    /// The hour that the words themselves belong to («أصبحنا» is not said at night); nil for what is said at any time.
    static func hour(of text: String) -> AdhkarCategory? { hours[text] }
    private static let hours: [String: AdhkarCategory] = {
        let free = Set((quranDuas + sunnahDuas + shortDhikr + afterPrayer + mosque + adhan + ruqyah).map(\.text))
        var out: [String: AdhkarCategory] = [:], twice = Set<String>()
        for (c, list) in [(AdhkarCategory.morning, morning + waking), (.evening, evening), (.sleep, sleep)] {
            for d in list where !free.contains(d.text) { if out[d.text] != nil { twice.insert(d.text) } else { out[d.text] = c } }
        }
        return out.filter { !twice.contains($0.key) }
    }()
}

// MARK: What was loved

extension DhikrPlan {
    /// The loved ones with their sources; the person's own words have none.
    public var lovedAdhkar: [Dhikr] { loved.compactMap { t in Adhkar.placed(t) ?? (own.contains(t) ? Dhikr(t, 1, "") : nil) } }
    public func loves(_ d: Dhikr) -> Bool { !loved.isEmpty && loved.contains { d.isSame($0) } }
    /// Keeps it, or lets it go. What is loved is shown again if it had been left out.
    public mutating func love(_ text: String, _ on: Bool) {
        loved.removeAll { Dhikr.key($0) == Dhikr.key(text) }
        if on { loved.insert(text, at: 0); loved = Array(loved.prefix(Self.maxLoved)); hidden.remove(text) }
        // A plan of loved ones alone goes back to the short adhkar when the last of them is let go.
        else if loved.isEmpty, sources.remove(.loved) != nil, sources.isEmpty { sources = [.short] }
    }
    /// The dhikr with these words, wherever this plan could have taken it from.
    public func find(_ text: String) -> Dhikr? { Adhkar.known[text] ?? (own.contains(text) ? Dhikr(text, 1, "") : nil) }
}

// MARK: Ready plans

/// What to show, chosen at one touch. The number a day, the look, and what was written, loved or left out all stay as they are.
public enum DhikrReady: String, CaseIterable, Sendable, Identifiable {
    case mixed, tasbih, quran, sunnah, hours, loved
    public var id: String { rawValue }
    public func applied(to plan: DhikrPlan) -> DhikrPlan {
        var p = plan
        p.sources = sources(plan); p.moment = self == .mixed || self == .hours; p.momentAlone = self == .hours
        return p
    }
    private func sources(_ plan: DhikrPlan) -> Set<DhikrSource> {
        switch self {
        case .mixed: plan.own.isEmpty ? [.quran, .sunnah, .short] : [.quran, .sunnah, .short, .own]
        case .tasbih, .hours: [.short]
        case .quran: [.quran]
        case .sunnah: [.sunnah]
        case .loved: [.loved]
        }
    }
    /// The ready plan that is in use; nil when the person made one of their own.
    public static func current(_ plan: DhikrPlan) -> DhikrReady? {
        allCases.first { r in let p = r.applied(to: plan); return p.sources == plan.sources && p.moment == plan.moment && (!p.moment || p.momentAlone == plan.momentAlone) }
    }
    /// How many adhkar it holds.
    public func count(_ plan: DhikrPlan) -> Int {
        if self == .loved { return plan.lovedAdhkar.filter { !plan.hidden.contains($0.text) }.count }
        return DhikrDeck.pool(applied(to: plan)).count
    }
}

// MARK: The walk through a day

/// A day's adhkar in one shape of a widget: which stands at each step, so that none comes back before half of the others were seen.
///
/// Every shape has the same places in the day. Where one is too long for a shape, another of the plan that fits stands in its place,
/// so the widgets show the same dhikr whenever they can. Nothing is kept: the same plan, day and step always give the same dhikr.
public struct DhikrWalk: Sendable {
    /// The day's own.
    public let mine: [Dhikr]
    /// Those of the hour, which take every `every`-th step; none at 0, all at 1.
    public let now: [Dhikr]
    public let every: Int
    private let seed: UInt64, base: Int
    /// The first round of a day whose adhkar are not yesterday's: what was seen last in the evening comes last.
    private let opening: [Dhikr]

    public init(_ plan: DhikrPlan, day: CivilDate, moment: AdhkarCategory? = nil, fits: ((Dhikr) -> Bool)? = nil) {
        self.init(plan, day, moment, fits, after: true)
    }
    private init(_ plan: DhikrPlan, _ day: CivilDate, _ moment: AdhkarCategory?, _ fits: ((Dhikr) -> Bool)?, after yesterday: Bool) {
        let all = DhikrDeck.pool(plan), list = DhikrDeck.today(plan, day: day)
        // What was chosen by hand comes at any time, and its source says when it is said.
        let picked = Set(plan.picks.map(\.text))
        func stands(_ d: Dhikr) -> Bool { let h = Adhkar.hour(of: d.text); return (h == nil || h == moment || picked.contains(d.text)) && fits?(d) ?? true }
        // The same adhkar every day go on over midnight as if there were none.
        let same = plan.cycle == .day || list.count == all.count
        var rng = SeededRandom(plan.seed)
        let places = same && list.count == all.count ? all.shuffled(using: &rng) : list
        // Measured one by one, only as far as they are needed.
        var spare = DhikrDeck.others(plan, day: day, than: places).lazy.filter(stands).makeIterator()
        var mine = places.compactMap { stands($0) ? $0 : spare.next() }
        // Hardly anything fits: the short adhkar help out, except beside what the person chose one by one.
        if mine.isEmpty || (mine.count < 2 && list.count > 1 && !plan.sources.isSubset(of: [.own, .loved])) {
            mine += Adhkar.shortDhikr.filter { d in fits?(d) ?? true && !mine.contains(d) }.prefix(max(list.count - mine.count, 1))
        }
        if mine.isEmpty { mine = [places[0]] }

        var hour = moment.map { plan.timed($0).filter { fits?($0) ?? true } } ?? []
        if plan.moment, plan.momentAlone, hour.count >= 4 { every = 1 } else {
            hour.removeAll { d in mine.contains { $0.text == d.text } }
            every = hour.isEmpty ? 0 : max(mine.count < 4 ? 3 : 2, (8 + hour.count - 1) / hour.count)
        }
        self.mine = mine; now = hour
        let steps = 1440 / max(plan.minutes, 1)
        base = same ? max(day.epochDay, 0) * steps : 0
        seed = same ? plan.seed : plan.seed &+ UInt64(bitPattern: Int64(day.epochDay)) &* 0x9E37_79B9
        guard !same, yesterday, mine.count > 1 else { opening = []; return }
        let before = DhikrWalk(plan, day.adding(days: -1), nil, fits, after: false)
        var seen: [String: Int] = [:]
        for i in max(steps - mine.count, 0)..<steps { seen[before.at(i).text] = i }
        let half = Self.half(mine)
        opening = mine[..<half].enumerated().sorted { a, b in (seen[a.element.text] ?? -1, a.offset) < (seen[b.element.text] ?? -1, b.offset) }.map(\.element) + mine[half...]
    }
    private static func half(_ d: [Dhikr]) -> Int { (d.count + 1) / 2 }
    /// Mixed anew each time, the two halves apart: the one shown last in the first half waits for all of the second.
    private func round(_ r: Int) -> [Dhikr] {
        if r == 0, !opening.isEmpty { return opening }
        var rng = SeededRandom(seed ^ UInt64(r) &* 0xD6E8_FEB8_6659_FD93)
        let half = Self.half(mine)
        return mine[..<half].shuffled(using: &rng) + mine[half...].shuffled(using: &rng)
    }
    public func at(_ step: Int) -> Dhikr {
        let step = max(step, 0)
        if every > 0, step % every == 0 { return now[(step / every) % now.count] }
        guard mine.count > 1 else { return mine[0] }
        return round((base + step) / mine.count)[(base + step) % mine.count]
    }
}

extension DhikrDeck {
    /// Seconds since midnight on the clock of the place.
    private static func clock(_ date: Date, _ zone: TimeZone) -> Int {
        let s = Int(date.timeIntervalSince1970.rounded(.down)) + zone.secondsFromGMT(for: date)
        return ((s % 86_400) + 86_400) % 86_400
    }
    /// How many adhkar have had their time since midnight.
    public static func step(_ date: Date, _ plan: DhikrPlan, _ zone: TimeZone) -> Int { clock(date, zone) / 60 / max(plan.minutes, 1) }
    /// The next moment at which another one shows.
    public static func change(after date: Date, _ plan: DhikrPlan, _ zone: TimeZone) -> Date {
        let stay = max(plan.minutes, 1) * 60
        return Date(timeIntervalSince1970: date.timeIntervalSince1970.rounded(.down) + Double(stay - clock(date, zone) % stay))
    }
    /// The rest of the list on this day, those whose turn is furthest away first.
    static func others(_ plan: DhikrPlan, day: CivilDate, than list: [Dhikr]) -> [Dhikr] {
        let all = pool(plan), taken = Set(list.map(\.text))
        guard all.count > taken.count else { return [] }
        let since = max(day.epochDay - plan.start, 0), turn = plan.length.map { since % $0 } ?? since
        var rng = SeededRandom(plan.seed &+ UInt64(turn * list.count / all.count) &* 0x9E37_79B9)
        let mixed = all.shuffled(using: &rng), from = (turn * list.count + all.count / 2) % all.count
        return (mixed[from...] + mixed[..<from]).filter { !taken.contains($0.text) }
    }
}

// MARK: Counting from the widget

/// The dhikr last counted in a widget, and how far.
public struct DhikrTally: Codable, Equatable, Sendable {
    public var day = "", text = "", count = 0, target = 33
    public init() {}
}
public enum DhikrTouch: Sendable, Equatable {
    /// One more; the last of them; already said in full, or not a dhikr that is counted: nothing was recorded.
    case counted, complete, nothing
}

extension WorshipState {
    /// How many times a dhikr was said in the widget, of how many; nil for one that is not counted.
    /// What is among the adhkar of the hour shows their own count; a short dhikr, the number chosen in the plan.
    public func said(_ d: Dhikr, moment: DhikrMoment?, plan: DhikrPlan, day: CivilDate) -> (count: Int, target: Int)? {
        if let moment, let i = Self.place(d, moment.category) { return (d.count - min(max(left(DhikrPlace(moment.category, i), day, current: moment.prayer), 0), d.count), d.count) }
        guard Self.short(d, plan) else { return nil }
        guard let t = tally, t.day == day.description, t.text == d.text, t.count < t.target || t.target == plan.target else { return (0, plan.target) }
        return (min(max(t.count, 0), max(t.target, 1)), max(t.target, 1))
    }
    /// One touch, recorded once: among the adhkar of the hour when it is one of them, else as a tasbeeh of the day.
    public mutating func say(_ d: Dhikr, moment: DhikrMoment?, plan: DhikrPlan, day: CivilDate) -> DhikrTouch {
        guard let now = said(d, moment: moment, plan: plan, day: day), now.count < now.target else { return .nothing }
        if let moment, let i = Self.place(d, moment.category) {
            let c = moment.category
            if beginsAgain(c, day, current: moment.prayer) { restart(c, day) }
            var r = remaining(c, day)
            r[i] -= 1
            setRemaining(c, r, day, current: moment.prayer)
            return r[i] == 0 ? .complete : .counted
        }
        var t = DhikrTally()
        t.day = day.description; t.text = d.text; t.count = now.count + 1; t.target = now.target
        tally = t
        tasbeeh.total += 1
        tasbeeh.days[day.description, default: 0] += 1
        guard t.count >= t.target else { return .counted }
        // As in the tasbeeh itself: only a full round is written among the day's records, and only of what Najwa has a text for.
        if let action = WorshipRecorder.action(d) { addRecord("w:", action, t.target, day) }
        return .complete
    }
    /// Said in full a while ago, it begins again when it comes back.
    public mutating func reopen(_ d: Dhikr) { if let t = tally, t.text == d.text, t.count >= t.target { tally = nil } }
    private static func place(_ d: Dhikr, _ c: AdhkarCategory) -> Int? { Adhkar.items(c).firstIndex { $0.text == d.text && $0.count == d.count } }
    /// The short adhkar, and the person's own words when they are as short.
    private static func short(_ d: Dhikr, _ plan: DhikrPlan) -> Bool {
        Adhkar.shortDhikr.contains { $0.text == d.text } || (plan.own.contains(d.text) && d.text.split(whereSeparator: \.isWhitespace).count <= 6)
    }
}
