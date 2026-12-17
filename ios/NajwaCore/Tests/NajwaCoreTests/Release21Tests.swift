import XCTest
@testable import NajwaCore

/// Najwa 1.11: the family circle's links, forecast, milestones and calendar. The same cases as Android's Release20Test.
final class Release21Tests: XCTestCase {
    private let day = CivilDate(year: 2026, month: 12, day: 16)
    /// Pages 1..3 hold verses 0..9, 10..19, 20..29; verses 0..14 are surah 1, the rest surah 2.
    private let versesOf = { (page: Int) in (page - 1) * 10 ..< page * 10 }
    private let surahOf = { (verse: Int) in verse < 15 ? 1 : 2 }
    private struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 { state = state &* 6364136223846793005 &+ 1442695040888963407; return state }
    }
    private func held(_ pages: Int...) -> Student {
        var s = Student(id: "k", name: "Yusuf", direction: .fromFatihah)
        for p in pages { s.pages[p] = PageProgress(rung: 3, due: day.adding(days: 5), sessions: 2, lastScore: 90) }
        s.started = day.adding(days: -30)
        return s
    }
    private func session(_ back: Int, _ page: Int, _ kind: SessionKind, _ score: Int) -> TahfizSession {
        TahfizSession(date: day.adding(days: -back), page: page, kind: kind, score: score, ayat: 10, slips: 0, prompts: 0, seconds: 60)
    }

    func testLinksStayInsideMemorizedPagesAndSurahs() {
        var s = held(1, 2); s.slips = [12: 3]
        var g = Seeded(state: 7)
        let qs = TahfizLinks.pick(s, versesOf: versesOf, surahOf: surahOf, count: 5, using: &g)
        XCTAssertEqual(qs.count, 5)
        XCTAssertTrue(qs.allSatisfy { $0.answer == $0.cue + 1 && (0...19).contains($0.answer) && surahOf($0.cue) == surahOf($0.answer) })
        XCTAssertFalse(qs.contains { $0.cue == 14 })
        XCTAssertTrue(qs.contains { $0.answer == 12 })
        XCTAssertTrue(TahfizLinks.pick(held(), versesOf: versesOf, surahOf: surahOf).isEmpty)
    }

    func testLinksHealOrCountSlipsAndLeaveTheLadder() {
        var s = held(1, 2); s.slips = [12: 2, 5: 1]
        let after = s.reciteLinks([12: .clean, 5: .clean, 7: .missed], page: 1, today: day, seconds: 60)
        XCTAssertEqual(after.slips, [12: 1, 7: 1])
        XCTAssertEqual(after.pages, s.pages)
        XCTAssertEqual(after.sessions.last?.kind, .links)
        XCTAssertEqual(after.sessions.last?.score, 67)
        XCTAssertTrue(after.linkedToday(day))
        XCTAssertEqual(after.newThisWeek(day), 0)
    }

    func testPaceAndFinishDate() {
        var fresh = Student(id: "k", name: "Yusuf", newPerWeek: 2); fresh.started = day
        XCTAssertEqual(fresh.pace(day), 2)
        XCTAssertEqual(fresh.finishBy(day, left: 10), day.adding(days: 35))
        XCTAssertNil(fresh.finishBy(day, left: 0))
        let sessions = (0..<8).map { session($0 * 3, 600 - $0, .new, 90) }
        var busy = fresh; busy.started = day.adding(days: -40); busy.sessions = sessions
        XCTAssertEqual(busy.pace(day), 2, accuracy: 0.001)
        var faster = busy; faster.sessions = sessions + (0..<8).map { session($0 * 3 + 1, 500 - $0, .new, 96) }
        XCTAssertEqual(faster.pace(day), 4, accuracy: 0.001)
    }

    func testMilestonesFollowTheChildsOrder() {
        let juz = [1...2, 3...3], surahs = [1...1, 1...2, 3...3]
        XCTAssertTrue(TahfizMilestones.of(held(), juzPages: juz, surahPages: surahs).isEmpty)
        let one = held(1), two = held(1, 2)
        XCTAssertEqual(TahfizMilestones.of(one, juzPages: juz, surahPages: surahs), [Milestone(.firstPage), Milestone(.surah, 1)])
        XCTAssertEqual(TahfizMilestones.earned(one, two, juzPages: juz, surahPages: surahs), [Milestone(.surah, 2), Milestone(.juz, 1)])
        let days = (0..<7).map { session($0, 1, .review, 96) }
        var steady = two; steady.sessions = days + days.prefix(3).map { var t = $0; t.page = 2; return t }
        XCTAssertEqual(steady.bestStreak(), 7)
        let got = TahfizMilestones.of(steady, juzPages: juz, surahPages: surahs)
        XCTAssertTrue(got.contains(Milestone(.streak7, 7)) && got.contains(Milestone(.excellent10, 10)))
    }

    func testCalendarKeepsTheBestScoreOfEachDay() {
        var s = held(1)
        s.sessions = [session(0, 1, .review, 70), session(0, 1, .review, 92), session(2, 1, .review, 81)]
        XCTAssertEqual(s.calendar(day, days: 4), [nil, 81, nil, 92])
    }
}
