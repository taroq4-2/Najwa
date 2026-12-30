import XCTest
@testable import NajwaCore

/// Questions about a surah, and about the pages being memorised.
final class MushafQuizTests: XCTestCase {
    private static let root: URL = { var u = URL(fileURLWithPath: #filePath); for _ in 0..<4 { u.deleteLastPathComponent() }; return u }()
    private static let mushaf = Mushaf(folder: root.deletingLastPathComponent().appendingPathComponent("app/src/main/assets/quran"))!
    private static let bank = QuizBank(file: root.appendingPathComponent("Najwa/quiz.json"))!
    private var m: Mushaf { Self.mushaf }
    private var bank: QuizBank { Self.bank }

    func testOnlySurahsWithEnoughAreOffered() {
        let offered = MushafQuiz.surahs(bank, m)
        for n in [1, 2, 18, 36, 67, 78, 114] { XCTAssertTrue(offered.contains(n), "\(n)") }
        // Four short verses, or long ones with nothing written about them: no challenge at all rather than a poor one.
        for n in [103, 108, 110, 112, 60, 65] { XCTAssertFalse(offered.contains(n), "\(n)") }
        for n in 1...114 {
            var rng = SeededRandom(UInt64(n))
            let q = MushafQuiz.ask(surah: n, bank, m, seen: [], using: &rng)
            guard offered.contains(n) else { XCTAssertTrue(q.isEmpty, "\(n)"); continue }
            XCTAssertTrue((MushafQuiz.least...MushafQuiz.most).contains(q.count), "\(n): \(q.count)")
            XCTAssertEqual(Set(q.map(\.id)).count, q.count); XCTAssertTrue(q.allSatisfy(\.isValid))
            XCTAssertGreaterThanOrEqual(q.filter(\.restsOnVerse).count, MushafQuiz.least, "\(n)")
            let s = m.surahs[n - 1]
            for x in q {
                XCTAssertNotEqual(x.options[x.answer], s.name, x.id)
                guard x.id.hasPrefix("m-") else { XCTAssertEqual(x.sura, n, x.id); continue }
                if x.id.hasPrefix("m-v") {
                    let aya = Int(x.verse!.split(separator: ":")[1])!, i = s.start + aya - 1
                    XCTAssertEqual(x.sura, n); XCTAssertEqual(x.options[x.answer], m.verses[i].text); XCTAssertEqual(x.quote, m.verses[i - 1].text)
                    // Every other choice is a verse of the same surah, as it is, and none could also be right.
                    XCTAssertEqual(m.verses[s.start..<s.start + s.verses].filter { $0.text == x.quote }.count, 1, x.id)
                    XCTAssertTrue(x.options.allSatisfy { o in m.verses[s.start..<s.start + s.verses].contains { $0.text == o } }, x.id)
                }
            }
        }
        var rng = SeededRandom(1)
        XCTAssertTrue(MushafQuiz.ask(surah: 0, bank, m, seen: [], using: &rng).isEmpty); XCTAssertTrue(MushafQuiz.ask(surah: 115, bank, m, seen: [], using: &rng).isEmpty)
    }
    func testWhatWasNotAskedComesFirst() {
        var rng = SeededRandom(4), s = QuizState(), ids = Set<String>()
        for _ in 0..<2 { for q in MushafQuiz.ask(surah: 2, bank, m, seen: s.seen, using: &rng) { if q.restsOnVerse { XCTAssertTrue(ids.insert(q.id).inserted, q.id) }; s.note(QuizAnswer(question: q, chosen: q.answer)) } }
        // The meanings of al-Baqarah are written: they are most of what is asked about it.
        XCTAssertGreaterThanOrEqual(ids.filter { !$0.hasPrefix("m-") }.count, 10)
    }
    func testMemorisedPagesAskOnlyAboutThemselves() {
        XCTAssertFalse(MushafQuiz.enough([], m)); XCTAssertFalse(MushafQuiz.enough([0, 605, -3], m)); XCTAssertFalse(MushafQuiz.enough([48], m), "one long verse")
        let pages: Set<Int> = [582, 583]
        XCTAssertTrue(MushafQuiz.enough(pages, m))
        var rng = SeededRandom(8)
        let q = MushafQuiz.ask(pages: pages, m, seen: [], using: &rng)
        XCTAssertEqual(q.count, 10)
        for x in q { let p = x.verse!.split(separator: ":").compactMap { Int($0) }; XCTAssertTrue(pages.contains(m.page(ofVerse: m.surahs[p[0] - 1].start + p[1] - 1)), x.id) }
        XCTAssertTrue(MushafQuiz.ask(pages: [48], m, seen: [], using: &rng).isEmpty)
    }
    /// A little more often, never more than that, and never outside the level or the subjects.
    func testMemorisedSurahsComeUpGently() {
        var with = 0, without = 0, s = QuizState(); s.count = 20
        for k in 0..<12 {
            var a = SeededRandom(UInt64(k)), b = SeededRandom(UInt64(k))
            let q = bank.pick(s, level: .easy, mushaf: m, favour: [2, 78], using: &a), plain = bank.pick(s, level: .easy, mushaf: m, using: &b)
            XCTAssertEqual(q.count, 20); XCTAssertEqual(Set(q.map(\.id)).count, 20); XCTAssertTrue(q.allSatisfy { $0.level == .easy }); XCTAssertEqual(Set(q.map(\.topic)), Set(QuizTopic.allCases))
            XCTAssertEqual(q.filter { $0.id.hasPrefix("m-") }.count, 6)
            let n = q.filter { [2, 78].contains($0.sura ?? 0) }.count
            XCTAssertLessThanOrEqual(n, 12, "most of the test is about everything else")
            with += n; without += plain.filter { [2, 78].contains($0.sura ?? 0) }.count
        }
        XCTAssertGreaterThan(with, without)
        s.topics = [.seerah]; var rng = SeededRandom(2)
        XCTAssertTrue(bank.pick(s, level: .easy, mushaf: m, favour: [2], using: &rng).allSatisfy { $0.topic == .seerah })
    }
    /// The opening of a surah whose number is asked for is no verse to go back to.
    func testVersesWorthGoingBackTo() {
        func q(_ id: String, _ v: String?) -> QuizQuestion { QuizQuestion(id: id, topic: .quran, level: .easy, text: "؟", options: ["١", "٢", "٣", "٤"], answer: 0, source: "م", verse: v) }
        XCTAssertTrue(q("qr-1-06", "2:185").restsOnVerse); XCTAssertTrue(q("m-v78:2", "78:3").restsOnVerse); XCTAssertTrue(q("m-s78:2", "78:2").restsOnVerse)
        XCTAssertFalse(q("m-p78", "78:1").restsOnVerse); XCTAssertFalse(q("fq-1-01", nil).restsOnVerse)
        XCTAssertEqual(q("a", "2:185").sura, 2); XCTAssertNil(q("a", "x").sura)
    }
}
