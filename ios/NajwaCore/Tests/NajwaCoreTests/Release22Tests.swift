import XCTest
@testable import NajwaCore

/// Najwa 1.12: zakat, the woven tafsir, and the circle shared between phones. The same cases as Android's tests.
final class Release22Tests: XCTestCase {
    private let d = CivilDate(year: 2026, month: 12, day: 1)

    func testZakatKaratsNisabAndDue() {
        var i = ZakatInput(); i.gold24 = 10; i.gold22 = 24; i.gold21 = 24; i.gold18 = 24
        XCTAssertEqual(Zakat.pureGold(i), 10 + 22 + 21 + 18, accuracy: 1e-9)
        var p = ZakatInput(); p.goldPrice = 300; p.silverPrice = 4
        XCTAssertEqual(Zakat.nisab(p)!, 595 * 4, accuracy: 1e-9)
        p.basis = .gold; XCTAssertEqual(Zakat.nisab(p)!, 85 * 300, accuracy: 1e-9)
        var c = ZakatInput(); c.cash = 14_000; c.silverPrice = 4
        let r = Zakat.of(c)
        XCTAssertTrue(r.reached); XCTAssertEqual(r.due, 350, accuracy: 1e-9)
        c.cash = 1000; XCTAssertFalse(Zakat.of(c).reached); XCTAssertEqual(Zakat.of(c).due, 0)
        var none = ZakatInput(); none.cash = 1e6
        XCTAssertNil(Zakat.of(none).nisab)
        var debt = ZakatInput(); debt.cash = 10; debt.debts = 50; debt.goldPrice = 1
        XCTAssertEqual(Zakat.of(debt).total, 0)
        var bad = ZakatInput(); bad.cash = .nan; bad.silver = -3; bad.currency = "ABCDEFGHIJ"
        XCTAssertEqual(bad.sanitized().cash, 0); XCTAssertEqual(bad.sanitized().silver, 0); XCTAssertEqual(bad.sanitized().currency.count, 8)
        XCTAssertEqual(Zakat.cleanHawl(1340), 0); XCTAssertEqual(Zakat.cleanHawl(905), 905); XCTAssertEqual(Zakat.cleanHawl(1300), 0)
    }

    func testTheZakatYearIsRemindedOnItsHijriDay() {
        var p = Preferences(); p.zakatHawl = 905
        let start = CivilDate(year: 2026, month: 1, day: 1)
        let hits = (0..<401).map { start.adding(days: $0) }.filter { zakatDue($0, p) }
        XCTAssertEqual(hits.count, 1)
        XCTAssertEqual(Hijri.month(hits[0], offset: p.hijriOffset), 9); XCTAssertEqual(Hijri.day(hits[0], offset: p.hijriOffset), 5)
    }

    func testTafsirFileAndGlosses() {
        let m = Tafsir.parse("# credit\n1|1|نص أول\n2|255|«الله» لا إله غيره\nbad line\n115|1|x\n")
        XCTAssertEqual(m.count, 2); XCTAssertEqual(m[1001], "نص أول")
        let g = Tafsir.glosses("«الحمد لله» جملة خبرية قصد بها الثناء، «رب العالمين» أي مالك جميع الخلق.")
        XCTAssertEqual(g.map(\.phrase), ["الحمد لله", "رب العالمين"])
        XCTAssertEqual(g[0].meaning, "جملة خبرية قصد بها الثناء"); XCTAssertEqual(g[1].meaning, "أي مالك جميع الخلق.")
        let intro = Tafsir.glosses("نزلت في قوم: «قل» يا محمد لهم")
        XCTAssertEqual(intro[0], Gloss("", "نزلت في قوم")); XCTAssertEqual(intro[1].phrase, "قل")
        let pair = Tafsir.glosses("«الرحمن» «الرحيم» أي ذي الرحمة.")
        XCTAssertEqual(pair.count, 2); XCTAssertEqual(pair[0].meaning, pair[1].meaning)
        XCTAssertEqual(Tafsir.glosses("الله أعلم بمراده بذلك."), [Gloss("", "الله أعلم بمراده بذلك.")])
        XCTAssertTrue(Tafsir.glosses("").isEmpty)
        // A verse brought as evidence, and a comparison not in this ayah, stay inside the step they support.
        let evidence = "«مالك يوم الدين» أي الجزاء وهو يوم القيامة، لا ملك ظاهرًا فيه لأحد إلا الله تعالى بدليل «لمن الملك اليوم؟ لله» ومن قرأ مالك فمعناه أو هو موصوف بذلك دائمًا «كغافر الذنب» فصح وقوعه صفة لمعرفة."
        let woven = Tafsir.glosses(evidence) { $0.contains("مالك") }
        XCTAssertEqual(woven.count, 1); XCTAssertEqual(woven[0].phrase, "مالك يوم الدين")
        XCTAssertTrue(woven[0].meaning.contains("بدليل «لمن الملك اليوم؟ لله» ومن قرأ"))
        XCTAssertTrue(woven[0].meaning.hasSuffix("«كغافر الذنب» فصح وقوعه صفة لمعرفة."))
        XCTAssertEqual(Tafsir.glosses(evidence).count, 2)
    }

    private func session(_ day: Int, _ page: Int, _ kind: SessionKind = .new, _ score: Int = 90) -> TahfizSession {
        TahfizSession(date: d.adding(days: day), page: page, kind: kind, score: score, ayat: 10, slips: 0, prompts: 0, seconds: 60)
    }

    func testMergeKeepsEverySessionOnceAndTheBetterPage() {
        let shared = session(0, 604)
        var mine = Student(id: "a", name: "أحمد"); mine.started = d
        mine.sessions = [shared, session(1, 603)]
        mine.pages = [604: PageProgress(rung: 2, due: d.adding(days: 3), sessions: 2, lastScore: 90), 603: PageProgress(rung: 1, due: d.adding(days: 2), sessions: 1, lastScore: 85)]
        mine.slips = [10: 1]
        var theirs = Student(id: "a", name: "أحمد ع"); theirs.started = d.adding(days: -5)
        theirs.sessions = [shared, session(2, 604, .review)]
        theirs.pages = [604: PageProgress(rung: 3, due: d.adding(days: 6), sessions: 3, lastScore: 95), 602: PageProgress(rung: 1, due: d.adding(days: 4), sessions: 1, lastScore: 80)]
        theirs.slips = [10: 3, 11: 1]
        let m = TahfizCircle.merge(mine, theirs)
        XCTAssertEqual(m.name, "أحمد"); XCTAssertEqual(m.sessions.count, 3)
        XCTAssertEqual(m.pages[604]?.rung, 3); XCTAssertNotNil(m.pages[603]); XCTAssertNotNil(m.pages[602])
        XCTAssertEqual(m.slips[10], 3); XCTAssertEqual(m.slips[11], 1); XCTAssertEqual(m.started, d.adding(days: -5))
        XCTAssertEqual(TahfizCircle.merge(m, m), m)
    }

    func testTheOldestWaitingReviewComesFirst() {
        let today = d.adding(days: 10)
        var late = Student(id: "b", name: "بلال"); late.pages = [604: PageProgress(rung: 1, due: d.adding(days: 2), sessions: 1, lastScore: 90)]
        var soon = Student(id: "c", name: "تميم"); soon.pages = [604: PageProgress(rung: 1, due: d.adding(days: 9), sessions: 1, lastScore: 90), 603: PageProgress(rung: 1, due: d.adding(days: 9), sessions: 1, lastScore: 90)]
        let rows = TahfizCircle.today([Student(id: "a", name: "أحمد"), soon, late], today)
        XCTAssertEqual(rows.map(\.student.name), ["بلال", "تميم", "أحمد"])
        XCTAssertEqual(rows[0].overdueDays, 8); XCTAssertEqual(rows[1].due, 2)
    }

    /// The very file Android 1.12 writes (sent from a test phone), read on iPhone and written back the same way.
    func testTheSharedFileIsTheSameOnBothPlatforms() throws {
        let android = #"{"kind":"najwa-hifz","version":1,"student":{"id":"14ce2d44-f511-4dab-bf2c-37b51138da4d","name":"Yusuf","color":0,"direction":"FROM_NAS","newPerWeek":3,"promise":"","promiseAt":0,"started":"2026-12-17","pages":{"604":[2,"2026-12-19",1,100],"603":[2,"2026-12-19",1,96]},"slips":{"6212":1},"sessions":[["2026-12-17",604,"NEW",100,15,0,0,16],["2026-12-17",603,"NEW",96,14,2,0,23],["2026-12-17",604,"LINKS",80,5,1,0,97]]}}"#
        let s = try XCTUnwrap(TahfizCircle.read(Data(android.utf8)))
        XCTAssertEqual(s.name, "Yusuf"); XCTAssertEqual(s.pages.count, 2); XCTAssertEqual(s.pages[603]?.lastScore, 96)
        XCTAssertEqual(s.slips[6212], 1); XCTAssertEqual(s.sessions.count, 3); XCTAssertEqual(s.sessions[2].kind, .links)
        XCTAssertEqual(s.started, CivilDate(year: 2026, month: 12, day: 17))
        XCTAssertEqual(TahfizCircle.read(TahfizCircle.export(s)), s)
        XCTAssertNil(TahfizCircle.read(Data(#"{"kind":"other"}"#.utf8)))
        XCTAssertNil(TahfizCircle.read(Data("not json".utf8)))
    }
}
