import XCTest
@testable import NajwaCore

/// The changing adhkar: none comes back too soon, a ready plan changes only what it says, and a touch is recorded once.
final class DhikrPlanTests: XCTestCase {
    private let zone = TimeZone(identifier: "Asia/Riyadh")!
    private func day(_ n: Int) -> CivilDate { CivilDate(iso: "2026-12-24")!.adding(days: n) }
    /// The words shown at every step of the days, one after another.
    private func words(_ p: DhikrPlan, days: Range<Int>) -> [String] {
        days.flatMap { n -> [String] in let w = DhikrWalk(p, day: day(n)); return (0..<(1440 / p.minutes)).map { w.at($0).text } }
    }
    /// The fewest others between two showings of the same dhikr.
    private func gap(_ list: [String]) -> Int {
        var last: [String: Int] = [:], least = Int.max
        for (i, t) in list.enumerated() { if let l = last[t] { least = min(least, i - l) }; last[t] = i }
        return least
    }

    func testNoneComesBackBeforeHalfOfTheOthers() {
        for (n, cycle, minutes) in [(10, DhikrCycle.day, 1), (5, .day, 5), (65, .day, 1), (20, .week, 1), (7, .week, 10)] {
            var p = DhikrPlan(); p.moment = false; p.perDay = n; p.cycle = cycle; p.minutes = minutes; p.start = day(0).epochDay
            for d in 0..<4 {
                let w = DhikrWalk(p, day: day(d)), one = (0..<(1440 / minutes)).map { w.at($0).text }
                XCTAssertGreaterThan(gap(one), w.mine.count / 2, "\(n) \(cycle) \(minutes) day \(d)")
                XCTAssertEqual(Set(one), Set(w.mine.map(\.text)), "all of the day's are seen")
            }
        }
    }
    func testTheSameListGoesOnOverMidnight() {
        var p = DhikrPlan(); p.moment = false; p.perDay = 10; p.cycle = .day; p.start = day(0).epochDay
        XCTAssertGreaterThan(gap(words(p, days: 0..<3)), 5)
    }
    func testANewDayDoesNotBeginWithWhatWasJustSeen() {
        var p = DhikrPlan(); p.moment = false; p.perDay = 20; p.cycle = .week; p.start = day(0).epochDay
        for d in 0..<6 {
            let two = words(p, days: d..<(d + 2)), around = Array(two[1430..<1450])
            XCTAssertGreaterThan(gap(around), 3, "midnight after day \(d)")
        }
    }
    func testAShapeThatHoldsLessStillWaitsAsLong() {
        var p = DhikrPlan(); p.moment = false; p.perDay = 12; p.start = day(0).epochDay
        let fits: (Dhikr) -> Bool = { $0.text.count < 90 }
        for d in 0..<4 {
            let w = DhikrWalk(p, day: day(d), fits: fits), all = (0..<1440).map { w.at($0) }
            XCTAssertTrue(all.allSatisfy(fits))
            XCTAssertGreaterThan(gap(all.map(\.text)), w.mine.count / 2)
            // The same place in the day holds the same dhikr in both shapes whenever it fits.
            let whole = DhikrWalk(p, day: day(d))
            XCTAssertEqual(w.mine.count, whole.mine.count)
            for (a, b) in zip(w.mine, whole.mine) where fits(b) { XCTAssertEqual(a, b) }
        }
    }
    func testTheHoursAdhkarAreSpacedToo() {
        var p = DhikrPlan(); p.perDay = 10
        for c in [AdhkarCategory.morning, .evening] {
            let w = DhikrWalk(p, day: day(0), moment: c)
            XCTAssertGreaterThan(w.every, 1); XCTAssertFalse(w.now.isEmpty)
            XCTAssertGreaterThan(gap((0..<200).map { w.at($0).text }), 5)
        }
        XCTAssertEqual(DhikrWalk(p, day: day(0), moment: .sleep).every, 0, "before sleep only when they were asked for")
        p.momentAlone = true
        for c in [AdhkarCategory.morning, .evening, .sleep] {
            let w = DhikrWalk(p, day: day(0), moment: c), own = Set(Adhkar.items(c).map(\.text))
            XCTAssertEqual(w.every, 1)
            for s in 0..<100 { XCTAssertTrue(own.contains(w.at(s).text)) }
        }
    }
    func testNextAlwaysBringsAnother() {
        var p = DhikrPlan(); p.perDay = 2; p.moment = false
        let t = Date(timeIntervalSince1970: 1_798_000_000)
        for s in 0..<60 { XCTAssertNotEqual(DhikrDeck.at(t, plan: p, zone: zone, skip: s), DhikrDeck.at(t, plan: p, zone: zone, skip: s + 1)) }
    }
    func testTheChangeFallsOnTheNextTurnOfTheClock() {
        var p = DhikrPlan()
        for m in DhikrPlan.minuteChoices {
            p.minutes = m
            for s in [0.0, 1, 59, 3_599, 40_000, 86_399] {
                let t = Date(timeIntervalSince1970: 1_798_000_000 + s), c = DhikrDeck.change(after: t, p, zone)
                XCTAssertGreaterThan(c, t); XCTAssertLessThanOrEqual(c.timeIntervalSince(t), Double(m * 60))
                XCTAssertNotEqual(DhikrDeck.step(t, p, zone), DhikrDeck.step(c, p, zone))
            }
        }
    }

    // MARK: Ready plans

    func testAReadyPlanKeepsEverythingElse() {
        var p = DhikrPlan(); p.perDay = 17; p.cycle = .month; p.minutes = 5; p.tap = .count; p.target = 100; p.paper = .dawn; p.scale = 1.2; p.showSource = false
        p.own = ["دعائي"]; p.loved = [Adhkar.shortDhikr[0].text]; p.hidden = [Adhkar.quranDuas[0].text]
        for r in DhikrReady.allCases {
            let q = r.applied(to: p)
            XCTAssertEqual(DhikrReady.current(q), r); XCTAssertEqual(r.applied(to: q), q)
            var back = q; back.sources = p.sources; back.moment = p.moment; back.momentAlone = p.momentAlone
            XCTAssertEqual(back, p, "\(r) changed more than it says")
            XCTAssertGreaterThan(r.count(p), 0)
        }
        XCTAssertEqual(DhikrReady.current(DhikrPlan()), .mixed, "what everyone had stays what it was")
        XCTAssertEqual(DhikrReady.quran.count(p), Adhkar.quranDuas.count - 1, "what was left out stays out")
        p.sources = [.quran, .short]; XCTAssertNil(DhikrReady.current(p))
    }
    func testReadyPlansHoldOnlyWhatNajwaHas() {
        for r in DhikrReady.allCases where r != .loved {
            for d in DhikrDeck.pool(r.applied(to: DhikrPlan())) { XCTAssertNotNil(Adhkar.known[d.text]); XCTAssertFalse(d.source.isEmpty) }
        }
    }

    // MARK: Loved

    func testLovedAreKeptOnceAndLetGo() {
        var p = DhikrPlan(); let a = Adhkar.quranDuas[3], b = Adhkar.shortDhikr[2]
        p.hidden = [a.text]
        p.love(a.text, true); p.love(b.text, true); p.love(a.text, true)
        XCTAssertEqual(p.loved, [a.text, b.text]); XCTAssertFalse(p.hidden.contains(a.text)); XCTAssertEqual(p.lovedAdhkar, [a, b])
        p = DhikrReady.loved.applied(to: p)
        XCTAssertEqual(Set(DhikrDeck.pool(p).map(\.text)), [a.text, b.text])
        p.love(a.text, false); p.love(b.text, false)
        XCTAssertEqual(p.sources, [.short], "never a plan of nothing")
        p.loved = ["ليس في نجوى"]; XCTAssertTrue(p.lovedAdhkar.isEmpty)
        p.own = ["ليس في نجوى"]; XCTAssertEqual(p.lovedAdhkar.first?.source, "")
    }
    func testLovedOfTheMorningWaitsForTheMorning() throws {
        let dawn = try XCTUnwrap(Adhkar.morning.first { Adhkar.hour(of: $0.text) == .morning && $0.guide == nil })
        var p = DhikrPlan(); p.love(dawn.text, true); p.love(Adhkar.shortDhikr[0].text, true); p.love(Adhkar.shortDhikr[1].text, true); p.sources = [.loved]; p.moment = false
        let noon = DhikrWalk(p, day: day(0)), early = DhikrWalk(p, day: day(0), moment: .morning)
        XCTAssertFalse((0..<100).contains { noon.at($0).text == dawn.text })
        XCTAssertTrue((0..<100).contains { early.at($0).text == dawn.text })
        XCTAssertNil(Adhkar.hour(of: Adhkar.shortDhikr[0].text))
    }

    // MARK: Counting

    func testAShortDhikrIsCountedOnceInTheTasbeeh() {
        var s = WorshipState(), p = DhikrPlan(); p.target = 3
        let d = Adhkar.shortDhikr[0], today = day(0)
        XCTAssertEqual(s.said(d, moment: nil, plan: p, day: today)?.count, 0)
        XCTAssertEqual((0..<4).map { _ in s.say(d, moment: nil, plan: p, day: today) }, [.counted, .counted, .complete, .nothing])
        XCTAssertEqual(s.tasbeeh.total, 3); XCTAssertEqual(s.tasbeeh.days[today.description], 3)
        let records = s.records[today.description] ?? []
        XCTAssertEqual(records.count, WorshipRecorder.action(d) == nil ? 0 : 1); XCTAssertEqual(records.first?.count ?? 3, 3)
        s.reopen(d)
        XCTAssertEqual(s.said(d, moment: nil, plan: p, day: today)?.count, 0)
        XCTAssertEqual(s.said(d, moment: nil, plan: p, day: day(1))?.count, 0, "a new day begins anew")
        XCTAssertEqual(s.tasbeeh.total, 3, "opening it again takes nothing back")
    }
    func testAnAdhkarOfTheHourIsCountedThereAndNowhereElse() throws {
        var s = WorshipState(); let p = DhikrPlan(), today = day(0)
        let i = try XCTUnwrap(Adhkar.morning.firstIndex { $0.count == 3 }), d = Adhkar.morning[i]
        XCTAssertEqual((0..<4).map { _ in s.say(d, moment: .morning, plan: p, day: today) }, [.counted, .counted, .complete, .nothing])
        XCTAssertEqual(s.remaining(.morning, today)[i], 0)
        // Exactly what the adhkar page itself leaves behind after the same three touches.
        var page = WorshipState()
        for _ in 0..<3 { var r = page.remaining(.morning, today); r[i] -= 1; page.setRemaining(.morning, r, today) }
        XCTAssertEqual(s, page)
        XCTAssertEqual(s.tasbeeh.total, 0); XCTAssertNil(s.tally)
    }
    func testALongDuaIsNotCounted() {
        var s = WorshipState(); let before = s
        XCTAssertNil(s.said(Adhkar.quranDuas[0], moment: nil, plan: DhikrPlan(), day: day(0)))
        XCTAssertEqual(s.say(Adhkar.quranDuas[0], moment: nil, plan: DhikrPlan(), day: day(0)), .nothing)
        XCTAssertEqual(s, before)
    }

    // MARK: Data

    func testOldAndNewerPlansOpen() throws {
        func edited(_ change: (inout [String: Any]) -> Void) throws -> DhikrPlan {
            var whole = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(Preferences())) as? [String: Any])
            var plan = try XCTUnwrap(whole["dhikr"] as? [String: Any]); change(&plan); whole["dhikr"] = plan
            return try XCTUnwrap(Preferences.decode(JSONSerialization.data(withJSONObject: whole))).dhikr
        }
        let old = try edited { $0["loved"] = nil; $0["momentAlone"] = nil; $0["target"] = nil; $0["perDay"] = 7; $0["tap"] = "OPEN"; $0["own"] = ["دعائي"] }
        var same = DhikrPlan(); same.perDay = 7; same.tap = .open; same.own = ["دعائي"]
        XCTAssertEqual(old, same)
        // From a version after this one: what is not known is left out, the rest stays.
        let new = try edited { $0["tap"] = "SPIN"; $0["sources"] = ["QURAN", "MOON"]; $0["perDay"] = 9 }
        XCTAssertEqual(new.perDay, 9); XCTAssertEqual(new.tap, .next); XCTAssertEqual(new.sources, [.quran])
        var p = Preferences(); p.dhikr.love(Adhkar.quranDuas[0].text, true); p.dhikr = DhikrReady.loved.applied(to: p.dhikr); p.dhikr.tap = .count; p.dhikr.target = 100
        XCTAssertEqual(Preferences.decode(try JSONEncoder().encode(p))?.dhikr, p.dhikr)
        var s = WorshipState(); _ = s.say(Adhkar.shortDhikr[0], moment: nil, plan: p.dhikr, day: day(0))
        XCTAssertEqual(try JSONDecoder().decode(WorshipState.self, from: JSONEncoder().encode(s)), s)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(s)) as? [String: Any]); json["tally"] = "?"
        let mended = try XCTUnwrap(Tolerant.decode(JSONSerialization.data(withJSONObject: json), WorshipState()))
        XCTAssertNil(mended.tally); XCTAssertEqual(mended.tasbeeh.total, 1)
    }
    func testWhatIsKeptIsBounded() {
        var p = DhikrPlan(); p.loved = (0..<500).map { "ذكر \($0 % 300)" } + [""]; p.target = 0
        let q = p.sanitized()
        XCTAssertEqual(q.loved.count, DhikrPlan.maxLoved); XCTAssertEqual(Set(q.loved).count, q.loved.count); XCTAssertEqual(q.target, 1)
    }
    /// Counted on the widget after a prayer, they are the very ones of that prayer's page, and begin again with the next.
    func testCountingAfterAPrayer() throws {
        var p = DhikrPlan(); p.tap = .count
        let d = try XCTUnwrap(Adhkar.afterPrayer.first { $0.count == 33 }), i = try XCTUnwrap(Adhkar.afterPrayer.firstIndex(of: d)), today = day(0)
        func after(_ x: Prayer) -> DhikrMoment { DhikrMoment(.after, from: Date(), to: Date(), prayer: x) }
        var s = WorshipState()
        XCTAssertEqual((0..<34).map { _ in s.say(d, moment: after(.dhuhr), plan: p, day: today) }.last, .nothing)
        XCTAssertEqual(s.remaining(.after, today)[i], 0); XCTAssertEqual(s.said(d, moment: after(.dhuhr), plan: p, day: today)?.count, 33)
        XCTAssertEqual(s.said(d, moment: after(.asr), plan: p, day: today)?.count, 0, "another prayer")
        XCTAssertEqual(s.say(d, moment: after(.asr), plan: p, day: today), .counted)
        XCTAssertEqual(s.left(DhikrPlace(.after, i), today, current: .asr), 32); XCTAssertEqual(s.remaining(.after, today).filter { $0 == 0 }.count, 0, "nothing of the noon prayer is taken for this one")
        XCTAssertEqual(s.tasbeeh.total, 0, "counted in one place")
    }
    /// A shape that cannot hold a prayer's dhikr shows one of theirs that it can.
    func testAPrayersAdhkarFit() throws {
        let from = Date(timeIntervalSince1970: 1_798_000_020), m = DhikrMoment(.after, from: from, to: from.addingTimeInterval(1200), prayer: .dhuhr)
        for n in 0..<20 {
            let d = DhikrDeck.at(from.addingTimeInterval(Double(n) * 60), plan: DhikrPlan(), zone: TimeZone(identifier: "Asia/Riyadh")!, moment: m) { $0.text.count < 60 }
            XCTAssertLessThan(d.text.count, 60)
        }
    }
}
