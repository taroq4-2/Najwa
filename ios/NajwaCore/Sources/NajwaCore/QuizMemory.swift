import Foundation

// What is remembered of each question: what was missed comes back after a while, what is known rests longer each time,
// and what is known in each subject is counted from it. Also a family's challenge, played in turns.

/// How well one question is known, and the day from which it may be asked again.
public struct QuizMemory: Codable, Equatable, Sendable {
    public var topic: QuizTopic, level: QuizLevel
    /// Right answers one after another, each after its rest; 0 after a miss.
    public var step: Int
    /// The day it may come back, counted from 1970.
    public var due: Int
    public init(topic: QuizTopic, level: QuizLevel, step: Int, due: Int) { self.topic = topic; self.level = level; self.step = step; self.due = due }
    enum CodingKeys: String, CodingKey { case topic = "t", level = "l", step = "s", due = "d" }
    /// Days of rest after a miss, then after the first right answer, the second…
    public static let rests = [1, 4, 10, 25, 60, 120]
    public static func today(_ now: Date = Date()) -> Int { CivilDate(now, in: .current).epochDay }
    static func rest(_ step: Int) -> Int { rests[min(max(step, 0), rests.count - 1)] }
}

/// Reads what it can of the memory and leaves the rest: one entry that is wrong, or from a newer version, never costs the others.
@propertyWrapper public struct QuizRemembered: Codable, Equatable, Sendable {
    private struct Entry: Decodable { let value: QuizMemory?; init(from d: Decoder) { value = try? QuizMemory(from: d) } }
    public var wrappedValue: [String: QuizMemory]
    public init(wrappedValue: [String: QuizMemory]) { self.wrappedValue = wrappedValue }
    public init(from d: Decoder) throws { wrappedValue = (try? d.singleValueContainer().decode([String: Entry].self))?.compactMapValues(\.value) ?? [:] }
    public func encode(to e: Encoder) throws { var c = e.singleValueContainer(); try c.encode(wrappedValue) }
}

/// Who plays together on one phone, and how much.
public struct QuizFamily: Codable, Equatable, Sendable {
    /// An empty name is shown by its place.
    public var names = ["", ""]
    public var level: QuizLevel = .easy
    /// Questions for each person.
    public var each = 5
    public init() {}
    public static let people = 2...4, lengths = [3, 5, 10]
    public func sanitized() -> QuizFamily {
        var f = self
        f.names = f.names.prefix(Self.people.upperBound).map { String(String.UnicodeScalarView($0.unicodeScalars.prefix(24))) }
        while f.names.count < Self.people.lowerBound { f.names.append("") }
        if !Self.lengths.contains(f.each) { f.each = 5 }
        return f
    }
    /// Each person's own answers, when `n` people answered in turn.
    public static func shares(_ answers: [QuizAnswer], of n: Int) -> [[QuizAnswer]] {
        (0..<max(n, 0)).map { p in answers.indices.filter { $0 % n == p }.map { answers[$0] } }
    }
    /// Those with the most right answers; nobody when all are even, nor when naming them would only point at the one left out.
    public static func leaders(_ answers: [QuizAnswer], of n: Int) -> Set<Int> {
        let right = shares(answers, of: n).map { $0.count(where: \.right) }
        guard let top = right.max(), right.contains(where: { $0 < top }) else { return [] }
        let first = Set(right.indices.filter { right[$0] == top })
        return first.count * 2 <= n ? first : []
    }
}

public extension QuizState {
    /// A miss brings the question back soon. A right answer lets it rest longer, but only once its rest is over:
    /// repeating it at once proves nothing more.
    mutating func remember(_ a: QuizAnswer, on day: Int) {
        let q = a.question, old = memory[q.id]
        guard a.right else { memory[q.id] = QuizMemory(topic: q.topic, level: q.level, step: 0, due: day + QuizMemory.rest(0)); return }
        if let old, old.step > 0, old.due > day { return }
        let step = min((old?.step ?? 0) + 1, QuizMemory.rests.count - 1)
        memory[q.id] = QuizMemory(topic: q.topic, level: q.level, step: step, due: day + QuizMemory.rest(step))
    }
    /// Asked, with nothing said about who knew it: a family's questions do not come back soon either.
    mutating func saw(_ ids: [String]) {
        let now = Set(ids)
        seen.removeAll { now.contains($0) }; seen += ids
        self = sanitized()
    }
    /// The memory of an older version, made from the tests it kept.
    internal mutating func recall() {
        guard memory.isEmpty, !results.isEmpty else { return }
        for r in results { for a in r.answers { remember(a, on: QuizMemory.today(r.day)) } }
        // Missed in a review or in the question of the day since then.
        for q in missed { memory[q.id] = QuizMemory(topic: q.topic, level: q.level, step: 0, due: 0) }
    }

    /// How many questions are known in each subject, level by level, up to what the bank holds of them.
    func mastery(_ goals: [QuizTopic: [Int]]) -> [QuizTopic: [Int]] {
        var out = goals.mapValues { $0.map { _ in 0 } }
        for m in memory.values where m.step > 0 { out[m.topic]?[m.level.rawValue - 1] += 1 }
        return Dictionary(uniqueKeysWithValues: out.map { t, n in (t, zip(n, goals[t] ?? []).map(min)) })
    }
    /// The level to practise next: the first that is not yet well known.
    static func nextLevel(_ known: [Int], of goals: [Int]) -> QuizLevel {
        let there = QuizLevel.allCases.filter { l in goals.indices.contains(l.rawValue - 1) && known.indices.contains(l.rawValue - 1) && goals[l.rawValue - 1] > 0 }
        return there.first { !wellKnown(known[$0.rawValue - 1], of: goals[$0.rawValue - 1]) } ?? there.last ?? .easy
    }
    static func wellKnown(_ n: Int, of goal: Int) -> Bool { goal > 0 && n * 5 >= goal * 4 }
}

public extension QuizBank {
    /// A question as the bank holds it now, so a correction reaches what was missed before it; nil when it was taken out.
    func current(_ q: QuizQuestion) -> QuizQuestion? { q.id.hasPrefix("m-") ? q : byID[q.id] }

    /// What was missed and has waited long enough: a night, or forty other questions. The longest waiting first.
    internal func returning(_ state: QuizState, _ level: QuizLevel, _ topics: Set<QuizTopic>, _ age: [String: Int], _ day: Int) -> [QuizQuestion] {
        state.missed.filter { q in
            q.level == level && topics.contains(q.topic) && ((state.memory[q.id]?.due ?? day) <= day || state.seen.count - (age[q.id] ?? 0) > 40)
        }.compactMap(current)
    }
    /// What was never asked; then what is known and has rested; then the rest, the longest unasked first but never in the very same order.
    /// `late` holds those among the forty asked last: only for when nothing else is left.
    internal func ranked<G: RandomNumberGenerator>(_ list: [QuizQuestion], _ state: QuizState, _ age: [String: Int], _ day: Int, using rng: inout G) -> (ready: [QuizQuestion], late: [QuizQuestion]) {
        var new: [QuizQuestion] = [], due: [QuizQuestion] = [], rest: [QuizQuestion] = [], late: [QuizQuestion] = []
        for q in list.shuffled(using: &rng) {
            if age[q.id] == nil { new.append(q) }
            else if state.seen.count - (age[q.id] ?? 0) <= 40 { late.append(q) }
            else if let m = state.memory[q.id], m.step > 0, m.due <= day { due.append(q) }
            else { rest.append(q) }
        }
        due.sort { (state.memory[$0.id]?.due ?? 0) < (state.memory[$1.id]?.due ?? 0) }
        rest.sort { (age[$0.id] ?? 0) < (age[$1.id] ?? 0) }
        late.sort { (age[$0.id] ?? 0) < (age[$1.id] ?? 0) }
        let play = Double(max(rest.count / 3, 1))
        let loose = rest.enumerated().map { (at: Double($0.offset) + Double.random(in: 0..<play, using: &rng), q: $0.element) }.sorted { $0.at < $1.at }.map(\.q)
        return (new + due + loose, late)
    }

    /// Questions for people who answer in turn: in each round everyone is asked about the same subject at the same level, so that nobody's share is harder.
    func family<G: RandomNumberGenerator>(_ state: QuizState, players: Int, each: Int, level: QuizLevel, mushaf: Mushaf?, day: Int = QuizMemory.today(), using rng: inout G) -> [QuizQuestion] {
        let n = min(max(players, QuizFamily.people.lowerBound), QuizFamily.people.upperBound), rounds = min(max(each, 1), 40 / n)
        var age = Dictionary(state.seen.enumerated().map { ($0.element, $0.offset) }, uniquingKeysWith: max)
        let list = ranked(questions.filter { $0.level == level }, state, age, day, using: &rng)
        var piles = Dictionary(grouping: list.ready + list.late, by: \.topic)
        var out: [QuizQuestion] = [], order: [QuizTopic] = [], passed = 0
        while out.count < n * rounds, passed < QuizTopic.allCases.count {
            if order.isEmpty { order = QuizTopic.allCases.shuffled(using: &rng) }
            let t = order.removeFirst()
            var round: [QuizQuestion] = []
            if t == .quran, let mushaf, Bool.random(using: &rng) || (piles[t]?.count ?? 0) < n { round = QuizMaker.make(n, level: level, mushaf: mushaf, avoiding: age, using: &rng) }
            if round.count < n, let pile = piles[t], pile.count >= n { round = Array(pile.prefix(n)); piles[t] = Array(pile.dropFirst(n)) }
            guard round.count == n else { passed += 1; continue }
            passed = 0
            for q in round { age[q.id] = age.count + state.seen.count }
            out += round.shuffled(using: &rng).map { $0.mixed(using: &rng) }
        }
        return out
    }
}
