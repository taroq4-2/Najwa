import XCTest
import SwiftUI
import WidgetKit
import NajwaCore
@testable import Najwa

/// The Lock Screen studio as the app holds it: names for every shape, a design that changes with the day, and one that comes by link.
@MainActor final class LockStudioAppTests: XCTestCase {
    private var flow: LockDesign { LockDesign.ready.first { $0.id == "flow" } ?? LockDesign.ready[0] }
    private func at(_ y: Int, _ m: Int, _ d: Int, _ q: Prayer, _ add: Double = 0) throws -> Date {
        try XCTUnwrap(PrayerCalculator().calculate(CivilDate(year: y, month: m, day: d), Preferences()).time(q)).addingTimeInterval(add)
    }

    func testEveryShapeAndPlaceHasItsWords() {
        for t in LockRect.allCases.map(\.studioTitle) + LockRound.allCases.map(\.studioTitle) + LockMoment.allCases.map(\.title) + LockMoment.allCases.map({ T("studio_moment_" + $0.rawValue.lowercased() + "_help") }) + LockDesign.ready.map(\.studioHelp) {
            XCTAssertFalse(t.isEmpty || t.hasPrefix("studio_") || t.hasPrefix("lock_"), t)
        }
        var d = LockDesign.ready[0]
        for r in LockRect.allCases { d.rect = r; XCTAssertEqual(d.places(.wide).count, r.places, "\(r)"); for p in d.places(.wide) { XCTAssertFalse(p.title.hasPrefix("studio_"), p.title) } }
        for r in LockRound.allCases { d.round = r; for p in d.places(.round) { XCTAssertFalse(p.title.hasPrefix("studio_"), p.title) } }
        XCTAssertFalse(StudioGroup.allCases.flatMap(\.slots).contains(.kahf), "Al-Kahf comes with its day only")
    }
    /// The widget is drawn at the very second another moment begins, never more than its share of entries, whatever moves in it.
    func testTheClockIsExactAndCapped() throws {
        var p = Preferences(); p.dhikr.minutes = 1
        for hour in stride(from: 0.0, to: 30, by: 5) {
            let now = try at(2026, 12, 31, .fajr, hour * 3600 + 17)
            for f in [WidgetFamily.accessoryRectangular, .accessoryCircular, .accessoryInline] {
                for d in LockDesign.ready + [flow] {
                    let day = d.day(now, p, WorshipState()), m = LockClock.moments(from: now, d, day, f, p)
                    XCTAssertEqual(m.first, now); XCTAssertLessThanOrEqual(m.count, LockClock.most); XCTAssertEqual(m, Set(m).sorted())
                    let last = try XCTUnwrap(m.last)
                    for c in day.changes(after: now, until: last) { XCTAssertTrue(m.contains(c), "\(d.id) \(f) misses \(c)") }
                    XCTAssertGreaterThan(last.timeIntervalSince(now), 1800, "\(d.id) \(f) ends too soon")
                }
            }
        }
    }
    func testFridayEndsWithItsLastPage() throws {
        var p = Preferences(), s = WorshipState()
        let noon = try at(2027, 1, 1, .dhuhr, -7200), day = WorshipDay.today(noon, p)
        XCTAssertEqual(flow.day(noon, p, s).moment(at: noon), .friday)
        for page in 293...303 { s.readPage(page, day) }
        XCTAssertEqual(LockDesign.kahfRead(s, p, noon), 11); XCTAssertEqual(flow.day(noon, p, s).moment(at: noon), .friday)
        s.readPage(304, day)
        XCTAssertNil(flow.day(noon, p, s).moment(at: noon), "read to its end, the design comes back")
        p.hideDetails = true
        XCTAssertNil(flow.day(noon, p, WorshipState()).moment(at: noon), "not told with «hide details»")
    }
    /// Without the moments a design is what it always was.
    func testADesignWithoutMomentsStaysItself() throws {
        let p = Preferences(), now = try at(2026, 12, 29, .isha, 9000)
        for d in LockDesign.ready where d.moments.isEmpty { XCTAssertNil(d.day(now, p, WorshipState()).moment(at: now)); XCTAssertEqual(d.worn(nil, p), d) }
    }
    func testALinkWaitsForAYes() throws {
        let model = AppModel(), before = model.prefs.lockDesigns
        var d = LockDesign.ready[7]; d.id = "sender"; d.name = "من صديق"; d.text = "كلماتي"
        model.open(try XCTUnwrap(URL(string: d.link(words: false))))
        let got = try XCTUnwrap(model.pendingDesign)
        XCTAssertEqual(got.rect, d.rect); XCTAssertEqual(got.name, "من صديق"); XCTAssertEqual(got.text, "", "words stay unless they are sent on purpose"); XCTAssertNotEqual(got.id, "sender")
        XCTAssertEqual(model.prefs.lockDesigns, before, "nothing is added by itself")
        model.pendingDesign = nil; model.notice = nil
        for bad in ["najwa://design", "najwa://design#", "najwa://design#AAAA", "najwa://design#" + String(repeating: "A", count: 4000)] {
            model.open(try XCTUnwrap(URL(string: bad))); XCTAssertNil(model.pendingDesign, bad); XCTAssertEqual(model.notice, T("studio_link_bad")); model.notice = nil
        }
    }
    /// Even the longest design a person can make has its QR code.
    func testTheLongestDesignFitsACode() {
        var d = flow; d.name = String(repeating: "ن", count: 40); d.text = String(repeating: "ص", count: 200); d.slots = [.lastThird, .countdown, .hasanat, .tasbeeh]
        XCTAssertNotNil(QRCode.image(d.link(words: true))); XCTAssertEqual(LockDesign.decode(d.link(words: true))?.text, d.sanitized().text)
    }
    /// Every shape draws something with every value, by day and by night, and with nothing in its places.
    func testEveryShapeDraws() throws {
        let p = Preferences()
        for now in [try at(2026, 12, 29, .asr, -1000), try at(2026, 12, 29, .isha, 9000)] {
            for slot in [LockSlot.none, .lastThird, .dhikr, .kahf, .hijri] {
                for (i, r) in LockRect.allCases.enumerated() {
                    var d = LockDesign.ready[0]; d.rect = r; d.slots = [slot, .none, .none, .none]; d.round = LockRound.allCases[i % LockRound.allCases.count]; d.roundSlots = [slot, .none]
                    let data = LockData.make(d, DayEntry.make(at: now, prefs: p, state: WorshipState(), mushaf: nil))
                    XCTAssertTrue(inked(LockRectView(design: d, data: data).frame(width: 160, height: 72)), "\(r) \(slot)")
                    XCTAssertTrue(inked(LockRoundView(design: d, data: data).frame(width: 72, height: 72)), "\(d.round) \(slot)")
                }
            }
        }
    }
    /// Some of it is drawn.
    private func inked<V: View>(_ v: V) -> Bool {
        let r = ImageRenderer(content: v.foregroundStyle(.white).environment(\.colorScheme, .dark))
        guard let cg = r.cgImage else { return false }
        var px = [UInt8](repeating: 0, count: cg.width * cg.height * 4)
        guard let c = CGContext(data: &px, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
        c.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        return stride(from: 3, to: px.count, by: 4).reduce(0) { $0 + (px[$1] > 60 ? 1 : 0) } > 40
    }
}
