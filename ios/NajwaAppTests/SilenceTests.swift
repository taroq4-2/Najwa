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
    func testOnlyTheAlertsOwnAutomationIsBlamedForAMiss() throws {
        let d = try XCTUnwrap(UserDefaults(suiteName: "najwa.tests.answers")); d.removePersistentDomain(forName: "najwa.tests.answers")
        let now = Date()
        // Reaching the mosque at one adhan, asked twice, is one answer; away from any adhan it is none.
        SilenceNote.answered(now, trying: false, near: true, d); SilenceNote.answered(now.addingTimeInterval(20), trying: false, near: true, d)
        SilenceNote.answered(now.addingTimeInterval(9000), trying: false, near: false, d)
        XCTAssertFalse(d.bool(forKey: SilenceNote.byAlertKey))
        SilenceNote.answered(now.addingTimeInterval(20_000), trying: false, near: true, d); SilenceNote.answered(now.addingTimeInterval(30_000), trying: false, near: true, d)
        XCTAssertTrue(d.bool(forKey: SilenceNote.byAlertKey))
        d.removePersistentDomain(forName: "najwa.tests.answers")
        SilenceNote.answered(now, trying: true, near: false, d); XCTAssertTrue(d.bool(forKey: SilenceNote.byAlertKey))
    }
    func testMinutesNeverEndBeforeThePrayer() {
        let now = Date()
        XCTAssertEqual(silenceMinutes(until: now.addingTimeInterval(20 * 60 + 1), now: now), 21)
        XCTAssertEqual(silenceMinutes(until: now.addingTimeInterval(10), now: now), 1)
    }
    /// In Berlin's June Isha and the next Fajr come together in the middle of the night: with Fajr kept out, Isha keeps its silence.
    func testAPrayerKeptOutNeverTakesTheSilenceOfItsNeighbour() throws {
        var p = Preferences(); p.city = City(name: "Berlin", latitude: 52.52, longitude: 13.4, zone: "Europe/Berlin"); p.method = .mwl
        var close = 0
        for k in 0..<40 {
            let day = CivilDate(year: 2026, month: 6, day: 1).adding(days: k), c = PrayerCalculator()
            let isha = try XCTUnwrap(c.calculate(day, p).time(.isha)), fajr = try XCTUnwrap(c.calculate(day.adding(days: 1), p).time(.fajr))
            if abs(fajr.timeIntervalSince(isha)) < 900 { close += 1 }
            p.silencePrayers = [.dhuhr, .asr, .maghrib, .isha]
            XCTAssertEqual(silenceUntil(p, now: isha.addingTimeInterval(4)).timeIntervalSince(isha), Double(p.prayerWindow(.isha)) * 60, accuracy: 1, "\(day)")
            p.silencePrayers = [.fajr, .dhuhr, .asr, .maghrib]
            XCTAssertEqual(silenceUntil(p, now: fajr.addingTimeInterval(4)).timeIntervalSince(fajr), Double(p.prayerWindow(.fajr)) * 60, accuracy: 1, "\(day)")
        }
        XCTAssertGreaterThan(close, 10)
    }
    /// Najwa's own step as Shortcuts runs it, with a noon prayer called `ago` seconds before now.
    private func answer(called ago: Double, asked: [Double]? = nil, trial: [Double]? = nil, note: Double? = nil, _ change: (inout Preferences) -> Void = { _ in }) async throws -> Double {
        let d = SettingsStore.defaults, old = SettingsStore.load(), keys = ["until", "trial", "active", "automation", "automation.lang", "answers", "byalert", "ready", "first", "served", "offered"].map { "najwa.silence." + $0 }
        let kept = keys.map { d.object(forKey: $0) }
        defer { SettingsStore.save(old); for (k, v) in zip(keys, kept) { if let v { d.set(v, forKey: k) } else { d.removeObject(forKey: k) } } }
        keys.forEach(d.removeObject)
        let now = Date(), n = now.timeIntervalSince1970
        var p = Preferences(), utc = Calendar(identifier: .gregorian); utc.timeZone = TimeZone(identifier: "GMT")!
        var o = 12 - utc.component(.hour, from: now); if o < -11 { o += 24 }
        p.city = City(name: "Test", latitude: 10, longitude: Double(o) * 15, zone: o == 0 ? "GMT" : "Etc/GMT" + (o > 0 ? "-\(o)" : "+\(-o)")); p.method = .mwl; p.jumuah = false
        // The noon that is called at the wanted second, to the minute the calculation gives.
        let noon = try XCTUnwrap(PrayerCalculator().calculate(CivilDate(now, in: p.city.timeZone), p).time(.dhuhr))
        p.city.longitude += noon.timeIntervalSince(now.addingTimeInterval(-ago)) / 240
        change(&p); SettingsStore.save(p)
        if let asked { d.set([n + asked[0], n + asked[1]], forKey: "najwa.silence.until") }
        if let trial { d.set([n + trial[0], n + trial[1]], forKey: "najwa.silence.trial") }
        if let note { d.set(n + note, forKey: "najwa.silence.active") }
        let dhuhr = try XCTUnwrap(PrayerCalculator().around(now, p).flatMap(\.events).filter { $0.prayer == .dhuhr }.min { abs($0.time.timeIntervalSince(now)) < abs($1.time.timeIntervalSince(now)) })
        let end = await SilenceMinutesIntent.answer()
        // Minutes from this very adhan to the end given: the prayer's own are thirty.
        return end.timeIntervalSince(dhuhr.time) / 60
    }
    func testARequestOfAMomentAgoNeverAnswersForThePrayer() async throws {
        var m = try await answer(called: 90); XCTAssertEqual(m, 30, accuracy: 0.1)
        // One minute tried, and the shortcut never came back; then the adhan.
        m = try await answer(called: 90, asked: [-300, -240]); XCTAssertEqual(m, 30, accuracy: 0.1)
        m = try await answer(called: 90, asked: [-300, 600]); XCTAssertEqual(m, 30, accuracy: 0.1)
        // Asked for longer than the prayer, it stays longer.
        m = try await answer(called: 90, asked: [-300, 3600]); XCTAssertGreaterThan(m, 60)
        // Asked for after the adhan: as the person wished.
        m = try await answer(called: 150, asked: [-5, 600]); XCTAssertEqual(m, 12.5, accuracy: 0.6)
        // Kept out of the silence, or paused: as asked.
        m = try await answer(called: 90, asked: [-300, 600]) { $0.silencePrayers.remove(.dhuhr) }; XCTAssertEqual(m, 11.5, accuracy: 0.6)
        m = try await answer(called: 90, asked: [-300, 600]) { $0.silencePausedUntil = Date().timeIntervalSince1970 + 86_400 }; XCTAssertEqual(m, 11.5, accuracy: 0.6)
    }
    func testATrialNeverShortensAPrayer() async throws {
        // Alone it is two minutes.
        var m = try await answer(called: 3000, trial: [-30, 120]); XCTAssertEqual(m, 52, accuracy: 0.6)
        // The adhan itself comes while the trial waits.
        m = try await answer(called: 60, trial: [-120, 60]); XCTAssertEqual(m, 30, accuracy: 0.1)
        // Tried while the phone is silent for a prayer.
        m = try await answer(called: 300, trial: [-30, 120], note: 1500); XCTAssertEqual(m, 30, accuracy: 0.6)
    }
}
