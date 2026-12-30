import SwiftUI
import WidgetKit
import XCTest
import NajwaCore
@testable import Najwa

/// The changing adhkar as the widget makes them: the list of a night, its weight, its faces and what a touch does.
@MainActor final class DhikrPlanAppTests: XCTestCase {
    private let families: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline]
    private let at = Date(timeIntervalSince1970: 1_798_000_030)
    private func memory() -> Double {
        var info = task_vm_info_data_t(), n = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let r = withUnsafeMutablePointer(to: &info) { $0.withMemoryRebound(to: integer_t.self, capacity: Int(n)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &n) } }
        XCTAssertEqual(r, KERN_SUCCESS)
        return Double(info.phys_footprint) / 1_048_576
    }
    /// A whole night, list after list as iOS asks for them: none too soon, few entries, little time and memory.
    func testANightOfTheWidget() {
        var p = Preferences(); p.dhikr.minutes = 1; p.dhikr.perDay = 10; p.dhikr.moment = false
        for f in families {
            var shown: [String] = [], now = at, slowest = 0.0, kept: [[DhikrEntry]] = []; let before = memory()
            XCTAssertGreaterThan(before, 5, "the measure itself works")
            for _ in 0..<6 {
                let dates = DhikrClock.moments(from: now, p.dhikr, zone: p.city.timeZone); XCTAssertLessThanOrEqual(dates.count, 121)
                let t = ProcessInfo.processInfo.systemUptime, list = DhikrEntry.list(dates, prefs: p, family: f)
                slowest = max(slowest, ProcessInfo.processInfo.systemUptime - t)
                kept.append(list)
                shown += list.dropFirst(shown.isEmpty ? 0 : 1).map(\.dhikr.text); now = dates[dates.count - 1]
            }
            var last: [String: Int] = [:], least = Int.max
            for (i, t) in shown.enumerated() { if let l = last[t] { least = min(least, i - l) }; last[t] = i }
            let grown = memory() - before
            print("NIGHT \(f): \(shown.count) entries, \(last.count) adhkar, least gap \(least), slowest list \(Int(slowest * 1000)) ms, memory \(String(format: "%.2f", before)) +\(String(format: "%.2f", grown)) MB with \(kept.count) lists held")
            XCTAssertGreaterThanOrEqual(least, 4, "\(f)"); XCTAssertLessThan(grown, 12, "\(f)")
        }
    }
    /// The page shows what the widget will show.
    func testThePreviewIsTheWidget() {
        var p = Preferences(); p.dhikr.perDay = 25
        for f in families { for m in 0..<30 {
            let d = at.addingTimeInterval(Double(m) * 60), skip = DhikrSkip.today(p, d)
            XCTAssertEqual(DhikrEntry.list([d], prefs: p, family: f)[0].dhikr, DhikrFace.pick(d, p, f, skip: skip, moment: DhikrDeck.moment(d, p)))
        } }
    }
    /// iOS gives the size of the whole widget; the words live inside its margins, never under the least size that can be read.
    func testNoTinyTypeOnAnyWidget() {
        for (f, whole) in [(WidgetFamily.systemSmall, CGSize(width: 148, height: 148)), (.systemSmall, CGSize(width: 170, height: 170)), (.systemMedium, CGSize(width: 321, height: 148)), (.systemMedium, CGSize(width: 364, height: 170)), (.systemLarge, CGSize(width: 321, height: 324))] {
            for tap in [DhikrTap.next, .count] { for font in LockFont.allCases {
                var p = Preferences(); p.dhikr.perDay = 40; p.dhikr.font = font; p.dhikr.tap = tap
                let inside = CGSize(width: whole.width - 32, height: whole.height - 32)
                for e in DhikrEntry.list((0..<40).map { at.addingTimeInterval(Double($0) * 60) }, prefs: p, family: f, size: whole) { XCTAssertTrue(DhikrFace.fits(e.dhikr, f, plan: p.dhikr, size: inside), "\(f) \(font) \(e.dhikr.text.prefix(30))") }
            } }
        }
    }
    /// No mark above or below the letters leaves the room that the words were given, in any font.
    func testNoMarkIsCut() throws {
        let all = DhikrDeck.pool(DhikrPlan()).sorted { $0.text.count < $1.text.count }, some = stride(from: 0, to: all.count, by: 4).map { all[$0] }
        for font in LockFont.allCases {
            for d in some {
                let script = DhikrScript(font: font, for: d.text), fit = script.laid(d.text, 22, 300)
                func drawn(cut: Bool) throws -> Int {
                    let v = script.text(d.text, fit.size).lineHeight(.exact(points: script.line(fit.size))).multilineTextAlignment(.center).frame(width: fit.width).fixedSize(horizontal: false, vertical: true).padding(script.edges(fit.size))
                    return try Self.ink(Group { if cut { v.clipped() } else { v } }.padding(30).environment(\.layoutDirection, DhikrFace.direction(d.text)).foregroundStyle(.black))
                }
                let whole = try drawn(cut: false)
                XCTAssertGreaterThan(whole, 100); XCTAssertLessThanOrEqual(whole - (try drawn(cut: true)), whole / 400, "\(font) \(d.text.prefix(40))")
            }
        }
    }
    /// Every sign of every dhikr is in the font it is set in: one borrowed in the middle of a word would part its letters.
    func testNoWordIsDrawnInTwoFonts() throws {
        let nile = CTFontCopyCharacterSet(try XCTUnwrap(UIFont(name: "AlNile", size: 20)) as CTFont) as CharacterSet, geeza = CTFontCopyCharacterSet(try XCTUnwrap(UIFont(name: "GeezaPro", size: 20)) as CTFont) as CharacterSet
        let damascus = CTFontCopyCharacterSet(try XCTUnwrap(UIFont(name: "Damascus", size: 20)) as CTFont) as CharacterSet
        for d in Adhkar.known.values { for font in [LockFont.nile, .geeza, .damascus] {
            let used = DhikrScript(font: font, for: d.text).font, has = used == .nile ? nile : used == .geeza ? geeza : damascus
            XCTAssertNil(d.text.unicodeScalars.first { (0x0600...0x06FF).contains($0.value) && !has.contains($0) }, "\(font) \(d.text.prefix(30))")
        } }
        XCTAssertEqual(DhikrScript(font: .nile, for: Adhkar.shortDhikr[0].text).font, .nile, "where the font has every sign it stays the one chosen")
    }
    /// How many points of a picture are written on.
    private static func ink<V: View>(_ v: V) throws -> Int {
        let r = ImageRenderer(content: v); r.scale = 2
        let image = try XCTUnwrap(r.cgImage), w = image.width, h = image.height
        var px = [UInt8](repeating: 0, count: w * h * 4)
        let c = try XCTUnwrap(CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        c.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return stride(from: 3, to: px.count, by: 4).reduce(0) { $0 + (px[$1] > 100 ? 1 : 0) }
    }
    /// Every dhikr Najwa has can be sent whole, at a size that can be read, with its source.
    func testThePictureHoldsEveryDhikr() throws {
        for font in LockFont.allCases { var p = DhikrPlan(); p.font = font
            for d in DhikrDeck.pool(DhikrPlan()) { XCTAssertNotNil(DhikrPictureView.fit(d, p, DhikrPictureView.frame(d, p, .square)), "\(font) \(d.text.prefix(30))") } }
        let d = Adhkar.shortDhikr[0], image = try XCTUnwrap(DhikrPictureView.image(d, Preferences(), .square)), tall = try XCTUnwrap(DhikrPictureView.image(d, Preferences(), .tall))
        XCTAssertEqual(image.size, DhikrFrame.square.size); XCTAssertEqual(image.scale, 3); XCTAssertEqual(tall.size, DhikrFrame.tall.size)
    }
    /// The buttons of the widget themselves, on the real records, which are put back afterwards.
    func testTouchesAreRecordedOnce() async throws {
        let prefs = SettingsStore.load(), state = WorshipFile.load()
        defer { SettingsStore.save(prefs); WorshipFile.replace(state); DhikrHold.clear() }
        let timed = Set((Adhkar.morning + Adhkar.evening + Adhkar.sleep).map(\.text)), d = try XCTUnwrap(Adhkar.shortDhikr.first { !timed.contains($0.text) })
        var p = Preferences(); p.city = prefs.city; p.dhikr = DhikrReady.tasbih.applied(to: DhikrPlan()); p.dhikr.tap = .count; p.dhikr.target = 3
        SettingsStore.save(p); WorshipFile.replace(WorshipState())
        for n in 1...3 { _ = try await CountDhikrIntent(d).perform(); XCTAssertEqual(WorshipFile.load().tasbeeh.total, n); XCTAssertEqual(DhikrHold.now()?.text, d.text) }
        _ = try await CountDhikrIntent(d).perform()
        XCTAssertEqual(WorshipFile.load().tasbeeh.total, 3, "said in full, a touch goes on and records nothing"); XCTAssertNil(DhikrHold.now())
        for _ in 0..<2 { _ = try await LoveDhikrIntent(d, on: true).perform() }
        XCTAssertEqual(SettingsStore.load().dhikr.loved, [d.text])
        _ = try await LoveDhikrIntent(d, on: false).perform(); XCTAssertEqual(SettingsStore.load().dhikr.loved, [])
    }
    func testTheOneBeingCountedWaitsAndThenLeaves() throws {
        defer { DhikrHold.clear() }
        var p = Preferences(); p.dhikr.tap = .count; p.dhikr.target = 33; p.dhikr.moment = false
        let now = Date(), d = Adhkar.shortDhikr[1]
        DhikrHold.set(d.text, until: now.addingTimeInterval(DhikrHold.wait))
        let list = DhikrEntry.list([now, now.addingTimeInterval(120), now.addingTimeInterval(DhikrHold.wait)], prefs: p, family: .systemMedium, state: WorshipState())
        XCTAssertEqual(list[0].dhikr.text, d.text); XCTAssertEqual(list[1].dhikr.text, d.text); XCTAssertEqual(list[0].said, DhikrSaid(count: 0, target: 33))
        // When it does not count, nothing is held.
        XCTAssertNil(DhikrEntry.list([now], prefs: p, family: .systemMedium)[0].said)
        DhikrHold.set(d.text, until: now.addingTimeInterval(-1)); XCTAssertNil(DhikrHold.now(now))
        p.hideDetails = true; XCTAssertEqual(p.dhikrTap, .next)
    }
}
