import XCTest
import NajwaCore
@testable import Najwa

/// The challenge and the mushaf joined, as the app holds them.
@MainActor final class QuizLinkAppTests: XCTestCase {
    private func ready() async throws -> (AppModel, QuizBank, Mushaf) {
        let model = AppModel(); await model.loadMushaf(); await QuizModel.shared.load()
        return (model, try XCTUnwrap(QuizModel.shared.bank), try XCTUnwrap(model.mushaf))
    }
    /// Asked, kept on the way, finished without a grade, and what was missed waits with the other mistakes.
    func testQuestionsAboutASurahAreKeptAndGiveNoGrade() async throws {
        let (_, bank, m) = try await ready(), quiz = QuizModel.shared, before = quiz.state
        defer { quiz.restore(before) }
        quiz.restore(QuizState())
        var rng = SeededRandom(3)
        let list = MushafQuiz.ask(surah: 18, bank, m, seen: [], using: &rng)
        quiz.begin([], surah: 18); XCTAssertNil(quiz.runs[.mushaf], "nothing to ask, nothing begun"); XCTAssertTrue(quiz.path.isEmpty)
        quiz.begin(list, surah: 18)
        XCTAssertEqual(quiz.path, [.run(.mushaf)])
        XCTAssertEqual(QuizRun.load()[.mushaf]?.surah, 18, "it waits on the phone")
        XCTAssertEqual(quiz.runs[.mushaf]?.heading(m), T("h21_m_surah", m.surahs[17].title))
        for (i, q) in list.enumerated() { quiz.answer(.mushaf, i == 0 ? (q.answer + 1) % 4 : q.answer); quiz.next(.mushaf) }
        guard case .mushaf(let r, 18)? = quiz.path.last else { return XCTFail("\(quiz.path)") }
        XCTAssertEqual(r.right, list.count - 1); XCTAssertNil(quiz.runs[.mushaf])
        XCTAssertTrue(quiz.state.results.isEmpty, "no grade and no certificate"); XCTAssertEqual(quiz.state.missed.map(\.id), [list[0].id])
        XCTAssertEqual(quiz.state.tally.values.reduce(0) { $0 + $1[1] }, list.count)
    }
    /// Tests kept by the version before open as they were; a kind this version does not know is no crash.
    func testRunsOfOtherVersions() throws {
        let key = "najwa.quiz.runs.v1", d = SettingsStore.defaults, kept = d.data(forKey: key)
        defer { d.set(kept, forKey: key) }
        let q = QuizQuestion(id: "x", topic: .adab, level: .easy, text: "؟", options: ["١", "٢", "٣", "٤"], answer: 0, source: "م")
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode([QuizRun(kind: .test, level: .easy, questions: [q], seconds: 0)])) as? [[String: Any]])
        old[0]["surah"] = nil
        d.set(try JSONSerialization.data(withJSONObject: old), forKey: key)
        XCTAssertEqual(QuizRun.load()[.test]?.questions, [q])
        old[0]["kind"] = "later"
        d.set(try JSONSerialization.data(withJSONObject: old), forKey: key)
        XCTAssertTrue(QuizRun.load().isEmpty)
    }
    /// A place in the mushaf is read safely, whatever is written in it.
    func testPlacesOfVerses() async throws {
        let (model, bank, m) = try await ready()
        XCTAssertEqual(model.verseIndex("1:1"), 0); XCTAssertEqual(model.verseIndex("114:6"), 6235)
        for bad in ["", "x", "0:1", "115:1", "1:0", "1:8", "2", "2:1:3", "-1:2"] { XCTAssertNil(model.verseIndex(bad), bad) }
        for q in bank.questions { if let v = q.verse { XCTAssertNotNil(model.verseIndex(v), q.id); XCTAssertNotNil(q.sura) } }
        XCTAssertNil(m.surahs.first { $0.number == 0 })
    }
    /// What is left of the portion is said only to who keeps one, and only while something is left.
    func testTheRestOfThePortion() {
        let model = AppModel(), before = model.worship, day = model.day
        defer { model.replaceWorship(before) }
        model.replaceWorship(WorshipState()); XCTAssertNil(model.wirdLeft, "never begun")
        var s = WorshipState(); s.quran.goal = 5; s.quran.page = 100; s.addPages(3, day)
        model.replaceWorship(s); XCTAssertEqual(model.wirdLeft, 2)
        s.log.startExcuse(day); model.replaceWorship(s); XCTAssertNil(model.wirdLeft, "a day of excuse")
        s.log = WorshipState().log; s.addPages(2, day); model.replaceWorship(s); XCTAssertNil(model.wirdLeft, "done")
    }
}
