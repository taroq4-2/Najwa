import XCTest
@testable import NajwaCore

/// Repetition that serves memory, mastery by subject, and the family's challenge: proven over many tests, with the app's own questions.
final class QuizMemoryTests: XCTestCase {
    private static func up(_ n: Int) -> URL { var u = URL(fileURLWithPath: #filePath); for _ in 0..<n { u.deleteLastPathComponent() }; return u }
    private static let mushaf = Mushaf(folder: up(5).appendingPathComponent("app/src/main/assets/quran"))!
    private static let bank = QuizBank(file: up(4).appendingPathComponent("Najwa/quiz.json"))!
    private func q(_ id: String, _ t: QuizTopic = .fiqh, _ l: QuizLevel = .easy) -> QuizQuestion { QuizQuestion(id: id, topic: t, level: l, text: "؟", options: ["أ", "ب", "ج", "د"], answer: 0, source: "م") }

    // MARK: Memory

    func testAMissComesBackSoonAndWhatIsKnownRestsLonger() {
        var s = QuizState(); let x = q("a"), right = QuizAnswer(question: x, chosen: 0), wrong = QuizAnswer(question: x, chosen: 1)
        s.note(wrong, on: 100); XCTAssertEqual(s.memory["a"], QuizMemory(topic: .fiqh, level: .easy, step: 0, due: 101))
        var day = 101
        for (step, rest) in [(1, 4), (2, 10), (3, 25), (4, 60), (5, 120), (5, 120)] {
            s.note(right, on: day); XCTAssertEqual(s.memory["a"]?.step, step); XCTAssertEqual(s.memory["a"]?.due, day + rest); day += rest
        }
        s.note(wrong, on: day); XCTAssertEqual(s.memory["a"]?.step, 0, "a miss begins it again"); XCTAssertEqual(s.missed.map(\.id), ["a"])
        // Reviewed the same evening it is known, and repeating it at once adds nothing.
        s.note(right, on: day); let once = s.memory["a"]; s.note(right, on: day + 1); XCTAssertEqual(s.memory["a"], once); XCTAssertEqual(once?.step, 1); XCTAssertTrue(s.missed.isEmpty)
    }
    func testMasteryCountsWhatIsKnownNow() {
        var s = QuizState()
        for i in 0..<20 { s.note(QuizAnswer(question: q("f\(i)"), chosen: 0), on: 10) }
        for i in 0..<3 { s.note(QuizAnswer(question: q("s\(i)", .seerah, .expert), chosen: i), on: 10) }
        // However many questions the bank holds, now or later.
        let b = QuizBank((0..<18).map { q("f\($0)") } + (0..<7).map { q("s\($0)", .seerah, .expert) })
        XCTAssertEqual(b.goals[.fiqh], [18, 0, 0, 0]); XCTAssertEqual(b.goals[.seerah], [0, 0, 0, 7]); XCTAssertEqual(b.goals[.quran], [15, 15, 15, 15], "the mushaf gives its own")
        let known = s.mastery(b.goals)
        XCTAssertEqual(known[.fiqh], [18, 0, 0, 0], "never above what there is"); XCTAssertEqual(known[.seerah], [0, 0, 0, 1]); XCTAssertEqual(known[.adab], [0, 0, 0, 0])
        XCTAssertEqual(QuizState.nextLevel([15, 0, 0, 0], of: [15, 60, 60, 60]), .medium); XCTAssertEqual(QuizState.nextLevel([15, 0, 0, 0], of: [60, 60, 60, 60]), .easy)
        XCTAssertEqual(QuizState.nextLevel([12, 12, 12, 12], of: [15, 15, 15, 15]), .expert); XCTAssertEqual(QuizState.nextLevel([0, 0, 0, 1], of: [0, 0, 0, 7]), .expert); XCTAssertFalse(QuizState.wellKnown(0, of: 0))
    }
    /// A phone that played before this version: its results speak, and nothing of them is lost.
    func testOlderStateIsReadAndRemembered() throws {
        var s = QuizState()
        let r = QuizResult(date: Date(timeIntervalSince1970: 1_798_000_000), level: .easy, name: "سارة", answers: (0..<10).map { QuizAnswer(question: q("f\($0)"), chosen: $0 < 7 ? 0 : 1) }, seconds: 50)
        s.record(r)
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any]); old["memory"] = nil; old["family"] = nil
        let read = try XCTUnwrap(Tolerant.decode(JSONSerialization.data(withJSONObject: old), QuizState())).sanitized()
        XCTAssertEqual(read.results, s.results); XCTAssertEqual(read.memory.values.count { $0.step == 1 }, 7); XCTAssertEqual(read.family, QuizFamily())
        XCTAssertEqual(read.memory.filter { $0.value.step == 0 }.count, 3)
        // Something wrong in the new parts loses those parts only.
        old["memory"] = ["f1": ["t": "fiqh", "l": 1, "s": 2, "d": 20_000], "f2": ["t": "nothing", "l": 9], "f3": ["t": "fiqh", "l": 1, "s": 99, "d": -4]]
        old["family"] = ["names": ["أ", 7, String(repeating: "ن", count: 90), "ب", "ج", "د"], "each": 4, "level": "x"]
        let mended = try XCTUnwrap(Tolerant.decode(JSONSerialization.data(withJSONObject: old), QuizState())).sanitized()
        XCTAssertEqual(mended.memory.count, 1); XCTAssertEqual(mended.memory["f1"]?.step, 2); XCTAssertEqual(mended.results.count, 1)
        XCTAssertEqual(mended.family.each, 5); XCTAssertTrue(2...4 ~= mended.family.names.count); XCTAssertTrue(mended.family.names.allSatisfy { $0.count <= 24 })
        XCTAssertEqual(try JSONDecoder().decode(QuizState.self, from: JSONEncoder().encode(mended)), mended)
    }
    func testMemoryDoesNotGrowForEver() {
        var s = QuizState()
        for i in 0..<4_400 { s.seen.append("x\(i)"); s.memory["x\(i)"] = QuizMemory(topic: .quran, level: .easy, step: 1, due: 5) }
        s = s.sanitized(); XCTAssertEqual(s.memory.count, 3_000); XCTAssertNotNil(s.memory["x4399"]); XCTAssertNil(s.memory["x3"])
    }
    /// A question corrected in an update is asked as corrected, and one taken out is asked no more.
    func testCorrectionsReachWhatWasMissed() {
        var s = QuizState(), rng = SeededRandom(4); s.count = 10; s.topics = [.fiqh]
        for id in ["fixed", "gone"] { s.note(QuizAnswer(question: q(id), chosen: 1), on: 1) }
        var better = q("fixed"); better.source = "المصدر الصحيح"
        let b = QuizBank([better] + (0..<12).map { q("f\($0)") }), t = b.pick(s, level: .easy, mushaf: nil, day: 9, using: &rng)
        XCTAssertEqual(t.first { $0.id == "fixed" }?.source, "المصدر الصحيح"); XCTAssertFalse(t.contains { $0.id == "gone" })
    }

    // MARK: Many tests

    private struct Run { var asked: [String: Int] = [:], tests: [[QuizQuestion]] = [], places = [0, 0, 0, 0], topics: [QuizTopic: Int] = [:], missedGaps: [Int] = [], knownGaps: [Int] = [], fresh: [Double] = [] }
    /// Someone who knows `skill` of what is new, learns from what was missed, and takes `perDay` tests a day.
    private func play(_ level: QuizLevel, tests: Int, perDay: Int, count: Int = 10, skill: Double, seed: UInt64, bank: QuizBank = QuizMemoryTests.bank) -> Run {
        var rng = SeededRandom(seed), s = QuizState(), out = Run(), last: [String: (day: Int, right: Bool)] = [:]; s.count = count
        for n in 0..<tests {
            let day = 20_000 + n / perDay, t = bank.pick(s, level: level, mushaf: Self.mushaf, day: day, using: &rng)
            out.tests.append(t); out.fresh.append(Double(t.count { last[$0.id] == nil }) / Double(t.count))
            for x in t {
                out.asked[x.id, default: 0] += 1; out.places[x.answer] += 1; out.topics[x.topic, default: 0] += 1
                if let l = last[x.id] { if l.right { out.knownGaps.append(day - l.day) } else { out.missedGaps.append(day - l.day) } }
                let right = Double.random(in: 0..<1, using: &rng) < (last[x.id] == nil ? skill : 0.85)
                last[x.id] = (day, right); s.note(QuizAnswer(question: x, chosen: right ? x.answer : (x.answer + 1) % 4), on: day)
            }
            s = s.sanitized()
        }
        return out
    }
    func testEveryTestIsNewAndMissesReturn() {
        for level in QuizLevel.allCases { for perDay in [1, 6] {
            // As many tests as the bank asks for, whatever its size.
            let mine = Set(Self.bank.questions.filter { $0.level == level }.map(\.id)), tests = max(60, mine.count * 2 / 3)
            let r = play(level, tests: tests, perDay: perDay, skill: 0.65, seed: UInt64(level.rawValue * 10 + perDay)), name = "level \(level.rawValue), \(perDay) a day"
            for t in r.tests { XCTAssertEqual(t.count, 10, name); XCTAssertEqual(Set(t.map(\.id)).count, 10, name); XCTAssertTrue(t.allSatisfy { $0.level == level && $0.isValid }, name) }
            // Nothing is asked in two tests one after the other on the same day.
            for i in 1..<tests where i % perDay != 0 { XCTAssertTrue(Set(r.tests[i - 1].map(\.id)).isDisjoint(with: r.tests[i].map(\.id)), name) }
            // While the bank has unseen questions, at least seven in ten were never seen.
            XCTAssertGreaterThanOrEqual(r.fresh.prefix(9).min() ?? 0, 0.7, name)
            // The whole bank of the level is asked before long.
            let first = Set(r.tests.prefix(mine.count / 3).flatMap { $0.map(\.id) })
            XCTAssertGreaterThanOrEqual(first.intersection(mine).count, mine.count * 9 / 10, name); XCTAssertTrue(mine.isSubset(of: r.asked.keys), name)
            // What was missed comes back, sooner than what is known; what is known has its rest.
            let missed = r.missedGaps.sorted(), known = r.knownGaps.sorted()
            XCTAssertFalse(missed.isEmpty, name); XCTAssertFalse(known.isEmpty, name)
            if perDay == 1 {
                XCTAssertGreaterThanOrEqual(missed.first ?? 0, 1, name); XCTAssertGreaterThanOrEqual(known.first ?? 0, 4, name)
                XCTAssertLessThan(missed[missed.count / 2] * 2, known[known.count / 2], name)
            }
            // No question wears out, the right answer stands anywhere, and no subject takes over.
            let most = r.asked.values.max() ?? 0, sum = Double(tests * 10)
            XCTAssertLessThanOrEqual(most, tests / 5, name)
            for p in r.places { XCTAssertEqual(Double(p) / sum, 0.25, accuracy: 0.07, name) }
            for t in QuizTopic.allCases { XCTAssertTrue(0.08...0.5 ~= Double(r.topics[t] ?? 0) / sum, "\(name) \(t) \(r.topics[t] ?? 0)") }
            print("SPREAD \(name): different \(r.asked.count) of \(Int(sum)) asked, most often \(most), new in the first nine tests ≥ \(Int((r.fresh.prefix(9).min() ?? 0) * 100))%, over all \(Int(r.fresh.reduce(0, +) / Double(tests) * 100))%, days back: missed \(missed[missed.count / 2]), known \(known[known.count / 2]), places \(r.places)")
        } }
    }
    /// A bank three times as large, unevenly filled, is gone through as well.
    func testAMuchLargerBankIsAskedWhole() {
        let sizes: [QuizTopic: Int] = [.quran: 70, .aqeedah: 55, .hadith: 40, .fiqh: 60, .seerah: 45, .adab: 20]
        let large = QuizBank(sizes.sorted { $0.key.rawValue < $1.key.rawValue }.flatMap { t, n in (0..<n).map { q("\(t.rawValue)-\($0)", t) } }), tests = 130
        XCTAssertEqual(large.goals[.quran], [70, 15, 15, 15])
        let r = play(.easy, tests: tests, perDay: 2, skill: 0.6, seed: 21, bank: large)
        XCTAssertTrue(Set(large.questions.map(\.id)).isSubset(of: r.asked.keys))
        // Until the smallest subject has been gone through, and its known questions take their turn.
        XCTAssertGreaterThanOrEqual(r.fresh.prefix(15).min() ?? 0, 0.7)
        XCTAssertGreaterThanOrEqual(r.knownGaps.min() ?? 0, 2); XCTAssertLessThanOrEqual(r.asked.values.max() ?? 0, tests / 5)
        for i in 1..<tests where i % 2 != 0 { XCTAssertTrue(Set(r.tests[i - 1].map(\.id)).isDisjoint(with: r.tests[i].map(\.id))) }
    }
    /// Two phones, or the same one begun again, do not get the same test.
    func testNoTwoPeopleGetTheSameTest() {
        for level in QuizLevel.allCases {
            var common = 0
            for i in 0..<40 {
                var a = SeededRandom(UInt64(1_000 + i)), b = SeededRandom(UInt64(9_000 + i))
                common += Set(Self.bank.pick(QuizState(), level: level, mushaf: Self.mushaf, using: &a).map(\.id)).intersection(Self.bank.pick(QuizState(), level: level, mushaf: Self.mushaf, using: &b).map(\.id)).count
            }
            XCTAssertLessThan(Double(common) / 40, 2, "of ten questions, fewer than two are shared")
        }
    }
    func testPractisingOneSubjectBringsItsMissesFirst() {
        var s = QuizState(), rng = SeededRandom(8); s.topics = [.hadith]; s.count = 10
        let mine = Self.bank.questions.filter { $0.topic == .hadith && $0.level == .medium }
        for (i, x) in mine.enumerated() { s.note(QuizAnswer(question: x, chosen: i < 4 ? (x.answer + 1) % 4 : x.answer), on: 50) }
        let t = Self.bank.pick(s, level: .medium, mushaf: Self.mushaf, day: 51, again: 5, using: &rng)
        XCTAssertEqual(t.count, 10); XCTAssertTrue(Set(mine.prefix(4).map(\.id)).isSubset(of: t.map(\.id))); XCTAssertTrue(t.allSatisfy { $0.topic == .hadith })
    }

    // MARK: Family

    func testAFamilyIsAskedEvenly() {
        var rng = SeededRandom(12), s = QuizState(); let bank = Self.bank
        for level in QuizLevel.allCases { for n in 2...4 { for each in QuizFamily.lengths { for mushaf in [Self.mushaf, nil] {
            let list = bank.family(s, players: n, each: each, level: level, mushaf: mushaf, using: &rng), name = "\(n) people, \(each) each, level \(level.rawValue)"
            XCTAssertEqual(list.count, n * each, name); XCTAssertEqual(Set(list.map(\.id)).count, list.count, name); XCTAssertTrue(list.allSatisfy { $0.level == level && $0.isValid }, name)
            for r in 0..<each { XCTAssertEqual(Set(list[(r * n)..<(r * n + n)].map(\.topic)).count, 1, "one subject in each round: \(name)") }
            XCTAssertEqual(Set(stride(from: 0, to: list.count, by: n).prefix(6).map { list[$0].topic }).count, min(each, 6), "another subject in the next: \(name)")
        } } } }
        // Played again and again, the questions keep changing.
        var before = Set<String>()
        for _ in 0..<5 { let t = bank.family(s, players: 3, each: 5, level: .easy, mushaf: Self.mushaf, using: &rng); XCTAssertTrue(before.isDisjoint(with: t.map(\.id))); before = Set(t.map(\.id)); s.saw(t.map(\.id)) }
        XCTAssertTrue(s.tally.isEmpty && s.missed.isEmpty && s.memory.isEmpty, "nobody's answers are put to the owner's account")
    }
    func testFamilySharesAndLeaders() {
        let a = [true, false, true, true, false, true].enumerated().map { QuizAnswer(question: q("\($0.offset)"), chosen: $0.element ? 0 : 1) }
        XCTAssertEqual(QuizFamily.shares(a, of: 2).map { $0.map(\.right) }, [[true, true, false], [false, true, true]]); XCTAssertEqual(QuizFamily.leaders(a, of: 2), [], "even")
        XCTAssertEqual(QuizFamily.shares(a, of: 3).map { $0.map(\.right) }, [[true, true], [false, false], [true, true]]); XCTAssertEqual(QuizFamily.leaders(a, of: 3), [], "two of three are not named, or the third would be pointed at")
        let b = [true, false, false, true, false, true, false, true].enumerated().map { QuizAnswer(question: q("\($0.offset)"), chosen: $0.element ? 0 : 1) }
        XCTAssertEqual(QuizFamily.leaders(b, of: 4), [3]); XCTAssertEqual(QuizFamily.leaders(Array(a.prefix(2)), of: 2), [0])
        XCTAssertEqual(QuizFamily.leaders([], of: 2), [])
    }
}
