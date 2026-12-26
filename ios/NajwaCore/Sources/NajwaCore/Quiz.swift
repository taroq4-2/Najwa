import Foundation

// Najwa's challenge: questions with their sources, picked at random and never the same soon again.

public enum QuizLevel: Int, CaseIterable, Codable, Sendable, Identifiable, Comparable {
    case easy = 1, medium, advanced, expert
    public var id: Int { rawValue }
    public static func < (a: QuizLevel, b: QuizLevel) -> Bool { a.rawValue < b.rawValue }
}
public enum QuizTopic: String, CaseIterable, Codable, Sendable, Identifiable {
    case quran, aqeedah, prophets, hadith, fiqh, seasons, seerah, sahaba, adab
    public var id: String { rawValue }
}
/// The subjects chosen. Whoever had every subject before there were more of them has every subject still; one that is not known is left out.
@propertyWrapper public struct QuizSubjects: Codable, Equatable, Sendable {
    private static let first: Set<QuizTopic> = [.quran, .aqeedah, .hadith, .fiqh, .seerah, .adab], mark = "of9"
    public var wrappedValue: Set<QuizTopic>
    public init(wrappedValue: Set<QuizTopic>) { self.wrappedValue = wrappedValue }
    public init(from d: Decoder) throws {
        let names = try d.singleValueContainer().decode([String].self), known = Set(names.compactMap(QuizTopic.init(rawValue:)))
        wrappedValue = !names.contains(Self.mark) && known == Self.first ? Set(QuizTopic.allCases) : known
    }
    public func encode(to e: Encoder) throws { var c = e.singleValueContainer(); try c.encode(wrappedValue.map(\.rawValue).sorted() + [Self.mark]) }
}
/// Four answers with the right one's place, and where it comes from.
public struct QuizQuestion: Codable, Equatable, Sendable, Identifiable, Hashable {
    public var id: String
    public var topic: QuizTopic
    public var level: QuizLevel
    public var text: String
    public var options: [String]
    public var answer: Int
    public var source: String
    /// A line that teaches why.
    public var note: String
    /// The verse it rests on, as "sura:aya", to open in the mushaf.
    public var verse: String?
    /// The question's own verse, or its options, are Quran: drawn in the mushaf's script.
    public var quote: String?
    public var scripture: Bool?
    /// The lesson of «بصيرة» it belongs to.
    public var lesson: String?
    /// 1 for a question a child can answer.
    public var kid: Int?
    /// The words of the hadith that settle the answer, and the page of the book it was taken from.
    public var proof: String?, link: String?
    public var forChildren: Bool { kid == 1 }
    /// Only a secure page is ever opened.
    public var page: URL? { link.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" && $0.host?.isEmpty == false ? $0 : nil } }
    public init(id: String, topic: QuizTopic, level: QuizLevel, text: String, options: [String], answer: Int, source: String, note: String = "", verse: String? = nil, quote: String? = nil, scripture: Bool? = nil) {
        self.id = id; self.topic = topic; self.level = level; self.text = text; self.options = options; self.answer = answer; self.source = source; self.note = note; self.verse = verse; self.quote = quote; self.scripture = scripture
    }
    enum CodingKeys: String, CodingKey { case id, topic = "t", level = "l", text = "q", options = "o", answer = "a", source = "s", note = "n", verse = "v", quote = "u", scripture = "z", lesson = "k", kid, proof = "x", link = "w" }
    public var isValid: Bool { options.count == 4 && Set(options).count == 4 && options.indices.contains(answer) && !text.isEmpty && !source.isEmpty }
    /// The same question with its answers in another order.
    public func mixed<G: RandomNumberGenerator>(using rng: inout G) -> QuizQuestion {
        var q = self
        let right = options[answer]
        q.options = options.shuffled(using: &rng)
        q.answer = q.options.firstIndex(of: right) ?? 0
        return q
    }
}

/// A question as it was asked, and what was chosen (nil when time ran out).
public struct QuizAnswer: Codable, Equatable, Sendable, Hashable {
    public var question: QuizQuestion, chosen: Int?
    public init(question: QuizQuestion, chosen: Int?) { self.question = question; self.chosen = chosen }
    public var right: Bool { chosen == question.answer }
}
public enum QuizGrade: String, CaseIterable, Codable, Sendable {
    case excellent, veryGood, good, pass, tryAgain
    public static func of(_ percent: Int) -> QuizGrade {
        switch percent { case 90...: .excellent; case 80..<90: .veryGood; case 70..<80: .good; case 60..<70: .pass; default: .tryAgain }
    }
}
public struct QuizResult: Codable, Equatable, Sendable, Identifiable, Hashable {
    public var id = UUID().uuidString
    public var date: Double
    public var level: QuizLevel
    public var name: String
    public var answers: [QuizAnswer]
    /// Seconds the whole test took.
    public var seconds: Int
    /// The template of its certificate, once one was chosen for it.
    public var look: String?
    /// The subjects chosen for the test, by name; nil in results older than this.
    public var chosen: [String]?
    /// What the test was about, in the order of the subjects: what was chosen, else what its questions were about.
    public var subjects: [QuizTopic] {
        let named = Set((chosen ?? []).compactMap(QuizTopic.init)), asked = Set(answers.map(\.question.topic))
        return QuizTopic.allCases.filter((named.isEmpty ? asked : named).contains)
    }
    public init(date: Date, level: QuizLevel, name: String, answers: [QuizAnswer], seconds: Int, topics: Set<QuizTopic>? = nil) { chosen = topics.map { t in QuizTopic.allCases.filter(t.contains).map(\.rawValue) }; self.date = date.timeIntervalSince1970; self.level = level; self.name = name; self.answers = answers; self.seconds = seconds }
    public var right: Int { answers.filter(\.right).count }
    public var total: Int { answers.count }
    public var percent: Int { total == 0 ? 0 : Int((Double(right) / Double(total) * 100).rounded()) }
    public var grade: QuizGrade { .of(percent) }
    public var passed: Bool { percent >= 60 }
    public var day: Date { Date(timeIntervalSince1970: date) }
    /// Short enough to read aloud, the same for the same result: printed on the certificate.
    public var serial: String { QuizSerial.of(id) }
}

/// What the challenge keeps on the phone.
public struct QuizState: Codable, Equatable, Sendable {
    public var name = ""
    public var level: QuizLevel = .easy
    public var count = 10
    /// Seconds for each question; 0 for none.
    public var seconds = 0
    @QuizSubjects public var topics: Set<QuizTopic> = Set(QuizTopic.allCases)
    /// Questions asked, the latest last.
    public var seen: [String] = []
    /// Questions missed and not yet answered right.
    public var missed: [QuizQuestion] = []
    public var results: [QuizResult] = []
    /// The template the next certificates begin with.
    public var look = QuizLook.woven.rawValue
    /// The certificates for all four levels, each as it was issued.
    public var completions: [QuizCompletion] = []
    /// The question of the day: the days answered, and whether rightly.
    public var daily: [String: Bool] = [:]
    /// Right and asked, by topic.
    public var tally: [String: [Int]] = [:]
    /// What is remembered of each question asked, by its id.
    @QuizRemembered public var memory: [String: QuizMemory] = [:]
    /// Who played together last.
    public var family = QuizFamily()
    public init() {}

    public func sanitized() -> QuizState {
        var s = self
        s.name = String(String.UnicodeScalarView(s.name.unicodeScalars.prefix(60)))
        s.count = [10, 20].contains(s.count) ? s.count : 10
        s.seconds = [0, 20, 30, 45].contains(s.seconds) ? s.seconds : 0
        if s.topics.isEmpty { s.topics = Set(QuizTopic.allCases) }
        s.seen = Array(s.seen.suffix(4_000)); s.missed = Array(s.missed.filter(\.isValid).suffix(100))
        s.results = Self.kept(s.results.filter { $0.date.isFinite && !$0.answers.isEmpty && $0.answers.count <= 40 && $0.answers.allSatisfy { a in a.question.isValid } })
        s.look = (QuizLook(rawValue: s.look) ?? .woven).rawValue
        s.completions = Array(s.completions.filter(\.isValid).suffix(12))
        s.daily = s.daily.filter { CivilDate(iso: $0.key) != nil }
        if s.daily.count > 400 { s.daily = Dictionary(uniqueKeysWithValues: s.daily.sorted { $0.key < $1.key }.suffix(400).map { ($0.key, $0.value) }) }
        s.tally = s.tally.filter { QuizTopic(rawValue: $0.key) != nil && $0.value.count == 2 && $0.value[0] >= 0 && $0.value[1] >= $0.value[0] && $0.value[1] < 1_000_000_000 }
        s.memory = s.memory.filter { !$0.key.isEmpty && 0..<QuizMemory.rests.count ~= $0.value.step && 0...100_000 ~= $0.value.due }
        if s.memory.count > 3_000 { let recent = Set(s.seen.suffix(3_000)); s.memory = s.memory.filter { recent.contains($0.key) } }
        s.family = s.family.sanitized()
        s.recall()
        return s
    }
    public mutating func record(_ r: QuizResult) {
        for a in r.answers { note(a, on: QuizMemory.today(r.day)) }
        var r = r
        r.look = r.look ?? look
        results.append(r)
        self = sanitized()
        issueCompletions(at: r.day)
    }
    public mutating func note(_ a: QuizAnswer, on day: Int = QuizMemory.today()) {
        remember(a, on: day)
        seen.removeAll { $0 == a.question.id }; seen.append(a.question.id)
        var t = tally[a.question.topic.rawValue] ?? [0, 0]
        t[1] += 1; if a.right { t[0] += 1 }
        tally[a.question.topic.rawValue] = t
        missed.removeAll { $0.id == a.question.id }
        if !a.right { missed.append(a.question) }
    }
    /// Days in a row with the question of the day answered, up to today or yesterday.
    public func streak(_ today: CivilDate) -> Int {
        var d = daily[today.description] != nil ? today : today.adding(days: -1), n = 0
        while daily[d.description] != nil { n += 1; d = d.adding(days: -1) }
        return n
    }
    public func best(_ level: QuizLevel) -> Int? { results.filter { $0.level == level }.map(\.percent).max() }
}

public enum QuizStore {
    private static let key = "najwa.quiz.v1"
    public static func load() -> QuizState {
        guard let d = SettingsStore.defaults.data(forKey: key), let s = Tolerant.decode(d, QuizState()) else { return QuizState() }
        return s.sanitized()
    }
    public static func save(_ s: QuizState) { if let d = try? JSONEncoder().encode(s) { SettingsStore.defaults.set(d, forKey: key) } }
    public static func erase() { SettingsStore.defaults.removeObject(forKey: key) }
}

public struct QuizBank: Sendable {
    public let questions: [QuizQuestion]
    let byID: [String: QuizQuestion]
    private let lessons: [String: [QuizQuestion]]
    /// How many questions there are to know in each subject, level by level. The mushaf always gives some of its own.
    public let goals: [QuizTopic: [Int]]
    public init(_ questions: [QuizQuestion]) {
        var ids = Set<String>(); self.questions = questions.filter { $0.isValid && ids.insert($0.id).inserted }
        byID = Dictionary(self.questions.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        lessons = Dictionary(grouping: self.questions.filter { $0.lesson != nil }, by: { $0.lesson! })
        var n = Dictionary(uniqueKeysWithValues: QuizTopic.allCases.map { ($0, QuizLevel.allCases.map { _ in 0 }) })
        for q in self.questions { n[q.topic]?[q.level.rawValue - 1] += 1 }
        n[.quran] = n[.quran]?.map { max($0, 15) }
        goals = n
    }
    public init?(file: URL) {
        guard let d = Packed.data(file), let q = try? JSONDecoder().decode([QuizQuestion].self, from: d) else { return nil }
        self.init(q)
    }

    /// A test of `count` questions: up to a third made from the mushaf itself, as long as every chosen subject keeps its place, the rest from the bank, the unseen first, in a new order each time.
    /// A few that were missed come back among them (`again` at most), and what is known rests longer each time.
    /// Surahs in `favour` (those being memorised) come up a little more often: at most one question in five of the bank's, and half of the mushaf's.
    public func pick<G: RandomNumberGenerator>(_ state: QuizState, level: QuizLevel, mushaf: Mushaf?, day: Int = QuizMemory.today(), again: Int? = nil, favour: Set<Int> = [], using rng: inout G) -> [QuizQuestion] {
        let topics = state.topics.isEmpty ? Set(QuizTopic.allCases) : state.topics, count = state.count
        let age = Dictionary(state.seen.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: max)
        let waiting = returning(state, level, topics, age, day), back = Array(waiting.prefix(min(again ?? (waiting.count > count ? count * 3 / 10 : max(1, count / 5)), count))), taken = Set(back.map(\.id))
        var list = ranked(questions.filter { $0.level == level && topics.contains($0.topic) && !taken.contains($0.id) }, state, age, day, using: &rng)
        if !favour.isEmpty {
            let near = Set(list.ready.filter { q in age[q.id] == nil && q.sura.map(favour.contains) == true }.prefix(count / 5).map(\.id))
            list.ready = list.ready.filter { near.contains($0.id) } + list.ready.filter { !near.contains($0.id) }
        }
        var made: [QuizQuestion] = []
        if topics.contains(.quran), let mushaf {
            // Those made from the mushaf that come back are part of its share, so that the Quran does not take half of every test.
            let left = count - back.count, share = (topics.count == 1 ? count / 2 : min(count * 3 / 10, max(count - topics.count, 1))) - back.count { $0.id.hasPrefix("m-") }
            let want = min(left, max(share, 0, left - list.ready.count - list.late.count))
            made = QuizMaker.make(want, level: level, mushaf: mushaf, avoiding: age, favour: favour, using: &rng)
        }
        // Every chosen subject is asked about, in turn: those with nothing coming back go first.
        let mixed = topics.shuffled(using: &rng), heard = Set(back.filter { !$0.id.hasPrefix("m-") }.map(\.topic))
        var out = back + made, piles = Dictionary(grouping: list.ready, by: \.topic), order = mixed.filter { !heard.contains($0) } + mixed.filter(heard.contains)
        while out.count < count, !order.isEmpty {
            for t in order where out.count < count { if piles[t]?.isEmpty == false { out.append(piles[t]!.removeFirst()) } else { order.removeAll { $0 == t } } }
        }
        out += list.late.prefix(max(count - out.count, 0))
        return out.shuffled(using: &rng).map { $0.mixed(using: &rng) }
    }
    /// What there is to ask about a lesson.
    public func about(_ lesson: String) -> [QuizQuestion] { lessons[lesson] ?? [] }
    /// Questions about a lesson just read: the unseen first, then the longest unasked.
    public func ask<G: RandomNumberGenerator>(about lesson: String, _ state: QuizState, count: Int = 10, day: Int = QuizMemory.today(), using rng: inout G) -> [QuizQuestion] {
        let list = ranked(about(lesson), state, ages(state), day, using: &rng)
        return (list.ready + list.late).prefix(count).map { $0.mixed(using: &rng) }
    }
    /// Questions a child can answer, from every subject in turn, the unseen first and the easiest at the start.
    public func forChildren<G: RandomNumberGenerator>(_ state: QuizState, count: Int = 10, day: Int = QuizMemory.today(), using rng: inout G) -> [QuizQuestion] {
        let list = ranked(questions.filter(\.forChildren), state, ages(state), day, using: &rng)
        var piles = Dictionary(grouping: list.ready, by: \.topic), order = piles.keys.sorted { $0.rawValue < $1.rawValue }.shuffled(using: &rng), out: [QuizQuestion] = []
        while out.count < count, !order.isEmpty {
            for t in order where out.count < count { if piles[t]?.isEmpty == false { out.append(piles[t]!.removeFirst()) } else { order.removeAll { $0 == t } } }
        }
        out += list.late.prefix(max(count - out.count, 0))
        return out.enumerated().sorted { ($0.element.level, $0.offset) < ($1.element.level, $1.offset) }.map { $0.element.mixed(using: &rng) }
    }
    private func ages(_ state: QuizState) -> [String: Int] { Dictionary(state.seen.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: max) }
    /// One question for everyone on this day.
    public func daily(_ day: CivilDate) -> QuizQuestion? {
        let list = questions.filter { $0.level <= .advanced }.sorted { $0.id < $1.id }
        guard !list.isEmpty else { return nil }
        let turn = max(day.epochDay, 0)
        var lap = SeededRandom(UInt64(turn / list.count) &+ 77), one = SeededRandom(UInt64(turn))
        return list.shuffled(using: &lap)[turn % list.count].mixed(using: &one)
    }
}

/// Questions made from the mushaf that Najwa carries: thousands of them, each with its verse for a source, and no verse ever altered.
public enum QuizMaker {
    enum Kind: CaseIterable { case surahOf, nextSurah, nextVerse, verseCount, juzOf, place }
    private static func kinds(_ l: QuizLevel) -> [Kind] {
        switch l { case .easy: [.surahOf, .nextSurah]; case .medium: [.surahOf, .nextSurah, .place]; case .advanced: [.surahOf, .juzOf, .place, .nextVerse]; case .expert: [.nextVerse, .verseCount, .surahOf, .juzOf] }
    }
    private static let known = [2, 12, 18, 19, 20, 24, 31, 36, 44, 48, 49, 55, 56, 57, 59, 61, 62, 63, 66, 67, 68, 71, 72, 73, 74, 75, 76, 77]
    private static func surahs(_ l: QuizLevel) -> [Int] { l == .easy ? Array(78...114) : l == .medium ? known : Array(1...114) }
    private static func ar(_ n: Int) -> String { Mushaf.arabicDigits(n) }

    public static func make<G: RandomNumberGenerator>(_ n: Int, level: QuizLevel, mushaf m: Mushaf, avoiding seen: [String: Int], favour: Set<Int> = [], using rng: inout G) -> [QuizQuestion] {
        var out: [QuizQuestion] = [], ids = Set<String>(), tries = 0
        guard n > 0 else { return [] }
        let all = Verses(m), newest = seen.values.max() ?? 0
        // Only surahs this level asks about, and only for the first half.
        let near = surahs(level).filter(favour.contains)
        // Never asked, if one is found; then one that is not among the forty asked last; and any at all only when there is no other.
        func fits(_ id: String) -> Bool { seen[id].map { tries > 500 || tries > 200 && newest - $0 >= 40 } ?? true }
        while out.count < n, tries < 700 {
            tries += 1
            guard let kind = kinds(level).randomElement(using: &rng), let q = one(kind, level, m, all, &rng, surah: out.count < n / 2 && tries < 100 ? near.randomElement(using: &rng) : nil), q.isValid, fits(q.id), ids.insert(q.id).inserted else { continue }
            out.append(q)
        }
        return out
    }
    /// The verse that follows another in its surah.
    static func next(_ v: Mushaf.Verse, _ next: Mushaf.Verse, beside wrong: [String], in s: Mushaf.Surah, _ level: QuizLevel) -> QuizQuestion {
        QuizQuestion(id: "m-v\(v.sura):\(v.aya)", topic: .quran, level: level, text: "ما الآية التي تلي هذه الآية من سورة \(s.name)؟", options: [next.text] + wrong, answer: 0,
                     source: "سورة \(s.name)، الآية \(ar(next.aya)) · مصحف المدينة", verse: "\(next.sura):\(next.aya)", quote: v.text, scripture: true)
    }
    /// One question of this kind, about a surah of the level or the one asked for.
    static func one<G: RandomNumberGenerator>(_ kind: Kind, _ level: QuizLevel, _ m: Mushaf, _ all: Verses, _ rng: inout G, surah: Int? = nil) -> QuizQuestion? {
        let list = surahs(level)
        guard let n = surah ?? list.randomElement(using: &rng) else { return nil }
        let s = m.surahs[n - 1]
        func others(_ from: [Int], _ keep: Int = 3) -> [Int] { Array(from.filter { $0 != n }.shuffled(using: &rng).prefix(keep)) }
        func q(_ id: String, _ text: String, _ right: String, _ wrong: [String], _ source: String, _ note: String = "", verse: String? = nil, quote: String? = nil, scripture: Bool? = nil) -> QuizQuestion {
            QuizQuestion(id: "m-" + id, topic: .quran, level: level, text: text, options: [right] + wrong, answer: 0, source: source, note: note, verse: verse, quote: quote, scripture: scripture)
        }
        switch kind {
        case .surahOf:
            let i = s.start + Int.random(in: 0..<s.verses, using: &rng), v = m.verses[i], words = v.text.split(separator: " ").count
            // Long enough to know, short enough to read, and in one surah only; never the letters that open a surah, nor its name in it.
            guard (level == .easy ? 2 : 5)...22 ~= words, n != 1, all.once(v.text), !Mushaf.searchKey(v.text).contains(Mushaf.searchKey(s.name)) else { return nil }
            return q("s\(v.sura):\(v.aya)", "في أي سورة وردت هذه الآية؟", s.name, others(list).map { m.surahs[$0 - 1].name }, "سورة \(s.name)، الآية \(ar(v.aya)) · مصحف المدينة", verse: "\(v.sura):\(v.aya)", quote: v.text)
        case .nextSurah:
            guard n < 114 else { return nil }
            let next = m.surahs[n], pool = Array(max(1, n - 5)...min(114, n + 7)).filter { $0 != n && $0 != n + 1 }.shuffled(using: &rng).prefix(3)
            return q("n\(n)", "ما السورة التي تلي سورة \(s.name) في ترتيب المصحف؟", next.name, pool.map { m.surahs[$0 - 1].name }, "ترتيب السور في مصحف المدينة", "سورة \(s.name) هي السورة \(ar(n))، وسورة \(next.name) هي السورة \(ar(n + 1)).", verse: "\(n + 1):1")
        case .place:
            let near = near(n, 1...114, &rng)
            return q("p\(n)", "ما رقم سورة \(s.name) في ترتيب المصحف؟", ar(n), near.map(ar), "ترتيب السور في مصحف المدينة", verse: "\(n):1")
        case .verseCount:
            let near = near(s.verses, 3...286, &rng)
            return q("c\(n)", "كم عدد آيات سورة \(s.name) في مصحف المدينة؟", ar(s.verses), near.map(ar), "مصحف المدينة (العدّ الكوفي)", verse: "\(n):1")
        case .juzOf:
            let j = m.juz(of: s.page), exact = (0..<30).last { m.verseIndex(ofJuz: $0 + 1) <= s.start }.map { $0 + 1 } ?? j
            let near = near(exact, 1...30, &rng)
            return q("j\(n)", "في أي جزء تبدأ سورة \(s.name)؟", ar(exact), near.map(ar), "تجزئة مصحف المدينة", verse: "\(n):1")
        case .nextVerse:
            guard s.verses >= 8 else { return nil }
            let i = s.start + Int.random(in: 0..<(s.verses - 1), using: &rng), v = m.verses[i], next = m.verses[i + 1]
            func fits(_ t: String) -> Bool { 3...13 ~= t.split(separator: " ").count }
            guard fits(v.text), fits(next.text), all.once(v.text), all.once(next.text) else { return nil }
            let near = (max(s.start, i - 8)..<min(s.start + s.verses, i + 10)).filter { $0 != i && $0 != i + 1 && fits(m.verses[$0].text) && all.once(m.verses[$0].text) }.shuffled(using: &rng).prefix(3)
            guard near.count == 3 else { return nil }
            return self.next(v, next, beside: near.map { m.verses[$0].text }, in: s, level)
        }
    }
    private static func near<G: RandomNumberGenerator>(_ n: Int, _ range: ClosedRange<Int>, _ rng: inout G) -> [Int] {
        let step = max(1, n / 25)
        return Array(((n - 6 * step)...(n + 6 * step)).filter { $0 != n && range.contains($0) && ($0 - n) % step == 0 }.shuffled(using: &rng).prefix(3))
    }
    /// The whole mushaf as one run of bytes, a verse on each line, so that a verse is looked for in it in a moment.
    struct Verses {
        private let bytes: [UInt8]
        init(_ m: Mushaf) {
            var b: [UInt8] = []
            for v in m.verses { b.append(contentsOf: v.text.utf8); b.append(10) }
            bytes = b
        }
        /// The verse stands once in the Quran, and is no part of another.
        func once(_ text: String) -> Bool {
            let clean = Array(text.replacingOccurrences(of: "۞", with: "").trimmingCharacters(in: .whitespaces).utf8)
            guard !clean.isEmpty else { return false }
            return bytes.withUnsafeBytes { all in
                var from = 0, seen = 0
                while from < all.count, let base = all.baseAddress, let hit = memmem(base + from, all.count - from, clean, clean.count) {
                    seen += 1
                    if seen > 1 { return false }
                    // On to the next verse.
                    from = base.distance(to: UnsafeRawPointer(hit))
                    while from < all.count, all[from] != 10 { from += 1 }
                }
                return seen == 1
            }
        }
    }
}
