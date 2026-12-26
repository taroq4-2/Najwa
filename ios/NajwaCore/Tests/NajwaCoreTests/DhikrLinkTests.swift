import XCTest
@testable import NajwaCore

/// One dhikr, from the widget to its page, the tasbeeh and the changing adhkar.
final class DhikrLinkTests: XCTestCase {
    private let zone = TimeZone(identifier: "Asia/Riyadh")!
    private let day = CivilDate(iso: "2026-12-25")!
    private let tahlil = "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ، وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ"
    private var every: [Dhikr] { Adhkar.quranDuas + Adhkar.sunnahDuas + Adhkar.shortDhikr + AdhkarCategory.allCases.flatMap(Adhkar.items) }
    private func timed() throws -> Dhikr { try XCTUnwrap(Adhkar.morning.first { $0.text.hasPrefix("اللَّهُمَّ بِكَ أَصْبَحْنَا") }) }

    /// Whatever the widget shows, its link leads back to those very words with their source.
    func testEveryDhikrIsFoundByItsLink() {
        for d in every where d.guide == nil {
            XCTAssertTrue(d.key.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber) }, d.key)
            let back = DhikrPlan().linked(d.key)
            XCTAssertEqual(back?.isSame(d.text), true, d.text); XCTAssertFalse(back?.source.isEmpty ?? true)
        }
        // Two different adhkar never share a link, and the two spellings of one do.
        XCTAssertEqual(Set(every.map(\.key)).count, Set(every.map { Dhikr.plain($0.text) }).count)
        XCTAssertEqual(Dhikr.key(tahlil), Dhikr.key(WorshipRecorder.tahlil)); XCTAssertNotEqual(tahlil, WorshipRecorder.tahlil)
        XCTAssertNil(DhikrPlan().linked("nothing")); XCTAssertNil(DhikrPlan().linked(""))
        for d in every where d.guide != nil { XCTAssertNil(Adhkar.entry(d.text), "what to do is not a dhikr") }
    }
    /// The link is the same on every phone and every run: a widget drawn by an older version still opens it.
    func testLinksDoNotChange() { XCTAssertEqual(Dhikr.key("الْحَمْدُ لِلَّهِ"), Dhikr.hash("الْحَمْدُ  لِلَّهِ،")); XCTAssertEqual(Dhikr.hash("a"), String(0xAF63_DC4C_8601_EC8C as UInt64, radix: 36)) }
    func testThePersonsOwnWordsAreFoundAndNotWritten() {
        var p = DhikrPlan(); p.own = ["دعائي لأمي"]
        XCTAssertEqual(p.linked(Dhikr.key("دعائي لأمي")), Dhikr("دعائي لأمي", 1, "")); XCTAssertFalse(Dhikr.key("دعائي لأمي").contains("دعائي"))
        XCTAssertNil(DhikrPlan().linked(Dhikr.key("دعائي لأمي")))
    }
    func testThePageOfTheHourGivesItsCount() {
        let words = "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ"
        XCTAssertEqual(DhikrPlan().linked(Dhikr.key(words), now: [.morning])?.count, 100); XCTAssertEqual(DhikrPlan().linked(Dhikr.key(words))?.count, 1)
    }

    // MARK: Counted once

    func testCountedInThePageOfTheHourThenOnTheTasbeeh() throws {
        var s = WorshipState(); let words = "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ", at = try XCTUnwrap(Adhkar.morning.firstIndex { $0.text == words })
        XCTAssertEqual(s.counter(words, now: [.morning], day), .page(DhikrPlace(.morning, at)))
        var left = s.remaining(.morning, day); left[at] = 0
        s.setRemaining(.morning, left, day)
        // Finished there, more of it goes to the tasbeeh, and what was recorded stays one record.
        XCTAssertEqual(s.counter(words, now: [.morning], day), .tasbeeh(words))
        XCTAssertEqual(s.records[day.description]?.filter { $0.action == Act.tasbihBihamdihi }.map(\.count), [100])
        // A dhikr of another hour that is not for the tasbeeh leads to its own page; a dua of the Quran is only read.
        XCTAssertEqual(s.counter(try timed().text, now: [.evening], day), .page(DhikrPlace(.morning, 5)))
        XCTAssertNil(s.counter(Adhkar.quranDuas[0].text, now: [.morning], day)); XCTAssertNil(s.counter("كلماتي", now: [.morning], day))
    }
    /// After another prayer its adhkar begin again, as their page does when it is opened.
    func testAfterEachPrayerItsAdhkarBeginAgain() {
        var s = WorshipState(); let words = "الْحَمْدُ لِلَّهِ", p = Adhkar.places(words).first { $0.category == .after }!
        s.setRemaining(.after, Adhkar.afterPrayer.map { _ in 0 }, day, current: .fajr)
        XCTAssertEqual(s.left(p, day, current: .fajr), 0); XCTAssertEqual(s.counter(words, now: [.after], day, current: .fajr), .tasbeeh(words))
        XCTAssertEqual(s.left(p, day, current: .dhuhr), 33); XCTAssertEqual(s.counter(words, now: [.after], day, current: .dhuhr), .page(p))
        XCTAssertEqual(s.left(DhikrPlace(.ruqyah, 0), day, current: nil), 1); XCTAssertEqual(s.left(DhikrPlace(.ruqyah, 999), day, current: nil), 0)
    }
    func testTheTasbeehCountsTheVeryDhikrOnce() {
        var s = WorshipState(); s.tasbeeh.choose(tahlil); s.tasbeeh.target = 100
        XCTAssertEqual(s.tasbeeh.currentWords, tahlil); XCTAssertTrue(s.tasbeeh.counts(WorshipRecorder.tahlil))
        for _ in 0..<40 { s.tapTasbeeh(day) }
        s.tasbeeh.choose(tahlil); XCTAssertEqual(s.tasbeeh.count, 40, "opened again, the count goes on")
        for _ in 0..<60 { s.tapTasbeeh(day) }
        XCTAssertEqual(s.records[day.description]?.map(\.action), [Act.tahlil]); XCTAssertEqual(s.records[day.description]?.first?.count, 100)
        XCTAssertEqual(s.tasbeeh.total, 100); XCTAssertEqual(s.left(.morning, day), Adhkar.morning.count, "no page is touched")
        s.undoTasbeeh(day); XCTAssertEqual(s.records[day.description]?.count ?? 0, 0); XCTAssertEqual(s.tasbeeh.count, 99)
        // One of its seven phrases stays the phrase it was, and is recorded as before.
        s.tasbeeh.choose("سُبْحَانَ اللَّهِ"); XCTAssertNil(s.tasbeeh.words); XCTAssertEqual(s.tasbeeh.phrase, 0); XCTAssertEqual(s.tasbeeh.count, 0)
        s.tasbeeh.target = 33; for _ in 0..<33 { s.tapTasbeeh(day) }
        XCTAssertEqual(s.records[day.description]?.map(\.action), [Act.tasbih])
        s.tasbeeh.choose(Adhkar.quranDuas[0].text); XCTAssertEqual(s.tasbeeh.phrase, 0, "a dua is not counted there")
    }
    func testTasbeehSavedBeforeReads() throws {
        var s = WorshipState(); s.tasbeeh.phrase = 5; s.tasbeeh.count = 7
        let data = try JSONEncoder().encode(s)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("\"words\""))
        XCTAssertEqual(try JSONDecoder().decode(WorshipState.self, from: data).tasbeeh.currentWords, "سُبْحَانَ اللَّهِ وَبِحَمْدِهِ")
    }

    // MARK: In and out of the changing adhkar

    func testAnyDhikrGoesInAndOut() {
        for start in [DhikrPlan(), { var p = DhikrPlan(); p.sources = []; p.moment = false; return p }()] {
            for d in every where d.guide == nil {
                var p = start
                p.putIn(d.text); XCTAssertTrue(p.shows(d.text).on, d.text)
                p.takeOut(d.text); XCTAssertEqual(p.shows(d.text), .no, d.text)
                p.putIn(d.text); XCTAssertTrue(p.shows(d.text).on, d.text)
                XCTAssertEqual(p.sanitized(), p, d.text)
            }
        }
    }
    /// What is said to be in is really shown, and what is out is not.
    func testWhatIsSaidIsWhatIsShown() throws {
        let start = Date(timeIntervalSince1970: 1_798_000_020), sleep = "بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا"
        func shown(_ p: DhikrPlan, _ m: DhikrMoment?) -> [Dhikr] { (0..<240).map { DhikrDeck.at(start.addingTimeInterval(Double($0) * 60), plan: p, zone: zone, moment: m) } }
        var p = DhikrPlan(); p.putIn(sleep)
        XCTAssertEqual(p.shows(sleep), .daily); XCTAssertEqual(p.picked, [sleep])
        let mine = try XCTUnwrap(shown(p, nil).first { $0.text == sleep }, "chosen today, seen today")
        XCTAssertEqual(mine.source, "عند النوم · البخاري", "it says when it is said")
        XCTAssertEqual(DhikrDeck.today(p, day: day).count, p.perDay + 1, "beyond the number")
        p.takeOut(sleep); XCTAssertFalse(shown(p, nil).contains { $0.text == sleep }); XCTAssertEqual(p, DhikrPlan())
        // One of the morning's, taken out: gone from its moment too.
        let words = "رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ ﷺ نَبِيًّا"
        XCTAssertEqual(p.shows(words), .moment([.morning, .evening])); XCTAssertTrue(shown(p, .morning).contains { $0.text == words })
        p.takeOut(words); XCTAssertFalse(shown(p, .morning).contains { $0.text == words })
        // Nothing left but what was chosen by hand.
        p = DhikrPlan(); p.sources = []; p.moment = false; p.putIn(sleep)
        XCTAssertEqual(Set(shown(p, nil).map(\.text)), [sleep])
    }
    /// «We have reached the morning» is never shown in the evening, even when chosen by hand; and it does not crowd out the rest.
    func testWordsOfTheMorningComeInTheMorningAlone() throws {
        let start = Date(timeIntervalSince1970: 1_798_000_020), d = try timed()
        var p = DhikrPlan(); p.moment = false; p.putIn(d.text)
        XCTAssertEqual(p.shows(d.text), .moment([.morning]))
        func shown(_ m: DhikrMoment?) -> [Dhikr] { (0..<220).map { DhikrDeck.at(start.addingTimeInterval(Double($0) * 60), plan: p, zone: zone, moment: m) } }
        XCTAssertFalse(shown(nil).contains(d)); XCTAssertFalse(shown(.evening).contains(d))
        let morning = shown(.morning), n = morning.filter { $0 == d }.count
        XCTAssertGreaterThan(n, 10); XCTAssertLessThan(n, 30)
        for (a, b) in zip(morning, morning.dropFirst()) { XCTAssertNotEqual(a, b) }
        XCTAssertEqual(Set(morning.map(\.id)).count, p.perDay + 1, "the day's own all come")
    }
    func testAPlanFromElsewhereIsMended() throws {
        var p = Preferences(); p.dhikr.picked = ["كلام لا تعرفه نجوى", "سُبْحَانَ اللَّهِ", "سُبْحَانَ  اللَّهِ"]
        XCTAssertEqual(p.sanitized().dhikr.picked, ["سُبْحَانَ اللَّهِ"])
        // A plan saved before this version keeps its choices.
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(Preferences())) as? [String: Any]), plan = try XCTUnwrap(old["dhikr"] as? [String: Any])
        plan["picked"] = nil; plan["perDay"] = 7; old["dhikr"] = plan
        let read = try XCTUnwrap(Preferences.decode(JSONSerialization.data(withJSONObject: old)))
        XCTAssertEqual(read.dhikr.perDay, 7); XCTAssertEqual(read.dhikr.picked, [])
    }
}
