import Foundation

// The challenge and the mushaf as one: what can be asked about a surah, or about the pages a person memorises.
// Every question is one Najwa already holds with its source, or is made from the mushaf's own text; none is offered where too few exist.

extension QuizQuestion {
    /// Its verse is what it asks about, not only the opening of a surah whose place or length is asked for.
    public var restsOnVerse: Bool { verse != nil && (!id.hasPrefix("m-") || id.hasPrefix("m-s") || id.hasPrefix("m-v")) }
    /// The surah of its verse.
    public var sura: Int? { verse?.split(separator: ":").first.flatMap { Int($0) } }
}

public enum MushafQuiz {
    /// Fewer than this about the verses themselves, and nothing is offered.
    public static let least = 5
    public static let most = 10

    /// The written questions about a surah; never one whose answer is its name, which the title gives away.
    static func written(_ s: Mushaf.Surah, _ bank: QuizBank) -> [QuizQuestion] {
        let name = Mushaf.searchKey(s.name)
        return bank.questions.filter { $0.sura == s.number && $0.restsOnVerse && Mushaf.searchKey($0.options[$0.answer]) != name }
    }
    private static func plain(_ text: String) -> String { text.replacingOccurrences(of: "۞", with: "").trimmingCharacters(in: .whitespaces) }
    /// Verses of a surah after which the next one can be asked for: both short enough to read among four, both said once in it.
    /// With each, the other verses near it that can stand beside the right one.
    static func joins(_ s: Mushaf.Surah, _ m: Mushaf) -> [(cue: Int, near: [Int])] {
        let texts = (s.start..<s.start + s.verses).map { plain(m.verses[$0].text) }
        let said = Dictionary(texts.map { ($0, 1) }, uniquingKeysWith: +)
        let fits = texts.map { said[$0] == 1 && 2...13 ~= $0.split(separator: " ").count }
        return texts.indices.dropLast().compactMap { i in
            guard fits[i], fits[i + 1] else { return nil }
            let near = (max(0, i - 8)..<min(texts.count, i + 10)).filter { $0 != i && $0 != i + 1 && fits[$0] }
            return near.count >= 3 ? (s.start + i, near.map { s.start + $0 }) : nil
        }
    }
    private static func memorised(_ pages: Set<Int>, _ m: Mushaf) -> [(cue: Int, near: [Int])] {
        var held = Set<Int>()
        for p in pages where (1...Mushaf.pages).contains(p) { let first = m.firstIndex(p); held.formUnion(first..<first + m.page(p).count) }
        return Set(held.map { m.verses[$0].sura }).sorted().flatMap { joins(m.surahs[$0 - 1], m).filter { held.contains($0.cue) && held.contains($0.cue + 1) } }
    }

    /// The surahs with enough to ask about.
    public static func surahs(_ bank: QuizBank, _ m: Mushaf) -> Set<Int> {
        Set(m.surahs.filter { s in let n = written(s, bank).count; return n >= least || n + joins(s, m).count >= least }.map(\.number))
    }
    /// The surahs these pages hold verses of.
    public static func surahs(on pages: Set<Int>, _ m: Mushaf) -> Set<Int> { Set(pages.filter { (1...Mushaf.pages).contains($0) }.flatMap { m.page($0).map(\.sura) }) }
    /// Whether the pages being memorised hold enough verses to go on from.
    public static func enough(_ pages: Set<Int>, _ m: Mushaf) -> Bool { !pages.isEmpty && memorised(pages, m).count >= least }

    /// Up to ten questions about one surah: the written ones first, a fact or two about its place, and which verse comes next.
    /// The unseen come before the seen. Empty when there is too little to ask.
    public static func ask<G: RandomNumberGenerator>(surah n: Int, _ bank: QuizBank, _ m: Mushaf, seen: [String], count: Int = most, using rng: inout G) -> [QuizQuestion] {
        guard m.surahs.indices.contains(n - 1) else { return [] }
        let s = m.surahs[n - 1], age = ages(seen)
        let text = ranked(written(s, bank).shuffled(using: &rng), age) { $0.id }, next = ranked(joins(s, m).shuffled(using: &rng), age) { id($0.cue, m) }
        guard text.count + next.count >= least else { return [] }
        let all = QuizMaker.Verses(m)
        let facts = [QuizMaker.Kind.place, .juzOf, .verseCount, .nextSurah].shuffled(using: &rng).compactMap { kind -> QuizQuestion? in
            let level: QuizLevel = switch kind { case .nextSurah: .easy; case .place: .medium; case .juzOf: .advanced; default: .expert }
            return QuizMaker.one(kind, level, m, all, &rng, surah: n).flatMap { $0.isValid ? $0 : nil }
        }.prefix(2)
        // What the verses mean comes before how they follow one another, and neither pushes the other out.
        let first = max(count * 6 / 10, count - facts.count - next.count)
        var out = Array(text.prefix(first)) + facts
        out += next.prefix(max(count - out.count, 0)).map { join($0, m, &rng) }
        return finish(out, count, &rng)
    }
    /// Up to ten questions on the pages being memorised: which verse comes next.
    public static func ask<G: RandomNumberGenerator>(pages: Set<Int>, _ m: Mushaf, seen: [String], count: Int = most, using rng: inout G) -> [QuizQuestion] {
        let next = ranked(memorised(pages, m).shuffled(using: &rng), ages(seen)) { id($0.cue, m) }
        guard next.count >= least else { return [] }
        return finish(next.prefix(count).map { join($0, m, &rng) }, count, &rng)
    }

    private static func finish<G: RandomNumberGenerator>(_ list: [QuizQuestion], _ count: Int, _ rng: inout G) -> [QuizQuestion] {
        var ids = Set<String>()
        return list.filter { $0.isValid && ids.insert($0.id).inserted }.prefix(count).shuffled(using: &rng).map { $0.mixed(using: &rng) }
    }
    private static func id(_ cue: Int, _ m: Mushaf) -> String { "m-v\(m.verses[cue].sura):\(m.verses[cue].aya)" }
    private static func join<G: RandomNumberGenerator>(_ j: (cue: Int, near: [Int]), _ m: Mushaf, _ rng: inout G) -> QuizQuestion {
        QuizMaker.next(m.verses[j.cue], m.verses[j.cue + 1], beside: j.near.shuffled(using: &rng).prefix(3).map { m.verses[$0].text }, in: m.surahs[m.verses[j.cue].sura - 1], .advanced)
    }
    private static func ages(_ seen: [String]) -> [String: Int] { Dictionary(seen.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: max) }
    /// What was never asked, then what was asked longest ago.
    private static func ranked<V>(_ list: [V], _ age: [String: Int], _ id: (V) -> String) -> [V] {
        list.enumerated().map { (age[id($0.element)] ?? -1, $0.offset, $0.element) }.sorted { ($0.0, $0.1) < ($1.0, $1.1) }.map(\.2)
    }
}
