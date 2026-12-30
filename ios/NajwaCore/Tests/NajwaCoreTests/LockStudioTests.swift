import XCTest
@testable import NajwaCore

/// The design that changes with the day, the one drawn by lot, and the one that comes by link.
final class LockStudioTests: XCTestCase {
    private let friday = CivilDate(iso: "2027-01-01")!, p = Preferences(), all = Set(LockMoment.allCases)
    private func time(_ d: CivilDate, _ q: Prayer) throws -> Date { try XCTUnwrap(PrayerCalculator().calculate(d, p).time(q)) }

    // MARK: The day

    func testEachMomentComesInItsTime() throws {
        XCTAssertEqual(friday.isoWeekday, 5)
        let asr = try time(friday, .asr), day = LockDay(all, around: asr, p)
        func at(_ q: Prayer, _ minutes: Double, _ d: Int = 0) throws -> LockMoment? { day.moment(at: try time(friday.adding(days: d), q).addingTimeInterval(minutes * 60)) }
        XCTAssertEqual(try at(.asr, -30), .prayer); XCTAssertNotEqual(try at(.asr, -31), .prayer); XCTAssertEqual(try at(.asr, 5), .prayer)
        XCTAssertEqual(try at(.sunrise, 30), .adhkar, "the morning's adhkar last an hour past sunrise")
        XCTAssertEqual(try at(.sunrise, 61), .friday); XCTAssertEqual(try at(.maghrib, -45), .adhkar, "the evening's come before Friday's reading")
        XCTAssertEqual(try at(.isha, 119), .night); XCTAssertEqual(try at(.fajr, -31, 1), .night); XCTAssertEqual(try at(.fajr, -29, 1), .prayer)
        // On Saturday, between the morning's adhkar and noon, the design is the person's own.
        XCTAssertNil(try at(.sunrise, 90, 1))
        XCTAssertNil(LockDay([], around: asr, p).moment(at: asr))
        XCTAssertEqual(LockDay([.friday], around: asr, p).moment(at: asr), .friday, "only what was chosen")
    }
    func testAPrayerRecordedIsOver() throws {
        let asr = try time(friday, .asr); var log = PrayerLog(); log.set(friday, .asr, .onTime)
        XCTAssertEqual(LockDay([.prayer], around: asr, p).moment(at: asr.addingTimeInterval(300)), .prayer)
        let day = LockDay([.prayer], around: asr, p, log: log)
        XCTAssertNil(day.moment(at: asr.addingTimeInterval(300))); XCTAssertEqual(day.moment(at: asr.addingTimeInterval(-300)), .prayer)
    }
    /// The widget is drawn at each change to the second, and nowhere is a change missed.
    func testChangesAreExact() throws {
        let now = try time(friday, .fajr).addingTimeInterval(-7200), end = now.addingTimeInterval(30 * 3600), day = LockDay(all, around: now, p)
        let changes = day.changes(after: now, until: end)
        XCTAssertEqual(changes, changes.sorted()); XCTAssertTrue(changes.contains(try time(friday, .asr).addingTimeInterval(-1800)))
        var shown = day.moment(at: now), at = now, seen = 0
        while at <= end {
            let m = day.moment(at: at)
            if m != shown { seen += 1; XCTAssertTrue(changes.contains { $0 <= at && $0 > at.addingTimeInterval(-60) }, "\(at)"); shown = m }
            at = at.addingTimeInterval(60)
        }
        XCTAssertEqual(seen, changes.count); XCTAssertGreaterThan(seen, 8)
    }
    func testEachMomentCanBeSeenBeforeItComes() throws {
        for hour in stride(from: 0.0, to: 24 * 8, by: 7) {
            let now = try time(friday, .fajr).addingTimeInterval(hour * 3600)
            for m in LockMoment.allCases {
                let d = try XCTUnwrap(LockDay.sample(m, on: all, after: now, p), "\(m) after \(hour)")
                XCTAssertGreaterThan(d, now); XCTAssertLessThan(d, now.addingTimeInterval(8 * 86_400)); XCTAssertEqual(LockDay(all, around: d, p).moment(at: d), m)
            }
        }
    }
    func testAMomentKeepsTheLook() {
        var d = LockDesign.ready[2]; d.font = .nile; d.weight = .bold; d.align = .center; d.scale = 1.15; d.ground = true; d.name = "أ"; d.text = "ب"; d.moments = all
        for m in LockMoment.allCases {
            let w = d.wearing(m)
            XCTAssertEqual([w.id, w.name, w.text], [d.id, d.name, d.text]); XCTAssertEqual(w.font, .nile); XCTAssertEqual(w.weight, .bold); XCTAssertEqual(w.align, .center); XCTAssertEqual(w.scale, 1.15); XCTAssertTrue(w.ground)
            XCTAssertNotEqual(w.rect, d.rect); XCTAssertEqual(w.sanitized().slots, w.slots)
        }
        XCTAssertEqual(d.wearing(.adhkar, hidden: true).round, d.round); XCTAssertEqual(d.wearing(.adhkar, hidden: true).roundSlots, d.roundSlots)
    }
    func testTheNightAndItsThirds() throws {
        let maghrib = try time(friday, .maghrib), fajr = try time(friday.adding(days: 1), .fajr)
        for at in [maghrib.addingTimeInterval(-3600), maghrib.addingTimeInterval(60), fajr.addingTimeInterval(-60)] { XCTAssertEqual(LockNight(at: at, p)?.maghrib, maghrib); XCTAssertEqual(LockNight(at: at, p)?.fajr, fajr) }
        let n = try XCTUnwrap(LockNight(at: maghrib, p)), days = PrayerCalculator().around(maghrib, p)
        XCTAssertEqual(n.lastThird.timeIntervalSince1970, try XCTUnwrap(extraTimes(days[1], days[2])).lastThird.timeIntervalSince1970, accuracy: 1)
        XCTAssertNil(n.share(at: maghrib.addingTimeInterval(-1))); XCTAssertEqual(try XCTUnwrap(n.share(at: n.lastThird)), 2 / 3.0, accuracy: 0.001)
    }
    func testTheMoon() {
        func phase(_ iso: String) -> Double { Moon.phase(ISO8601DateFormatter().date(from: iso)!) }
        // Full on 3 January 2026 and new on 17 February 2026, the day of an eclipse of the sun: within a day of the mean month.
        XCTAssertEqual(phase("2026-01-03T10:03:00Z"), 0.5, accuracy: 0.035)
        let new = phase("2026-02-17T12:01:00Z"); XCTAssertLessThan(min(new, 1 - new), 0.035)
    }

    // MARK: Saved designs

    func testADesignFromBeforeOrFromLaterIsRead() throws {
        var p = Preferences(); var d = LockDesign.ready[3]; d.id = "a"; d.name = "قديم"; p.lockDesigns = [d]
        var file = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as? [String: Any]), list = try XCTUnwrap(file["lockDesigns"] as? [[String: Any]])
        list[0]["moments"] = nil; file["lockDesigns"] = list
        XCTAssertEqual(Preferences.decode(try JSONSerialization.data(withJSONObject: file))?.lockDesigns, [d], "one saved before the moments is the same")
        list[0]["rect"] = "HOLOGRAM"; list[0]["slots"] = ["PRAYED", "TOMORROW", "PAGES", "NONE"]; list[0]["moments"] = ["NIGHT", "ECLIPSE"]; list[0]["extra"] = 4; file["lockDesigns"] = list
        let read = try XCTUnwrap(Preferences.decode(try JSONSerialization.data(withJSONObject: file))?.lockDesigns.first)
        XCTAssertEqual(read.name, "قديم"); XCTAssertEqual(read.rect, .hero); XCTAssertEqual(read.slots, [.prayed, .none, .pages, .none]); XCTAssertEqual(read.moments, [.night]); XCTAssertEqual(read.weight, .bold)
    }
    func testAnotherShapeBeginsAtItsBest() {
        var d = LockDesign.ready[0]
        for r in LockRect.allCases + [.hero] { d.lay(r); XCTAssertEqual(d.rect, r); XCTAssertEqual(d.slots, r.start); XCTAssertEqual(d.sanitized(), d) }
        for r in LockRound.allCases + [.ring] { d.lay(r); XCTAssertEqual(d.round, r); XCTAssertEqual(d.roundSlots, r.start) }
        d.slots[2] = .city; d.lay(LockRect.night); XCTAssertEqual(d.slots, [.prayer, .countdown, .city, .iqama], "what the person chose stays")
    }
    func testTheReadyDesignsAreAllDifferent() {
        XCTAssertGreaterThanOrEqual(LockDesign.ready.count, 12); XCTAssertEqual(LockDesign.ready.prefix(6).map(\.id), ["next", "times", "arc", "day", "date", "calm"])
        XCTAssertEqual(Set(LockDesign.ready.map { "\($0.rect)\($0.slots)" }).count, LockDesign.ready.count - 1, "only the one that changes with the day begins like another")
        XCTAssertEqual(Set(LockDesign.ready.map(\.rect)), Set(LockRect.allCases))
        XCTAssertEqual(LockDesign.ready.filter { !$0.moments.isEmpty }.map(\.id), ["silence", "flow"])
    }

    // MARK: By lot

    func testASurpriseIsAlwaysWholeAndNew() {
        var d = LockDesign(); d.name = "لي"; d.text = "كلماتي"; d.moments = [.night]; var shapes = Set<LockRect>(), rounds = Set<LockRound>(), looks = Set<String>()
        for seed in 0..<600 {
            let n = LockSurprise.design(from: d, seed: UInt64(seed), arabic: seed % 2 == 0) { _ in true }
            XCTAssertNotEqual(n.rect, d.rect); XCTAssertEqual([n.id, n.name, n.text], [d.id, d.name, d.text]); XCTAssertEqual(n.moments, d.moments); XCTAssertEqual(n.sanitized(), n)
            XCTAssertTrue(n.rect == .week || n.slot(0) != .none); XCTAssertNotEqual(n.inline[0], .none); XCTAssertEqual(n.scale, 1)
            if seed % 2 == 1, !n.slots.contains(.dhikr) { XCTAssertTrue([.rounded, .plain, .serif].contains(n.font)) }
            shapes.insert(n.rect); rounds.insert(n.round); looks.insert("\(n.rect)\(n.slots)\(n.round)\(n.roundSlots)\(n.inline)\(n.font)\(n.weight)\(n.align)\(n.mark)\(n.ground)"); d = n
        }
        XCTAssertEqual(shapes, Set(LockRect.allCases)); XCTAssertEqual(rounds, Set(LockRound.allCases)); XCTAssertGreaterThan(looks.count, 400)
        XCTAssertEqual(LockSurprise.design(from: d, seed: 4, arabic: true) { _ in true }, LockSurprise.design(from: d, seed: 4, arabic: true) { _ in true })
    }
    func testASurpriseRespectsWhatIsHidden() {
        for seed in 0..<300 {
            let n = LockSurprise.design(from: LockDesign(), seed: UInt64(seed), arabic: true) { !$0.personal && $0 != .text }
            XCTAssertFalse((n.slots + n.roundSlots + n.inline).contains { $0.personal || $0 == .text }); XCTAssertNotEqual(n.rect, .week)
        }
    }

    // MARK: Links

    func testADesignTravelsWhole() throws {
        var d = LockDesign(); d.name = "تصميم أمي"; d.text = "سطر أول | ثانٍ\nسطر"; d.scale = 1.15; d.moments = [.night, .prayer]; d.slots = [.text, .kahf, .none, .city]
        for r in [d] + LockDesign.ready {
            let got = try XCTUnwrap(LockDesign.decode("تصميم من نجوى:\n" + r.link(words: true) + "\nشكرًا")); var want = r; want.id = got.id
            XCTAssertEqual(got, want); XCTAssertNotEqual(got.id, r.id); XCTAssertEqual(LockDesign.decode(r.code(words: true))?.rect, r.rect)
        }
        let bare = try XCTUnwrap(LockDesign.decode(d.link(words: false)))
        XCTAssertEqual(bare.text, ""); XCTAssertEqual(bare.slots, d.slots)
        XCTAssertFalse(String(data: Data(base64Encoded: d.code(words: false) + String(repeating: "=", count: (4 - d.code(words: false).count % 4) % 4)) ?? Data(), encoding: .utf8)?.contains("سطر") ?? true, "the words do not leave unless agreed")
        d.text = String(repeating: "ﷺ", count: 200); d.name = String(repeating: "ﷺ", count: 40)
        XCTAssertLessThan(d.link(words: true).utf8.count, 2_300, "it fits in a QR code"); XCTAssertNotNil(LockDesign.decode(d.link(words: true)))
    }
    func testALinkFromAnywhereIsReadStrictly() {
        func link(_ raw: String) -> String { "najwa://design#" + Data(raw.utf8).base64EncodedString() }
        let good = "L1|HERO|PRAYER,ADHAN|RING|ADHAN|PRAYER|ROUNDED|BOLD|CENTER|100|3||اسم|"
        XCTAssertNotNil(LockDesign.decode(link(good)))
        for (a, b) in [("L1", "L2"), ("HERO", "HER0"), ("PRAYER,ADHAN", "PRAYER,X"), ("PRAYER,ADHAN", ""), ("PRAYER,ADHAN", "PRAYER,ADHAN,CITY,CITY,CITY"), ("RING", ""), ("ROUNDED", "Papyrus"), ("|100|", "|900|"), ("|100|", "|nan|"), ("|3|", "|8|"), ("|3|", "|-1|"), ("|3||", "|3|NOON|"), ("|اسم|", "")] {
            XCTAssertNil(LockDesign.decode(link(good.replacingOccurrences(of: a, with: b))), "\(a) → \(b)")
        }
        XCTAssertNil(LockDesign.decode("")); XCTAssertNil(LockDesign.decode("najwa://design#")); XCTAssertNil(LockDesign.decode("najwa://design#%%%")); XCTAssertNil(LockDesign.decode("السلام عليكم"))
        XCTAssertNil(LockDesign.decode(link(good + String(repeating: "ن", count: 30_000)))); XCTAssertNil(LockDesign.decode(link(good + String(repeating: "n", count: 4_000))))
        // Hidden marks and endless lines are taken out of what is kept.
        let d = LockDesign.decode(link("L1|HERO|TEXT|RING|ADHAN|PRAYER|ROUNDED|BOLD|CENTER|100|3||a\u{202E}b=~|x\u{202E}y\u{0007}\n\n\n1\n2\n3\n4\n5\n6"))
        XCTAssertEqual(d?.name, "ab"); XCTAssertEqual(d?.text, "xy\n1\n2\n3\n4")
    }
}
