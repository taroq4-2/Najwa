import XCTest
@testable import NajwaCore

/// What is earned in the challenge and kept.
final class QuizCertificateTests: XCTestCase {
    private func q(_ id: String, _ topic: QuizTopic = .fiqh, _ level: QuizLevel = .easy) -> QuizQuestion { QuizQuestion(id: id, topic: topic, level: level, text: "س", options: ["أ", "ب", "ج", "د"], answer: 1, source: "م") }
    private func result(_ level: QuizLevel, _ percent: Int, _ name: String, day: Int, topic: QuizTopic = .fiqh) -> QuizResult {
        var r = QuizResult(date: Date(timeIntervalSince1970: 1_798_000_000 + Double(day) * 86_400), level: level, name: name, answers: (0..<10).map { QuizAnswer(question: q("q\($0)", topic, level), chosen: $0 < percent / 10 ? 1 : 0) }, seconds: 100)
        r.id = "r\(day)"
        return r
    }
    private func state(_ list: [QuizResult]) -> QuizState { var s = QuizState(); list.forEach { s.record($0) }; return s }

    func testSerialIsWhatWasPrintedBefore() {
        // Printed on certificates already shared: it may never change.
        var r = result(.easy, 80, "", day: 1); r.id = "sample-3-17-20"
        XCTAssertEqual(r.serial, "NJ-MURZD7QH")
        r.name = "سارة"; r.look = "night"
        XCTAssertEqual(r.serial, "NJ-MURZD7QH")
    }
    func testFourLevelsGiveOneCertificate() throws {
        var s = state([result(.easy, 70, "سارة", day: 1), result(.medium, 80, "سارة", day: 2), result(.advanced, 60, "سارة", day: 3)])
        XCTAssertTrue(s.completions.isEmpty)
        s.record(result(.expert, 50, "سارة", day: 4)); XCTAssertTrue(s.completions.isEmpty, "not passed")
        s.record(result(.easy, 90, "سارة", day: 5)); s.record(result(.expert, 60, "سارة", day: 6))
        let c = try XCTUnwrap(s.completions.first)
        XCTAssertEqual(c.steps.map(\.percent), [90, 80, 60, 60]); XCTAssertEqual(c.steps.map(\.result), ["r5", "r2", "r3", "r6"]); XCTAssertEqual(c.percent, 73); XCTAssertTrue(c.isValid)
        XCTAssertEqual(c.day, result(.expert, 60, "", day: 6).day)
        s.issueCompletions(at: Date()); s.record(result(.expert, 100, "سارة", day: 7))
        XCTAssertEqual(s.completions, [c], "issued once, and as it was")
        // Asked for, a better one has its own number.
        let n = try XCTUnwrap(s.better(than: c, at: Date()))
        XCTAssertEqual(n.steps.map(\.percent), [90, 80, 60, 100]); XCTAssertNotEqual(n.serial, c.serial)
        s.completions.append(n); XCTAssertNil(s.better(than: n, at: Date())); XCTAssertNil(s.better(than: c, at: Date()))
    }
    func testEachPersonHasTheirOwn() {
        var s = state([result(.easy, 70, "سارة", day: 1), result(.medium, 80, "عمر", day: 2), result(.advanced, 60, "سارة", day: 3), result(.expert, 60, " سَارة ", day: 4)])
        XCTAssertTrue(s.completions.isEmpty); XCTAssertEqual(s.passed(by: "سارة").count, 3)
        s.sign("r2", "سارة", at: Date())
        XCTAssertEqual(s.completions.count, 1)
        s.sign("r2", "عمر", at: Date()); XCTAssertEqual(s.completions.count, 1, "issued, it stays")
    }
    func testNamelessCertificateTakesTheNameWrittenLater() {
        var s = state([result(.easy, 70, "", day: 1), result(.medium, 80, "", day: 2), result(.advanced, 60, "", day: 3), result(.expert, 60, "", day: 4)])
        XCTAssertEqual(s.completions.map(\.name), [""]); let number = s.completions[0].serial
        s.sign("r4", "سارة", at: Date())
        XCTAssertEqual(s.completions.map(\.name), ["سارة"]); XCTAssertEqual(s.completions[0].serial, number); XCTAssertEqual(s.completions[0].owner, QuizState.key("سارة"))
    }
    func testCertificatesOutliveManyTests() {
        var list = [result(.easy, 100, "سارة", day: 0), result(.medium, 70, "سارة", day: 1)]
        for d in 2..<200 { list.append(result(.easy, d % 2 == 0 ? 70 : 30, "سارة", day: d)) }
        let s = state(list)
        XCTAssertEqual(s.best(.easy), 100); XCTAssertEqual(s.best(.medium), 70, "the orbit stays lit")
        XCTAssertLessThanOrEqual(s.results.count, 100)
        XCTAssertEqual(s.results.suffix(60).map(\.id), list.suffix(60).map(\.id)); XCTAssertEqual(s.results.map(\.date), s.results.map(\.date).sorted())
        XCTAssertEqual(s.sanitized(), s)
    }
    func testOldAndBrokenFieldsDecode() throws {
        let s = state([result(.easy, 70, "سارة", day: 1)])
        var o = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any])
        // As the version before wrote it.
        o["completions"] = nil; o["look"] = nil
        var rs = try XCTUnwrap(o["results"] as? [[String: Any]]); rs[0]["look"] = nil; o["results"] = rs
        let old = try XCTUnwrap(Tolerant.decode(JSONSerialization.data(withJSONObject: o), QuizState())).sanitized()
        XCTAssertEqual(old.results.count, 1); XCTAssertEqual(old.results[0].serial, s.results[0].serial); XCTAssertEqual(old.look, "woven"); XCTAssertTrue(old.completions.isEmpty)
        // As nobody should have written it.
        o["completions"] = "x"; o["look"] = 7; rs[0]["look"] = [1]; o["results"] = rs
        let odd = try XCTUnwrap(Tolerant.decode(JSONSerialization.data(withJSONObject: o), QuizState())).sanitized()
        XCTAssertEqual(odd.results.count, 1); XCTAssertEqual(odd.look, "woven"); XCTAssertTrue(odd.completions.isEmpty)
        // A certificate for four levels that does not hold four passes is not shown.
        var bad = QuizCompletion([result(.easy, 70, "س", day: 1)], name: "س", date: Date()); XCTAssertFalse(bad.isValid)
        bad = QuizCompletion(QuizLevel.allCases.enumerated().map { result($1, 40, "س", day: $0) }, name: "س", date: Date()); XCTAssertFalse(bad.isValid)
    }
    func testProgressIsHonest() {
        let two = [result(.easy, 50, "", day: 1), result(.easy, 60, "", day: 2), result(.medium, 90, "", day: 3)]
        XCTAssertFalse(QuizProgress(two, level: .easy).isLine); XCTAssertNil(QuizProgress(two, level: .easy).change); XCTAssertEqual(QuizProgress.levels(two), [.easy, .medium])
        let six = [40, 50, 60, 80, 90, 100].enumerated().map { result(.easy, $1, "", day: $0) }, p = QuizProgress(six, level: .easy)
        XCTAssertTrue(p.isLine); XCTAssertEqual(p.points.map(\.percent), [40, 50, 60, 80, 90, 100]); XCTAssertEqual(p.change?.first, 50); XCTAssertEqual(p.change?.last, 90)
        let t = QuizProgress.topics(six, level: .easy)
        XCTAssertEqual(t.map(\.topic), [.fiqh]); XCTAssertEqual(t[0].before, 50); XCTAssertEqual(t[0].lately, 90); XCTAssertEqual(t[0].asked, 60)
        XCTAssertTrue(QuizProgress.topics(Array(six.prefix(1)), level: .easy).isEmpty, "five in each half is too few")
        XCTAssertTrue(QuizProgress.topics(six, level: .medium).isEmpty)
    }
}
