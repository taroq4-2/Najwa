import XCTest
@testable import NajwaCore

/// The confirmed sunnah prayers and the family hifz circle: the same rules as Android's Release20Test.
final class Release20Tests: XCTestCase {
    private let day = CivilDate(year: 2026, month: 12, day: 16)

    func testTwelveRakahsInFive() {
        XCTAssertEqual(Ratiba.allCases.reduce(0) { $0 + $1.rakahs }, 12)
        XCTAssertEqual(Ratiba.of(.dhuhr, before: true), .dhuhrBefore)
        XCTAssertNil(Ratiba.of(.asr, before: false))
    }

    func testAllFiveMarkTheDayAndOneLessClearsIt() {
        var log = PrayerLog()
        for r in Ratiba.allCases.dropLast() { log.setRatiba(day, r, true) }
        XCTAssertEqual(log.rawatibRakahs(day), 10)
        XCTAssertFalse(log.sunnah[day.description]?.contains(.rawatib) == true)
        log.setRatiba(day, .ishaAfter, true)
        XCTAssertTrue(log.sunnah[day.description]?.contains(.rawatib) == true)
        XCTAssertEqual(log.rawatibDays(day), 1)
        log.setRatiba(day, .fajrBefore, false)
        XCTAssertFalse(log.sunnah[day.description]?.contains(.rawatib) == true)
        XCTAssertEqual(log.rawatibRakahs(day), 10)
    }

    func testTheOldPillCountsAsAllFive() {
        var log = PrayerLog()
        log.setSunnah(day, .rawatib, true)
        XCTAssertEqual(log.rawatibRakahs(day), 12)
        log.setRatiba(day, .ishaAfter, false)
        XCTAssertEqual(log.rawatibRakahs(day), 10)
        log.setAllRawatib(day, false)
        XCTAssertEqual(log.rawatibRakahs(day), 0)
    }

    func testStreakCountsWholeDays() {
        var log = PrayerLog()
        for i in 0..<3 { log.setAllRawatib(day.adding(days: -i), true) }
        XCTAssertEqual(log.rawatibStreak(day), 3)
        XCTAssertEqual(log.rawatibStreak(day.adding(days: 1)), 3)
    }

    func testRawatibCountOnTheHasanatCounter() {
        var log = PrayerLog()
        log.setRatiba(day, .dhuhrBefore, true)
        let r = WorshipRecorder.rawatib(log, day)
        XCTAssertEqual(r.count, 1)
        XCTAssertEqual(r.first?.count, QuranLetters.fatihah * 4)
    }

    func testRemindersFollowAdhanAndIqama() throws {
        var p = Preferences()
        p.rawatibReminder = true
        let now = CivilDate(year: 2026, month: 12, day: 15).utcStart
        let alerts = upcomingAlerts(from: now, prefs: p, days: 3, limit: 500).filter { $0.kind == .rawatibBefore || $0.kind == .rawatibAfter }
        XCTAssertFalse(alerts.isEmpty)
        for a in alerts {
            let r = try XCTUnwrap(Ratiba.of(a.event.prayer, before: a.kind == .rawatibBefore))
            XCTAssertEqual(a.at, p.ratibaReminder(r, a.event))
        }
        XCTAssertTrue(upcomingAlerts(from: now, prefs: Preferences(), days: 3, limit: 500).allSatisfy { $0.kind != .rawatibAfter })
    }

    /// The day's harvest comes once a day with the rawatib reminders, after the isha prayer and its sunnah.
    func testHarvestComesAfterIshaWithTheRawatib() throws {
        var p = Preferences()
        p.rawatibReminder = true
        let now = CivilDate(year: 2026, month: 12, day: 15).utcStart
        let all = upcomingAlerts(from: now, prefs: p, days: 3, limit: 500)
        let harvest = all.filter { $0.kind == .dayHarvest }
        XCTAssertEqual(harvest.count, 3)
        for h in harvest {
            XCTAssertEqual(h.event.prayer, .isha)
            XCTAssertEqual(h.at, h.event.time.addingTimeInterval(TimeInterval((p.window(h.event) + 60) * 60)))
            let after = try XCTUnwrap(all.first { $0.kind == .rawatibAfter && $0.event.prayer == .isha && $0.event.time == h.event.time })
            XCTAssertGreaterThan(h.at, after.at)
        }
        XCTAssertTrue(upcomingAlerts(from: now, prefs: Preferences(), days: 3, limit: 500).allSatisfy { $0.kind != .dayHarvest })
    }

    func testScoreWeighsEachMark() {
        XCTAssertEqual(TahfizScore.of(Array(repeating: .clean, count: 10)), 100)
        XCTAssertEqual(TahfizScore.of([.missed]), 0)
        XCTAssertEqual(TahfizScore.of([.clean, .hesitation]), 88)
    }

    func testLadderClimbsAndFalls() {
        XCTAssertEqual(TahfizScore.nextRung(0, 100), 2)
        XCTAssertEqual(TahfizScore.nextRung(0, 85), 1)
        XCTAssertEqual(TahfizScore.nextRung(0, 50), 0)
        XCTAssertEqual(TahfizScore.nextRung(3, 96), 4)
        XCTAssertEqual(TahfizScore.nextRung(3, 50), 2)
        XCTAssertEqual(TahfizScore.nextRung(1, 10), 1)
        XCTAssertEqual(TahfizScore.nextRung(Tahfiz.top, 100), Tahfiz.top)
    }

    func testReciteMovesThePageAndRemembersSlips() throws {
        let kid = Student(id: "k", name: "Yusuf")
        XCTAssertEqual(kid.nextNew(), 604)
        let marks: [Int: AyahMark] = [6230: .clean, 6231: .hesitation, 6232: .clean, 6233: .clean]
        let after = kid.recite(604, marks, today: day, seconds: 120)
        let page = try XCTUnwrap(after.pages[604])
        XCTAssertEqual(page.lastScore, 94)
        XCTAssertEqual(page.rung, 1)
        XCTAssertEqual(page.due, day.adding(days: 1))
        XCTAssertEqual(after.slips[6231], 1)
        XCTAssertEqual(after.nextNew(), 603)
        XCTAssertEqual(after.due(day.adding(days: 1)), [604])
        XCTAssertEqual(after.newThisWeek(day), 1)
        XCTAssertEqual(after.weakest(Array(marks.keys)), [6231])
        let failed = after.recite(604, marks.mapValues { _ in .missed }, today: day.adding(days: 1))
        XCTAssertEqual(failed.pages[604]?.rung, 1)
        XCTAssertEqual(failed.sessions.last?.kind, .review)
        XCTAssertEqual(failed.streak(day.adding(days: 1)), 2)
        // Kept and read back whole.
        let back = try JSONDecoder().decode(Student.self, from: JSONEncoder().encode(failed))
        XCTAssertEqual(back, failed)
    }

    func testFromFatihahWalksForward() {
        XCTAssertEqual(Student(id: "a", name: "Maryam", direction: .fromFatihah).nextNew(), 1)
    }

    func testAnOldLogWithoutRawatibStillReads() throws {
        let old = #"{"detail":{},"sunnah":{"2026-12-16":["RAWATIB"]},"qada":0,"excused":[]}"#
        let log = try XCTUnwrap(Tolerant.decode(Data(old.utf8), PrayerLog()))
        XCTAssertEqual(log.rawatibRakahs(day), 12)
    }
}
