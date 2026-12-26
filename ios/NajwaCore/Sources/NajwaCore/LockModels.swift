import Foundation

// What the person puts on the Lock Screen: designs made in Najwa and chosen in the widget, and the plan of the changing adhkar.

/// One thing a place in a Lock Screen widget can hold.
public enum LockSlot: String, CaseIterable, Codable, Sendable, Identifiable {
    case none = "NONE", prayer = "PRAYER", adhan = "ADHAN", countdown = "COUNTDOWN", iqama = "IQAMA", after = "AFTER"
    case silence = "SILENCE", rawatib = "RAWATIB"
    case hijri = "HIJRI", weekday = "WEEKDAY", city = "CITY", sunrise = "SUNRISE", lastThird = "LAST_THIRD"
    case prayed = "PRAYED", hasanat = "HASANAT", pages = "PAGES", adhkar = "ADHKAR", tasbeeh = "TASBEEH", streak = "STREAK"
    case dhikr = "DHIKR", text = "TEXT"
    /// Friday's reading of Al-Kahf, brought by the day itself (see LockMoment) and not listed among the choices.
    case kahf = "KAHF"
    public var id: String { rawValue }
    /// What someone else could read about the person's worship: hidden with «hide details».
    public var personal: Bool { [.prayed, .rawatib, .hasanat, .pages, .adhkar, .tasbeeh, .streak, .kahf].contains(self) }
}

/// How the wide place is laid out.
public enum LockRect: String, CaseIterable, Codable, Sendable, Identifiable {
    /// A large line with a small one above and below, two or three equal columns, stacked lines, the day's five times, the day as an arc, words alone.
    case hero = "HERO", columns = "COLUMNS", lines = "LINES", times = "TIMES", arc = "ARC", words = "WORDS"
    /// One value beside a fine ring, the Hijri day as a block, the night as a vault in thirds, the week's prayers day by day.
    case solo = "SOLO", date = "DATE", night = "NIGHT", week = "WEEK"
    public var id: String { rawValue }
    /// How many places the person fills in it.
    public var places: Int { switch self { case .hero: 4; case .columns: 3; case .lines: 3; case .times: 1; case .arc: 2; case .words: 1; case .solo, .date: 2; case .night, .week: 1 } }
}
/// How the round place is drawn.
public enum LockRound: String, CaseIterable, Codable, Sendable, Identifiable {
    case ring = "RING", dial = "DIAL", mark = "MARK", stack = "STACK", solid = "SOLID"
    /// The day's five prayers on their orbit, tonight's moon, the night in thirds.
    case orbit = "ORBIT", moon = "MOON", night = "NIGHT"
    public var id: String { rawValue }
}
public enum LockFont: String, CaseIterable, Codable, Sendable, Identifiable {
    case rounded = "ROUNDED", plain = "PLAIN", serif = "SERIF", naskh = "NASKH", geeza = "GEEZA", damascus = "DAMASCUS", nile = "NILE"
    public var id: String { rawValue }
}
public enum LockWeight: String, CaseIterable, Codable, Sendable, Identifiable { case light = "LIGHT", regular = "REGULAR", bold = "BOLD"; public var id: String { rawValue } }
public enum LockAlign: String, CaseIterable, Codable, Sendable, Identifiable { case leading = "LEADING", center = "CENTER"; public var id: String { rawValue } }

/// One design for the three shapes iOS gives on the Lock Screen: wide, round, and the line over the clock.
public struct LockDesign: Codable, Equatable, Sendable, Identifiable, Hashable {
    public var id = UUID().uuidString
    public var name = ""
    public var rect: LockRect = .hero
    /// Four at most, in reading order; those the layout does not use are kept.
    public var slots: [LockSlot] = [.prayer, .countdown, .adhan, .iqama]
    public var round: LockRound = .ring
    /// In the middle, and the small word over it.
    public var roundSlots: [LockSlot] = [.adhan, .prayer]
    public var inline: [LockSlot] = [.prayer, .adhan]
    public var font: LockFont = .rounded
    public var weight: LockWeight = .regular
    public var align: LockAlign = .leading
    /// 0.8 to 1.3 of the ordinary size.
    public var scale = 1.0
    /// Najwa's mark, the line of time passed, and iOS's soft ground behind the wide place.
    public var mark = true
    public var bar = true
    public var ground = false
    /// The person's own words, for `.text`.
    public var text = ""
    /// The times of the day at which it gives its place to what is needed then (see LockDay).
    public var moments: Set<LockMoment> = []
    public init() {}
    public init(id: String, name: String = "", rect: LockRect, slots: [LockSlot], round: LockRound, roundSlots: [LockSlot], inline: [LockSlot], font: LockFont = .rounded, weight: LockWeight = .regular, align: LockAlign = .leading, mark: Bool = true, bar: Bool = true, ground: Bool = false, moments: Set<LockMoment> = []) {
        self.moments = moments
        self.id = id; self.name = name; self.rect = rect; self.slots = slots; self.round = round; self.roundSlots = roundSlots; self.inline = inline
        self.font = font; self.weight = weight; self.align = align; self.mark = mark; self.bar = bar; self.ground = ground
    }
    public func slot(_ i: Int) -> LockSlot { slots.indices.contains(i) ? slots[i] : .none }
    public func roundSlot(_ i: Int) -> LockSlot { roundSlots.indices.contains(i) ? roundSlots[i] : .none }

    public func sanitized() -> LockDesign {
        var d = self
        func short(_ s: String, _ n: Int) -> String { String(String.UnicodeScalarView(s.unicodeScalars.prefix(n))) }
        d.id = d.id.isEmpty ? UUID().uuidString : short(d.id, 60); d.name = short(d.name, 40); d.text = short(d.text, 200)
        d.scale = d.scale.isFinite ? min(max(d.scale, 0.8), 1.3) : 1
        d.slots = Array((d.slots + Array(repeating: .none, count: 4)).prefix(4))
        d.roundSlots = Array((d.roundSlots + Array(repeating: .none, count: 2)).prefix(2))
        d.inline = Array((d.inline + Array(repeating: .none, count: 2)).prefix(2))
        return d
    }
    /// Read part by part: a design from a newer Najwa keeps all that this one knows, and one from before takes the new parts at their defaults.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ k: CodingKeys, _ usual: T) -> T { (try? c.decodeIfPresent(T.self, forKey: k)) ?? usual }
        func list(_ k: CodingKeys, _ usual: [LockSlot]) -> [LockSlot] { (try? c.decodeIfPresent([String].self, forKey: k))?.map { LockSlot(rawValue: $0) ?? .none } ?? usual }
        id = read(.id, id); name = read(.name, name); rect = read(.rect, rect); slots = list(.slots, slots); round = read(.round, round); roundSlots = list(.roundSlots, roundSlots); inline = list(.inline, inline)
        font = read(.font, font); weight = read(.weight, weight); align = read(.align, align); scale = read(.scale, scale); mark = read(.mark, mark); bar = read(.bar, bar); ground = read(.ground, ground); text = read(.text, text)
        moments = Set(read(.moments, [String]()).compactMap(LockMoment.init(rawValue:)))
    }
    /// Najwa's own designs, to use as they are or to start from. Their names are `lock_ready_<id>`.
    public static let ready: [LockDesign] = [
        LockDesign(id: "next", rect: .hero, slots: [.prayer, .countdown, .adhan, .iqama], round: .ring, roundSlots: [.adhan, .prayer], inline: [.prayer, .adhan]),
        LockDesign(id: "times", rect: .times, slots: [.hijri, .none, .none, .none], round: .dial, roundSlots: [.countdown, .prayer], inline: [.prayer, .countdown], bar: false),
        LockDesign(id: "arc", rect: .arc, slots: [.prayer, .countdown, .none, .none], round: .dial, roundSlots: [.adhan, .prayer], inline: [.hijri, .none]),
        LockDesign(id: "day", rect: .columns, slots: [.prayed, .hasanat, .pages, .none], round: .stack, roundSlots: [.prayed, .none], inline: [.prayed, .hasanat], weight: .bold, bar: false, ground: true),
        LockDesign(id: "date", rect: .lines, slots: [.hijri, .weekday, .city, .none], round: .stack, roundSlots: [.hijri, .none], inline: [.weekday, .hijri], font: .serif, bar: false),
        LockDesign(id: "calm", rect: .words, slots: [.dhikr, .none, .none, .none], round: .mark, roundSlots: [.none, .none], inline: [.dhikr, .none], font: .naskh, align: .center, mark: false, bar: false),
        LockDesign(id: "silence", rect: .hero, slots: [.prayer, .countdown, .silence, .none], round: .ring, roundSlots: [.silence, .none], inline: [.prayer, .silence], moments: [.prayer]),
        LockDesign(id: "flow", rect: .times, slots: [.hijri, .none, .none, .none], round: .orbit, roundSlots: [.adhan, .prayer], inline: [.prayer, .adhan], bar: false, moments: Set(LockMoment.allCases)),
        LockDesign(id: "focus", rect: .solo, slots: [.countdown, .prayer, .none, .none], round: .orbit, roundSlots: [.adhan, .prayer], inline: [.prayer, .adhan], weight: .bold),
        LockDesign(id: "hijri", rect: .date, slots: [.weekday, .none, .none, .none], round: .moon, roundSlots: [.hijri, .none], inline: [.hijri, .weekday], font: .naskh),
        LockDesign(id: "night", rect: .night, slots: [.lastThird, .none, .none, .none], round: .night, roundSlots: [.lastThird, .none], inline: [.lastThird, .none]),
        LockDesign(id: "week", rect: .week, slots: [.prayed, .none, .none, .none], round: .stack, roundSlots: [.streak, .none], inline: [.prayed, .streak], weight: .bold, bar: false),
        LockDesign(id: "clear", rect: .words, slots: [.countdown, .none, .none, .none], round: .solid, roundSlots: [.adhan, .prayer], inline: [.prayer, .countdown], weight: .bold, align: .center, ground: true),
    ]
}

// MARK: Changing adhkar

/// Where the changing adhkar are taken from.
public enum DhikrSource: String, CaseIterable, Codable, Sendable, Identifiable {
    case quran = "QURAN", sunnah = "SUNNAH", short = "SHORT", own = "OWN", loved = "LOVED"
    public var id: String { rawValue }
}
/// When the same adhkar come round again.
public enum DhikrCycle: String, CaseIterable, Codable, Sendable, Identifiable {
    /// The same ones every day; each day of the week or the month has its own; so many days as the person says; or on through the whole list.
    case day = "DAY", week = "WEEK", month = "MONTH", custom = "CUSTOM", through = "THROUGH"
    public var id: String { rawValue }
}
/// `count` says a short dhikr and counts it; one that is not counted gives way to another.
public enum DhikrTap: String, CaseIterable, Codable, Sendable, Identifiable { case next = "NEXT", count = "COUNT", open = "OPEN"; public var id: String { rawValue } }
/// What lies behind it on the Home Screen.
public enum DhikrPaper: String, CaseIterable, Codable, Sendable, Identifiable { case glass = "GLASS", deep = "DEEP", paper = "PAPER", dawn = "DAWN"; public var id: String { rawValue } }

public struct DhikrPlan: Codable, Equatable, Sendable {
    public var sources: Set<DhikrSource> = [.quran, .sunnah, .short]
    /// The person's own words, never given a source by Najwa.
    public var own: [String] = []
    /// Adhkar the person loved, by their text, the latest first.
    public var loved: [String] = []
    /// Adhkar left out one by one, by their text.
    public var hidden: Set<String> = []
    /// Adhkar chosen one by one from their pages, by their text: they come every day, beyond the number.
    public var picked: [String] = []
    public var perDay = 10
    public var cycle: DhikrCycle = .through
    public var customDays = 3
    /// Minutes each one stays. iOS does not tell an app that the screen was locked; one minute shows another at nearly every look.
    public var minutes = 1
    /// In the morning and evening, their own adhkar come between the day's.
    public var moment = true
    /// Those of the prayer around it (`aroundPrayer`).
    public var around: Bool?
    /// In their time only they show, and at night those said before sleep.
    public var momentAlone = false
    public var tap: DhikrTap = .next
    /// How many times a short dhikr is said when it is counted from the widget.
    public var target = 33
    /// The day the plan began, and what the order is drawn from: «mix again» changes it.
    public var start = 0
    public var seed: UInt64 = 1
    public var font: LockFont = .naskh
    public var scale = 1.0
    public var align: LockAlign = .center
    /// Nil follows Najwa's colour.
    public var accent: Accent?
    public var paper: DhikrPaper = .glass
    public var showSource = true
    public var showMark = true
    public init() {}

    public static let minuteChoices = [1, 2, 5, 10, 15, 30, 60, 180]
    public static let targetChoices = [3, 10, 33, 100]
    public static let maxOwn = 60, maxLoved = 200

    public func sanitized() -> DhikrPlan {
        var p = self
        func short(_ s: String, _ n: Int) -> String { String(String.UnicodeScalarView(s.unicodeScalars.prefix(n))) }
        p.perDay = min(max(p.perDay, 1), 60); p.customDays = min(max(p.customDays, 2), 365)
        let m = min(max(p.minutes, 0), 1_440); p.minutes = Self.minuteChoices.min { abs($0 - m) < abs($1 - m) } ?? 1
        p.scale = p.scale.isFinite ? min(max(p.scale, 0.8), 1.4) : 1
        p.start = min(max(p.start, 0), 60_000)
        var seen = Set<String>()
        p.own = Array(p.own.map { short($0.trimmingCharacters(in: .whitespacesAndNewlines), 300) }.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(Self.maxOwn))
        p.hidden = Set(p.hidden.sorted().prefix(300)); p.picked = Self.clean(p.picked)
        seen = []
        p.loved = Array(p.loved.map { short($0, 2_000) }.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(Self.maxLoved))
        p.target = min(max(p.target, 1), 1_000)
        return p
    }
    /// Days before the same ones come round; nil when the list is walked to its end.
    public var length: Int? { switch cycle { case .day: 1; case .week: 7; case .month: 30; case .custom: customDays; case .through: nil } }
}

/// Which dhikr shows when. Nothing is kept: the same plan and moment always give the same dhikr, in the app and in the widget.
public enum DhikrDeck {
    public static func pool(_ plan: DhikrPlan) -> [Dhikr] {
        let all = listed(plan), picks = plan.picks, out = picks.isEmpty ? all : all + picks.filter { p in !all.contains { $0.isSame(p.text) } }
        return out.isEmpty ? Adhkar.shortDhikr : out
    }
    /// Those the chosen sources bring, without the ones left out.
    static func listed(_ plan: DhikrPlan) -> [Dhikr] {
        var out: [Dhikr] = []
        if plan.sources.contains(.quran) { out += Adhkar.quranDuas }
        if plan.sources.contains(.sunnah) { out += Adhkar.sunnahDuas }
        if plan.sources.contains(.short) { out += Adhkar.shortDhikr }
        if plan.sources.contains(.own) { out += plan.own.map { Dhikr($0, 1, "") } }
        if plan.sources.contains(.loved) { out += plan.lovedAdhkar }
        var seen = Set<String>()
        return out.filter { !plan.hidden.contains($0.text) && seen.insert($0.text).inserted }
    }
    /// The day's own adhkar, in the day's order.
    public static func today(_ plan: DhikrPlan, day: CivilDate) -> [Dhikr] {
        let picks = plan.picks, listed = picks.isEmpty ? listed(plan) : listed(plan).filter { d in !picks.contains { $0.isSame(d.text) } }
        // Nothing but what was chosen by hand: that is the day's.
        if listed.isEmpty, !picks.isEmpty { return picks }
        let all = listed.isEmpty ? Adhkar.shortDhikr : listed, n = min(plan.perDay, all.count), since = max(day.epochDay - plan.start, 0)
        let turn = plan.length.map { since % $0 } ?? since
        // The list is mixed once for each time it is gone through, so that nothing returns before all have been seen.
        var picked: [Dhikr] = [], at = turn * n
        while picked.count < n {
            let lap = at / all.count
            var rng = SeededRandom(plan.seed &+ UInt64(lap) &* 0x9E37_79B9)
            let mixed = all.shuffled(using: &rng)
            let from = at % all.count, take = min(n - picked.count, all.count - from)
            for d in mixed[from..<(from + take)] where !picked.contains(d) { picked.append(d) }
            at += take
            // A lap that begins inside a day may repeat one of the day's: the next ones fill the place.
            if at > (turn + 3) * all.count + n { break }
        }
        return picked + picks
    }
    /// The dhikr that shows at this moment. `skip` is how many times «next» was pressed today.
    /// `fits` says what a shape can hold whole: in place of one that it cannot, another of the plan stands (see `DhikrWalk`).
    public static func at(_ date: Date, plan: DhikrPlan, zone: TimeZone, skip: Int = 0, moment: DhikrMoment? = nil, fits: ((Dhikr) -> Bool)? = nil) -> Dhikr {
        if let moment, let d = DhikrPrayer.at(date, moment, plan, skip: skip, fits: fits) { return d }
        return DhikrWalk(plan, day: CivilDate(date, in: zone), moment: moment?.hour, fits: fits).at(step(date, plan, zone) + skip)
    }
    /// The morning's adhkar from Fajr to sunrise and a little past it, the evening's from Asr to Maghrib and a little past it,
    /// and those before sleep from an hour after Isha to Fajr. Those of a prayer, in their time, come before them all.
    public static func moment(_ date: Date, _ prefs: Preferences, excused: Bool = false) -> DhikrMoment? {
        if let m = DhikrPrayer.moment(date, prefs, excused: excused) { return m }
        let day = PrayerCalculator().calculate(CivilDate(date, in: prefs.city.timeZone), prefs)
        func inside(_ a: Prayer, _ b: Prayer, _ extra: Double) -> Bool { if let x = day.time(a), let y = day.time(b) { return date >= x && date < y.addingTimeInterval(extra) } else { return false } }
        if inside(.fajr, .sunrise, 3600) { return .morning }
        if inside(.asr, .maghrib, 3600) { return .evening }
        if let fajr = day.time(.fajr), date < fajr { return .sleep }
        if let isha = day.time(.isha), date >= isha.addingTimeInterval(3600) { return .sleep }
        return nil
    }
}

/// The same numbers for the same seed, on every phone.
public struct SeededRandom: RandomNumberGenerator {
    private var state: UInt64
    public init(_ seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }
    public mutating func next() -> UInt64 {
        state = state &+ 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
