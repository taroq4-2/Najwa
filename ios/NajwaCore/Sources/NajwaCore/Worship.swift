import Foundation

// Worship companion: what the person recorded, which evidence applies to it, and the day's summary.
// Port of core/.../Worship.kt and WorshipCatalog.kt. Rules and numbers must stay identical (docs/worship/EVIDENCE.md).

public enum VirtueKind: String, Sendable { case hasanat, expiation, protection, virtue }
public struct Outcome: Equatable, Sendable {
    public let kind: VirtueKind, quantity: Int?
    public init(_ kind: VirtueKind, _ quantity: Int? = nil) { self.kind = kind; self.quantity = quantity }
}
/// When the recorded action must happen for the rule to apply, and how often it may count in one day.
public enum TimeWindow: String, Codable, Sendable {
    case anyTime = "ANY_TIME", day = "DAY", morning = "MORNING", evening = "EVENING", afterPrayer = "AFTER_PRAYER", beforeSleep = "BEFORE_SLEEP"
    var perDay: Int { switch self { case .anyTime: .max; case .afterPrayer: 5; default: 1 } }
}
public struct Evidence: Equatable, Sendable {
    public let collection: String, reference: String
    public init(_ collection: String, _ reference: String) { self.collection = collection; self.reference = reference }
}
public struct VirtueRule: Equatable, Sendable, Identifiable {
    public let id: String, action: String, required: Int, window: TimeWindow, outcomes: [Outcome], evidence: [Evidence]
    /// false: the text says "or", so no single number is added for it.
    public let allTogether: Bool
    public let perUnit: Bool
    public init(_ id: String, _ action: String, _ required: Int, _ window: TimeWindow, _ outcomes: [Outcome], _ evidence: [Evidence],
                allTogether: Bool = true, perUnit: Bool = false) {
        self.id = id; self.action = action; self.required = required; self.window = window
        self.outcomes = outcomes; self.evidence = evidence; self.allTogether = allTogether; self.perUnit = perUnit
    }
    public var numeric: Bool { allTogether && outcomes.contains { $0.kind == .hasanat && $0.quantity != nil } }
    public func has(_ kind: VirtueKind) -> Bool { outcomes.contains { $0.kind == kind } }
}

public enum Act {
    public static let prayer = "prayer", jamaah = "prayer.jamaah", letter = "quran.letter", fatihah = "prayer.fatihah"
    public static let tasbih = "dhikr.tasbih", tasbihBihamdihi = "dhikr.tasbih_bihamdihi", tahlil = "dhikr.tahlil", salawat = "dhikr.salawat"
    public static let kursi = "dhikr.kursi", muawwidhat = "dhikr.muawwidhat", shield = "dhikr.bismillah_la_yadurr"
    public static let sayyidIstighfar = "dhikr.sayyid_istighfar", kalimat = "dhikr.kalimat_tammat"
    public static let afterHundred = "routine.after_prayer_tasbih", sleepHundred = "routine.sleep_tasbih"
}

/// The 20 rules of the Android catalog (the owner reported a qualified scholar's approval; see docs/worship/EVIDENCE.md).
public enum WorshipCatalog {
    public static let rules: [VirtueRule] = [
        VirtueRule("quran.letters", Act.letter, 1, .anyTime, [Outcome(.hasanat, 10)], [Evidence("الترمذي", "2910")], perUnit: true),
        VirtueRule("prayer.five", Act.prayer, 1, .anyTime, [Outcome(.expiation)], [Evidence("مسلم", "233")]),
        VirtueRule("prayer.jamaah", Act.jamaah, 1, .anyTime, [Outcome(.virtue, 27)], [Evidence("البخاري", "645"), Evidence("مسلم", "650")]),
        VirtueRule("dhikr.tasbih_bihamdihi.100", Act.tasbihBihamdihi, 100, .day, [Outcome(.expiation)], [Evidence("البخاري", "6405"), Evidence("مسلم", "2691")]),
        VirtueRule("dhikr.tahlil.100", Act.tahlil, 100, .day, [Outcome(.hasanat, 100), Outcome(.expiation, 100), Outcome(.protection), Outcome(.virtue)],
                   [Evidence("البخاري", "3293"), Evidence("مسلم", "2691")]),
        VirtueRule("dhikr.tahlil.10", Act.tahlil, 10, .day, [Outcome(.virtue)], [Evidence("مسلم", "2693")]),
        VirtueRule("dhikr.tasbih.100", Act.tasbih, 100, .day, [Outcome(.hasanat, 1000), Outcome(.expiation, 1000)], [Evidence("مسلم", "2698")], allTogether: false),
        VirtueRule("routine.after_prayer.100", Act.afterHundred, 1, .afterPrayer, [Outcome(.expiation)], [Evidence("مسلم", "597")]),
        VirtueRule("dhikr.salawat", Act.salawat, 1, .anyTime, [Outcome(.virtue, 10)], [Evidence("مسلم", "408")]),
        VirtueRule("dhikr.kursi.sleep", Act.kursi, 1, .beforeSleep, [Outcome(.protection)], [Evidence("البخاري", "2311")]),
        VirtueRule("dhikr.muawwidhat.morning", Act.muawwidhat, 3, .morning, [Outcome(.protection)], [Evidence("أبو داود", "5082"), Evidence("الترمذي", "3575")]),
        VirtueRule("dhikr.muawwidhat.evening", Act.muawwidhat, 3, .evening, [Outcome(.protection)], [Evidence("أبو داود", "5082"), Evidence("الترمذي", "3575")]),
        VirtueRule("dhikr.bismillah.morning", Act.shield, 3, .morning, [Outcome(.protection)], [Evidence("أبو داود", "5088"), Evidence("الترمذي", "3388")]),
        VirtueRule("dhikr.bismillah.evening", Act.shield, 3, .evening, [Outcome(.protection)], [Evidence("أبو داود", "5088"), Evidence("الترمذي", "3388")]),
        VirtueRule("dhikr.kalimat.evening", Act.kalimat, 1, .evening, [Outcome(.protection)], [Evidence("مسلم", "2709")]),
        VirtueRule("dhikr.sayyid_istighfar.morning", Act.sayyidIstighfar, 1, .morning, [Outcome(.virtue)], [Evidence("البخاري", "6306")]),
        VirtueRule("dhikr.sayyid_istighfar.evening", Act.sayyidIstighfar, 1, .evening, [Outcome(.virtue)], [Evidence("البخاري", "6306")]),
        VirtueRule("prayer.fatihah", Act.fatihah, 1, .anyTime, [Outcome(.hasanat, 10)], [Evidence("الترمذي", "2910"), Evidence("البخاري", "756")], perUnit: true),
        VirtueRule("dhikr.sleep.hundred", Act.sleepHundred, 1, .beforeSleep, [Outcome(.hasanat, 1000)], [Evidence("أبو داود", "5065"), Evidence("الترمذي", "3410")]),
        VirtueRule("dhikr.tahlil.morning", Act.tahlil, 1, .morning, [Outcome(.hasanat, 10), Outcome(.expiation, 10), Outcome(.protection), Outcome(.virtue)],
                   [Evidence("أبو داود", "5077")]),
    ]
}

/// Letters written in the bundled mushaf text (method 1, docs/worship/QURAN_LETTERS.md).
public enum QuranLetters {
    public static let fatihah = 139, kursi = 185, baqarahEnd = 314, ikhlas = 47, falaq = 71, nas = 80
    public static func isLetter(_ s: Unicode.Scalar) -> Bool {
        (0x0621...0x063A).contains(s.value) || (0x0641...0x064A).contains(s.value) || s.value == 0x0671 || s.value == 0x0654
    }
    public static func count(_ text: String) -> Int { text.unicodeScalars.reduce(0) { $0 + (isLetter($1) ? 1 : 0) } }
    /// Rak'ahs of an obligatory prayer; Friday's noon prayer counts as the two of Jumu'ah.
    public static func rakahs(_ prayer: Prayer, _ date: CivilDate, jumuah: Bool = true) -> Int {
        switch prayer {
        case .fajr: 2
        case .dhuhr: jumuah && date.isoWeekday == 5 ? 2 : 4
        case .maghrib: 3
        case .asr, .isha: 4
        case .sunrise: 0
        }
    }
}

public struct WorshipRecord: Codable, Equatable, Sendable {
    public let id: String, action: String, count: Int, window: TimeWindow
    /// First page of a Quran reading range (only for `WorshipRecord.range`).
    public var from = 0
    public static let range = "quran.range"
    public init(_ id: String, _ action: String, _ count: Int, _ window: TimeWindow, from: Int = 0) {
        self.id = id; self.action = action; self.count = count; self.window = window; self.from = from
    }
}

public struct Qualified: Sendable, Identifiable {
    public let rule: VirtueRule, times: Int
    public var id: String { rule.id }
}
public struct DayVirtues: Sendable {
    /// Hoped-for hasanat: a hope based on the texts and the records, never a measure of reward.
    public let hasanat: Int
    public let qualified: [Qualified]
    /// Recorded actions linked to an expiation virtue: a count of actions, never of erased sins.
    public var expiationActions: Int { qualified.filter { $0.rule.has(.expiation) && !$0.rule.perUnit }.reduce(0) { $0 + $1.times } }
}

public enum WorshipEngine {
    public static func evaluate(_ records: [WorshipRecord], _ rules: [VirtueRule] = WorshipCatalog.rules) -> DayVirtues {
        // The same record id counts once however often it was delivered.
        var unique: [String: WorshipRecord] = [:]
        for r in records { unique[r.id] = r }
        let qualified: [Qualified] = rules.compactMap { rule in
            let matching = unique.values.filter { $0.action == rule.action && (rule.window == .anyTime || rule.window == .day || rule.window == $0.window) }
            let times = rule.perUnit ? min(matching.reduce(0) { $0 + min(max($1.count, 0), 1_000_000) }, 100_000_000) : min(matching.filter { $0.count >= rule.required }.count, rule.window.perDay)
            return times > 0 ? Qualified(rule: rule, times: times) : nil
        }
        let hasanat = qualified.filter(\.rule.numeric).reduce(0) { sum, q in
            sum + q.rule.outcomes.filter { $0.kind == .hasanat }.reduce(0) { $0 + ($1.quantity ?? 0) } * q.times
        }
        return DayVirtues(hasanat: hasanat, qualified: qualified)
    }
}

/// Translates confirmed progress into worship records.
public enum WorshipRecorder {
    static let tahlil = "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ"
    public static func window(_ category: AdhkarCategory) -> TimeWindow {
        switch category {
        case .morning: .morning
        case .evening: .evening
        case .after: .afterPrayer
        case .sleep: .beforeSleep
        default: .day
        }
    }
    static func action(_ d: Dhikr) -> String? {
        if d.text == Adhkar.kursi { return Act.kursi }
        if d.text == "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ" { return Act.tasbihBihamdihi }
        if d.text == tahlil { return Act.tahlil }
        if d.text.hasPrefix("بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ") { return Act.shield }
        if d.text.hasPrefix("أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ") { return Act.kalimat }
        if d.source.hasPrefix("سيد الاستغفار") { return Act.sayyidIstighfar }
        return nil
    }
    /// The records a category's current progress implies (completed items only).
    public static func adhkar(_ category: AdhkarCategory, _ remaining: [Int], session: Int) -> [WorshipRecord] {
        let items = Adhkar.items(category), w = window(category), key = category.rawValue
        func done(_ i: Int) -> Bool { remaining.indices.contains(i) && remaining[i] == 0 }
        var out: [WorshipRecord] = []
        for (i, d) in items.enumerated() where done(i) {
            if let a = action(d) { out.append(WorshipRecord("a:\(key):\(session):\(i)", a, d.count, w)) }
            let letters = Adhkar.quranLetters(d)
            if letters > 0 { out.append(WorshipRecord("a:\(key):\(session):\(i):q", Act.letter, letters * d.count, .anyTime)) }
        }
        let trio = items.indices.filter { Adhkar.muawwidhat.contains(items[$0].text) }
        if trio.count == 3, trio.allSatisfy(done) {
            out.append(WorshipRecord("a:\(key):\(session):trio", Act.muawwidhat, trio.map { items[$0].count }.min() ?? 0, w))
        }
        if category == .after {
            let hundred = items.indices.filter { Adhkar.isAfterPrayerHundred(items[$0]) }
            if hundred.count == 4, hundred.allSatisfy(done) { out.append(WorshipRecord("a:\(key):\(session):hundred", Act.afterHundred, 1, w)) }
        }
        if category == .sleep {
            let hundred = items.indices.filter { Adhkar.isSleepHundred(items[$0]) }
            if hundred.count == 3, hundred.allSatisfy(done) { out.append(WorshipRecord("a:\(key):\(session):hundred", Act.sleepHundred, 1, w)) }
        }
        return out
    }
    static func fatihah(_ prayer: Prayer, _ date: CivilDate, jumuah: Bool = true) -> WorshipRecord {
        WorshipRecord("f:\(prayer.rawValue)", Act.fatihah, QuranLetters.fatihah * QuranLetters.rakahs(prayer, date, jumuah: jumuah), .anyTime)
    }
    /// Prayers come straight from the prayer log, never copied.
    public static func prayers(_ log: PrayerLog, _ date: CivilDate, jumuah: Bool = true) -> [WorshipRecord] {
        Prayer.daily.flatMap { p -> [WorshipRecord] in
            guard let status = log.status(date, p), status.prayed else { return [] }
            var r = [WorshipRecord("p:\(p.rawValue)", Act.prayer, 1, .anyTime), fatihah(p, date, jumuah: jumuah)]
            if status == .jamaah { r.append(WorshipRecord("j:\(p.rawValue)", Act.jamaah, 1, .anyTime)) }
            return r
        } + rawatib(log, date)
    }
    /// The confirmed sunnah prayers count like the obligatory ones: al-Fatihah in each of their rak'at (approved rule).
    public static func rawatib(_ log: PrayerLog, _ date: CivilDate) -> [WorshipRecord] {
        log.rawatibDone(date).sorted { $0.rawValue < $1.rawValue }.map { WorshipRecord("r:\($0.rawValue)", Act.fatihah, QuranLetters.fatihah * $0.rakahs, .anyTime) }
    }
}
