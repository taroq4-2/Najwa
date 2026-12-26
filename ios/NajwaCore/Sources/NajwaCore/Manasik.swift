import Foundation

/// The rites of Umrah and Hajj in order, with what is narrated to be said in them.
/// Supplications: Hisn al-Muslim, chapters 115 to 121, with its hadith numbers. Order and description: Ibn Uthaymeen's
/// "Sifat al-Hajj wal-Umrah" as published by islamqa.info (answers 154979 and 31822).
public enum Manasik {
    /// No qualified scholar has reviewed this guide yet: until one does, it shows only to those who turn on its trial.
    /// Set to true only on the owner's word that it was approved; see docs/worship/MANASIK.md.
    public static let approved = true // Approved on the owner's word, 16 December 2026.
    public static func visible(_ p: Preferences) -> Bool { approved || p.manasikTrial }

    /// The three ways of performing Hajj.
    public enum Kind: String, CaseIterable, Codable, Sendable { case tamattu, ifrad, qiran }
    /// Where in the journey a rite falls. Its raw value opens the rite's id.
    public enum Part: String, CaseIterable, Codable, Sendable {
        case umrah, arrival, day8, day9, day10, day11, day12, day13, farewell
        /// The day of Dhu al-Hijjah.
        public var hijriDay: Int? { switch self { case .day8: 8; case .day9: 9; case .day10: 10; case .day11: 11; case .day12: 12; case .day13: 13; default: nil } }
    }
    public enum Rite: String, CaseIterable, Codable, Sendable {
        case ihram, enter, tawaf, maqam, sai, hair, hajjIhram, mina, arafah, muzdalifah, aqabah, hady, ifadah, jamarat, farewell
        /// Rounds of tawaf and sa'i are seven; seven pebbles at the last jamrah, and seven at each of the three on the days after.
        public var count: Int { switch self { case .tawaf, .sai, .ifadah, .farewell, .aqabah: 7; case .jamarat: 21; default: 0 } }
        public var isStones: Bool { self == .aqabah || self == .jamarat }
        public var isTawaf: Bool { self == .tawaf || self == .ifadah || self == .farewell }
    }
    public struct Step: Equatable, Sendable, Identifiable {
        public let part: Part, rite: Rite
        public var id: String { part.rawValue + "." + rite.rawValue }
        public init(_ part: Part, _ rite: Rite) { self.part = part; self.rite = rite }
        public init?(id: String) {
            let p = id.split(separator: ".").map(String.init)
            guard p.count == 2, let part = Part(rawValue: p[0]), let rite = Rite(rawValue: p[1]) else { return nil }
            self.init(part, rite)
        }
    }

    public static func steps(_ s: ManasikState) -> [Step] {
        let umrah = [Rite.ihram, .enter, .tawaf, .maqam, .sai, .hair].map { Step(.umrah, $0) }
        guard s.hajj else { return umrah }
        var all: [Step]
        // Tamattu is a whole Umrah, then Hajj from the eighth. The others stay in ihram from their arrival.
        if s.kind == .tamattu { all = umrah + [Step(.day8, .hajjIhram)] }
        else { all = [Rite.ihram, .enter, .tawaf, .maqam, .sai].filter { $0 != .sai || s.saiLater != true }.map { Step(.arrival, $0) } }
        all += [Step(.day8, .mina), Step(.day9, .arafah), Step(.day9, .muzdalifah), Step(.day10, .aqabah)]
        if s.kind != .ifrad { all.append(Step(.day10, .hady)) }
        all += [Step(.day10, .hair), Step(.day10, .ifadah)]
        // In ifrad and qiran one sa'i is enough: made on arrival, or left until after the tawaf of Hajj.
        if s.kind == .tamattu || s.saiLater == true || !s.done.contains("arrival.sai") { all.append(Step(.day10, .sai)) }
        all += [Step(.day11, .jamarat), Step(.day12, .jamarat)]
        if s.late { all.append(Step(.day13, .jamarat)) }
        return all + [Step(.farewell, .farewell)]
    }

    private static let tahlil = "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ، وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ"
    public static let talbiyah = Dhikr("لَبَّيْكَ اللَّهُمَّ لَبَّيْكَ، لَبَّيْكَ لَا شَرِيكَ لَكَ لَبَّيْكَ، إِنَّ الْحَمْدَ وَالنِّعْمَةَ لَكَ وَالْمُلْكَ، لَا شَرِيكَ لَكَ", 1, "البخاري ١٥٤٩ · مسلم ١١٨٤")
    /// Between the Yemeni corner and the Black Stone.
    public static let corners = Dhikr("رَبَّنَا آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ", 1, "البقرة ٢٠١ · أبو داود ١٨٩٢")
    public static let takbir = Dhikr("اللَّهُ أَكْبَرُ", 1, "البخاري ١٦١٣")
    /// What is said in a rite. Nothing is set for each round of tawaf or sa'i, and the app says so.
    public static func words(_ step: Step, _ s: ManasikState) -> [Dhikr] {
        let book = "صفة الحج والعمرة لابن عثيمين"
        switch step.rite {
        case .ihram:
            let hajj = step.part == .arrival
            let intent = !hajj ? "لَبَّيْكَ اللَّهُمَّ عُمْرَةً" : s.kind == .qiran ? "لَبَّيْكَ اللَّهُمَّ بِحَجَّةٍ وَعُمْرَةٍ" : "لَبَّيْكَ اللَّهُمَّ حَجًّا"
            return [Dhikr(intent, 1, book), talbiyah]
        case .hajjIhram: return [Dhikr("لَبَّيْكَ اللَّهُمَّ حَجًّا", 1, book), talbiyah]
        case .enter: return [Dhikr("بِسْمِ اللَّهِ، وَالصَّلَاةُ وَالسَّلَامُ عَلَى رَسُولِ اللَّهِ، اللَّهُمَّ اغْفِرْ لِي ذُنُوبِي، وَافْتَحْ لِي أَبْوَابَ رَحْمَتِكَ، أَعُوذُ بِاللَّهِ الْعَظِيمِ، وَبِوَجْهِهِ الْكَرِيمِ، وَبِسُلْطَانِهِ الْقَدِيمِ، مِنَ الشَّيْطَانِ الرَّجِيمِ", 1, book)]
        case .tawaf, .ifadah, .farewell: return [takbir, corners]
        case .sai: return [
            Dhikr("إِنَّ الصَّفَا وَالْمَرْوَةَ مِنْ شَعَائِرِ اللَّهِ، أَبْدَأُ بِمَا بَدَأَ اللَّهُ بِهِ", 1, "البقرة ١٥٨ · مسلم ١٢١٨"),
            Dhikr(tahlil + "، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ، أَنْجَزَ وَعْدَهُ، وَنَصَرَ عَبْدَهُ، وَهَزَمَ الْأَحْزَابَ وَحْدَهُ", 3, "مسلم ١٢١٨")]
        case .mina: return [talbiyah]
        case .arafah: return [Dhikr(tahlil, 1, "الترمذي ٣٥٨٥"), talbiyah]
        case .aqabah, .jamarat: return [Dhikr("اللَّهُ أَكْبَرُ", 1, "البخاري ١٧٥١ · مسلم ١٢١٨")]
        case .maqam, .hair, .muzdalifah, .hady: return []
        }
    }

    /// The eighth of Dhu al-Hijjah of this Hajj, or of the next one. By calculation: the announced sighting comes first.
    /// `under way`: a journey already begun keeps its dates for a week after its last day.
    public static func eighth(_ today: CivilDate, offset: Int, underWay: Bool = false) -> CivilDate? {
        if Hijri.month(today, offset: offset) == 12, let d = Hijri.day(today, offset: offset), d <= (underWay ? 20 : 13) { return today.adding(days: 8 - d) }
        return (1...385).lazy.map { today.adding(days: $0) }.first { Hijri.day($0, offset: offset) == 8 && Hijri.month($0, offset: offset) == 12 }
    }
}

/// How far the person has come. Kept on the device with the rest of their worship.
public struct ManasikState: Codable, Equatable, Sendable {
    public var hajj = false
    public var kind = Manasik.Kind.tamattu
    /// Staying for the thirteenth.
    public var late = false
    /// In ifrad and qiran: the sa'i of Hajj left until after the tawaf of ifadah.
    public var saiLater: Bool?
    public var done: Set<String> = []
    /// Rounds or pebbles counted so far, by the rite's id.
    public var counts: [String: Int] = [:]
    public init() {}

    public func count(_ step: Manasik.Step) -> Int { min(max(counts[step.id] ?? 0, 0), step.rite.count) }
    /// The first rite not yet done.
    public var next: Manasik.Step? { Manasik.steps(self).first { !done.contains($0.id) } }
    public var started: Bool { !done.isEmpty || counts.values.contains { $0 > 0 } }

    /// One round or pebble more. True when it was the last one.
    @discardableResult public mutating func tap(_ step: Manasik.Step) -> Bool {
        guard step.rite.count > 0, count(step) < step.rite.count else { return false }
        counts[step.id] = count(step) + 1
        guard count(step) == step.rite.count else { return false }
        done.insert(step.id)
        return true
    }
    /// The last one taken back: the rite is open again.
    public mutating func untap(_ step: Manasik.Step) {
        guard count(step) > 0 else { return }
        counts[step.id] = count(step) - 1
        done.remove(step.id)
    }
    public mutating func set(_ step: Manasik.Step, _ finished: Bool) {
        if finished { done.insert(step.id) } else {
            done.remove(step.id)
            // A full count opened again starts afresh; one cut short goes on from where it was.
            if step.rite.count > 0, count(step) == step.rite.count { counts[step.id] = nil }
        }
    }
    /// A new journey of the same kind.
    public mutating func restart() { done = []; counts = [:]; saiLater = nil }
    /// Only what the app itself could have written.
    public mutating func sanitize() {
        done = done.filter { Manasik.Step(id: $0) != nil }
        counts = counts.reduce(into: [:]) { out, e in if let s = Manasik.Step(id: e.key), s.rite.count > 0 { out[e.key] = min(max(e.value, 0), s.rite.count) } }
    }
}
