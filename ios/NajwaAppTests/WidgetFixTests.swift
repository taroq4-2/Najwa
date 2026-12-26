import SwiftUI
import WidgetKit
import XCTest
import NajwaCore
@testable import Najwa

/// Faults met in the widgets and in Siri: who is excused, what is hidden, and touches that follow one another quickly.
@MainActor final class WidgetFixTests: XCTestCase {
    private var saved = (Preferences(), WorshipState())
    override func setUp() async throws { saved = (SettingsStore.load(), WorshipFile.load()) }
    override func tearDown() async throws { SettingsStore.save(saved.0); WorshipFile.replace(saved.1); DhikrHold.clear() }

    /// Somewhere the time of Asr has just ended, whatever the hour of the test.
    private func justAfterAsr(_ now: Date) throws -> Preferences {
        var p = Preferences(); p.method = .mwl; p.jumuah = false; p.prayerLog = true
        for o in -11...12 { for d in stride(from: -7.0, through: 7, by: 0.5) {
            p.city = City(name: "T", latitude: 10, longitude: min(max(Double(o) * 15 + d, -180), 180), zone: o == 0 ? "GMT" : "Etc/GMT" + (o > 0 ? "-\(o)" : "+\(-o)"))
            if let m = DhikrDeck.moment(now, p), m.category == .after, m.prayer == .asr, let from = m.from, let to = m.to, now.timeIntervalSince(from) > 120, to.timeIntervalSince(now) > 120 { return p }
        } }
        throw XCTSkip("no such place")
    }
    /// Who is excused sees the evening's adhkar after Asr: a touch counts the one that is seen, and opens it.
    func testAnExcusedPersonCountsWhatIsSeen() async throws {
        let now = Date(); var p = try justAfterAsr(now)
        p.dhikr = DhikrReady.hours.applied(to: DhikrPlan()); p.dhikr.tap = .count
        var w = WorshipState(); let day = WorshipDay.today(now, p); w.log.startExcuse(day)
        SettingsStore.save(p); WorshipFile.replace(w)
        let e = try XCTUnwrap(DhikrEntry.list([now], prefs: p, family: .systemLarge, state: w).first)
        XCTAssertTrue(Adhkar.evening.contains { $0.text == e.dhikr.text }); XCTAssertEqual(e.said?.count, 0)
        let before = WorshipFile.load().remaining(.evening, day).reduce(0, +)
        _ = try await CountDhikrIntent(e.dhikr).perform()
        XCTAssertEqual(WorshipFile.load().remaining(.evening, day).reduce(0, +), before - 1, "the touch is counted")
        XCTAssertEqual(DhikrHold.now()?.text, e.dhikr.text, "and the dhikr stays under the finger")
        var x = LockDesign.ready[0]; x.rect = .hero; x.slots = [.dhikr, .prayer, .none, .none]
        let data = LockData.make(x, DayEntry.make(at: now, prefs: p, state: w, mushaf: nil))
        XCTAssertEqual(data.link(x, .accessoryRectangular)?.absoluteString, "najwa://dhikr")
        XCTAssertEqual(DhikrWay.url(e.dhikr, at: e.date, e.prefs, excused: e.excused), DhikrWay.url(e.dhikr))
    }
    /// The words the person wrote, loved or not, are never shown or said on the Lock Screen while details are hidden.
    func testOwnWordsAreHidden() {
        var p = Preferences(); p.hideDetails = true; p.dhikr.moment = false
        p.dhikr.own = ["دعائي لأمي"]; p.dhikr.loved = p.dhikr.own + [Adhkar.shortDhikr[0].text]
        for sources in [Set<DhikrSource>([.own]), [.loved], [.own, .loved, .short]] {
            p.dhikr.sources = sources
            for i in 0..<60 {
                let at = Date(timeIntervalSince1970: 1_798_000_030 + Double(i) * 60)
                XCTAssertNotEqual(MomentIntent.dhikr(p, now: at, skip: i).text, p.dhikr.own[0], "Siri \(sources)")
                let l = LockDesign.ready[5], v = LockData.make(l, DayEntry.make(at: at, prefs: p, state: WorshipState(), mushaf: nil)).value(.dhikr)
                XCTAssertNotEqual(v.text, p.dhikr.own[0], "design \(sources)")
                for f in [WidgetFamily.accessoryRectangular, .accessoryInline] { XCTAssertNotEqual(DhikrEntry.list([at], prefs: p, family: f)[0].dhikr.text, p.dhikr.own[0], "widget \(sources)") }
            }
        }
    }
    /// With details hidden the Lock Screen's hasanat look the same whatever was done.
    func testTheLockScreenTellsNoHasanat() throws {
        var p = Preferences(); let at = Date(), day = WorshipDay.today(at, p)
        var done = WorshipState(); done.setRemaining(.morning, Adhkar.morning.map { _ in 0 }, day)
        func picture(_ s: WorshipState, _ f: WidgetFamily) throws -> Data {
            let r = ImageRenderer(content: HasanatWidgetView(entry: DayEntry.make(at: at, prefs: p, state: s, mushaf: nil), family: f).frame(width: 160, height: 72).background(.black).environment(\.colorScheme, .dark))
            return try XCTUnwrap(r.uiImage?.pngData())
        }
        for f in [WidgetFamily.accessoryRectangular, .accessoryCircular] {
            p.hideDetails = false; XCTAssertNotEqual(try picture(done, f), try picture(WorshipState(), f))
            p.hideDetails = true; XCTAssertEqual(try picture(done, f), try picture(WorshipState(), f), "\(f)")
        }
    }
    /// Two quick touches on a dhikr said once: the second does not count the next one, which was not on the widget yet.
    func testTwoTouchesCountOnlyWhatIsSeen() async throws {
        var p = Preferences(); p.hideDetails = false; SettingsStore.save(p)
        let day = WorshipDay.today(Date(), p), i = try XCTUnwrap(Adhkar.morning.indices.dropLast().first { Adhkar.morning[$0].count == 1 })
        var w = WorshipState(); w.setRemaining(.morning, Adhkar.morning.indices.map { $0 < i ? 0 : Adhkar.morning[$0].count }, day); WorshipFile.replace(w)
        for _ in 0..<2 { _ = try await AdhkarTapIntent(.morning, i).perform() }
        let left = WorshipFile.load().remaining(.morning, day)
        XCTAssertEqual(left[i], 0); XCTAssertEqual(left[i + 1], Adhkar.morning[i + 1].count)
    }
    /// At every minute of a day what the widget of the moment says is what holds then.
    func testTheStepOfTheMomentChangesOnTime() {
        var p = Preferences(); p.prayerLog = true
        let noon = Date(timeIntervalSince1970: 1_798_000_030), day = WorshipDay.today(noon, p)
        var s = WorshipState(); for q in Prayer.daily { s.log.set(day, q, .onTime) }
        let points = DayEntry.moments(from: noon, p, horizon: 12 * 3600); XCTAssertLessThanOrEqual(points.count, 31)
        var i = 0, t = noon, kinds = Set<StepKind>()
        while t < points[points.count - 1] {
            while i + 1 < points.count, points[i + 1] <= t { i += 1 }
            let truth = DaySummary.build(s, p, now: t, mushaf: nil).next, shown = DaySummary.build(s, p, now: points[i], mushaf: nil).next
            XCTAssertEqual(shown, truth, "\(t)"); kinds.insert(truth.kind); t += 60
        }
        XCTAssertTrue(kinds.contains(.afterPrayer))
    }
    /// «12:23 PM» does not fit under each of the five names on the Lock Screen: the time stands alone there, whatever its digits.
    func testTheTimeAlone() {
        for (time, hour) in [("12:23 PM", "12:23"), ("12:23 ÖS", "12:23"), ("١٢:٢٣ م", "١٢:٢٣"), ("17:05", "17:05"), ("", "")] {
            XCTAssertEqual(PrayerCellModel(prayer: .dhuhr, name: "", time: time, active: false, passed: false, status: nil, future: true).hour, hour)
        }
    }
    /// How long a timeline of the Lock Screen takes, and how many entries it has.
    func testMeasureTheLockTimeline() {
        var p = Preferences(); p.dhikr.minutes = 1
        let at = Date(timeIntervalSince1970: 1_798_000_030), s = WorshipState()
        for d in LockDesign.ready { for f in [WidgetFamily.accessoryRectangular, .accessoryCircular] {
            let t = ProcessInfo.processInfo.systemUptime, day = d.day(at, p, s), points = LockClock.moments(from: at, d, day, f, p)
            for x in points { _ = LockData.make(d.worn(day.moment(at: x), p), DayEntry.make(at: x, prefs: LockData.prefs(p, for: d), state: s, mushaf: nil)) }
            print("LOCKTIME \(d.id) \(f) entries \(points.count) ms \(Int((ProcessInfo.processInfo.systemUptime - t) * 1000))")
            XCTAssertLessThanOrEqual(points.count, LockClock.most)
        } }
    }
}
