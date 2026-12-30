import XCTest
@testable import NajwaCore

final class LearnTests: XCTestCase {
    private func lesson(_ id: String, _ title: String = "درس", text: String = "كلام قصير") -> Lesson {
        Lesson(id: id, title: title, kid: "للصغير", body: [LearnBlock(text: text, refs: ["4:103/14-20", "muslim:8", "s0"]), LearnBlock(verse: "51:56")], act: "عمل", books: [LearnBook(book: "كتاب", author: "مؤلف", place: "١/٢", url: "https://shamela.ws/book/1")])
    }
    private func library() -> Library {
        Library(doors: [
            LearnDoor(id: "a", title: "باب", line: "س", symbol: "star", branches: [LearnBranch(id: "a.1", title: "فرع", line: "س", lessons: [lesson("a.1.1", "الصلاة"), lesson("a.1.2")]), LearnBranch(id: "a.2", title: "فرع", line: "س", lessons: [lesson("a.2.1", text: "فضل الصَّلاةِ في وقتها")])]),
            LearnDoor(id: "b", title: "باب", line: "س", symbol: "star", branches: [LearnBranch(id: "b.1", title: "فرع", line: "س", lessons: [lesson("b.1.1"), lesson("a.1.1")])]),
            LearnDoor(id: "c", title: "باب", line: "س", symbol: "star", branches: [LearnBranch(id: "c.1", title: "فرع", line: "س", lessons: [Lesson(id: "c.1.1", title: "بلا مصدر", kid: "", body: [LearnBlock(text: "كلام")], act: "")])]),
        ])
    }
    func testReferences() {
        XCTAssertEqual(LearnRef("4:103/14-20"), .verse(sura: 4, from: 103, to: 103))
        XCTAssertEqual(LearnRef("112:1-4"), .verse(sura: 112, from: 1, to: 4))
        XCTAssertEqual(LearnRef("abudawud:4252"), .hadith(book: "abudawud", number: 4252))
        XCTAssertEqual(LearnRef("s2"), .source(2))
        for bad in ["", "115:1", "2:0", "2:5-3", "ahmad:3", "muslim:0", "s", "s-1", "2", "2:3:4", "x:y"] { XCTAssertNil(LearnRef(bad), bad) }
    }
    func testAStatementWithoutItsSourceIsNeverShown() {
        let l = library()
        XCTAssertEqual(l.doors.map(\.id), ["a", "b"], "a door left with nothing sound does not appear")
        XCTAssertEqual(l.order, ["a.1.1", "a.1.2", "a.2.1", "b.1.1"], "an id is kept once")
        XCTAssertFalse(LearnBlock(hadith: "muslim:8").isValid)
        XCTAssertFalse(LearnBlock(text: "كلام", refs: []).isValid)
        XCTAssertNil(LearnBook(book: "", author: "", place: "", url: "http://shamela.ws").page)
        XCTAssertNil(LearnBook(book: "", author: "", place: "", url: "tel:123").page)
    }
    func testTheNextLesson() {
        let l = library(); var s = LearnState(); let day = CivilDate(year: 2026, month: 12, day: 25)
        XCTAssertEqual(l.next(s)?.id, "a.1.1")
        s.last = "a.1.2"
        XCTAssertEqual(l.next(s)?.id, "a.1.2", "one opened and not finished comes first")
        s.finish("a.1.2", day)
        XCTAssertEqual(l.next(s)?.id, "a.2.1")
        s.finish("a.2.1", day)
        XCTAssertEqual(l.next(s)?.id, "a.1.1", "what was passed over in the same door, before another door")
        s.finish("a.1.1", day); XCTAssertEqual(l.next(s)?.id, "b.1.1")
        s.finish("b.1.1", day); XCTAssertNil(l.next(s))
        XCTAssertEqual(l.after("a.1.2")?.id, "a.2.1"); XCTAssertNil(l.after("b.1.1"))
        XCTAssertEqual(l.progress(l.doors[0], s).done, 3); XCTAssertEqual(s.today(day), 4)
    }
    func testSearch() {
        let l = library()
        XCTAssertEqual(l.search("الصلاه").map(\.id), ["a.1.1", "a.2.1"], "with or without vowels, titles first")
        XCTAssertEqual(l.search("  ").count, 0); XCTAssertEqual(l.search("ليس هنا").count, 0)
    }
    func testStateIsKeptAndCleaned() throws {
        var s = LearnState(); s.done = ["a.1.1": "2026-12-25", "x": "bad", "": "2026-12-25"]; s.saved = ["a", "a", "", "b"]; s.last = String(repeating: "x", count: 90); s.kids = true
        let c = s.sanitized()
        XCTAssertEqual(c.done, ["a.1.1": "2026-12-25"]); XCTAssertEqual(c.saved, ["a", "b"]); XCTAssertNil(c.last)
        XCTAssertEqual(Tolerant.decode(try JSONEncoder().encode(c), LearnState()), c)
        XCTAssertEqual(Tolerant.decode(Data(#"{"kids":true,"saved":7}"#.utf8), LearnState())?.kids, true)
    }
    func testPassagesComeFromTheMushafAsTheyAre() throws {
        let m = try XCTUnwrap(Mushaf(folder: assets("quran")))
        XCTAssertEqual(m.passage("112:1"), m.verses[m.surahs[111].start].text)
        XCTAssertEqual(m.passage("112:1-4")?.components(separatedBy: "\u{FD3F}").count, 5)
        let whole = try XCTUnwrap(m.passage("4:103")), part = try XCTUnwrap(m.passage("4:103", words: "3-9"))
        XCTAssertTrue(whole.contains(part)); XCTAssertNotEqual(whole, part)
        XCTAssertNil(m.passage("112:5")); XCTAssertNil(m.passage("112:1", words: "1-40")); XCTAssertNil(m.passage("112:1-2", words: "1-2"))
        // The same count of words as the tool the lessons are checked with (77,430 less the marks that stand alone).
        XCTAssertEqual(m.verses.reduce(0) { $0 + Mushaf.words(of: $1.text).count }, 77_432)
        for v in m.verses { XCTAssertEqual(Mushaf.words(of: v.text).joined(separator: " "), v.text) }
    }
    /// The real lessons, once they are in the app: every reference opens, every verse is there.
    func testTheAppsOwnLessons() throws {
        let file = root.appendingPathComponent("Najwa/learn.json")
        guard Packed.data(file) != nil else { throw XCTSkip("no lessons yet") }
        let l = try XCTUnwrap(Library(file: file)), m = try XCTUnwrap(Mushaf(folder: assets("quran")))
        XCTAssertGreaterThan(l.order.count, 100)
        for id in l.order {
            let x = l.lesson(id)!
            for b in x.body {
                if let v = b.verse { XCTAssertNotNil(m.passage(v, words: b.words), id) }
                for r in (b.refs ?? []) + (b.hadith.map { [$0] } ?? []) {
                    switch LearnRef(r) {
                    case .verse(let s, _, let to): XCTAssertLessThanOrEqual(to, m.surahs[s - 1].verses, id)
                    case .hadith(let book, _): if book != "bukhari", book != "muslim" { XCTAssertNotNil(l.grades[r], "\(id) \(r) has no grade") }
                    case .source(let n): XCTAssertLessThan(n, x.books?.count ?? 0, id)
                    case nil: XCTFail("\(id) \(r)")
                    }
                }
            }
            for b in x.books ?? [] { XCTAssertNotNil(b.page, id) }
        }
    }
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../..").standardizedFileURL }
    private func assets(_ name: String) -> URL { root.appendingPathComponent("../app/src/main/assets/" + name).standardizedFileURL }
}
