import XCTest
import SwiftUI
import NajwaCore
@testable import Najwa

/// Playing the challenge as the app holds it: practice, the family's turns, what waits on the phone, and telling of a mistake.
@MainActor final class QuizPlayAppTests: XCTestCase {
    private let key = "najwa.quiz.runs.v1"
    private func bank() throws -> QuizBank { try XCTUnwrap(QuizBank.inNajwa()) }
    /// The challenge begun afresh, and the phone's own put back after the test.
    private func fresh() -> QuizModel {
        let before = QuizStore.load(), quiz = QuizModel.shared
        addTeardownBlock { @MainActor in QuizModel.shared.restore(before) }
        quiz.restore(QuizState())
        return quiz
    }
    private func answer(_ quiz: QuizModel, _ kind: QuizRun.Kind, right: (Int) -> Bool) {
        while let r = quiz.runs[kind] { quiz.answer(kind, right(r.at) ? r.question.answer : (r.question.answer + 1) % 4); quiz.next(kind) }
    }

    func testPracticeStaysInItsSubjectAndGivesNoGrade() async throws {
        let quiz = fresh(), ok = await quiz.practise(.seerah, .medium, mushaf: nil)
        XCTAssertTrue(ok); XCTAssertEqual(quiz.path, [.run(.practice)])
        let r = try XCTUnwrap(quiz.runs[.practice]); XCTAssertEqual(r.questions.count, 10); XCTAssertTrue(r.questions.allSatisfy { $0.topic == .seerah && $0.level == .medium })
        answer(quiz, .practice) { $0 < 7 }
        guard case .topic(.seerah, let done?)? = quiz.path.last else { return XCTFail("back on the subject's page") }
        XCTAssertEqual(done.right, 7); XCTAssertTrue(quiz.state.results.isEmpty, "no result and no certificate"); XCTAssertEqual(quiz.state.missed.count, 3)
        XCTAssertEqual(quiz.state.mastery(try bank().goals)[.seerah], [0, 7, 0, 0])
    }
    func testAFamilyPlaysInTurnsAndLeavesTheOwnersResultsAlone() async throws {
        let quiz = fresh(); var f = QuizFamily(); f.names = ["سارة", "", "عمر"]; f.each = 3
        let ok = await quiz.play(f, mushaf: nil); XCTAssertTrue(ok)
        let r = try XCTUnwrap(quiz.runs[.family]); XCTAssertEqual(r.questions.count, 9); XCTAssertEqual(r.player, 0); XCTAssertEqual(quiz.state.family, f, "offered again next time")
        XCTAssertEqual(QuizFamily.name(f.names, 0, Preferences()), "سارة"); XCTAssertFalse(QuizFamily.name(f.names, 1, Preferences()).isEmpty)
        // Put aside in the middle, it is read back as it was.
        quiz.answer(.family, 0); quiz.next(.family); XCTAssertEqual(QuizRun.load()[.family], quiz.runs[.family]); XCTAssertEqual(quiz.runs[.family]?.player, 1)
        answer(quiz, .family) { $0 % 3 == 2 }
        guard case .family(let end)? = quiz.path.last else { return XCTFail("the family's end") }
        XCTAssertEqual(end.players, f.names); XCTAssertTrue(QuizFamily.leaders(end.result.answers, of: 3).contains(2))
        XCTAssertTrue(quiz.state.results.isEmpty && quiz.state.tally.isEmpty && quiz.state.missed.isEmpty && quiz.state.memory.isEmpty); XCTAssertEqual(quiz.state.seen.count, 9)
        XCTAssertNil(QuizRun.load()[.family])
    }
    /// A test begun before this version is still there, and something unknown beside it does no harm.
    func testWaitingTestsOfOtherVersionsAreRead() throws {
        let old = SettingsStore.defaults.data(forKey: key); defer { SettingsStore.defaults.set(old, forKey: key) }
        let q = Array(try bank().questions.prefix(3)), run = QuizRun(kind: .test, level: .easy, questions: q, seconds: 20)
        var one = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(run)) as? [String: Any]); one["players"] = nil
        var other = one; other["kind"] = "something new"
        var broken = one; broken["kind"] = "family"
        SettingsStore.defaults.set(try JSONSerialization.data(withJSONObject: [other, one, broken]), forKey: key)
        XCTAssertEqual(QuizRun.load(), [.test: run])
    }
    /// The message holds what is needed to correct the question, and nothing of the person.
    func testTheReportHoldsTheQuestionAndItsSource() throws {
        let quiz = fresh(); quiz.state.name = "هيفاء القحطاني"
        for q in try bank().questions {
            let text = QuizReport.text(q, place: .source, details: "  الصواب كذا  ")
            for part in [q.id, q.text, q.source, q.options[q.answer], "الصواب كذا", QuizReport.Place.source.title] { XCTAssertTrue(text.contains(part), "\(q.id): \(part)") }
            XCTAssertFalse(text.contains("هيفاء القحطاني"))
            let c = try XCTUnwrap(QuizReport.mail(text, q).flatMap { URLComponents(url: $0, resolvingAgainstBaseURL: false) })
            XCTAssertEqual(c.scheme, "mailto"); XCTAssertEqual(c.path, ContactView.address); XCTAssertEqual(c.queryItems?.last?.value, text)
        }
        XCTAssertLessThan(QuizReport.text(try XCTUnwrap(bank().questions.first), place: nil, details: String(repeating: "ن", count: 5_000)).count, 1_500)
    }

    // MARK: Pictures, to be looked at

    private func picture<V: View>(_ name: String, _ size: CGSize, _ view: V) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first), w = UIWindow(windowScene: scene)
        w.frame = CGRect(origin: .zero, size: size)
        let host = UIHostingController(rootView: view); w.rootViewController = host; w.isHidden = false
        host.view.frame = w.bounds; host.view.layoutIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(2))
        let image = UIGraphicsImageRenderer(size: size).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
        w.isHidden = true
        let a = XCTAttachment(image: image); a.name = "q-" + name; a.lifetime = .keepAlways; add(a)
        XCTAssertEqual(image.size, size)
    }
    /// The iPad's width, and the largest words on a phone.
    func testPagesOnIPadAndWithLargeWords() async throws {
        let quiz = fresh(), model = AppModel(), all = try bank().questions
        for (i, q) in all.enumerated() where i % 3 != 0 { quiz.state.note(QuizAnswer(question: q, chosen: i % 7 == 0 ? (q.answer + 1) % 4 : q.answer)) }
        var f = QuizFamily(); f.names = ["سارة", "عبد الرحمن", "نورة", "جدّي"]
        _ = await quiz.play(f, mushaf: nil)
        quiz.answer(.family, 0); quiz.next(.family); quiz.answer(.family, 1)
        let answers = all.prefix(20).enumerated().map { QuizAnswer(question: $0.element, chosen: $0.offset % 4 == 3 ? ($0.element.answer + 1) % 4 : $0.element.answer) }
        let end = QuizFamilyEnd(players: f.names, result: QuizResult(date: Date(), level: .easy, name: "", answers: answers, seconds: 0))
        let pad = CGSize(width: 1024, height: 1366), phone = CGSize(width: 402, height: 1500)
        func pages(_ tag: String, _ size: CGSize, _ type: DynamicTypeSize, _ width: UserInterfaceSizeClass) throws {
            func dress<V: View>(_ v: V) -> some View { NavigationStack { v }.environmentObject(model).environment(\.dynamicTypeSize, type).environment(\.horizontalSizeClass, width).environment(\.layoutDirection, .rightToLeft) }
            try picture(tag + "-run", size, dress(QuizRunView(kind: .family)))
            try picture(tag + "-end", size, dress(QuizFamilyEndView(end: end)))
            try picture(tag + "-topic", size, dress(QuizTopicView(topic: .fiqh, done: nil)))
            try picture(tag + "-mastery", size, dress(QuizPage { QuizMasteryCard(state: quiz.state, goals: quiz.bank?.goals ?? [:], prefs: model.prefs); QuizFamilyCard() }))
            try picture(tag + "-sheet", size, dress(QuizFamilySheet()))
        }
        let q = all[20], seen = VStack(spacing: 14) {
            QuizQuestionCard(question: q, prefs: model.prefs, back: true)
            QuizVerdict(answer: QuizAnswer(question: q, chosen: q.answer), prefs: model.prefs, back: true)
        }
        try picture("back", CGSize(width: 402, height: 420), seen.padding().environment(\.layoutDirection, .rightToLeft))
        try pages("pad", pad, .large, .regular)
        try pages("big", phone, .accessibility3, .compact)
    }
}
