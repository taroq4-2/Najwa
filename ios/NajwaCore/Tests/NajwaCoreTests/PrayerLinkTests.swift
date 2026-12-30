import XCTest
@testable import NajwaCore

/// The prayer's own time as the Lock Screen, the changing adhkar and the challenge see it, walked through minute by minute.
final class PrayerLinkTests: XCTestCase {
    private let calculator = PrayerCalculator()
    private let riyadh = City(name: "الرياض", latitude: 24.7136, longitude: 46.6753, zone: "Asia/Riyadh")
    private let london = City(name: "London", latitude: 51.5074, longitude: -0.1278, zone: "Europe/London")
    private func prefs(_ city: City? = nil) -> Preferences {
        var p = Preferences()
        p.city = city ?? riyadh; p.method = .ummAlQura; p.adhanNotifications = true; p.dhikr.minutes = 1
        return p
    }
    private func day(_ iso: String, _ p: Preferences) -> PrayerDay { calculator.calculate(CivilDate(iso: iso)!, p) }
    /// Each minute from midnight to midnight in the city, and one second before and after it.
    private func walk(_ iso: String, _ p: Preferences, _ body: (Date) -> Void) {
        var c = Calendar(identifier: .gregorian); c.timeZone = p.city.timeZone
        let parts = iso.split(separator: "-").compactMap { Int($0) }
        let start = c.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))!, end = c.date(byAdding: .day, value: 1, to: start)!
        var t = start
        while t <= end { body(t.addingTimeInterval(-1)); body(t); body(t.addingTimeInterval(1)); t += 60 }
    }

    // MARK: Whose time it is

    /// Thursday, Friday, the night a clock changes and a day in Ramadan: what the function says is what the times say.
    func testThePrayersTimeMinuteByMinute() {
        var fixed = prefs(); fixed.iqamaClock = [.isha: 23 * 60 + 55]
        for (iso, p) in [("2026-12-24", prefs()), ("2026-12-25", prefs()), ("2027-02-20", prefs()), ("2026-12-24", fixed), ("2027-03-28", prefs(london)), ("2027-06-21", prefs(london))] {
            let all = (-1...1).flatMap { calculator.calculate(CivilDate(iso: iso)!.adding(days: $0), p).prayers }
            XCTAssertEqual(all.count, 15)
            var seen = Set<Prayer>()
            walk(iso, p) { t in
                let want = all.last { e in e.time <= t && t < e.time.addingTimeInterval(Double(max(p.window(e), p.iqama(e))) * 60) }
                let got = PrayerNow.at(t, p, calculator: calculator)
                XCTAssertEqual(got?.event, want, "\(iso) \(t)")
                if let got { seen.insert(got.event.prayer); XCTAssertEqual(got.iqama, got.event.time.addingTimeInterval(Double(p.iqama(got.event)) * 60)); XCTAssertGreaterThanOrEqual(got.end, got.iqama) }
            }
            XCTAssertEqual(seen, Set(Prayer.daily), iso)
        }
    }
    func testBoundariesAreExact() throws {
        let p = prefs(), e = try XCTUnwrap(day("2026-12-24", p).prayers.first { $0.prayer == .asr }), n = PrayerNow(e, p)
        XCTAssertNil(PrayerNow.at(e.time.addingTimeInterval(-1), p))
        XCTAssertEqual(PrayerNow.at(e.time, p), n)
        XCTAssertEqual(PrayerNow.at(n.end.addingTimeInterval(-1), p), n)
        XCTAssertNil(PrayerNow.at(n.end, p))
        // On Friday the khutbah follows the adhan: no wait for an iqama, and an hour of its own.
        let f = try XCTUnwrap(day("2026-12-25", p).prayers.first { $0.prayer == .dhuhr }), j = PrayerNow(f, p)
        XCTAssertEqual(j.iqama, f.time); XCTAssertEqual(j.end.timeIntervalSince(f.time), 3600)
    }
    /// An Isha that runs past midnight belongs to the evening before, before midnight and after it.
    func testPastMidnightAndRecorded() throws {
        var p = prefs(london); p.method = .mwl; p.prayerMinutes[.isha] = 120
        // Its end past midnight, and then its adhan too.
        for (iso, late) in [("2027-04-30", false), ("2027-06-21", true)] {
            let date = CivilDate(iso: iso)!, isha = try XCTUnwrap(day(iso, p).time(.isha)), n = PrayerNow(PrayerEvent(prayer: .isha, time: isha), p)
            XCTAssertEqual(CivilDate(isha, in: p.city.timeZone) != date, late, iso); XCTAssertNotEqual(CivilDate(n.end, in: p.city.timeZone), date, iso)
            var log = PrayerLog(); p.prayerLog = true
            for t in [isha, n.end.addingTimeInterval(-1)] { XCTAssertEqual(PrayerNow.at(t, p, log: log)?.event.time, isha, iso) }
            log.set(date, .isha, .jamaah)
            for t in [isha, n.end.addingTimeInterval(-60)] { XCTAssertNil(PrayerNow.at(t, p, log: log), "recorded, it is over") }
            p.prayerLog = false
            XCTAssertNotNil(PrayerNow.at(n.end.addingTimeInterval(-60), p, log: log), "a log that is off says nothing")
            p.prayerLog = true
            var excused = PrayerLog(); excused.startExcuse(date)
            XCTAssertNil(PrayerNow.at(isha, p, log: excused))
        }
    }
    /// The same instant in another city is another prayer's time, or none.
    func testTravel() throws {
        var p = prefs(); let asr = try XCTUnwrap(day("2026-12-24", p).time(.asr)).addingTimeInterval(60)
        XCTAssertEqual(PrayerNow.at(asr, p)?.event.prayer, .asr)
        let s = SilenceState(automatic: true)
        XCTAssertEqual(SilenceFact.at(asr, p, s), .due(PrayerNow.at(asr, p)!.end))
        p.move(to: london)
        let noon = try XCTUnwrap(day("2026-12-24", p).prayers.first { $0.time > asr })
        XCTAssertNil(PrayerNow.at(asr, p)); XCTAssertEqual(SilenceFact.at(asr, p, s), .next(noon))
        // A silence already given is a fact of the phone, wherever it is.
        XCTAssertEqual(SilenceFact.at(asr, p, SilenceState(until: asr.addingTimeInterval(600), automatic: true)), .on(asr.addingTimeInterval(600)))
    }

    // MARK: The silence

    /// A timeline made at any hour says at every minute after it what is true at that minute.
    func testTheSilencesTimelineIsNeverBehind() throws {
        for iso in ["2026-12-24", "2026-12-25", "2027-03-28"] {
            let p = prefs(iso == "2027-03-28" ? london : nil), first = try XCTUnwrap(day(iso, p).time(.dhuhr))
            for (hour, state) in [(-3.0, SilenceState(automatic: true)), (0.05, SilenceState(until: first.addingTimeInterval(1800), automatic: true, answered: first)), (2, SilenceState()), (5, SilenceState(automatic: true, rests: true))] {
                let from = first.addingTimeInterval(hour * 3600), end = from.addingTimeInterval(12 * 3600)
                let points = [from] + SilenceFact.moments(from: from, to: end, p, state)
                var kinds = Set<String>(), t = from
                while t < end {
                    let shown = SilenceFact.at(points.last { $0 <= t }!, p, state), now = SilenceFact.at(t, p, state)
                    XCTAssertEqual(shown, now, "\(iso) \(t)")
                    kinds.insert(String("\(now)".prefix(3)))
                    t += 60
                }
                if state.automatic, !state.rests { XCTAssertTrue(kinds.contains("due") && kinds.contains("nex")) } else { XCTAssertEqual(kinds, ["off"]) }
                if state.until != nil { XCTAssertTrue(kinds.contains("on(")) }
            }
        }
    }
    func testTheSilenceIsToldHonestly() throws {
        var p = prefs(); let e = try XCTUnwrap(day("2026-12-24", p).prayers.first { $0.prayer == .asr }), end = e.time.addingTimeInterval(Double(p.silence(e)) * 60), on = SilenceState(automatic: true)
        XCTAssertEqual(SilenceFact.at(e.time.addingTimeInterval(-1), p, on), .next(e))
        // The adhan has come and nothing answered yet: its time is told, not a silence nobody has seen.
        XCTAssertEqual(SilenceFact.at(e.time, p, on), .due(end))
        XCTAssertEqual(SilenceFact.at(e.time.addingTimeInterval(30), p, SilenceState(until: end, automatic: true, answered: e.time.addingTimeInterval(4))), .on(end))
        let maghrib = try XCTUnwrap(day("2026-12-24", p).prayers.first { $0.prayer == .maghrib })
        XCTAssertEqual(SilenceFact.at(end, p, SilenceState(until: end, automatic: true, answered: e.time)), .next(maghrib))
        // Ended early by the person: the next one.
        XCTAssertEqual(SilenceFact.at(e.time.addingTimeInterval(300), p, SilenceState(automatic: true, answered: e.time.addingTimeInterval(4))), .next(maghrib))
        // Silenced by hand, without an automation.
        XCTAssertEqual(SilenceFact.at(e.time, p, SilenceState(until: end)), .on(end)); XCTAssertEqual(SilenceFact.at(e.time, p, SilenceState()), .off)
        // A prayer kept out of the silence, or without its alert, starts none.
        p.silencePrayers.remove(.asr); XCTAssertEqual(SilenceFact.at(e.time, p, on), .next(maghrib))
        p.adhanPrayers.remove(.maghrib); XCTAssertEqual(SilenceFact.at(e.time, p, on), .next(try XCTUnwrap(day("2026-12-24", p).prayers.first { $0.prayer == .isha })))
        p.adhanNotifications = false; XCTAssertEqual(SilenceFact.at(e.time, p, on), .off)
        p = prefs(); p.silencePrayers = []; XCTAssertEqual(SilenceFact.at(e.time, p, on), .off)
        // Put off until tomorrow noon.
        p = prefs(); let back = e.time.addingTimeInterval(20 * 3600); p.silencePausedUntil = back.timeIntervalSince1970
        XCTAssertEqual(SilenceFact.at(e.time, p, on), .paused(Date(timeIntervalSince1970: p.silencePausedUntil)))
        XCTAssertTrue(SilenceFact.moments(from: e.time, to: back.addingTimeInterval(60), p, on).contains(back))
        if case .next(let n) = SilenceFact.at(back, p, on) { XCTAssertGreaterThan(n.time, back) } else { XCTFail("the silence comes back") }
    }
    /// On the nights of Ramadan the silence of Isha lasts through tarawih, past the prayer's own time.
    func testTarawih() throws {
        var p = prefs(); p.ramadanMode = true; p.taraweehSilence = true; p.taraweehSilenceMinutes = 100
        let e = try XCTUnwrap(day("2027-02-20", p).prayers.first { $0.prayer == .isha })
        XCTAssertEqual(SilenceFact.at(e.time.addingTimeInterval(5400), p, SilenceState(automatic: true)), .due(e.time.addingTimeInterval(6000)))
        XCTAssertTrue(SilenceFact.moments(from: e.time, to: e.time.addingTimeInterval(7200), p, SilenceState(automatic: true)).contains(e.time.addingTimeInterval(6000)))
    }

    // MARK: A design in the prayer

    func testADesignTurnsToThePrayerAndBack() throws {
        let p = prefs(); var d = LockDesign.ready.first { $0.id == "date" }!
        XCTAssertEqual(d.facing(.iqama), d, "not unless asked to")
        d.turns = true
        for iso in ["2026-12-24", "2026-12-25"] {
            walk(iso, p) { t in
                let shown = d.facing(widgetCountdown(t, p, calculator: calculator)?.phase), now = PrayerNow.at(t, p, calculator: calculator)
                if let now, t < now.iqama { XCTAssertEqual(shown.slots, [.prayer, .countdown, .adhan, .iqama]); XCTAssertEqual(shown.roundSlots, [.countdown, .prayer]) }
                else if now != nil { XCTAssertFalse((shown.slots + shown.roundSlots + shown.inline).contains(.countdown), "nothing counts during the prayer"); XCTAssertEqual(shown.slots[0], .prayer); XCTAssertFalse(shown.bar) }
                else { XCTAssertEqual(shown, d) }
                XCTAssertEqual(shown.font, d.font); XCTAssertEqual(shown.id, d.id)
            }
        }
        XCTAssertTrue(d.facing(.prayer, silent: true).slots.contains(.silence)); XCTAssertFalse(d.facing(.prayer).slots.contains(.silence))
    }
    /// Designs of before, and ones with something unreadable in the new place, open as they were.
    func testOldDesignsAndPlansOpen() throws {
        var p = Preferences(), d = LockDesign.ready[1]; d.id = "mine"; d.turns = true; p.lockDesigns = [d]
        XCTAssertEqual(Preferences.decode(try JSONEncoder().encode(p))?.lockDesigns.first?.turns, true)
        for value in [nil, "yes", 7, NSNull(), ["a": 1]] as [Any?] {
            var raw = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as? [String: Any]), list = try XCTUnwrap(raw["lockDesigns"] as? [[String: Any]]), plan = try XCTUnwrap(raw["dhikr"] as? [String: Any])
            list[0]["moments"] = value; plan["around"] = value; raw["lockDesigns"] = list; raw["dhikr"] = plan
            let read = try XCTUnwrap(Preferences.decode(JSONSerialization.data(withJSONObject: raw)))
            XCTAssertEqual(read.lockDesigns.count, 1, "\(String(describing: value))"); XCTAssertEqual(read.lockDesigns.first?.turns, false); XCTAssertEqual(read.lockDesigns.first?.slots, d.slots)
            XCTAssertTrue(read.dhikr.aroundPrayer)
        }
        // Who had turned the morning's and evening's off is not given others.
        var plan = DhikrPlan(); plan.moment = false; XCTAssertFalse(plan.aroundPrayer)
        plan.aroundPrayer = true; plan.moment = false; XCTAssertTrue(plan.aroundPrayer)
        for d in LockDesign.ready { XCTAssertEqual(d.sanitized(), d); XCTAssertEqual(d.turns, ["silence", "flow"].contains(d.id)) }
    }

    // MARK: The adhkar of the prayer

    func testTheirWordsAreNajwasOwn() {
        let adhan = DhikrPrayer.items(.adhan), after = DhikrPrayer.items(.after)
        XCTAssertEqual(adhan.count, 3); XCTAssertTrue(adhan.allSatisfy { Adhkar.adhan.contains($0) && $0.guide == nil })
        XCTAssertEqual(after.first, Adhkar.afterPrayer.first); XCTAssertTrue(after.allSatisfy(Adhkar.afterPrayer.contains)); XCTAssertEqual(after.filter { $0.count == 33 }.count, 3)
        var p = DhikrPlan(); p.hidden = [after[0].text]; XCTAssertFalse(DhikrPrayer.items(.after, p).contains(after[0]), "left out by the person")
    }
    func testTheyComeInTheirTimeAlone() {
        for iso in ["2026-12-24", "2026-12-25"] {
            let p = prefs(), prayers = (-1...1).flatMap { calculator.calculate(CivilDate(iso: iso)!.adding(days: $0), p).prayers }
            walk(iso, p) { t in
                let e = prayers.last { $0.time <= t }!, n = PrayerNow(e, p), m = DhikrDeck.moment(t, p), d = DhikrDeck.at(t, plan: p.dhikr, zone: p.city.timeZone, moment: m)
                if t < n.iqama { XCTAssertEqual(m?.category, .adhan); XCTAssertEqual(m?.from, e.time); XCTAssertFalse(p.isJumuah(e), "nothing between the adhan and the khutbah") }
                else if t >= n.end, t < n.end.addingTimeInterval(1200) { XCTAssertEqual(m?.category, .after); XCTAssertEqual(m?.from, n.end) }
                else { XCTAssertNil(m?.from) }
                // The first ones are said before anything of the day's comes between them, in Najwa's order.
                if let m, let from = m.from {
                    let all = DhikrPrayer.items(m.category), k = Int(t.timeIntervalSince(from) / 60)
                    if k < all.count { XCTAssertEqual(d, all[k]) }
                }
            }
        }
        var off = prefs(); off.dhikr.aroundPrayer = false
        walk("2026-12-24", off) { XCTAssertNil(DhikrDeck.moment($0, off)?.from) }
    }
    /// However long each one stays, the widget shows at every minute what the app would show then.
    func testTheAdhkarsTimelineIsNeverBehind() throws {
        for minutes in DhikrPlan.minuteChoices {
            var p = prefs(); p.dhikr.minutes = minutes
            let zone = p.city.timeZone, from = try XCTUnwrap(day("2026-12-24", p).time(.dhuhr)).addingTimeInterval(-600), end = from.addingTimeInterval(minutes == 1 ? 7200 : 6 * 3600), step = Double(minutes * 60)
            var points = [from], t = (floor(from.timeIntervalSince1970 / step) + 1) * step
            while t <= end.timeIntervalSince1970 { points.append(Date(timeIntervalSince1970: t)); t += step }
            points = Set(points + DhikrPrayer.moments(from: from, to: end, p)).sorted()
            func shown(_ t: Date) -> Dhikr { DhikrDeck.at(t, plan: p.dhikr, zone: zone, moment: DhikrDeck.moment(t, p)) }
            var at = from, prayer = Set<String>()
            while at < end {
                let m = DhikrDeck.moment(at, p)
                // The morning's and evening's begin and end with the plan's own steps, as before.
                if m == nil || m?.from != nil, DhikrDeck.moment(points.last { $0 <= at }!, p) == m { XCTAssertEqual(shown(points.last { $0 <= at }!), shown(at), "\(minutes) \(at)") }
                if m?.from != nil { XCTAssertEqual(DhikrDeck.moment(points.last { $0 <= at }!, p), m); if m?.category == .adhan { prayer.insert(shown(at).text) } }
                at += 60
            }
            XCTAssertTrue(Set(DhikrPrayer.items(.adhan).map(\.text)).isSubset(of: prayer), "all three are seen before the iqama, \(minutes)")
        }
    }
    func testNextAndExcuse() throws {
        let p = prefs(), n = PrayerNow(try XCTUnwrap(day("2026-12-24", p).prayers.first { $0.prayer == .asr }), p)
        for t in [n.event.time.addingTimeInterval(60), n.event.time.addingTimeInterval(400), n.end, n.end.addingTimeInterval(900)] {
            let m = DhikrDeck.moment(t, p)
            for s in 0..<30 { XCTAssertNotEqual(DhikrDeck.at(t, plan: p.dhikr, zone: p.city.timeZone, skip: s, moment: m), DhikrDeck.at(t, plan: p.dhikr, zone: p.city.timeZone, skip: s + 1, moment: m), "\(s)") }
        }
        XCTAssertNil(DhikrDeck.moment(n.end, p, excused: true)?.from, "none after a prayer that is not prayed")
        XCTAssertEqual(DhikrDeck.moment(n.event.time, p, excused: true)?.category, .adhan, "the adhan is answered all the same")
    }
}
