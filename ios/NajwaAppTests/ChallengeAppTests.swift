import XCTest
import PDFKit
import SwiftUI
import WidgetKit
import NajwaCore
@testable import Najwa

/// The challenge, its certificate, the Lock Screen's designs and the changing adhkar, as the app itself holds them.
@MainActor final class ChallengeAppTests: XCTestCase {
    private func bank() throws -> QuizBank { try XCTUnwrap(QuizBank.inNajwa()) }
    private func result(_ level: QuizLevel, right: Int, of total: Int, name: String = "محمد بن عبدالرحمن") throws -> QuizResult {
        var rng = SeededRandom(9), state = QuizState()
        state.level = level; state.count = total
        let qs = try bank().pick(state, level: level, mushaf: nil, using: &rng)
        XCTAssertEqual(qs.count, total)
        return QuizResult(date: Date(timeIntervalSince1970: 1_798_000_000), level: level, name: name,
                          answers: qs.enumerated().map { i, q in QuizAnswer(question: q, chosen: i < right ? q.answer : (q.answer + 1) % 4) }, seconds: 300)
    }
    func testEveryQuestionIsWholeAndHasItsSource() throws {
        let q = try bank().questions
        XCTAssertGreaterThanOrEqual(q.count, 340)
        for l in QuizLevel.allCases { for t in QuizTopic.allCases { XCTAssertGreaterThanOrEqual(q.filter { $0.level == l && $0.topic == t }.count, 12, "\(l) \(t)") } }
        for x in q {
            XCTAssertTrue(x.isValid && !x.note.isEmpty, x.id)
            XCTAssertNil((x.text + x.options.joined() + x.source).rangeOfCharacter(from: CharacterSet(charactersIn: "0123456789")), x.id)
        }
        XCTAssertEqual(Set(q.map(\.text)).count, q.count, "no question twice")
    }
    /// The certificate alone on the first page, the questions with their sources after it.
    func testCertificateHasTwoPagesForTen() throws {
        for (right, total, pages) in [(10, 10, 2), (3, 10, 2), (17, 20, 3)] {
            let r = try result(.advanced, right: right, of: total)
            let url = try XCTUnwrap(QuizPDF.file(r, prefs: Preferences())), pdf = try XCTUnwrap(PDFDocument(url: url))
            XCTAssertEqual(pdf.pageCount, pages, "\(total) questions")
            let first = try XCTUnwrap(pdf.page(at: 0)).bounds(for: .mediaBox), second = try XCTUnwrap(pdf.page(at: 1)).bounds(for: .mediaBox)
            XCTAssertGreaterThan(first.width, first.height); XCTAssertGreaterThan(second.height, second.width)
            XCTAssertNotNil(QuizPDF.image(r, prefs: Preferences()))
        }
    }
    /// A name with signs a file cannot carry, or none at all, still gives a file.
    func testCertificateFileNameIsSafe() throws {
        for name in ["../../a/b:c", "", String(repeating: "ن", count: 60), "Abdullah Al-Harbi 😀"] {
            let url = try XCTUnwrap(QuizPDF.file(try result(.easy, right: 9, of: 10, name: name), prefs: Preferences()))
            XCTAssertTrue(url.path.hasPrefix(FileManager.default.temporaryDirectory.path) || url.path.contains("/tmp/"), url.path)
            XCTAssertFalse(url.lastPathComponent.contains("/") || url.lastPathComponent.contains(":"))
            XCTAssertNotNil(PDFDocument(url: url))
        }
    }
    func testChallengeIsInTheBackupAndLeavesWithTheRecords() throws {
        let before = QuizStore.load(); defer { QuizModel.shared.restore(before) }
        var s = QuizState(); s.name = "سارة"; s.record(try result(.medium, right: 8, of: 10))
        QuizModel.shared.restore(s)
        let data = try Backup.make(Preferences(), WorshipState(), password: nil)
        QuizModel.shared.restore(QuizState())
        XCTAssertTrue(QuizStore.load().results.isEmpty)
        let a = try Backup.open(data, password: nil, current: Preferences(), worship: WorshipState())
        XCTAssertEqual(a.quiz?.name, "سارة"); XCTAssertEqual(a.quiz?.results.first?.percent, 80)
        XCTAssertNil(try Backup.open(JSONSerialization.data(withJSONObject: ["prefs": [String: Any](), "worship": [String: Any]()]), password: nil, current: Preferences(), worship: WorshipState()).quiz)
    }
    func testLinksOpenTheNewPages() {
        let model = AppModel()
        model.openPath("quiz", nil); XCTAssertEqual(model.tab, .quiz); XCTAssertEqual(model.bar, .learn, "the challenge is inside «بصيرة»")
        model.bar = .home; XCTAssertEqual(model.tab, .home)
        model.bar = .learn; XCTAssertEqual(model.tab, .quiz, "back where it was left"); model.bar = .learn; XCTAssertEqual(model.tab, .learn, "a second touch: the lessons")
        model.bar = .settings; model.bar = .learn; XCTAssertEqual(model.tab, .learn)
        model.openPath("dhikr", nil); XCTAssertEqual(model.tab, .settings); XCTAssertEqual(model.settingsPath, [.dhikr])
        model.openPath("studio", nil); XCTAssertEqual(model.settingsPath, [.lockScreen])
    }
    /// The certificate names what was chosen, whatever its questions happened to be about.
    func testCertificateNamesTheChosenSubjects() throws {
        let r = try result(.easy, right: 9, of: 10), one = QuizResult(date: r.day, level: .easy, name: "", answers: r.answers, seconds: 1, topics: [.quran])
        XCTAssertEqual(one.subjects, [.quran]); XCTAssertEqual(Set(r.subjects), Set(r.answers.map(\.question.topic)))
        let two = QuizResult(date: r.day, level: .easy, name: "", answers: r.answers, seconds: 1, topics: [.fiqh, .quran]); XCTAssertEqual(two.subjects.count, 2)
        for x in [one, two, QuizResult(date: r.day, level: .easy, name: "سارة", answers: r.answers, seconds: 1, topics: Set(QuizTopic.allCases))] {
            let text = try XCTUnwrap(PDFDocument(url: try XCTUnwrap(QuizPDF.file(x, prefs: Preferences())))?.string)
            XCTAssertFalse(text.contains("المختبَر")); XCTAssertEqual(try JSONDecoder().decode(QuizResult.self, from: JSONEncoder().encode(x)), x)
        }
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(one)) as? [String: Any]); old["chosen"] = nil
        XCTAssertNoThrow(try JSONDecoder().decode(QuizResult.self, from: JSONSerialization.data(withJSONObject: old)))
    }
    /// Najwa's own designs have names, and one that was deleted gives way to the first that is left.
    func testDesignsAreFound() {
        var p = Preferences()
        XCTAssertEqual(LockDesign.find("gone", p).id, LockDesign.ready[0].id)
        for d in LockDesign.ready { XCTAssertNotEqual(d.title, "lock_ready_" + d.id) }
        var mine = LockDesign.ready[2]; mine.id = "x1"; mine.name = "تصميمي الأول"; p.lockDesigns = [mine]
        XCTAssertEqual(LockDesign.find("gone", p).id, "x1"); XCTAssertEqual(LockDesign.all(p).first?.title, "تصميمي الأول")
    }
    /// A new dhikr at every minute mark, for two hours, and each one whole in its widget.
    func testDhikrChangesByTheMinute() {
        var p = Preferences(); p.dhikr.minutes = 1; p.dhikr.perDay = 40
        let now = Date(timeIntervalSince1970: 1_798_000_030), m = DhikrClock.moments(from: now, p.dhikr)
        XCTAssertEqual(m.count, 121); XCTAssertEqual(m[1].timeIntervalSince(now), 50); XCTAssertEqual(m[2].timeIntervalSince(m[1]), 60)
        for f in [WidgetFamily.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline] {
            let shown = DhikrEntry.list(m, prefs: p, family: f).map(\.dhikr)
            for d in shown { XCTAssertTrue(DhikrFace.fits(d, f, plan: p.dhikr) || Adhkar.shortDhikr.contains { $0.text == d.text }, "\(f) \(d.text)") }
            let changes = zip(shown, shown.dropFirst()).filter { $0.text != $1.text }.count
            XCTAssertGreaterThan(changes, 90, "\(f) changes \(changes) times in 120")
        }
    }
}
