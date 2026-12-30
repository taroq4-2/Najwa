import XCTest
@testable import NajwaCore

/// Files with one value spoiled, as a damaged disk, a hand or a newer version would leave them: whatever still opens
/// must be safe to use. A trap here would be the app closing at every launch.
final class DamageTests: XCTestCase {
    private func old(_ name: String) throws -> Any { try JSONSerialization.jsonObject(with: Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "old")))) }
    private static let bad: [Any] = [Int.max, Int.min, -1, 0, 1e300, -0.5, "", "x", "9999-12-31", "2026-02-31", true, NSNull(), [Any](), [String: Any](), [1, "a"], ["a": 1], 86_401, 1_000_000]
    /// Every place in the file (the first three of a list or of a table by days) with every bad value in turn; `step` leaves some out, for speed.
    private func spoiled(_ v: Any, most: Int = .max, step: Int = 23) -> [Any] {
        func each(_ v: Any) -> [(Any) -> Any] {
            var out: [(Any) -> Any] = [{ $0 }]
            if let d = v as? [String: Any] {
                let keys = d.count > 40 && d.keys.allSatisfy({ CivilDate(iso: $0) != nil }) ? Array(d.keys.sorted().suffix(3)) : d.keys.sorted()
                for k in keys { out += each(d[k] as Any).map { put in { x in var n = d; n[k] = put(x); return n } } }
            } else if let a = v as? [Any] { for i in a.indices.prefix(3) { out += each(a[i]).map { put in { x in var n = a; n[i] = put(x); return n } } } }
            return out
        }
        let bad = Self.bad.map { b in (b as? Int).map { min(max($0, -most), most) } ?? b }, all = each(v).dropFirst().flatMap { put in bad.map { (put, $0) } }
        return stride(from: 0, to: all.count, by: step).map { all[$0].0(all[$0].1) }
    }
    private let now = Date(timeIntervalSince1970: 1_798_150_000), day = CivilDate(year: 2026, month: 12, day: 25)

    func testSpoiledSettingsNeverStopTheApp() throws {
        for name in ["prefs112", "prefsmain"] {
            for o in spoiled(try old(name)) {
                guard let p = Preferences.decode(try JSONSerialization.data(withJSONObject: o))?.sanitized() else { continue }
                _ = upcomingAlerts(from: now, prefs: p); _ = stageBoundaries(from: now, prefs: p); _ = timerWindows(from: now, prefs: p); _ = wakeMoments(from: now, prefs: p); _ = alarmMoments(from: now, prefs: p)
                let c = widgetCountdown(now, p); _ = c?.progress(at: now); _ = c?.stage(at: now)
                let zone = p.city.timeZone, m = DhikrDeck.moment(now, p), step = DhikrDeck.step(now, p.dhikr, zone)
                _ = DhikrDeck.at(now, plan: p.dhikr, zone: zone, skip: step, moment: m); _ = DhikrDeck.today(p.dhikr, day: day); _ = DhikrDeck.change(after: now, p.dhikr, zone); _ = DhikrPrayer.moments(from: now, to: now + 86_400, p)
                for d in p.lockDesigns.prefix(3) { let l = LockDay(d.moments, around: now, p); _ = l.changes(after: now, until: now + 86_400); _ = d.wearing(.prayer).facing(.iqama) }
                _ = quizMoment(day, PrayerCalculator().calculate(day, p).prayers, p); _ = SilenceFact.at(now, p, SilenceState(automatic: true)); _ = LockNight(at: now, p)
                XCTAssertEqual(p, try XCTUnwrap(Preferences.decode(JSONEncoder().encode(p))).sanitized())
            }
        }
    }
    func testSpoiledRecordsNeverStopTheApp() throws {
        var p = Preferences(); p.companionSummary = true
        // Four days are enough, and quicker. The largest number of all comes only with a file from elsewhere, which `Backup.clean` mends.
        var whole = try XCTUnwrap(old("worship112") as? [String: Any]), r = try XCTUnwrap(whole["records"] as? [String: Any]); for k in r.keys.sorted().dropLast(4) { r[k] = nil }; whole["records"] = r
        for o in spoiled(whole, most: 1_000_000_000_000) {
            guard var w = Tolerant.decode(try JSONSerialization.data(withJSONObject: o), WorshipState()) else { continue }
            _ = DaySummary.build(w, p, now: now, mushaf: nil); _ = w.memoDue(day); _ = w.finishDate(day); _ = w.quran.resume; _ = w.goal(day); _ = w.fastedInMonth(day, offset: 0)
            for c in AdhkarCategory.allCases { _ = w.done(c, day); _ = w.adhkarStreak(c, day) }
            w.tapTasbeeh(day, after: .isha); w.undoTasbeeh(day); w.addPages(2, day); w.readPage(100, day); w.undoRead(page: 100, day); w.reviewed(5, day, well: true)
            w.setPrayer(day, .asr, .missed); w.setPrayer(day, .asr, .jamaah); w.restart(.evening, day); w.setRemaining(.evening, Adhkar.items(.evening).map { _ in 0 }, day); w.setFasted(day, true)
            if let f = w.families.first { w.readShared(300, day, family: f.id); w.unreadShared(300, day, family: f.id) }
            let d = Adhkar.shortDhikr[0]; _ = w.say(d, moment: nil, plan: p.dhikr, day: day)
        }
    }
    func testASpoiledChallengeNeverStopsTheApp() throws {
        var rng = SeededRandom(13)
        let whole = try old("quizmain"), first = try XCTUnwrap(Tolerant.decode(JSONSerialization.data(withJSONObject: whole), QuizState())).sanitized(), now = try JSONSerialization.jsonObject(with: JSONEncoder().encode(first))
        let bank = QuizBank(first.results.flatMap { $0.answers.map(\.question) })
        for start in [whole, now] {
            for o in spoiled(start) {
                guard var s = Tolerant.decode(try JSONSerialization.data(withJSONObject: o), QuizState())?.sanitized() else { continue }
                _ = s.mastery(bank.goals); _ = s.streak(day); _ = QuizWeek.build(s, day, zone: .current); s.issueCompletions(at: self.now); _ = s.completions.map(\.percent); _ = s.results.map { ($0.serial, $0.grade) }
                let q = bank.pick(s, level: .medium, mushaf: nil, using: &rng)
                s.record(QuizResult(date: self.now, level: .medium, name: s.name, answers: q.map { QuizAnswer(question: $0, chosen: 0) }, seconds: 5)); s.saw(["a", "b"])
                XCTAssertLessThanOrEqual(s.results.count, 100)
            }
        }
    }
}
