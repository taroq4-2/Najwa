import XCTest
import WidgetKit
import NajwaCore
@testable import Najwa

/// The ways from one dhikr, as the app itself holds them.
@MainActor final class DhikrLinkAppTests: XCTestCase {
    private var saved = (Preferences(), WorshipState(), false)
    private let zone = TimeZone(identifier: "Asia/Riyadh")!
    private var every: [Dhikr] { Adhkar.quranDuas + Adhkar.sunnahDuas + Adhkar.shortDhikr + AdhkarCategory.allCases.flatMap(Adhkar.items) }
    override func setUp() async throws { saved = (SettingsStore.load(), WorshipFile.load(), SettingsStore.setupDone); SettingsStore.setupDone = true }
    override func tearDown() async throws { SettingsStore.save(saved.0); let w = saved.1; WorshipFile.mutate { $0 = w }; SettingsStore.setupDone = saved.2 }

    /// What each widget shows for a day, its own link opens in Najwa.
    func testTheWidgetsLinkOpensWhatItShows() throws {
        let model = AppModel(); model.prefs.dhikr = DhikrPlan(); model.prefs.dhikr.own = ["دعائي لأمي"]; model.prefs.dhikr.sources.insert(.own); model.prefs.dhikr.putIn("بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا")
        let start = Date(timeIntervalSince1970: 1_798_000_020)
        for f in [WidgetFamily.accessoryInline, .accessoryRectangular, .systemSmall, .systemLarge] {
            for d in DhikrEntry.list((0..<120).map { start.addingTimeInterval(Double($0) * 600) }, prefs: model.prefs, family: f).map(\.dhikr) {
                let url = try XCTUnwrap(DhikrWay.url(d)); model.openDhikr = nil
                model.open(url)
                XCTAssertEqual(model.openDhikr?.isSame(d.text), true, d.text)
            }
        }
    }
    func testAnUnknownLinkStillOpensThePlan() {
        let model = AppModel()
        model.openPath("dhikr", "gone"); XCTAssertNil(model.openDhikr); XCTAssertEqual(model.settingsPath, [.dhikr])
        model.tab = .home; model.settingsPath = []
        model.openPath("dhikr", nil); XCTAssertNil(model.openDhikr); XCTAssertEqual(model.settingsPath, [.dhikr])
    }
    /// From its page to the one counter: the tasbeeh keeps its count when the same dhikr is opened again.
    func testCountingGoesToOnePlace() {
        let model = AppModel(), words = "لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ"
        model.count(.page(DhikrPlace(.evening, 3))); XCTAssertEqual(model.tab, .adhkar); XCTAssertEqual(model.adhkarCategory, .evening); XCTAssertEqual(model.adhkarAt, 3)
        model.openDhikr = Adhkar.entry(words); model.count(.tasbeeh(words))
        XCTAssertNil(model.openDhikr); XCTAssertEqual(model.homePath, [.tasbeeh]); XCTAssertEqual(model.worship.tasbeeh.currentWords, words)
        model.record(replans: false) { s in for _ in 0..<5 { s.tapTasbeeh(model.day) } }
        model.count(.tasbeeh(words)); XCTAssertEqual(model.worship.tasbeeh.count, 5)
    }
    /// Every design that is offered shows its dhikr whole; the same dhikr gives one design, not two.
    func testDesignsOfADhikr() throws {
        var offered = 0
        for d in every where LockDesign.holds(d) {
            let l = LockDesign.of(d, name: DhikrTell.name(d)); offered += 1
            XCTAssertEqual(l.text, d.text, "never shortened"); XCTAssertTrue(l.isOf(d)); XCTAssertFalse(l.name.isEmpty); XCTAssertLessThanOrEqual(l.name.count, 28)
            XCTAssertEqual(l, l.sanitized())
            let data = LockData.make(l, DayEntry.make(at: Date(), prefs: Preferences(), state: WorshipState(), mushaf: nil))
            XCTAssertEqual(data.value(.text).label, Adhkar.entry(d.text)?.source, "its source stands with it")
            XCTAssertEqual(DhikrWay.url(l, data, .accessoryRectangular), DhikrWay.url(d))
            XCTAssertFalse(l.inline.contains(.text), "not the same words over the clock and under it")
        }
        XCTAssertGreaterThan(offered, 40); XCTAssertLessThan(offered, every.count)
        for d in every where d.guide != nil { XCTAssertFalse(LockDesign.holds(d)) }
        let model = AppModel(), d = Adhkar.shortDhikr[0]; model.prefs.lockDesigns = []
        let a = try XCTUnwrap(model.lockDesign(of: d)), b = try XCTUnwrap(model.lockDesign(of: d))
        XCTAssertEqual(a.id, b.id); XCTAssertEqual(model.prefs.lockDesigns.count, 1)
        model.prefs.lockDesigns = (0..<LockDesign.most).map { i in var x = a; x.id = "\(i)"; x.text = "\(i)"; return x }
        XCTAssertNil(model.lockDesign(of: d)); XCTAssertEqual(model.prefs.lockDesigns.count, LockDesign.most)
    }
    /// Where no dhikr is shown whole there is no link to one: the design's own page is opened. And what is hidden is not named by a link.
    func testOnlyAWholeDhikrIsLinked() throws {
        let day = DayEntry.make(at: Date(), prefs: Preferences(), state: WorshipState(), mushaf: nil)
        for l in LockDesign.ready where l.rect != .words { XCTAssertNil(DhikrWay.url(l, LockData.make(l, day), .accessoryRectangular)) }
        let l = LockDesign.of(Adhkar.shortDhikr[0], name: "x")
        XCTAssertNil(DhikrWay.url(l, LockData.make(l, day), .accessoryCircular))
        var mine = l; mine.text = "كلمات كتبتها"; XCTAssertNil(DhikrWay.url(mine, LockData.make(mine, day), .accessoryRectangular))
        var p = Preferences(); p.hideDetails = true
        let hidden = DayEntry.make(at: Date(), prefs: p, state: WorshipState(), mushaf: nil)
        XCTAssertNil(DhikrWay.url(l, LockData.make(l, hidden), .accessoryRectangular))
    }
    func testChoicesAreInTheBackup() throws {
        var p = Preferences(), w = WorshipState(); p.dhikr.putIn("بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا"); w.tasbeeh.choose("لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ")
        let a = try Backup.open(Backup.make(p, w, password: nil), password: nil, current: Preferences(), worship: WorshipState())
        XCTAssertEqual(a.prefs.dhikr.picked, p.dhikr.picked); XCTAssertEqual(a.worship.tasbeeh.currentWords, w.tasbeeh.currentWords)
        // The count that comes from Android belongs to its own phrase.
        XCTAssertNil(try Backup.open(Data(AndroidSample.plain.utf8), password: nil, current: Preferences(), worship: w).worship.tasbeeh.words)
        // Words Najwa does not know are not put on the tasbeeh by a file.
        w.tasbeeh.words = "كلام من ملف"
        XCTAssertNil(try Backup.open(Backup.make(p, w, password: nil), password: nil, current: Preferences(), worship: WorshipState()).worship.tasbeeh.words)
    }
}
