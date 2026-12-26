import Foundation

// What is earned in the challenge and kept: which results stay, the certificate for all four levels, and how one gets on with time.

/// The number of a document, short enough to read aloud and always the same for the same document.
public enum QuizSerial {
    public static func of(_ id: String) -> String { "NJ-" + letters(hash(id), 8) }
    static func hash(_ text: String) -> UInt64 {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for b in text.utf8 { h = (h ^ UInt64(b)) &* 0x100_0000_01B3 }
        return h
    }
    private static func letters(_ h: UInt64, _ n: Int) -> String {
        let all = Array("23456789ABCDEFGHJKLMNPQRSTUVWXYZ")
        return String((0..<n).map { all[Int((h >> (UInt64($0) * 5)) & 31)] })
    }
}

/// The templates of a certificate, all in Najwa's own colours.
public enum QuizLook: String, CaseIterable, Codable, Sendable, Identifiable { case woven, night, serene; public var id: String { rawValue } }

/// The certificate for having passed all four levels. It keeps its own dates and percentages, so it stays as it was issued.
public struct QuizCompletion: Codable, Equatable, Sendable, Identifiable, Hashable {
    /// One level: the result it rests on.
    public struct Step: Codable, Equatable, Sendable, Hashable {
        public var result: String, level: QuizLevel, percent: Int, date: Double
        /// What this level's test was about; nil in certificates older than this.
        public var subjects: [String]?
        public init(_ r: QuizResult) { subjects = r.subjects.map(\.rawValue); result = r.id; level = r.level; percent = r.percent; date = r.date }
        public var day: Date { Date(timeIntervalSince1970: date) }
        public var serial: String { QuizSerial.of(result) }
    }
    public var id: String, date: Double, name: String
    /// Whose results these are, as the name was when it was issued: a correction of the name never issues it twice.
    public var owner: String
    public var steps: [Step]
    public var look: String?
    public init(_ results: [QuizResult], name: String, date: Date) {
        steps = results.sorted { $0.level < $1.level }.map(Step.init)
        id = Self.id(of: results); self.date = date.timeIntervalSince1970; self.name = name; owner = QuizState.key(name)
    }
    static func id(of results: [QuizResult]) -> String { "all-" + results.sorted { $0.level < $1.level }.map(\.id).joined(separator: "+") }
    public var day: Date { Date(timeIntervalSince1970: date) }
    public var serial: String { QuizSerial.of(id) }
    /// The mean of the four, for its grade.
    public var percent: Int { steps.isEmpty ? 0 : Int((Double(steps.reduce(0) { $0 + $1.percent }) / Double(steps.count)).rounded()) }
    public var grade: QuizGrade { .of(percent) }
    public var isValid: Bool { date.isFinite && steps.map(\.level) == QuizLevel.allCases && steps.allSatisfy { $0.date.isFinite && (60...100).contains($0.percent) } }
}

extension QuizResult {
    enum CodingKeys: String, CodingKey { case id, date, level, name, answers, seconds, look, chosen }
    /// A template that cannot be read costs the template, never the result.
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        self.init(date: Date(timeIntervalSince1970: try c.decode(Double.self, forKey: .date)), level: try c.decode(QuizLevel.self, forKey: .level), name: try c.decode(String.self, forKey: .name),
                  answers: try c.decode([QuizAnswer].self, forKey: .answers), seconds: try c.decode(Int.self, forKey: .seconds))
        id = try c.decode(String.self, forKey: .id)
        look = (try? c.decodeIfPresent(String.self, forKey: .look)) ?? nil
        chosen = (try? c.decodeIfPresent([String].self, forKey: .chosen)) ?? nil
    }
}

extension QuizState {
    /// The last sixty tests, and before them the certificates: what was earned is not pushed out by practice.
    static func kept(_ all: [QuizResult]) -> [QuizResult] {
        guard all.count > 60 else { return all }
        let recent = all.suffix(60), before = all.dropLast(60).filter(\.passed)
        guard before.count > 40 else { return Array(before) + recent }
        // The best of each level lights its orbit, and carries the certificate for all four.
        let best = Set(QuizLevel.allCases.compactMap { l in Self.best(l, in: all)?.id }), old = before.filter { best.contains($0.id) }
        let last = Set(before.filter { !best.contains($0.id) }.suffix(40 - old.count).map(\.id)).union(old.map(\.id))
        return before.filter { last.contains($0.id) } + recent
    }
    /// The highest, and the earliest of equals.
    static func best(_ level: QuizLevel, in list: [QuizResult]) -> QuizResult? {
        list.filter { $0.level == level }.reduce(nil) { b, r in b.map { r.percent > $0.percent ? r : $0 } ?? r }
    }
    /// Names that differ only in spaces, marks or capitals are one person's.
    public static func key(_ name: String) -> String {
        let plain = name.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil).unicodeScalars.filter { !(0x064B...0x065F ~= $0.value) && $0.value != 0x0670 && $0.properties.generalCategory != .format }
        return String(String.UnicodeScalarView(plain)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    /// What was passed, the latest first.
    public var certificates: [QuizResult] { results.filter(\.passed).reversed() }

    /// The best passed result of each level for one person. A result without a name is counted for whoever holds the phone.
    public func passed(by name: String) -> [QuizLevel: QuizResult] {
        let k = Self.key(name), mine = results.filter { $0.passed && (Self.key($0.name) == k || $0.name.isEmpty) }
        return Dictionary(uniqueKeysWithValues: QuizLevel.allCases.compactMap { l in Self.best(l, in: mine).map { (l, $0) } })
    }
    /// Issues the certificate for all four levels to each person who has passed them and holds none yet.
    public mutating func issueCompletions(at date: Date) {
        var names: [String] = []
        for r in results.reversed() where r.passed && !r.name.isEmpty && !names.contains(where: { Self.key($0) == Self.key(r.name) }) { names.append(r.name) }
        for n in names.isEmpty ? [""] : names.reversed() {
            let set = passed(by: n)
            guard set.count == QuizLevel.allCases.count else { continue }
            var c = QuizCompletion(Array(set.values), name: n, date: date)
            c.look = look
            if !completions.contains(where: { $0.owner == c.owner || $0.id == c.id }) { completions.append(c) }
        }
        completions = Array(completions.suffix(12))
    }
    /// A name for one result. The certificate for all four levels that waited for a name takes it too, and this may be what
    /// another one was waiting for.
    public mutating func sign(_ id: String, _ name: String, at date: Date) {
        guard let i = results.firstIndex(where: { $0.id == id }) else { return }
        results[i].name = name
        if let c = completions.firstIndex(where: { c in c.name.isEmpty && c.steps.contains { $0.result == id } }) { completions[c].name = name; completions[c].owner = Self.key(name) }
        issueCompletions(at: date)
    }
    /// Better results since: what a newer certificate would hold. Nil when there is nothing to gain.
    public func better(than c: QuizCompletion, at date: Date) -> QuizCompletion? {
        let set = passed(by: results.contains { Self.key($0.name) == c.owner } ? c.owner : c.name)
        guard set.count == QuizLevel.allCases.count, QuizLevel.allCases.allSatisfy({ l in set[l]!.percent >= c.steps.first { $0.level == l }?.percent ?? 0 }) else { return nil }
        var n = QuizCompletion(Array(set.values), name: c.name, date: date)
        n.owner = c.owner; n.look = c.look
        return n.percent > c.percent && !completions.contains { $0.id == n.id } ? n : nil
    }
}

/// How one gets on with time, told only when there is enough to tell.
public struct QuizProgress: Equatable, Sendable {
    public struct Point: Equatable, Sendable, Identifiable { public let id: String, turn: Int, percent: Int, date: Double; public var day: Date { Date(timeIntervalSince1970: date) } }
    /// One subject, before and lately, in hundredths.
    public struct Topic: Equatable, Sendable, Identifiable { public let topic: QuizTopic, before: Int, lately: Int, asked: Int; public var id: String { topic.rawValue } }
    /// A line is drawn from this many tests on.
    public static let enough = 3
    /// Questions needed in each half of a subject before the two are compared.
    public static let half = 6

    public let points: [Point]
    public init(_ results: [QuizResult], level: QuizLevel) {
        points = results.filter { $0.level == level }.suffix(20).enumerated().map { Point(id: $1.id, turn: $0 + 1, percent: $1.percent, date: $1.date) }
    }
    public var isLine: Bool { points.count >= Self.enough }
    /// The mean of the first three and of the last three, once they are different tests.
    public var change: (first: Int, last: Int)? {
        guard points.count >= 6 else { return nil }
        func mean(_ p: ArraySlice<Point>) -> Int { Int((Double(p.reduce(0) { $0 + $1.percent }) / Double(p.count)).rounded()) }
        return (mean(points.prefix(3)), mean(points.suffix(3)))
    }
    /// The levels that were tried, in their order.
    public static func levels(_ results: [QuizResult]) -> [QuizLevel] { QuizLevel.allCases.filter { l in results.contains { $0.level == l } } }
    /// Each subject's older half of questions beside its newer one, at one level so that harder questions are never read as a loss.
    public static func topics(_ results: [QuizResult], level: QuizLevel) -> [Topic] {
        let asked = results.filter { $0.level == level }.flatMap(\.answers)
        return QuizTopic.allCases.compactMap { t in
            let a = asked.filter { $0.question.topic == t }, cut = a.count / 2
            guard cut >= Self.half else { return nil }
            func share(_ s: ArraySlice<QuizAnswer>) -> Int { Int((Double(s.count { $0.right }) / Double(s.count) * 100).rounded()) }
            return Topic(topic: t, before: share(a.prefix(cut)), lately: share(a.dropFirst(cut)), asked: a.count)
        }
    }
}
