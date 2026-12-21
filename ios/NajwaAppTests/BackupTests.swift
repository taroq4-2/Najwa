import XCTest
import UIKit
import UserNotifications
import NajwaCore
import WidgetKit
@testable import Najwa

/// Backups made on either platform open here, protected or not.
final class BackupTests: XCTestCase {
    private func sample() -> (Preferences, WorshipState) {
        var p = Preferences(), w = WorshipState()
        p.iqamaMinutes[.fajr] = 27; p.widgetOpacity = 40
        let d = CivilDate(year: 2026, month: 11, day: 29)
        w.setPrayer(d, .fajr, .jamaah); w.addPages(9, d); w.quran.verses = [3, 4]
        return (p, w)
    }
    func testPlainRoundTrip() throws {
        let (p, w) = sample()
        let a = try Backup.open(Backup.make(p, w, password: nil), password: nil, current: Preferences(), worship: WorshipState())
        XCTAssertEqual(a.prefs, p); XCTAssertEqual(a.worship, w)
    }
    func testProtectedRoundTripAndWrongPassword() throws {
        let (p, w) = sample()
        let data = try Backup.make(p, w, password: "secret-12")
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("iqama"), "nothing readable without the password")
        XCTAssertThrowsError(try Backup.open(data, password: nil, current: p, worship: w)) { XCTAssertEqual($0 as? Backup.Failure, .needsPassword) }
        XCTAssertThrowsError(try Backup.open(data, password: "secret-13", current: p, worship: w)) { XCTAssertEqual($0 as? Backup.Failure, .wrongPassword) }
        let a = try Backup.open(data, password: "secret-12", current: Preferences(), worship: WorshipState())
        XCTAssertEqual(a.prefs, p); XCTAssertEqual(a.worship, w)
    }
    private func check(_ a: Backup.Archive) {
        let p = a.prefs, w = a.worship
        XCTAssertEqual(p.city.name, "القاهرة"); XCTAssertEqual(p.city.zone, "Africa/Cairo"); XCTAssertEqual(p.method, .egyptian)
        XCTAssertTrue(p.hanafi); XCTAssertEqual(p.highLatitude, .seventh); XCTAssertTrue(p.hour24); XCTAssertEqual(p.theme, .dark)
        XCTAssertTrue(p.adhanNotifications); XCTAssertEqual(p.adhanPrayers, [.fajr, .isha]); XCTAssertEqual(p.iqama(.fajr), 22); XCTAssertEqual(p.prayerWindow(.fajr), 40)
        XCTAssertEqual(p.offset(.fajr), 2); XCTAssertEqual(p.hijriOffset, 1); XCTAssertEqual(p.widgetOpacity, 60); XCTAssertEqual(p.digits, .latin)
        XCTAssertTrue(p.weeklySummary); XCTAssertTrue(p.logCheckIn); XCTAssertTrue(p.largeDisplay); XCTAssertEqual(p.secondCity?.name, "مكة")
        XCTAssertEqual(p.mosque?.name, "جامع الحي"); XCTAssertEqual(p.mosque?.jumuah, 70); XCTAssertEqual(p.goalKind, .pages); XCTAssertEqual(p.goalValue, 8)
        XCTAssertEqual(w.quran.page, 123); XCTAssertEqual(w.quran.khatmas, 2); XCTAssertEqual(w.quran.days["2026-11-29"], 3); XCTAssertEqual(w.quran.khatmaLog.count, 2)
        XCTAssertEqual(w.quran.verses, [10, 255]); XCTAssertEqual(w.quran.highlights, [7: 0])
        XCTAssertEqual(w.adhkarDone["morning"], ["2026-11-27", "2026-11-28"]); XCTAssertEqual(w.tasbeeh.total, 500); XCTAssertEqual(w.tasbeeh.count, 7)
        XCTAssertEqual(w.records["2026-11-29"]?.count, 2); XCTAssertEqual(w.qadaPerDay, 2); XCTAssertEqual(w.log.qada, 4)
        XCTAssertEqual(w.log.status(CivilDate(year: 2026, month: 11, day: 28), .fajr), .jamaah)
        XCTAssertEqual(w.log.status(CivilDate(year: 2026, month: 11, day: 28), .asr), .late)
        XCTAssertEqual(w.log.status(CivilDate(year: 2026, month: 11, day: 27), .dhuhr), .onTime)
    }
    func testAndroidPlain() throws { check(try Backup.open(Data(AndroidSample.plain.utf8), password: nil, current: Preferences(), worship: WorshipState())) }
    func testAndroidProtected() throws {
        let data = Data(AndroidSample.encrypted.utf8)
        XCTAssertThrowsError(try Backup.open(data, password: "no", current: Preferences(), worship: WorshipState()))
        check(try Backup.open(data, password: "najwa-test-1", current: Preferences(), worship: WorshipState()))
    }
    func testAndroidSettingsAloneKeepTheRecords() throws {
        var o = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(AndroidSample.plain.utf8)) as? [String: Any])
        o["data"] = nil
        let (_, w) = sample()
        let a = try Backup.open(JSONSerialization.data(withJSONObject: o), password: nil, current: Preferences(), worship: w)
        XCTAssertEqual(a.worship, w)
    }
    func testHarmfulNumbersAreBroughtBack() throws {
        var o = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(AndroidSample.plain.utf8)) as? [String: Any])
        o["iqamaMinutes"] = ["FAJR": Int.max, "DHUHR": -5]
        o["offsets"] = ["FAJR": Int.max]
        o["suhoorMinutes"] = Int.max; o["widgetOpacity"] = 900; o["elevation"] = Int.max
        var data = try XCTUnwrap(o["data"] as? [String: Any]), sets = try XCTUnwrap(data["preferences"] as? [String: Any])
        sets["worship"] = ["d_2026-11-29": ["t": "s", "v": "q:1,quran.range,9223372036854775807,ANY_TIME,121"], "seq": ["t": "l", "v": Int.max]]
        sets["tasbeeh"] = ["total": ["t": "i", "v": Int.max], "count": ["t": "i", "v": Int.max], "step": ["t": "i", "v": -9], "phrase": ["t": "i", "v": 999]]
        data["preferences"] = sets; o["data"] = data
        let a = try Backup.open(JSONSerialization.data(withJSONObject: o), password: nil, current: Preferences(), worship: WorshipState())
        XCTAssertLessThanOrEqual(a.prefs.iqama(.fajr), 120); XCTAssertGreaterThanOrEqual(a.prefs.iqama(.dhuhr), 1)
        XCTAssertLessThanOrEqual(a.prefs.offset(.fajr), 60); XCTAssertLessThanOrEqual(a.prefs.suhoorMinutes, 180); XCTAssertEqual(a.prefs.widgetOpacity, 100); XCTAssertLessThanOrEqual(a.prefs.elevation, 6000)
        // What follows would trap or hang if any of it had come through.
        _ = upcomingAlerts(from: Date(), prefs: a.prefs); _ = stageBoundaries(from: Date(), prefs: a.prefs); _ = timerWindows(from: Date(), prefs: a.prefs)
        var w = a.worship
        _ = w.tapTasbeeh(CivilDate(year: 2026, month: 11, day: 29)); w.addPages(1, CivilDate(year: 2026, month: 11, day: 29))
        _ = DaySummary.build(w, a.prefs, now: Date(), mushaf: Mushaf.shared())
    }
    /// A plan, an undo or a session from a harmful file must not stop the app at every launch.
    func testHarmfulWorshipIsBroughtBack() throws {
        var w = WorshipState()
        w.quran.planEnd = "9223372036854775807-01-01"; w.quran.khatmaStart = "0-99-99"
        w.quran.undo = try JSONDecoder().decode(QuranState.UndoPoint.self, from: Data(#"{"id":"x","page":9223372036854775807,"khatmas":-1,"count":-9}"#.utf8))
        w.adhkar["after"] = AdhkarProgress(date: "2026-11-29", remaining: [Int.max], session: Int.max)
        w.adhkar["after"]?.carried = Int.max
        w.tasbeeh.last = try JSONDecoder().decode(TasbeehState.Round.self, from: Data(#"{"target":-9223372036854775808,"step":7,"rounds":9223372036854775807}"#.utf8))
        w.qadaFrom = ["x": true, "2026-99-99:FAJR": true, "\(CivilDate(Date(), in: .current)):SUNRISE": true, "\(CivilDate(Date(), in: .current)):ASR": true]
        let c = Backup.clean(w)
        XCTAssertLessThanOrEqual(c.adhkar["after"]?.carried ?? 0, 100_000); XCTAssertNil(c.tasbeeh.last); XCTAssertEqual(c.qadaFrom.count, 1)
        XCTAssertNil(c.quran.planEnd); XCTAssertNil(c.quran.khatmaStart); XCTAssertNil(c.quran.undo)
        XCTAssertLessThanOrEqual(c.adhkar["after"]?.session ?? 0, 100_000)
        _ = DaySummary.build(c, Preferences(), now: Date(), mushaf: nil)
        XCTAssertNil(CivilDate(iso: "9223372036854775807-01-01"))
    }
    func testHiddenDetailsAndAlarmSilence() throws {
        var p = Preferences()
        let now = Date(), e = try XCTUnwrap(PrayerCalculator().around(now, p).flatMap(\.events).first { $0.prayer.isPrayer && $0.time > now })
        let a = ScheduledAlert(kind: .adhan, event: e, at: e.time), at = Int(e.time.timeIntervalSince1970)
        func c(_ alarms: Set<Int> = []) throws -> UNMutableNotificationContent {
            try XCTUnwrap(NotificationScheduler.content(a, p, WorshipState(), WorshipDay.today(now, p), alarms: alarms))
        }
        XCTAssertNotNil(try c().sound); XCTAssertNil(try c([at]).sound)
        p.hideDetails = true; p.silenceButton = true; p.silencePrayers = Set(Prayer.daily)
        let h = try c()
        XCTAssertEqual(h.body, T("system_private_alert")); XCTAssertEqual(h.subtitle, ""); XCTAssertTrue(h.attachments.isEmpty)
        // The words an automation looks for stay, the prayer's name does not.
        XCTAssertTrue(h.title.contains(NotificationScheduler.adhanWords)); XCTAssertFalse(h.title.contains(e.prayer.name))
        XCTAssertEqual(h.categoryIdentifier, NotificationScheduler.hiddenSilenceCategory)
        p.silencePrayers = []
        XCTAssertEqual(try c().categoryIdentifier, "")
    }
    /// The automation that silences the phone must answer the adhan alone, in every language.
    func testAdhanWordsAreInNoOtherAlert() throws {
        for lang in ["ar", "en", "id", "ur", "bn", "hi", "tr"] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: lang, ofType: "lproj")), b = try XCTUnwrap(Bundle(path: path))
            func text(_ k: String) -> String { b.localizedString(forKey: k, value: nil, table: nil) }
            let title = text("alert_adhan_title_ios").replacingOccurrences(of: "%1$@", with: "\u{1}"), words = NotificationScheduler.words(title)
            XCTAssertGreaterThan(words.count, 5, lang); XCTAssertTrue(title.contains("\u{1}"), lang)
            for k in ["notify_pre_title", "notify_pre_body", "alert_subtitle_ios", "alert_iqama_left_ios", "notify.iqama_title %@", "timer_alert_adhan", "timer_alert_iqama",
                      "after_prayer_title", "after_prayer_text", "log_check_title", "log_check_text", "log_check_fajr_text", "notify.friday_title", "system_friday_detail", "system_private_alert"] {
                XCTAssertFalse(text(k).contains(words), "\(lang) \(k)")
            }
        }
    }
    /// Run far from any prayer, or at one kept out of silence, the shortcut gets a minute: not half an hour, not the past.
    func testSilenceIsShortWhereNoneWasAsked() throws {
        var p = Preferences()
        p.silencePrayers = Set(Prayer.daily)
        let events = PrayerCalculator().around(Date(), p).flatMap(\.events), fajr = try XCTUnwrap(events.last { $0.prayer == .fajr && $0.time < Date().addingTimeInterval(86_400) })
        let far = fajr.time.addingTimeInterval(-3600)
        XCTAssertEqual(silenceUntil(p, now: far), far.addingTimeInterval(60))
        XCTAssertEqual(silenceUntil(p, now: fajr.time), fajr.time.addingTimeInterval(Double(p.window(fajr)) * 60))
        p.silencePrayers.remove(.fajr)
        XCTAssertEqual(silenceUntil(p, now: fajr.time), fajr.time.addingTimeInterval(60))
    }
    /// The minutes given to the shortcut are rounded up, so the silence never ends before the prayer's time.
    func testSilenceMinutesNeverEndEarly() {
        let now = Date()
        XCTAssertEqual(silenceMinutes(until: now.addingTimeInterval(29 * 60 + 59), now: now), 30)
        XCTAssertEqual(silenceMinutes(until: now.addingTimeInterval(30 * 60), now: now), 30)
        XCTAssertEqual(silenceMinutes(until: now.addingTimeInterval(61), now: now), 2)
        XCTAssertEqual(silenceMinutes(until: now.addingTimeInterval(-60), now: now), 1)
    }
    /// An Arabic sentence that opens with a Latin word keeps its right-to-left order.
    func testRightToLeftSentenceOpeningInLatin() {
        let s = rightToLeftStart("iPhone لا يسمح")
        if Bundle.main.preferredLocalizations.first == "ar" { XCTAssertEqual(s.unicodeScalars.first, "\u{200F}") }
        XCTAssertEqual(rightToLeftStart("Siri"), "Siri")
        XCTAssertEqual(rightToLeftStart("لا يسمح iPhone"), "لا يسمح iPhone")
    }
    /// Enlarged pages keep equal lines: no word is lost and none runs past the edge.
    func testEnlargedPagesKeepEqualLines() throws {
        let m = try XCTUnwrap(Mushaf.shared())
        for page in [1, 2, 3, 50, 293, 604] {
            let words = m.page(page).reduce(0) { $0 + MushafPageLayout.tokens($1.text).count }
            for size in [20, 34, 60] as [CGFloat] {
                let l = MushafPageLayout.enlarged(m, page: page, width: 360, fontSize: size)
                var seen = 0
                for case .line(let w) in l.rows {
                    seen += w.count
                    XCTAssertLessThanOrEqual(w.reduce(0) { $0 + $1.width } + l.space * CGFloat(w.count - 1), 362, "page \(page) at \(size)")
                }
                XCTAssertEqual(seen, words, "page \(page) at \(size)")
            }
        }
    }
    func testRubbishIsRefused() {
        for s in ["", "{}", "[]", "hello", "{\"najwaBackup\":1}"] {
            XCTAssertThrowsError(try Backup.open(Data(s.utf8), password: nil, current: Preferences(), worship: WorshipState()), s)
        }
    }
}

import AVFoundation
final class SoundTests: XCTestCase {
    func testTheBundledAdhansAreReadyForAlerts() throws {
        for name in ["adhan1", "adhan2"] {
            let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "caf"), name)
            let f = try AVAudioFile(forReading: url)
            let seconds = Double(f.length) / f.processingFormat.sampleRate
            XCTAssertTrue((5...30).contains(seconds), "\(name) \(seconds)")
        }
        XCTAssertNotNil(Bundle.main.url(forResource: "silence", withExtension: "caf"))
    }
    func testAPersonsOwnFileIsCutFadedAndKept() throws {
        let source = try XCTUnwrap(Bundle.main.url(forResource: "adhan_2", withExtension: "m4a"))
        try AdhanFiles.importFile(source)
        XCTAssertTrue(AdhanFiles.hasCustom)
        let f = try AVAudioFile(forReading: AdhanFiles.custom)
        let seconds = Double(f.length) / f.processingFormat.sampleRate
        XCTAssertTrue((5...29.5).contains(seconds), "\(seconds)")
        let b = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: f.processingFormat, frameCapacity: AVAudioFrameCount(f.length)))
        try f.read(into: b)
        let p = try XCTUnwrap(b.floatChannelData?[0]), n = Int(b.frameLength)
        let loud = (0..<n).reduce(Float(0)) { max($0, abs(p[$1])) }
        XCTAssertGreaterThan(loud, 0.05, "it is not silence")
        XCTAssertLessThan((n - 200..<n).reduce(Float(0)) { max($0, abs(p[$1])) }, 0.02, "it fades out")
        XCTAssertEqual(AdhanFiles.name(.custom), AdhanFiles.custom.lastPathComponent)
        AdhanFiles.removeCustom()
        XCTAssertFalse(AdhanFiles.hasCustom)
        XCTAssertEqual(AdhanFiles.name(.custom), "adhan2.caf", "a removed file falls back")
    }
    func testWhatIsNotSoundIsRefused() throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "x.mp3")
        try Data("not audio".utf8).write(to: url)
        XCTAssertThrowsError(try AdhanFiles.importFile(url))
    }
    func testEachPrayerHasItsOwnSound() {
        var p = Preferences()
        XCTAssertEqual(p.sound(.asr), .adhan2)
        p.soundFor["ASR"] = .system
        XCTAssertEqual(p.sound(.asr), .system); XCTAssertEqual(p.sound(.isha), .adhan2)
        p.fajrOwnSound = true; p.fajrSound = .adhan1
        XCTAssertEqual(p.sound(.fajr), .adhan1)
        p.soundFor["FAJR"] = AdhanSound.none
        XCTAssertEqual(p.sound(.fajr), AdhanSound.none)
    }
}

final class GlassTests: XCTestCase {
    func testTheHomeScreenPictureIsReducedAndBlurred() throws {
        let size = CGSize(width: 1206, height: 2622)
        let image = UIGraphicsImageRenderer(size: size, format: { let f = UIGraphicsImageRendererFormat(); f.scale = 1; return f }()).image { c in
            for i in 0..<40 { (i % 2 == 0 ? UIColor.white : .black).setFill(); c.fill(CGRect(x: CGFloat(i) * 30, y: 0, width: 30, height: 2622)) }
        }
        XCTAssertTrue(Wallpaper.save(try XCTUnwrap(image.jpegData(compressionQuality: 0.8))))
        let small = try XCTUnwrap(Wallpaper.load())
        XCTAssertLessThanOrEqual(small.size.width, 111)
        XCTAssertEqual(small.size.height / small.size.width, 2622.0 / 1206.0, accuracy: 0.05)
        Wallpaper.remove()
        XCTAssertNil(Wallpaper.load())
        XCTAssertFalse(Wallpaper.save(Data("not a picture".utf8)))
        let thin = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 4000)).image { $0.fill(CGRect(x: 0, y: 0, width: 10, height: 4000)) }
        XCTAssertFalse(Wallpaper.save(try XCTUnwrap(thin.pngData())), "not the shape of a screen")
    }
    func testEveryPlaceStaysOnTheScreen() {
        let screen = CGSize(width: 402, height: 874)
        for (family, size) in [(WidgetFamilyCase.small, CGSize(width: 164, height: 164)), (.medium, CGSize(width: 348, height: 164)), (.large, CGSize(width: 348, height: 364))] {
            for row in [SpotRow.top, .middle, .bottom] { for side in [SpotSide.left, .right] {
                var spot = Spot(); spot.row = row; spot.side = side
                let f = Wallpaper.frame(size, family.family, spot, screen)
                XCTAssertTrue(CGRect(origin: .zero, size: screen).contains(f), "\(family) \(row) \(side) \(f)")
            } }
        }
    }
}

enum WidgetFamilyCase { case small, medium, large
    var family: WidgetFamily { switch self { case .small: .systemSmall; case .medium: .systemMedium; case .large: .systemLarge } }
}

final class AlertTests: XCTestCase {
    func testEachPrayerHasItsPicture() throws {
        for p in Prayer.daily {
            for iqama in [false, true] {
                let url = try XCTUnwrap(AlertArt.file(p, iqama: iqama, accent: .jade))
                XCTAssertNotNil(UIImage(contentsOfFile: url.path)); XCTAssertLessThan(try Data(contentsOf: url).count, 400_000)
                let art = try UNNotificationAttachment(identifier: "art", url: url)
                XCTAssertFalse(art.type.isEmpty)
                try? FileManager.default.removeItem(at: url)
            }
        }
    }
    func testTheCardFollowsThePrayer() throws {
        var p = Preferences()
        p.iqamaMinutes[.asr] = 15; p.prayerMinutes[.asr] = 30
        let day = try XCTUnwrap(PrayerCalculator().around(Date(), p).first), asr = try XCTUnwrap(day.time(.asr))
        let m = AlertCardModel(prayer: .asr, adhan: asr, prefs: p)
        XCTAssertEqual(m.phase(asr.addingTimeInterval(-60)), .toAdhan); XCTAssertEqual(m.phase(asr.addingTimeInterval(60)), .toIqama)
        XCTAssertEqual(m.phase(asr.addingTimeInterval(16 * 60)), .praying); XCTAssertEqual(m.phase(asr.addingTimeInterval(40 * 60)), .passed)
        XCTAssertEqual(m.steps.count, 3); XCTAssertEqual(m.cells.count, 5); XCTAssertEqual(m.cells.filter(\.active).map(\.prayer), [.asr])
        for s in m.steps { XCTAssertGreaterThan(s.range.upperBound, s.range.lowerBound) }
    }
}
