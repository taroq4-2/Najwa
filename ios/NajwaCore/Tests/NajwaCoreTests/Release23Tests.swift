import XCTest
@testable import NajwaCore

/// What the review's last batch added: tarawih silence, pauses, reminders, the polar estimate and the waking alarm.
final class Release23Tests: XCTestCase {
    private let calc = PrayerCalculator()
    /// The first day of a Hijri month at or after a date.
    private func first(_ month: Int, _ d: Int, _ p: Preferences) -> CivilDate {
        var day = CivilDate(year: 2027, month: 1, day: 1)
        while !(Hijri.month(day, offset: p.hijriOffset) == month && Hijri.day(day, offset: p.hijriOffset) == d) { day = day.adding(days: 1) }
        return day
    }
    func testTarawihLengthensOnlyTheIshaOfRamadan() throws {
        var p = Preferences(); p.ramadanMode = true
        let eve = first(9, 1, p).adding(days: -1), last = first(10, 1, p).adding(days: -1)
        func isha(_ d: CivilDate) throws -> PrayerEvent { try XCTUnwrap(calc.calculate(d, p).events.first { $0.prayer == .isha }) }
        XCTAssertEqual(p.silence(try isha(eve)), p.window(try isha(eve)), "off until chosen")
        p.taraweehSilence = true; p.taraweehSilenceMinutes = 120
        XCTAssertEqual(p.silence(try isha(eve)), 120, "the first tarawih is on the eve")
        XCTAssertEqual(p.silence(try isha(eve.adding(days: -1))), p.window(try isha(eve.adding(days: -1))))
        XCTAssertEqual(p.silence(try isha(last)), p.window(try isha(last)), "no tarawih on the eve of Eid")
        let fajr = try XCTUnwrap(calc.calculate(eve.adding(days: 3), p).events.first { $0.prayer == .fajr })
        XCTAssertEqual(p.silence(fajr), p.window(fajr))
    }
    func testPausesEndByThemselvesAndNeverLastForEver() {
        var p = Preferences(); let now = Date()
        p.silencePausedUntil = now.timeIntervalSince1970 + 3600
        XCTAssertTrue(p.silencePaused(now)); XCTAssertFalse(p.silencePaused(now.addingTimeInterval(3601)))
        p.silencePausedUntil = now.timeIntervalSince1970 + 900 * 86_400; p.adhanMutedUntil = .infinity
        let s = p.sanitized()
        XCTAssertEqual(s.silencePausedUntil, 0); XCTAssertEqual(s.adhanMutedUntil, 0)
    }
    /// Muting silences the adhan's sound; an alarm asked for by name still rings.
    func testMutingTheAdhanLeavesTheAlarms() {
        var p = Preferences(); p.alarmAdhan = true; p.alarmPrayers = Set(Prayer.daily)
        let now = Date(), before = alarmMoments(from: now, prefs: p).count
        p.adhanMutedUntil = now.timeIntervalSince1970 + 30 * 86_400
        XCTAssertGreaterThan(before, 0)
        XCTAssertEqual(alarmMoments(from: now, prefs: p).count, before)
    }
    func testTheWakingAlarmFollowsFajr() throws {
        var p = Preferences(); XCTAssertTrue(wakeMoments(from: Date(), prefs: p).isEmpty)
        p.wakeAlarm = true; p.wakeMinutes = 40
        let day = CivilDate(year: 2027, month: 3, day: 3), noon = day.utcStart.addingTimeInterval(9 * 3600)
        let next = try XCTUnwrap(wakeMoments(from: noon, prefs: p).first)
        XCTAssertEqual(next.timeIntervalSince(try XCTUnwrap(calc.calculate(day.adding(days: 1), p).time(.fajr))), -2400, accuracy: 1)
    }
    func testThePolarEstimateIsAskedForAndNamed() {
        var p = Preferences()
        p.city = City(name: "Tromsø", latitude: 69.65, longitude: 18.96, zone: "Europe/Oslo")
        let june = CivilDate(year: 2027, month: 6, day: 21), march = CivilDate(year: 2027, month: 3, day: 21)
        XCTAssertTrue(calc.calculate(june, p).events.isEmpty)
        let plain = calc.calculate(march, p)
        p.polarEstimate = true
        let d = calc.calculate(june, p)
        XCTAssertTrue(d.complete); XCTAssertEqual(d.warning, "polar_estimate")
        XCTAssertEqual(d.events.map(\.time), d.events.map(\.time).sorted())
        XCTAssertEqual(calc.calculate(march, p), plain, "a day that can be worked out is untouched")
    }
    func testRemindersOfTheirOwnDays() throws {
        var p = Preferences(); p.ramadanMode = true; p.lastTenQiyam = true; p.fitrReminder = true
        func kinds(_ from: CivilDate) -> [(AlertKind, CivilDate)] {
            upcomingAlerts(from: from.utcStart, prefs: p).filter { [.qiyam, .fitr].contains($0.kind) }.map { ($0.kind, CivilDate($0.at, in: p.city.timeZone)) }
        }
        let start = first(9, 1, p)
        XCTAssertTrue(kinds(start).filter { $0.0 == .qiyam && Hijri.day($0.1, offset: p.hijriOffset)! < 21 }.isEmpty, "not before the last ten")
        XCTAssertTrue(kinds(start.adding(days: 21)).contains { $0.0 == .qiyam })
        XCTAssertTrue(kinds(start.adding(days: 25)).contains { $0.0 == .fitr && Hijri.day($0.1, offset: p.hijriOffset) == 28 })
        XCTAssertTrue(kinds(first(1, 5, p)).isEmpty)
    }
    func testAMadeUpPrayerCanBeTakenBack() {
        var s = WorshipState(); let day = CivilDate(year: 2027, month: 1, day: 5)
        s.setQada(3); s.changeQada(-1, day)
        XCTAssertEqual(s.log.qada, 2); s.undoQada(day)
        XCTAssertEqual(s.log.qada, 3); XCTAssertNil(s.qadaDays[day.description])
        s.undoQada(day); XCTAssertEqual(s.log.qada, 3, "nothing more to take back")
    }
    func testCitiesChosenLast() {
        var p = Preferences()
        for i in 0..<6 { p.remember(City(name: "C\(i)", latitude: Double(i) * 5, longitude: 10, zone: "UTC")) }
        p.remember(City(name: "C4", latitude: 20, longitude: 10, zone: "UTC"))
        XCTAssertEqual(p.recentCities.map(\.name), ["C4", "C5", "C3", "C2"])
    }
    func testGuidanceIsNotADhikr() {
        XCTAssertEqual(Adhkar.adhan.compactMap(\.guide).count, 2)
        XCTAssertTrue(Adhkar.items(.morning).allSatisfy { $0.guide == nil })
        XCTAssertTrue(Adhkar.items(.sleep).last?.text.contains("أَسْلَمْتُ نَفْسِي") == true)
    }
}
