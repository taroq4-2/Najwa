import XCTest
@testable import NajwaCore

final class GoldenTests: XCTestCase {
    struct Row: Decodable {
        let city: String, lat: Double, lon: Double, zone: String, method: String, hanafi: Bool, high: String
        let fajr: Double, isha: Double, elevation: Int, hijri: Int, offFajr: Int, offIsha: Int, date: String, times: [Int], ok: Bool
    }

    /// Every case exported from the Kotlin core must match to the second.
    func testMatchesAndroidCoreExactly() throws {
        let url = try XCTUnwrap(Bundle.module.url(forResource: "golden", withExtension: "json"))
        let rows = try JSONDecoder().decode([Row].self, from: Data(contentsOf: url))
        XCTAssertGreaterThan(rows.count, 1500)
        let calculator = PrayerCalculator()
        var mismatches: [String] = []
        for row in rows {
            var p = Preferences()
            p.city = City(name: row.city, latitude: row.lat, longitude: row.lon, zone: row.zone)
            p.method = try XCTUnwrap(Method(rawValue: row.method))
            p.hanafi = row.hanafi
            p.highLatitude = try XCTUnwrap(HighLatitude(rawValue: row.high))
            p.customFajr = row.fajr; p.customIsha = row.isha
            p.elevation = row.elevation; p.hijriOffset = row.hijri
            p.offsets = [.fajr: row.offFajr, .isha: row.offIsha]
            let day = calculator.calculate(try XCTUnwrap(CivilDate(iso: row.date)), p)
            let times = day.events.map { Int($0.time.timeIntervalSince1970) }
            if day.complete != row.ok || times != row.times {
                mismatches.append("\(row.city) \(row.method) hanafi=\(row.hanafi) \(row.high) \(row.date): \(times) != \(row.times)")
            }
        }
        XCTAssertTrue(mismatches.isEmpty, "\(mismatches.count) mismatches, first: \(mismatches.prefix(3).joined(separator: "\n"))")
    }

    func testCivilDateRoundTripAndWeekday() {
        for day in stride(from: -800_000, through: 800_000, by: 997) { XCTAssertEqual(CivilDate(epochDay: day).epochDay, day) }
        XCTAssertEqual(CivilDate(year: 2026, month: 11, day: 20).isoWeekday, 5) // Friday
        XCTAssertEqual(CivilDate(year: 1970, month: 1, day: 1).epochDay, 0)
    }
}

final class CountdownTests: XCTestCase {
    private let prefs = Preferences()
    private func dhuhr() -> PrayerEvent {
        PrayerCalculator().calculate(CivilDate(year: 2026, month: 11, day: 18), prefs).events.first { $0.prayer == .dhuhr }!
    }

    func testFourStagesAroundDhuhr() {
        let adhan = dhuhr().time
        func stage(_ offset: TimeInterval) -> (Prayer?, Stage?) {
            let now = adhan.addingTimeInterval(offset)
            let c = widgetCountdown(now, prefs)
            return (c?.prayer, c?.stage(at: now))
        }
        XCTAssertEqual(stage(-30 * 60).1, .adhan)
        XCTAssertEqual(stage(-5 * 60).1, .soon)
        XCTAssertEqual(stage(5 * 60).1, .iqama)          // iqama after 20 min
        XCTAssertEqual(stage(20 * 60).1, .prayer)        // prayer window 30 min
        XCTAssertEqual(stage(20 * 60).0, .dhuhr)
        XCTAssertEqual(stage(31 * 60).0, .asr)            // then the next adhan
        XCTAssertEqual(stage(31 * 60).1, .adhan)
    }

    func testProgressFillsUp() {
        let adhan = dhuhr().time
        let early = widgetCountdown(adhan.addingTimeInterval(-3 * 3600), prefs)!
        let late = widgetCountdown(adhan.addingTimeInterval(-10 * 60), prefs)!
        XCTAssertLessThan(early.progress(at: adhan.addingTimeInterval(-3 * 3600)), late.progress(at: adhan.addingTimeInterval(-10 * 60)))
    }

    func testBoundariesIncludeEveryStageChange() {
        let adhan = dhuhr().time
        let points = stageBoundaries(from: adhan.addingTimeInterval(-3600), prefs: prefs)
        let offsets: [TimeInterval] = [-600, 0, 20 * 60, 30 * 60]
        for offset in offsets { XCTAssertTrue(points.contains(adhan.addingTimeInterval(offset)), "\(offset)") }
    }

    func testAlertsAreCappedSortedAndIncludeFriday() {
        var p = prefs
        p.adhanNotifications = true; p.iqamaNotifications = true; p.fridayReminder = true
        let alerts = upcomingAlerts(from: dhuhr().time.addingTimeInterval(-3600), prefs: p, days: 8)
        XCTAssertLessThanOrEqual(alerts.count, maxPendingNotifications)
        XCTAssertEqual(alerts.map(\.at), alerts.map(\.at).sorted())
        XCTAssertTrue(alerts.contains { $0.kind == .friday })
        XCTAssertEqual(Set(alerts.map(\.id)).count, alerts.count)
    }
}

final class TimerTests: XCTestCase {
    private func dhuhr(_ p: Preferences) -> Date {
        PrayerCalculator().calculate(CivilDate(year: 2026, month: 11, day: 18), p).time(.dhuhr)!
    }

    func testTimersAppearFiveMinutesBeforeAdhanAndIqama() {
        let p = Preferences()                                    // five minutes each by default; Dhuhr iqama after 20 min
        let adhan = dhuhr(p)
        let w = timerWindows(from: adhan.addingTimeInterval(-3600), prefs: p)
        let a = w.first { $0.kind == .adhan && $0.prayer == .dhuhr }!
        let i = w.first { $0.kind == .iqama && $0.prayer == .dhuhr }!
        XCTAssertEqual(a.showFrom, adhan.addingTimeInterval(-300))
        XCTAssertEqual(a.target, adhan)
        XCTAssertEqual(i.showFrom, adhan.addingTimeInterval(900))
        XCTAssertEqual(i.target, adhan.addingTimeInterval(1200))
        XCTAssertEqual(Set(w.map(\.id)).count, w.count)
    }

    func testIqamaTimerNeverStartsBeforeAdhan() {
        var p = Preferences()
        p.timerIqamaLead = 20; p.iqamaMinutes[.dhuhr] = 5
        let adhan = dhuhr(p)
        XCTAssertEqual(timerWindows(from: adhan.addingTimeInterval(-3600), prefs: p).first { $0.kind == .iqama && $0.prayer == .dhuhr }!.showFrom, adhan)
        p.timerIqamaLead = 0                                     // from adhan
        XCTAssertEqual(timerWindows(from: adhan.addingTimeInterval(-3600), prefs: p).first { $0.kind == .iqama && $0.prayer == .dhuhr }!.showFrom, adhan)
    }

    func testOneContinuousTimerPerPrayerCoversAdhanAndIqama() {
        var p = Preferences()
        let from = dhuhr(p).addingTimeInterval(-3600)
        let live = liveTimers(from: from, prefs: p)
        XCTAssertTrue(live.allSatisfy { $0.kind == .adhan })
        XCTAssertEqual(Set(live.map(\.adhan)).count, live.count)
        // In the iqama wait itself the running prayer is an iqama timer.
        XCTAssertEqual(liveTimers(from: dhuhr(p).addingTimeInterval(60), prefs: p).first?.kind, .iqama)
        p.timerContinuous = false
        XCTAssertTrue(liveTimers(from: from, prefs: p).contains { $0.kind == .iqama })
        p.alarmAdhan = true
        XCTAssertEqual(Set(alarmMoments(from: from, prefs: p).map(\.prayer)), [.fajr])
    }

    func testTimersFollowTheChosenPrayersAndSwitches() {
        var p = Preferences()
        p.timerPrayers = [.fajr]
        let from = dhuhr(p).addingTimeInterval(-3600)
        XCTAssertEqual(Set(timerWindows(from: from, prefs: p).map(\.prayer)), [.fajr])
        p.timerAdhan = false; p.timerIqama = false
        XCTAssertTrue(timerWindows(from: from, prefs: p).isEmpty)
    }
}

final class SettingsTests: XCTestCase {
    func testOldSettingsKeepTheirValuesAndOneBadValueLosesOnlyItself() throws {
        let old = #"{"city":{"name":"Cairo","latitude":30.0444,"longitude":31.2357,"zone":"Africa/Cairo"},"hour24":true,"timerAdhanLead":"oops"}"#
        let p = try XCTUnwrap(Preferences.decode(Data(old.utf8)))
        XCTAssertEqual(p.city.name, "Cairo")
        XCTAssertTrue(p.hour24)
        XCTAssertEqual(p.timerAdhanLead, 5)
        var q = Preferences()
        q.iqamaMinutes[.fajr] = 25; q.timerPrayers = [.isha]
        XCTAssertEqual(Preferences.decode(try JSONEncoder().encode(q)), q)
    }
}

final class DigitTests: XCTestCase {
    func testDigitsFollowTheSettingEverywhere() {
        let ar = Locale(identifier: "ar_SA"), en = Locale(identifier: "en_US")
        XCTAssertEqual(NajwaFormat.render("12:34", .auto, locale: ar), "١٢:٣٤")
        XCTAssertEqual(NajwaFormat.render("١٢:٣٤", .latin, locale: ar), "12:34")
        XCTAssertEqual(NajwaFormat.render("12:34", .arabic, locale: en), "١٢:٣٤")
        XCTAssertEqual(NajwaFormat.render("12:34", .auto, locale: en), "12:34")
        var p = Preferences()
        let noon = PrayerCalculator().calculate(CivilDate(year: 2026, month: 11, day: 29), p).time(.dhuhr)!
        XCTAssertEqual(NajwaFormat.time(noon, p, locale: ar), "١٢:١٢ م")
        p.digits = .latin
        XCTAssertEqual(NajwaFormat.time(noon, p, locale: ar), "12:12 م")
        XCTAssertEqual(NajwaFormat.number(31_560, p, locale: ar), "31,560")
        p.digits = .arabic
        XCTAssertEqual(NajwaFormat.number(31_560, p, locale: en), "٣١٬٥٦٠")
    }
}

final class WorshipTests: XCTestCase {
    private let day = CivilDate(year: 2026, month: 11, day: 25)
    private var quran: URL {
        URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../app/src/main/assets/quran").standardizedFileURL
    }

    func testCatalogHasTheTwentyRulesOfAndroid() {
        XCTAssertEqual(WorshipCatalog.rules.count, 20)
        XCTAssertEqual(Set(WorshipCatalog.rules.map(\.id)).count, 20)
    }

    func testHasanatFromAdhkarReadingAndPrayersMatchAndroid() throws {
        let mushaf = try XCTUnwrap(Mushaf(folder: quran))
        var s = WorshipState()
        s.readPage(1, day)
        s.setRemaining(.morning, Adhkar.morning.map { _ in 0 }, day)
        s.setRemaining(.sleep, Adhkar.sleep.map { _ in 0 }, day)
        s.setPrayer(day, .fajr, .jamaah)
        let p = Preferences()
        let noon = PrayerCalculator().calculate(day, p).time(.dhuhr)!
        let summary = DaySummary.build(s, p, now: noon, mushaf: mushaf)
        XCTAssertEqual(summary.day, day)
        XCTAssertEqual(summary.sources.quran, 1390)
        let morning = (185 + 3 * (47 + 71 + 80)) * 10, sleep = (185 + 314 + 3 * (47 + 71 + 80)) * 10
        XCTAssertEqual(summary.sources.adhkar, morning + sleep + 1000 + 10)
        XCTAssertEqual(summary.sources.prayers, 2780)
        XCTAssertEqual(summary.hasanat, summary.sources.quran + summary.sources.adhkar + summary.sources.prayers)
        XCTAssertGreaterThan(summary.target, summary.hasanat)
        // Finishing more of the day never moves the target further away.
        let before = summary.target
        s.setRemaining(.evening, Adhkar.evening.map { _ in 0 }, day)
        XCTAssertEqual(DaySummary.build(s, p, now: noon, mushaf: mushaf).target, before)
        XCTAssertEqual(summary.next, NextStep(.prayer, 0, .dhuhr))
    }

    func testAlternativeOutcomesAndDailyLimits() {
        let hundred = WorshipRecord("a", Act.tasbih, 100, .day)
        XCTAssertEqual(WorshipEngine.evaluate([hundred]).hasanat, 0, "a thousand hasanat OR a thousand sins removed: never summed")
        let tahlil = [WorshipRecord("1", Act.tahlil, 100, .day), WorshipRecord("2", Act.tahlil, 100, .day)]
        XCTAssertEqual(WorshipEngine.evaluate(tahlil).hasanat, 100, "once a day")
        XCTAssertTrue(WorshipEngine.evaluate([WorshipRecord("1", Act.tahlil, 99, .day)]).qualified.filter { $0.rule.required == 100 }.isEmpty)
    }

    func testRecitedPassagesMatchTheBundledMushaf() throws {
        let m = try XCTUnwrap(Mushaf(folder: quran))
        func letters(_ s: Int, _ r: ClosedRange<Int>) -> Int { m.verses.filter { $0.sura == s && r.contains($0.aya) }.reduce(0) { $0 + QuranLetters.count($1.text) } }
        XCTAssertEqual(letters(1, 1...7), QuranLetters.fatihah)
        XCTAssertEqual(letters(2, 255...255), QuranLetters.kursi)
        XCTAssertEqual(letters(2, 285...286), QuranLetters.baqarahEnd)
        XCTAssertEqual(letters(112, 1...4), QuranLetters.ikhlas)
        XCTAssertEqual(letters(113, 1...5), QuranLetters.falaq)
        XCTAssertEqual(letters(114, 1...6), QuranLetters.nas)
        XCTAssertEqual(m.pageLetters.count, 604)
        XCTAssertEqual(m.surahs[17].page, 293)
        XCTAssertEqual(m.page(604).map(\.sura), [112, 112, 112, 112, 113, 113, 113, 113, 113, 114, 114, 114, 114, 114, 114])
        XCTAssertFalse(m.search("الرحمن").isEmpty)
    }

    func testKhatmaUndoAndPlan() {
        var s = WorshipState()
        s.readPage(1, day); s.readPage(2, day)
        XCTAssertEqual(s.quran.page, 2)
        s.undoRead(day)
        XCTAssertEqual(s.quran.page, 1)
        XCTAssertEqual(s.pagesToday(day), 1)
        s.setPlan(days: 30, from: day)
        XCTAssertEqual(s.goal(day), 21)
        s.movePage(603, day)
        XCTAssertTrue(s.readPage(604, day))
        XCTAssertEqual(s.quran.khatmas, 1)
    }

    func testAdhkarUndoRemovesTheRecordAndRestartIsANewOne() {
        var s = WorshipState()
        var r = Adhkar.morning.map(\.count)
        r[0] = 0
        s.setRemaining(.morning, r, day)
        XCTAssertEqual(s.records[day.description]?.count, 2)          // Ayat al-Kursi and its letters
        s.setRemaining(.morning, Adhkar.morning.map(\.count), day)
        XCTAssertNil(s.records[day.description])
        s.setRemaining(.morning, Adhkar.morning.map { _ in 0 }, day)
        let once = s.records[day.description]!.count
        s.restart(.morning, day)
        s.setRemaining(.morning, Adhkar.morning.map { _ in 0 }, day)
        XCTAssertEqual(s.records[day.description]!.count, once * 2)
        XCTAssertEqual(s.adhkarStreak(.morning, day), 1)
    }

    func testTasbeehSequence() {
        var s = WorshipState()
        s.tasbeeh.sequence = true
        var last = WorshipState.Tap.counted
        for _ in 0..<100 { last = s.tapTasbeeh(day) }
        XCTAssertEqual(last, .sequence)
        XCTAssertEqual(s.tasbeeh.total, 100)
    }

    func testStateSurvivesTheFile() throws {
        WorshipFile.overrideURL = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".json")
        defer { WorshipFile.overrideURL = nil }
        WorshipFile.mutate { $0.setPrayer(self.day, .asr, .jamaah); $0.quran.highlights[5] = 2 }
        let s = WorshipFile.load()
        XCTAssertEqual(s.log.status(day, .asr), .jamaah)
        XCTAssertEqual(s.quran.highlights[5], 2)
    }
}

final class TajweedTests: XCTestCase {
    func testLamAlifIsNeverSplitAndSpansStayInsideTheText() throws {
        let m = try XCTUnwrap(Mushaf(folder: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../app/src/main/assets/quran").standardizedFileURL))
        for v in m.verses {
            let u = Array(v.text.utf16)
            var end = 0
            for s in Tajweed.spans(v.text, verseEnd: true) {
                XCTAssertGreaterThanOrEqual(s.start, end)
                XCTAssertLessThanOrEqual(s.end, u.count)
                end = s.end
            }
        }
    }
    func testKnownRules() {
        XCTAssertTrue(Tajweed.spans("ٱللَّهِ").contains { $0.rule == .silent })
        XCTAssertTrue(Tajweed.spans("إِنَّ").contains { $0.rule == .nasal })
        XCTAssertTrue(Tajweed.spans("أَحَدٌ", verseEnd: true).contains { $0.rule == .qalqalah })
    }
}

final class ReminderTests: XCTestCase {
    func testPrayerAlertsAreKeptWhenIosLimitIsReached() {
        var p = Preferences()
        p.adhanNotifications = true; p.iqamaNotifications = true; p.preAdhanReminder = true
        p.duhaReminder = true; p.qiyamReminder = true; p.adhkarReminders = true; p.wirdReminder = true; p.sleepReminder = true; p.sunriseReminder = true
        let now = PrayerCalculator().calculate(CivilDate(year: 2026, month: 11, day: 18), p).time(.fajr)!.addingTimeInterval(-60)
        let alerts = upcomingAlerts(from: now, prefs: p)
        XCTAssertLessThanOrEqual(alerts.count, maxPendingNotifications)
        let adhans = alerts.filter { $0.kind == .adhan }
        XCTAssertGreaterThanOrEqual(adhans.count, 10, "at least two full days of adhan alerts")
        XCTAssertEqual(alerts.map(\.at), alerts.map(\.at).sorted())
    }
    func testMosqueCodeRoundTrip() throws {
        var p = Preferences()
        p.iqamaMinutes[.fajr] = 25
        let link = try XCTUnwrap(Mosque.link("مسجد النور", p))
        let m = try XCTUnwrap(Mosque.decode(link.absoluteString))
        XCTAssertEqual(m.name, "مسجد النور")
        XCTAssertEqual(m.iqama[.fajr], 25)
    }
}
