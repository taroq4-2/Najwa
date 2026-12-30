import XCTest
import SwiftUI
import WidgetKit
import NajwaCore
@testable import Najwa

/// «Hide details»: the lock screen says nothing of what was recorded, whichever widget stands there.
@MainActor final class HiddenDetailsTests: XCTestCase {
    private func picture<V: View>(_ v: V, _ f: WidgetFamily) -> Data? {
        let size = f == .accessoryCircular ? CGSize(width: 72, height: 72) : CGSize(width: 160, height: 72)
        let r = ImageRenderer(content: v.frame(width: size.width, height: size.height).background(.white))
        r.scale = 2
        return r.uiImage?.pngData()
    }
    private func faces(_ p: Preferences, _ s: WorshipState, _ now: Date) -> [(String, Data?)] {
        let e = DayEntry.make(at: now, prefs: p, state: s, mushaf: nil)
        return [("hasanat round", picture(HasanatWidgetView(entry: e, family: .accessoryCircular), .accessoryCircular)), ("hasanat wide", picture(HasanatWidgetView(entry: e, family: .accessoryRectangular), .accessoryRectangular)),
                ("quran round", picture(QuranWidgetView(entry: e, family: .accessoryCircular), .accessoryCircular)), ("quran wide", picture(QuranWidgetView(entry: e, family: .accessoryRectangular), .accessoryRectangular)),
                ("adhkar wide", picture(AdhkarWidgetView(entry: e, family: .accessoryRectangular), .accessoryRectangular)), ("tasbeeh round", picture(TasbeehWidgetView(entry: e, family: .accessoryCircular), .accessoryCircular)),
                ("now wide", picture(NowWidgetView(entry: e, family: .accessoryRectangular), .accessoryRectangular))]
    }
    func testTheLockScreenTellsNothingOfWhatWasRecorded() throws {
        var p = Preferences()
        let now = try XCTUnwrap(PrayerCalculator().calculate(CivilDate(year: 2026, month: 12, day: 29), p).time(.asr)).addingTimeInterval(3000), day = WorshipDay.today(now, p)
        let none = WorshipState()
        var much = WorshipState()
        for q in [Prayer.fajr, .dhuhr, .asr] { much.setPrayer(day, q, .jamaah) }
        much.quran.goal = 4; much.addPages(3, day)
        for _ in 0..<21 { much.tapTasbeeh(day) }
        for c in [AdhkarCategory.morning, .evening] { var r = much.remaining(c, day); for i in 0..<r.count / 2 { r[i] = 0 }; much.setRemaining(c, r, day) }
        // Shown, the two days differ, so the pictures do tell.
        for (a, b) in zip(faces(p, none, now), faces(p, much, now)) where a.0 != "now wide" { XCTAssertNotNil(a.1, a.0); XCTAssertNotEqual(a.1, b.1, a.0) }
        p.hideDetails = true
        for (a, b) in zip(faces(p, none, now), faces(p, much, now)) { XCTAssertNotNil(a.1, a.0); XCTAssertEqual(a.1, b.1, a.0) }
    }
}
