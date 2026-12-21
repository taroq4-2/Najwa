import XCTest
import NajwaCore
@testable import Najwa

/// The automation runs Najwa's step at each adhan alert: the end it gives must follow that day's own prayer times.
final class SilenceTests: XCTestCase {
    func testEachAdhanSilencesUntilItsOwnPrayerEnds() {
        var p = Preferences()
        p.prayerMinutes[.isha] = 25; p.iqamaMinutes[.fajr] = 25
        // Two days, so the times move between them.
        let now = Date()
        let events = PrayerCalculator().around(now, p).flatMap(\.events).filter(\.prayer.isPrayer)
        XCTAssertGreaterThanOrEqual(events.count, 10)
        for e in events {
            // The alert arrives at the adhan; the automation runs a few seconds later.
            let until = silenceUntil(p, now: e.time.addingTimeInterval(4))
            let end = e.time.addingTimeInterval(TimeInterval(p.window(e) * 60))
            XCTAssertEqual(until.timeIntervalSince1970, end.timeIntervalSince1970, accuracy: 1, "\(e.prayer) at \(e.time)")
        }
    }
    func testAPrayerKeptOutOfSilenceGivesOneMinute() throws {
        var p = Preferences()
        p.silencePrayers.remove(.asr)
        let asr = try XCTUnwrap(PrayerCalculator().around(Date(), p).flatMap(\.events).first { $0.prayer == .asr })
        let now = asr.time.addingTimeInterval(4)
        XCTAssertEqual(silenceUntil(p, now: now).timeIntervalSince(now), 60, accuracy: 1)
    }
    func testFarFromAnyPrayerGivesOneMinute() throws {
        let p = Preferences()
        let events = PrayerCalculator().around(Date(), p).flatMap(\.events).filter(\.prayer.isPrayer).sorted { $0.time < $1.time }
        // The widest gap between two prayers: its middle is far from both.
        let gap = try XCTUnwrap(zip(events, events.dropFirst()).max { $0.1.time.timeIntervalSince($0.0.time) < $1.1.time.timeIntervalSince($1.0.time) })
        let middle = gap.0.time.addingTimeInterval(gap.1.time.timeIntervalSince(gap.0.time) / 2)
        XCTAssertEqual(silenceUntil(p, now: middle).timeIntervalSince(middle), 60, accuracy: 1)
    }
    func testMinutesNeverEndBeforeThePrayer() {
        let now = Date()
        XCTAssertEqual(silenceMinutes(until: now.addingTimeInterval(20 * 60 + 1), now: now), 21)
        XCTAssertEqual(silenceMinutes(until: now.addingTimeInterval(10), now: now), 1)
    }
}
