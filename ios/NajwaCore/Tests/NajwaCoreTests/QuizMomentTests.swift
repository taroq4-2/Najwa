import XCTest
@testable import NajwaCore

/// The challenge beside the rest of the day: its reminder keeps clear of prayer, and its week is told apart.
final class QuizMomentTests: XCTestCase {
    private let riyadh = Preferences().city
    private func city(_ name: String, _ lat: Double, _ lon: Double, _ zone: String) -> City { City(name: name, latitude: lat, longitude: lon, zone: zone) }

    func testTheReminderIsOffUntilAskedFor() throws {
        XCTAssertFalse(Preferences().quizReminder); XCTAssertFalse(Preferences().anyReminder)
        let now = CivilDate(year: 2026, month: 12, day: 15).utcStart
        XCTAssertTrue(upcomingAlerts(from: now, prefs: Preferences(), days: 5, limit: 500).allSatisfy { $0.kind != .quiz })
        // Settings kept before there was such a reminder open as they were.
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(Preferences())) as? [String: Any])
        old["quizReminder"] = nil; old["quizReminderAt"] = nil
        let p = try XCTUnwrap(Preferences.decode(JSONSerialization.data(withJSONObject: old), limit: 1 << 20))
        XCTAssertFalse(p.quizReminder); XCTAssertEqual(p.quizReminderAt, 17 * 60)
        var wild = Preferences(); wild.quizReminderAt = 90_000
        XCTAssertEqual(wild.sanitized().quizReminderAt, 1439)
    }

    /// Whatever minute is chosen, in any season: never from ten minutes before an adhan until its silence has ended, and on its own day.
    func testItNeverComesDuringAPrayerOrItsSilence() {
        for c in [riyadh, city("London", 51.5, -0.12, "Europe/London"), city("Jakarta", -6.2, 106.8, "Asia/Jakarta"), city("Oslo", 59.9, 10.75, "Europe/Oslo")] {
            var p = Preferences(); p.city = c; p.quizReminder = true
            var none = 0, all = 0
            for month in 1...12 {
                let day = CivilDate(year: 2026, month: month, day: 21)
                let events = (-1...1).flatMap { PrayerCalculator().calculate(day.adding(days: $0), p).prayers }
                for minute in stride(from: 0, to: 1440, by: 7) {
                    p.quizReminderAt = minute; all += 1
                    guard let at = quizMoment(day, events, p) else { none += 1; continue }
                    XCTAssertEqual(CivilDate(at, in: c.timeZone), day, "\(c.name) \(month) \(minute)")
                    for e in events { XCTAssertFalse(at >= e.time.addingTimeInterval(-600) && at < e.time.addingTimeInterval(Double(p.silence(e)) * 60), "\(c.name) \(month) \(minute) \(e.prayer)") }
                }
            }
            XCTAssertLessThan(none, all / 50, c.name)
        }
    }
    func testAFreeMinuteIsKeptAsChosen() throws {
        var p = Preferences(); p.quizReminder = true
        let day = CivilDate(year: 2026, month: 12, day: 15), events = PrayerCalculator().calculate(day, p).prayers
        var cal = Calendar(identifier: .gregorian); cal.timeZone = p.city.timeZone
        p.quizReminderAt = 10 * 60
        let free = try XCTUnwrap(quizMoment(day, events, p)), t = cal.dateComponents([.hour, .minute], from: free)
        XCTAssertEqual([t.hour, t.minute], [10, 0])
        // Chosen at the very adhan of Maghrib: five minutes after its silence.
        let maghrib = try XCTUnwrap(events.first { $0.prayer == .maghrib }), m = cal.dateComponents([.hour, .minute], from: maghrib.time)
        p.quizReminderAt = (m.hour ?? 0) * 60 + (m.minute ?? 0)
        XCTAssertEqual(try XCTUnwrap(quizMoment(day, events, p)), maghrib.time.addingTimeInterval(Double(p.silence(maghrib)) * 60 + 300))
    }

    /// Once a day when there is room; with every reminder on, the prayers lose nothing and the next two questions are still asked.
    func testItFitsBesideThePrayers() {
        let now = CivilDate(year: 2026, month: 12, day: 15).utcStart
        var p = Preferences(); p.quizReminder = true
        let some = upcomingAlerts(from: now, prefs: p, days: 5, limit: 500).filter { $0.kind == .quiz }
        XCTAssertGreaterThanOrEqual(some.count, 4); XCTAssertEqual(Set(some.map(\.id)).count, some.count)
        p.adhanNotifications = true; p.iqamaNotifications = true; p.preAdhanMinutes = 10; p.fridayReminder = true; p.adhkarReminders = true; p.wirdReminder = true
        p.weeklySummary = true; p.kahfReminder = true; p.fastingReminders = true; p.qiyamReminder = true; p.duhaReminder = true; p.sunriseReminder = true; p.sleepReminder = true; p.rawatibReminder = true
        let with = upcomingAlerts(from: now, prefs: p)
        p.quizReminder = false
        let without = upcomingAlerts(from: now, prefs: p)
        XCTAssertLessThanOrEqual(with.count, maxPendingNotifications)
        XCTAssertGreaterThanOrEqual(with.filter { $0.kind == .quiz }.count, 2)
        XCTAssertEqual(with.filter { $0.kind == .adhan }.map(\.id), without.filter { $0.kind == .adhan }.map(\.id))
        XCTAssertEqual(with.filter { $0.kind == .friday }.map(\.id), without.filter { $0.kind == .friday }.map(\.id))
        // The question takes two places at most from what is furthest away.
        XCTAssertLessThanOrEqual(Set(without.filter { $0.kind != .renew }.map(\.id)).subtracting(with.map(\.id)).count, 2)
    }

    /// With the adhan and the iqama alone, more than iOS's places already: neither loses one to the question, in any month.
    func testNoPrayerAlertGivesWayToTheQuestion() {
        for month in 1...12 { for reminders in [false, true] {
            let now = CivilDate(year: 2026, month: month, day: 15).utcStart
            var p = Preferences(); p.adhanNotifications = true; p.iqamaNotifications = true; p.fridayReminder = true
            if reminders { p.preAdhanReminder = true; p.adhkarReminders = true; p.wirdReminder = true; p.rawatibReminder = true; p.logCheckIn = true; p.kahfReminder = true }
            for alarm in [false, true] {
                p.alarmAdhan = alarm; p.quizReminder = false
                let without = upcomingAlerts(from: now, prefs: p); p.quizReminder = true
                let with = upcomingAlerts(from: now, prefs: p), kinds: [AlertKind] = [.adhan, .iqama, .friday, .preAdhan]
                XCTAssertEqual(with.filter { kinds.contains($0.kind) }.map(\.id), without.filter { kinds.contains($0.kind) }.map(\.id), "\(month)")
                XCTAssertGreaterThanOrEqual(with.filter { $0.kind == .quiz }.count, 2); XCTAssertEqual(with.filter { $0.kind == .renew }.count, 1)
                XCTAssertLessThanOrEqual(with.count, reminders ? maxPendingNotifications : maxPendingNotifications + 2)
            }
        } }
    }

    func testTheWeekOfTheChallenge() {
        let zone = riyadh.timeZone, day = CivilDate(year: 2026, month: 12, day: 15)
        XCTAssertTrue(QuizWeek.build(QuizState(), day, zone: zone).isEmpty)
        var s = QuizState()
        for (back, right) in [(0, true), (1, false), (6, true), (7, true)] { s.daily[day.adding(days: -back).description] = right }
        let q = QuizQuestion(id: "x", topic: .fiqh, level: .easy, text: "؟", options: ["أ", "ب", "ج", "د"], answer: 0, source: "م")
        func test(_ back: Int, _ right: Int) -> QuizResult {
            QuizResult(date: day.adding(days: -back).utcStart.addingTimeInterval(43_200), level: .easy, name: "", answers: (0..<10).map { QuizAnswer(question: q, chosen: $0 < right ? 0 : 1) }, seconds: 60)
        }
        s.results = [test(0, 7), test(3, 9), test(9, 10)]
        XCTAssertEqual(QuizWeek.build(s, day, zone: zone), QuizWeek(answered: 3, right: 2, tests: 2, best: 90))
    }
}
