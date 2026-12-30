import Foundation

// The ways between one dhikr, the adhkar pages it is said in, the tasbeeh, and the changing adhkar.

/// A dhikr's place in an adhkar page.
public struct DhikrPlace: Hashable, Sendable {
    public let category: AdhkarCategory, index: Int
    public init(_ category: AdhkarCategory, _ index: Int) { self.category = category; self.index = index }
}
/// The one counter a dhikr is counted on, so that what is said once is recorded once.
public enum DhikrCounter: Hashable, Sendable { case page(DhikrPlace), tasbeeh(String) }
/// How a dhikr comes in the changing adhkar.
public enum DhikrShown: Hashable, Sendable {
    /// Not at all; among the others in its turn; every day, chosen by hand; in the morning or evening it belongs to.
    case no, turn, daily, moment([AdhkarCategory])
    public var on: Bool { self != .no }
}

extension Dhikr {
    /// The same words, whatever commas and spaces stand between them: the lists write one dhikr with a comma more or less.
    static func plain(_ text: String) -> String {
        text.precomposedStringWithCanonicalMapping.split { $0.isWhitespace || $0 == "،" || $0 == "," }.joined(separator: " ")
    }
    /// A short name for links, the same on every run. The words themselves, perhaps the person's own, never stand in an address.
    public static func key(_ text: String) -> String { Adhkar.keys[text] ?? hash(text) }
    static func hash(_ text: String) -> String {
        String(plain(text).utf8.reduce(0xCBF2_9CE4_8422_2325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100_0000_01B3 }, radix: 36)
    }
    public var key: String { Dhikr.key(text) }
    public func isSame(_ text: String) -> Bool { self.text == text || key == Dhikr.key(text) }
}

extension Adhkar {
    /// Worked out once: a widget asks for them hundreds of times.
    static let keys: [String: String] = Dictionary((quranDuas + sunnahDuas + shortDhikr + AdhkarCategory.allCases.flatMap(items)).map { ($0.text, Dhikr.hash($0.text)) }, uniquingKeysWith: { a, _ in a })
    private struct Known {
        /// As the duas and the short adhkar write it, else as its first page does; and as it stands in the changing adhkar.
        var dhikr: Dhikr, placed: Dhikr, listed: Bool
        var texts: Set<String> = [], places: [DhikrPlace] = []
        /// Said only in the morning or the evening: never shown at another time of day.
        var timed: Bool { !listed && !places.isEmpty && places.allSatisfy { [.morning, .evening].contains($0.category) } }
    }
    /// Every dhikr Najwa holds, once, by its key.
    private static let book: [String: Known] = {
        var out: [String: Known] = [:]
        func add(_ d: Dhikr, _ at: DhikrPlace?) {
            // What to do rather than words to say is no dhikr to repeat.
            guard d.guide == nil else { return }
            var k = out[d.key] ?? Known(dhikr: d, placed: d, listed: at == nil)
            if let at {
                // Away from its page, whose name no longer stands over it, the source says when it is said.
                if !k.listed, k.timed || k.places.isEmpty { k.placed = away(d, at.category) }
                k.places.append(at)
            }
            k.texts.insert(d.text); out[d.key] = k
        }
        (quranDuas + sunnahDuas + shortDhikr).forEach { add($0, nil) }
        for c in AdhkarCategory.allCases { for (i, d) in items(c).enumerated() { add(d, DhikrPlace(c, i)) } }
        return out
    }()
    private static func away(_ d: Dhikr, _ c: AdhkarCategory) -> Dhikr {
        let when: String? = switch c { case .after: d.source.contains("صلاة") ? nil : "بعد الصلاة"; case .sleep: "عند النوم"; case .waking: "عند الاستيقاظ"; case .ruqyah: "الرقية"; default: nil }
        return when.map { Dhikr(d.text, d.count, $0 + " · " + d.source) } ?? d
    }
    /// As Najwa writes it, with its source; nil for words of the person's own.
    public static func entry(_ text: String) -> Dhikr? { entry(key: Dhikr.key(text)) }
    static func entry(key: String) -> Dhikr? { book[key]?.dhikr }
    static func placed(_ text: String) -> Dhikr? { book[Dhikr.key(text)]?.placed }
    static func isTimed(_ text: String) -> Bool { book[Dhikr.key(text)]?.timed ?? false }
    /// The pages it is said in, in the order of the pages.
    public static func places(_ text: String) -> [DhikrPlace] { book[Dhikr.key(text)]?.places ?? [] }
    /// Each way Najwa's lists write these words.
    static func spellings(_ text: String) -> Set<String> { (book[Dhikr.key(text)]?.texts ?? []).union([text]) }
    /// The words as the tasbeeh counts them: its own phrases and the short adhkar. A dua is said, not counted by the hundred.
    public static func tasbeehWords(_ text: String) -> String? {
        if let own = tasbeeh.first(where: { Dhikr.key($0) == Dhikr.key(text) }) { return own }
        // The long salawat belongs to its page; the tasbeeh has a short one that its ring and widget hold whole.
        return shortDhikr.first { $0.isSame(text) && $0.text.count < 80 }?.text
    }
}

extension DhikrPlan {
    /// Those chosen one by one from the adhkar pages, with their sources, for any time of day.
    public var picks: [Dhikr] { picked.filter { !hidden.contains($0) && !Adhkar.isTimed($0) }.compactMap(Adhkar.placed) }
    /// The adhkar of the morning or evening that come between the day's.
    func timed(_ c: AdhkarCategory) -> [Dhikr] {
        // Those before sleep only when they were asked for; a hundred of one dhikr only where it can be counted.
        let whole = moment && (c != .sleep || momentAlone), most = tap == .count ? 100 : 32
        guard whole || !picked.isEmpty else { return [] }
        return Adhkar.items(c).filter { d in
            d.guide == nil && !hidden.contains(d.text) && (whole && d.text.count < 260 && d.count <= most || picked.contains { d.isSame($0) } && Adhkar.isTimed(d.text))
        }
    }
    /// How these words come now, by the very lists the widget reads.
    public func shows(_ text: String) -> DhikrShown {
        if picks.contains(where: { $0.isSame(text) }) { return .daily }
        if DhikrDeck.listed(self).contains(where: { $0.isSame(text) }) { return .turn }
        let when = [AdhkarCategory.morning, .evening].filter { c in timed(c).contains { $0.isSame(text) } }
        return when.isEmpty ? .no : .moment(when)
    }
    /// Lets these words come: shown again when they were left out, and chosen by hand when no list brings them.
    public mutating func putIn(_ text: String) {
        hidden.subtract(Adhkar.spellings(text))
        if !shows(text).on, let d = Adhkar.entry(text) { picked = Self.clean(picked + [d.text]) }
    }
    public mutating func takeOut(_ text: String) {
        picked.removeAll { Dhikr.key($0) == Dhikr.key(text) }
        // One the lists bring is left out of them, in each way they write it.
        if shows(text).on { hidden.formUnion(Adhkar.spellings(text)) }
    }
    /// Only words Najwa holds, once each.
    static func clean(_ list: [String]) -> [String] { var seen = Set<String>(); return list.filter { Adhkar.entry($0) != nil && seen.insert(Dhikr.key($0)).inserted } }
    /// The words behind a link: the person's own, or Najwa's as the page of this hour writes them.
    public func linked(_ key: String, now: [AdhkarCategory] = []) -> Dhikr? {
        for c in now { if let d = Adhkar.items(c).first(where: { $0.key == key && $0.guide == nil }) { return d } }
        return Adhkar.entry(key: key) ?? own.first { Dhikr.key($0) == key }.map { Dhikr($0, 1, "") }
    }
}

extension WorshipState {
    /// What is left of a dhikr when its page is opened now: those after a prayer begin afresh with each prayer, and some whenever they are opened again.
    public func left(_ p: DhikrPlace, _ day: CivilDate, current: Prayer?) -> Int {
        let all = Adhkar.items(p.category), left = remaining(p.category, day)
        guard all.indices.contains(p.index), left.indices.contains(p.index) else { return 0 }
        return beginsAgain(p.category, day, current: current) ? all[p.index].count : left[p.index]
    }
    /// Whether a page opened now begins afresh.
    func beginsAgain(_ c: AdhkarCategory, _ day: CivilDate, current: Prayer?) -> Bool {
        let done = remaining(c, day).allSatisfy { $0 == 0 }, other = current.map { isForAnother(c, $0, day) } ?? false
        return switch c {
        case .after: current.map { (done || other) && !afterDone.contains("\(day):\($0.rawValue)") } ?? false
        case .mosque, .adhan: done || other
        case .ruqyah: done
        default: false
        }
    }
    /// Where these words are counted now: in the page of this hour while something is left of them there, else on the tasbeeh,
    /// else in the page they belong to. Never in two places.
    public func counter(_ text: String, now: [AdhkarCategory], _ day: CivilDate, current: Prayer? = nil) -> DhikrCounter? {
        let all = Adhkar.places(text)
        for c in now { if let p = all.first(where: { $0.category == c }), left(p, day, current: current) > 0 { return .page(p) } }
        if let w = Adhkar.tasbeehWords(text) { return .tasbeeh(w) }
        return (all.first { now.contains($0.category) } ?? all.first).map { .page($0) }
    }
}

extension TasbeehState {
    /// The words being counted.
    public var currentWords: String { if !sequence, let words { return words }; return Adhkar.tasbeeh.indices.contains(currentPhrase) ? Adhkar.tasbeeh[currentPhrase] : "" }
    /// Whether the tasbeeh is on these words already: its count then goes on.
    public func counts(_ text: String) -> Bool { !sequence && Dhikr.key(currentWords) == Dhikr.key(text) }
    /// Begins these words from nothing, unless it is on them already.
    public mutating func choose(_ text: String) {
        guard !counts(text), let w = Adhkar.tasbeehWords(text) else { return }
        if let i = Adhkar.tasbeeh.firstIndex(of: w) { phrase = i; words = nil } else { words = w }
        sequence = false; step = 0; count = 0; last = nil
    }
    /// What a finished round is recorded as, the same as when these words are said in their page.
    var action: String? {
        if let words { return Dhikr.key(words) == Dhikr.key(WorshipRecorder.tahlil) ? Act.tahlil : nil }
        return phrase == 0 ? Act.tasbih : phrase == 5 ? Act.tasbihBihamdihi : phrase == 6 ? Act.salawat : nil
    }
}
