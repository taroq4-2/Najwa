import XCTest
@testable import NajwaCore

/// What the person recorded must survive updates, damage and two processes writing at once.
final class SafetyTests: XCTestCase {
    private var folder: URL!
    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        WorshipFile.overrideURL = folder.appendingPathComponent("worship.json")
    }
    override func tearDown() { WorshipFile.overrideURL = nil; try? FileManager.default.removeItem(at: folder) }
    private let day = CivilDate(year: 2026, month: 12, day: 15)

    func testAnOlderFileWithoutTheNewFieldsKeepsEverything() throws {
        WorshipFile.mutate { $0.setPrayer(self.day, .fajr, .jamaah); $0.addPages(7, self.day) }
        var o = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: WorshipFile.url)) as? [String: Any])
        o["qadaDays"] = nil
        var q = try XCTUnwrap(o["quran"] as? [String: Any])
        q["verses"] = nil; q["khatmaLog"] = nil; q["highlights"] = nil
        o["quran"] = q
        try JSONSerialization.data(withJSONObject: o).write(to: WorshipFile.url)
        let s = WorshipFile.load()
        XCTAssertEqual(s.log.status(day, .fajr), .jamaah)
        XCTAssertEqual(s.quran.page, 7)
        XCTAssertTrue(s.quran.khatmaLog.isEmpty)
    }
    func testOneUnknownValueDoesNotLoseTheRest() throws {
        WorshipFile.mutate { $0.setPrayer(self.day, .asr, .onTime); $0.quran.page = 120 }
        var o = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: WorshipFile.url)) as? [String: Any])
        o["sequence"] = "not a number"
        var q = try XCTUnwrap(o["quran"] as? [String: Any])
        q["khatmas"] = ["wrong"]
        o["quran"] = q
        try JSONSerialization.data(withJSONObject: o).write(to: WorshipFile.url)
        let s = WorshipFile.load()
        XCTAssertEqual(s.quran.page, 120)
        XCTAssertEqual(s.log.status(day, .asr), .onTime)
    }
    func testADamagedFileIsNeverReplacedByAnEmptyOne() throws {
        WorshipFile.mutate { $0.quran.page = 10 }
        WorshipFile.mutate { $0.quran.page = 11 }
        try Data("{ broken".utf8).write(to: WorshipFile.url)
        XCTAssertEqual(WorshipFile.load().quran.page, 10, "the copy before it is used")
        WorshipFile.mutate { $0.setPrayer(self.day, .isha, .onTime) }
        XCTAssertEqual(WorshipFile.load().quran.page, 10)
        // Nothing readable at all: the files stay as they are.
        try Data("{ broken".utf8).write(to: WorshipFile.url)
        try Data("{ broken".utf8).write(to: folder.appendingPathComponent("worship.prev.json"))
        WorshipFile.mutate { $0.quran.page = 99 }
        XCTAssertEqual(try String(contentsOf: WorshipFile.url, encoding: .utf8), "{ broken")
    }
    func testManyWritersLoseNothing() {
        let d = day
        DispatchQueue.concurrentPerform(iterations: 60) { _ in _ = WorshipFile.mutate { $0.tasbeeh.sequence = true; _ = $0.tapTasbeeh(d) } }
        XCTAssertEqual(WorshipFile.load().tasbeeh.total, 60)
    }

    func testOneBadRecordLosesOnlyItself() throws {
        let d = day
        WorshipFile.mutate { s in s.setPrayer(d, .fajr, .jamaah); s.setPrayer(d, .dhuhr, .onTime); s.addPages(2, d); s.tasbeeh.target = 1; _ = s.tapTasbeeh(d) }
        var o = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: WorshipFile.url)) as? [String: Any])
        var log = try XCTUnwrap(o["log"] as? [String: Any]), detail = try XCTUnwrap(log["detail"] as? [String: [String: Any]])
        detail[d.description]?["DHUHR"] = "SOMETHING_NEW"
        log["detail"] = detail; o["log"] = log
        var records = try XCTUnwrap(o["records"] as? [String: [[String: Any]]])
        records[d.description]?[0]["window"] = "NEXT_YEAR"
        o["records"] = records
        try JSONSerialization.data(withJSONObject: o).write(to: WorshipFile.url)
        let s = WorshipFile.load()
        XCTAssertEqual(s.log.status(d, .fajr), .jamaah)
        XCTAssertNil(s.log.status(d, .dhuhr))
        XCTAssertEqual(s.records[d.description]?.count, 1)
        XCTAssertEqual(s.quran.page, 2)
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("worship.bad.json").path), "the original is set aside")
    }
    func testErasingLeavesNothing() throws {
        WorshipFile.mutate { $0.quran.page = 5 }
        WorshipFile.mutate { $0.quran.page = 6 }
        WorshipFile.erase()
        XCTAssertEqual(WorshipFile.load(), WorshipState())
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: folder.path).filter { $0.hasSuffix(".json") }, [])
    }
    func testUndoingAKhatmaLeavesNoTrace() {
        var s = WorshipState()
        s.movePage(603, day)
        s.setPlan(days: 5, from: day)
        let before = s.quran
        XCTAssertTrue(s.readPage(604, day))
        s.undoRead(page: 604, day)
        XCTAssertEqual(s.quran.khatmaLog, [])
        XCTAssertEqual(s.quran.planEnd, before.planEnd)
        XCTAssertEqual(s.quran.khatmas, 0)
        XCTAssertEqual(s.quran.page, 603)
    }
    func testTakingBackTheLastDhikrReopensTheSet() {
        var s = WorshipState()
        let full = Adhkar.morning.map { _ in 0 }
        s.setRemaining(.morning, full, day)
        XCTAssertEqual(s.adhkarStreak(.morning, day), 1)
        var open = full
        open[0] = 1
        s.setRemaining(.morning, open, day)
        XCTAssertEqual(s.adhkarStreak(.morning, day), 0)
    }
    func testIshaAfterMidnightBelongsToTheDayBefore() {
        var p = Preferences()
        p.city = City(name: "Berlin", latitude: 52.52, longitude: 13.405, zone: "Europe/Berlin", countryCode: "DE")
        p.method = .mwl
        let d = CivilDate(year: 2026, month: 7, day: 20), isha = PrayerCalculator().calculate(d, p).time(.isha)!
        XCTAssertNotEqual(CivilDate(isha, in: p.city.timeZone), d, "past midnight in Berlin in July")
        XCTAssertEqual(WorshipDay.of(.isha, at: isha, p), d)
    }
    func testJuzOfEveryPageWithoutTheIndex() {
        XCTAssertEqual([1, 21, 22, 62, 63, 82, 502, 503, 604].map { Mushaf.juz(page: $0) }, [1, 1, 2, 3, 4, 5, 25, 26, 30])
    }

    // MARK: Quran

    func testUndoTakesBackThePageItSays() {
        var s = WorshipState()
        s.readPage(10, day); s.readPage(11, day)
        s.undoRead(page: 10, day)
        XCTAssertEqual(s.readPages(day), [11])
        XCTAssertEqual(s.pagesToday(day), 1)
        XCTAssertEqual(s.quran.page, 11)
        s.undoRead(page: 11, day)
        XCTAssertEqual(s.pagesToday(day), 0)
    }
    func testAKhatmaIsKeptWithItsDays() {
        var s = WorshipState()
        s.setPlan(days: 30, from: day)
        XCTAssertEqual(s.quran.goal, 21)
        XCTAssertFalse(s.addPages(300, day))
        XCTAssertTrue(s.addPages(304, day.adding(days: 9)))
        XCTAssertEqual(s.quran.khatmaLog.first?.days, 10)
        XCTAssertEqual(s.quran.khatmas, 1)
        XCTAssertNil(s.quran.planEnd)
        s.movePage(200, day)
        XCTAssertEqual(s.quran.page, 200)
    }
    func testSearchFindsHamzaSeats() {
        XCTAssertEqual(Mushaf.searchKey("المؤمنون"), Mushaf.searchKey("المومنون"))
        XCTAssertEqual(Mushaf.searchKey("سئل"), Mushaf.searchKey("سيل"))
    }

    // MARK: Settings

    func testOlderSettingsKeepTheirValues() throws {
        var p = Preferences()
        p.adhanNotifications = true; p.iqamaMinutes[.fajr] = 33
        var o = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(p)) as? [String: Any])
        o["mosques"] = nil; o["weeklySummary"] = nil; o["theme"] = "PURPLE"
        let back = try XCTUnwrap(Preferences.decode(JSONSerialization.data(withJSONObject: o)))
        XCTAssertTrue(back.adhanNotifications)
        XCTAssertEqual(back.iqama(.fajr), 33)
        XCTAssertEqual(back.theme, .system)
    }
    func testAMosqueBringsItsTimesAndFriday() throws {
        var p = Preferences()
        let m = MosqueProfile(name: "جامع الحي", iqama: [.fajr: 25, .dhuhr: 10, .asr: 12, .maghrib: 7, .isha: 14], jumuah: 75)
        XCTAssertTrue(m.isValid)
        let code = try XCTUnwrap(Mosque.link(m))
        let back = try XCTUnwrap(Mosque.decode(code.absoluteString))
        XCTAssertEqual(back.jumuah, 75)
        XCTAssertEqual(back.iqama[.maghrib], 7)
        p.use(m)
        XCTAssertEqual(p.iqama(.asr), 12)
        XCTAssertEqual(p.fridaySilenceMinutes, 75)
        XCTAssertEqual(p.mosque?.name, "جامع الحي")
        XCTAssertNil(Mosque.decode("https://example.com/#bm90IGEgbW9zcXVl"))
    }
    func testTravelIsNoticedOnceAndHomeIsOffered() {
        var p = Preferences()                                       // Jeddah
        let london = TimeZone(identifier: "Europe/London")!, riyadh = TimeZone(identifier: "Asia/Riyadh")!, now = Date(timeIntervalSince1970: 1_797_000_000)
        XCTAssertNil(p.travel(phone: riyadh, now: now))
        XCTAssertEqual(p.travel(phone: london, now: now), .away)
        p.travelSeen = london.identifier
        XCTAssertNil(p.travel(phone: london, now: now))
        p.homeCity = p.city
        p.city = City(name: "London", latitude: 51.5, longitude: -0.12, zone: "Europe/London")
        XCTAssertEqual(p.travel(phone: riyadh, now: now), .home)
    }

    // MARK: Alerts

    func testEveryAdhanOfTheWeekComesFirstAndTheEndIsAnnounced() {
        var p = Preferences()
        p.adhanNotifications = true; p.iqamaNotifications = true; p.preAdhanReminder = true
        p.adhkarReminders = true; p.duhaReminder = true; p.qiyamReminder = true; p.wirdReminder = true
        let now = PrayerCalculator().calculate(day, p).time(.fajr)!.addingTimeInterval(-60)
        let list = upcomingAlerts(from: now, prefs: p)
        XCTAssertLessThanOrEqual(list.count, maxPendingNotifications)
        XCTAssertGreaterThanOrEqual(list.filter { $0.kind == .adhan }.count, 35, "a week of adhan")
        XCTAssertEqual(list.filter { $0.kind == .renew }.count, 1)
        XCTAssertEqual(Set(list.map(\.id)).count, list.count)
        XCTAssertEqual(list.map(\.at), list.map(\.at).sorted())
    }
    func testCheckInWeekAndRamadan() {
        var p = Preferences()
        p.logCheckIn = true; p.weeklySummary = true
        let now = PrayerCalculator().calculate(day, p).time(.fajr)!.addingTimeInterval(-60)
        let list = upcomingAlerts(from: now, prefs: p)
        let times = PrayerCalculator().calculate(day, p)
        XCTAssertTrue(list.contains { $0.kind == .logCheck && $0.event.prayer == .dhuhr && $0.at == times.time(.asr)!.addingTimeInterval(-1200) })
        XCTAssertTrue(list.contains { $0.kind == .weekly })
        var busy = p
        busy.adhanNotifications = true; busy.iqamaNotifications = true; busy.adhkarReminders = true; busy.wirdReminder = true; busy.afterPrayerCard = true; busy.kahfReminder = true
        let full = upcomingAlerts(from: now, prefs: busy)
        XCTAssertTrue(full.contains { $0.kind == .weekly }, "the week's summary keeps its place on a full schedule")
        XCTAssertTrue(full.contains { $0.kind == .kahf })
        XCTAssertGreaterThanOrEqual(full.filter { $0.kind == .adhan }.count, 35)
        XCTAssertFalse(list.contains { $0.kind == .ramadan })
        p.ramadanMode = false
        let eve = (0..<400).map { day.adding(days: $0) }.first { Hijri.isRamadan($0.adding(days: 1), p) && !Hijri.isRamadan($0, p) }!
        let before = PrayerCalculator().calculate(eve, p).time(.dhuhr)!
        XCTAssertTrue(upcomingAlerts(from: before, prefs: p).contains { $0.kind == .ramadan })
        p.ramadanAsked = Hijri.components(eve.adding(days: 1), offset: 0).year ?? 0
        XCTAssertFalse(upcomingAlerts(from: before, prefs: p).contains { $0.kind == .ramadan })
    }
    func testAnAlarmFollowsItsIqamaAndSound() {
        var p = Preferences()
        p.alarmIqama = true
        let now = PrayerCalculator().calculate(day, p).time(.fajr)!.addingTimeInterval(-3600)
        let a = alarmMoments(from: now, prefs: p)
        XCTAssertGreaterThanOrEqual(a.count, 7, "Fajr for a week")
        p.iqamaMinutes[.fajr] = 40
        let b = alarmMoments(from: now, prefs: p)
        XCTAssertNotEqual(a[0].alarmKey(.adhan1), b[0].alarmKey(.adhan1))
        XCTAssertNotEqual(a[0].alarmKey(.adhan1), a[0].alarmKey(.adhan2))
    }
    func testWidgetsMoveOnBetweenPrayers() {
        let p = Preferences()
        let sunrise = PrayerCalculator().calculate(day, p).time(.sunrise)!
        let points = stageBoundaries(from: sunrise.addingTimeInterval(-60), prefs: p)
        XCTAssertTrue(points.contains(sunrise))
        for (a, b) in zip(points, points.dropFirst()) { XCTAssertLessThanOrEqual(b.timeIntervalSince(a), 1801) }
    }
    func testGoalsAndTheWeek() {
        var p = Preferences(), s = WorshipState()
        p.goalKind = .pages; p.goalValue = 5
        s.addPages(3, day); s.setPrayer(day, .fajr, .onTime)
        let now = PrayerCalculator().calculate(day, p).time(.dhuhr)!
        let d = DaySummary.build(s, p, now: now, mushaf: nil)
        XCTAssertEqual(d.personal?.value, 3); XCTAssertEqual(d.personal?.target, 5)
        XCTAssertEqual(WeekSummary.build(s, day), WeekSummary(prayed: 1, pages: 3, adhkarDays: 0, khatmaPercent: 0))
        p.prayerLog = false
        XCTAssertEqual(DaySummary.build(s, p, now: now, mushaf: nil).prayed, 0)
    }
    func testBestRun() {
        var l = PrayerLog()
        for back in [1, 2, 3, 6] { for p in Prayer.daily { l.set(day.adding(days: -back), p, .onTime) } }
        XCTAssertEqual(l.bestStreak(day), 3)
        XCTAssertEqual(l.prayerStreak(.fajr, day), 3)
    }
    func testClockFollowsNajwaAndDatesStayGregorian() {
        var p = Preferences()
        p.digits = .latin
        let dhuhr = PrayerCalculator().calculate(day, p).time(.dhuhr)!
        p.hour24 = true
        XCTAssertEqual(NajwaFormat.time(dhuhr, p, locale: Locale(identifier: "en_US")), "12:18")
        p.hour24 = false
        XCTAssertTrue(NajwaFormat.time(dhuhr, p, locale: Locale(identifier: "en_GB")).contains("12:18"))
        XCTAssertTrue(NajwaFormat.weekdayDate(dhuhr, zone: p.city.timeZone, digits: .latin, locale: Locale(identifier: "en_US@calendar=islamic-umalqura")).contains("December"))
    }
    func testPrayedNeverLowersAndAfterIsPerPrayer() {
        var s = WorshipState()
        let d = CivilDate(year: 2026, month: 11, day: 29), n = Adhkar.items(.after).count
        s.setPrayer(d, .dhuhr, .jamaah); s.markPrayed(d, .dhuhr)
        XCTAssertEqual(s.log.status(d, .dhuhr), .jamaah)
        s.setPrayer(d, .asr, .missed); s.markPrayed(d, .asr)
        XCTAssertEqual(s.log.status(d, .asr), .onTime)
        var left = s.remaining(.after, d)
        left[0] = 0
        s.setRemaining(.after, left, d, current: .dhuhr)
        XCTAssertEqual(s.afterLeft(.dhuhr, d), n - 1); XCTAssertEqual(s.afterLeft(.asr, d), n); XCTAssertTrue(s.afterIsForAnother(.asr, d))
        s.restart(.after, d)
        XCTAssertFalse(s.afterIsForAnother(.asr, d))
    }
    func testBengaliTimesFollowTheChosenDigits() {
        let bn = Locale(identifier: "bn_BD")
        XCTAssertEqual(NajwaFormat.render("৫:৩০", .latin, locale: bn), "5:30")
        XCTAssertEqual(NajwaFormat.render("৫:৩০", .arabic, locale: bn), "٥:٣٠")
        // One line never mixes two kinds of digits; an Arabic number quoted in it stays Arabic.
        XCTAssertEqual(NajwaFormat.render("১৪ দিনে 0 [طه: ١٤]", .auto, locale: bn), "14 দিনে 0 [طه: ١٤]")
        XCTAssertEqual(NajwaFormat.render("۵ میں سے 3", .auto, locale: Locale(identifier: "ur_PK")), "5 میں سے 3")
        XCTAssertEqual(NajwaFormat.render("5:30", .latin, locale: bn), "5:30")
    }
    func testTheAlertBeforeAdhanHasItsShare() {
        var p = Preferences()
        p.adhanNotifications = true; p.iqamaNotifications = true; p.preAdhanReminder = true
        let list = upcomingAlerts(from: Date(timeIntervalSince1970: 1_796_000_000), prefs: p)
        XCTAssertTrue(list.contains { $0.kind == .preAdhan }); XCTAssertTrue(list.contains { $0.kind == .iqama })
        XCTAssertGreaterThanOrEqual(list.filter { $0.kind == .adhan }.count, 34)
        XCTAssertLessThanOrEqual(list.count, 64)
    }
    func testCountedWordsAgree() {
        XCTAssertEqual(NajwaFormat.agree("الإقامة بعد 10 دقيقة"), "الإقامة بعد 10 دقائق")
        XCTAssertEqual(NajwaFormat.agree("٢٠ دقيقة"), "٢٠ دقيقة")
        XCTAssertEqual(NajwaFormat.agree("بقي 20 صفحات"), "بقي 20 صفحة")
        XCTAssertEqual(NajwaFormat.agree("٤ أيام · 30 أيام"), "٤ أيام · 30 يومًا")
        XCTAssertEqual(NajwaFormat.agree("1 pages, 2 pages"), "1 page, 2 pages")
        XCTAssertEqual(NajwaFormat.agree("9 درسًا · 12 درسًا · 2 درسًا"), "9 دروس · 12 درسًا · درسان"); XCTAssertEqual(NajwaFormat.agree("1 lessons"), "1 lesson")
        XCTAssertEqual(NajwaFormat.agree("5 دقيقتين"), "5 دقيقتين")
        XCTAssertEqual(NajwaFormat.agree("الإقامة بعد ١ دقيقة"), "الإقامة بعد دقيقة واحدة")
        XCTAssertEqual(NajwaFormat.agree("بعد 2 دقيقة"), "بعد دقيقتين")
        XCTAssertEqual(NajwaFormat.agree("11 دقيقة"), "11 دقيقة")
    }
    func testReadingFarAheadDoesNotMoveTheKhatma() {
        var s = WorshipState()
        s.movePage(50, day)
        XCTAssertFalse(s.readPage(293, day)); XCTAssertEqual(s.quran.page, 50)
        XCTAssertFalse(s.readPage(604, day)); XCTAssertEqual(s.quran.khatmas, 0)
        XCTAssertEqual(s.pagesToday(day), 2)
        s.readPage(51, day); XCTAssertEqual(s.quran.page, 51)
        // Completing, reading page 1, then taking the last page back restores the place.
        s.movePage(603, day)
        XCTAssertTrue(s.readPage(604, day))
        s.readPage(1, day)
        s.undoRead(page: 604, day)
        XCTAssertEqual(s.quran.khatmas, 0); XCTAssertEqual(s.quran.page, 603)
    }
    func testTheFinishingTasbeehCanBeTakenBack() {
        var s = WorshipState()
        s.tasbeeh.target = 33
        for _ in 0..<33 { s.tapTasbeeh(day) }
        XCTAssertEqual(s.tasbeeh.count, 0); XCTAssertEqual(s.tasbeeh.rounds, 1)
        s.undoTasbeeh(day)
        XCTAssertEqual(s.tasbeeh.count, 32); XCTAssertEqual(s.tasbeeh.rounds, 0)
        XCTAssertFalse((s.records[day.description] ?? []).contains { $0.id.hasPrefix("t:") })
    }
    func testAfterPrayerProgressStaysWithItsPrayerAndTheDayKeepsItsCount() {
        var s = WorshipState()
        var r = s.remaining(.after, day)
        r[0] = 0
        s.setRemaining(.after, r, day, current: .dhuhr)
        s.setRemaining(.after, r.map { _ in 0 }, day, current: .asr)
        XCTAssertTrue(s.afterDone.contains("\(day):DHUHR")); XCTAssertFalse(s.afterDone.contains("\(day):ASR"))
        let n = s.done(.after, day)
        s.restart(.after, day)
        XCTAssertEqual(s.done(.after, day), n)
    }
    func testNoIqamaAlertDuringTheKhutbah() {
        var p = Preferences()
        p.iqamaNotifications = true; p.adhanNotifications = true; p.jumuah = true
        let list = upcomingAlerts(from: Date(timeIntervalSince1970: 1_796_000_000), prefs: p)
        XCTAssertFalse(list.contains { $0.kind == .iqama && p.isJumuah($0.event) })
    }
    func testTonightsIqamaComesBeforeRemindersDaysAhead() {
        var p = Preferences()
        p.adhanNotifications = true; p.iqamaNotifications = true; p.preAdhanReminder = true
        p.adhkarReminders = true; p.wirdReminder = true; p.sleepReminder = true
        let now = Date(timeIntervalSince1970: 1_796_000_000)
        let list = upcomingAlerts(from: now, prefs: p)
        let lastIqama = list.filter { $0.kind == .iqama }.map(\.at).max() ?? now
        XCTAssertTrue(list.filter { $0.kind.essential == false && ![.weekly, .kahf, .fasting, .ramadan, .renew].contains($0.kind) }.allSatisfy { $0.at <= lastIqama.addingTimeInterval(86_400) })
        XCTAssertGreaterThan(lastIqama.timeIntervalSince(now), 86_400)
    }
    func testMoreCountedWordsAndLatinNames() {
        XCTAssertEqual(NajwaFormat.agree("٣٣ مرات · ١٠٠ مرات"), "٣٣ مرة · ١٠٠ مرة")
        XCTAssertEqual(NajwaFormat.agree("10 ثانية"), "10 ثوانٍ")
        XCTAssertEqual(NajwaFormat.agree("1 results, 1,001 pages"), "1 result, 1,001 pages")
        XCTAssertEqual(NajwaFormat.render("iOS 26 · AES-256 · 5", .arabic), "iOS 26 · AES-256 · ٥")
    }
    /// 4 December 2026 is a Friday: from the adhan straight to the prayer, with no iqama between.
    func testFridayHasNoIqamaAnywhere() throws {
        var p = Preferences()
        p.jumuah = true; p.timerAdhan = true; p.timerIqama = true
        let friday = CivilDate(year: 2026, month: 12, day: 4), adhan = try XCTUnwrap(PrayerCalculator().calculate(friday, p).time(.dhuhr))
        let before = adhan.addingTimeInterval(-600), after = adhan.addingTimeInterval(60)
        XCTAssertNil(widgetCountdown(before, p)?.upcomingIqama)
        let c = try XCTUnwrap(widgetCountdown(after, p))
        XCTAssertEqual(c.phase, .prayer); XCTAssertEqual(c.target, adhan.addingTimeInterval(Double(p.window(PrayerEvent(prayer: .dhuhr, time: adhan))) * 60))
        let w = timerWindows(from: before, prefs: p).filter { $0.adhan == adhan }
        XCTAssertEqual(w.map(\.kind), [.adhan]); XCTAssertEqual(w.first?.iqama, adhan)
        p.prayerLog = true; p.afterPrayerCard = true
        let card = upcomingAlerts(from: before, prefs: p).first { $0.kind == .afterPrayer && $0.event.time == adhan }
        XCTAssertEqual(card?.at, adhan.addingTimeInterval(Double(p.window(PrayerEvent(prayer: .dhuhr, time: adhan))) * 60))
        // The day after, and with Jumu'ah off, the iqama is there.
        XCTAssertEqual(widgetCountdown(after.addingTimeInterval(86_400), p)?.phase, .iqama)
        p.jumuah = false
        XCTAssertEqual(widgetCountdown(after, p)?.phase, .iqama)
    }
    func testIshaNeverPassesTheNextFajr() throws {
        var p = Preferences()
        p.method = .ummAlQura
        for (lat, lon, zone) in [(64.15, -21.94, "Atlantic/Reykjavik"), (63.43, 10.39, "Europe/Oslo"), (65.01, 25.47, "Europe/Helsinki")] {
            p.city = City(name: "x", latitude: lat, longitude: lon, zone: zone)
            for rule in [HighLatitude.middle, .seventh, .angle] {
                p.highLatitude = rule
                for i in 0..<365 {
                    let d = CivilDate(year: 2026, month: 1, day: 1).adding(days: i)
                    guard let isha = PrayerCalculator().calculate(d, p).time(.isha), let fajr = PrayerCalculator().calculate(d.adding(days: 1), p).time(.fajr) else { continue }
                    XCTAssertLessThanOrEqual(isha, fajr.addingTimeInterval(60), "\(zone) \(rule) \(d)")
                }
            }
        }
        // Where the interval fits the night it stays as it is, to the minute.
        p = Preferences(); p.method = .ummAlQura; p.highLatitude = .seventh
        let m = PrayerCalculator().calculate(CivilDate(year: 2026, month: 6, day: 21), p)
        XCTAssertEqual(try XCTUnwrap(m.time(.isha)).timeIntervalSince(try XCTUnwrap(m.time(.maghrib))), 5400, accuracy: 61)
    }
    func testANewKhatmaDoesNotJump() {
        var s = WorshipState()
        // The last page alone is not a khatma, however often it is read.
        s.readPage(604, day); XCTAssertFalse(s.readPage(604, day.adding(days: 1)))
        XCTAssertEqual(s.quran.khatmas, 0); XCTAssertEqual(s.quran.page, 0)
        s.movePage(603, day)
        XCTAssertTrue(s.readPage(604, day))
        s.readPage(293, day); XCTAssertEqual(s.quran.page, 0)
        s.readPage(1, day); XCTAssertEqual(s.quran.page, 1)
        // The very first khatma starts in the first juz; a surah opened on its own does not start one.
        var n = WorshipState()
        n.readPage(562, day); XCTAssertEqual(n.quran.page, 0); XCTAssertNil(n.quran.khatmaStart)
        n.readPage(5, day); XCTAssertEqual(n.quran.page, 5)
    }
    func testAMissedPrayerIsOwedOnce() throws {
        var s = WorshipState()
        s.oweMissed(day, .asr, today: day); XCTAssertEqual(s.log.qada, 0, "not missed")
        s.setPrayer(day, .asr, .missed)
        s.oweMissed(day, .asr, today: day); s.oweMissed(day, .asr, today: day)
        XCTAssertEqual(s.log.qada, 1); XCTAssertTrue(s.isOwed(day, .asr))
        // It is remembered in the file.
        s = try JSONDecoder().decode(WorshipState.self, from: JSONEncoder().encode(s))
        s.oweMissed(day, .asr, today: day); XCTAssertEqual(s.log.qada, 1)
        s.setPrayer(day, .asr, .late)
        XCTAssertEqual(s.log.qada, 0); XCTAssertFalse(s.isOwed(day, .asr))
        // Made up first, corrected later: nothing is taken away twice.
        s.changeQada(5, day); s.setPrayer(day, .fajr, .missed); s.oweMissed(day, .fajr, today: day)
        s.changeQada(-1, day); s.setPrayer(day, .fajr, .late)
        XCTAssertEqual(s.log.qada, 5)
    }
    func testDamagedCountsDoNotTrap() {
        var s = WorshipState()
        var a = AdhkarProgress(date: day.description, remaining: Adhkar.morning.map { _ in 0 })
        a.carried = .max; s.adhkar["morning"] = a
        XCTAssertGreaterThan(s.done(.morning, day), 0)
        s.restart(.morning, day); _ = DaySummary.build(s, Preferences(), now: Date(), mushaf: nil)
        s.tasbeeh.last = .init(target: .min, step: 99, rounds: .max, record: nil)
        s.undoTasbeeh(day); s.tapTasbeeh(day)
        XCTAssertLessThanOrEqual(s.tasbeeh.step, 2); XCTAssertGreaterThanOrEqual(s.tasbeeh.count, 0)
    }
    func testIqamaAtAFixedHour() throws {
        var p = Preferences()
        let times = PrayerCalculator().calculate(day, p)
        let isha = PrayerEvent(prayer: .isha, time: try XCTUnwrap(times.time(.isha)))
        var c = Calendar(identifier: .gregorian)
        c.timeZone = p.city.timeZone
        let t = c.dateComponents([.hour, .minute], from: isha.time), adhan = t.hour! * 60 + t.minute!
        p.iqamaClock[.isha] = adhan + 25
        XCTAssertEqual(p.iqama(isha), 25)
        XCTAssertGreaterThanOrEqual(p.window(isha), 30)
        XCTAssertEqual(upcomingAlerts(from: isha.time.addingTimeInterval(-60), prefs: { var q = p; q.iqamaNotifications = true; return q }()).first { $0.kind == .iqama }?.at, isha.time.addingTimeInterval(25 * 60))
        // The adhan has moved past it, or far before it: the usual minutes.
        for clock in [adhan - 5, adhan, adhan + 121] {
            p.iqamaClock[.isha] = clock
            XCTAssertEqual(p.iqama(isha), p.iqama(.isha))
        }
        // An iqama after midnight.
        XCTAssertEqual({ var q = p; q.iqamaClock[.isha] = 10; return q.iqama(PrayerEvent(prayer: .isha, time: c.date(bySettingHour: 23, minute: 50, second: 0, of: isha.time)!)) }(), 20)
        // Following a mosque replaces it, and a damaged value goes.
        p.iqamaClock[.fajr] = 5000
        XCTAssertNil(p.sanitized().iqamaClock[.fajr])
        p.use(MosqueProfile(name: "M", iqama: [.isha: 12]))
        XCTAssertEqual(p.iqama(isha), 12)
        XCTAssertEqual(Preferences.decode(Data("{}".utf8))?.iqamaClock, [:])
    }
    func testAWidgetMovesOnOnceThePrayerIsRecorded() throws {
        let p = Preferences(), asr = try XCTUnwrap(PrayerCalculator().calculate(day, p).time(.asr)), now = asr.addingTimeInterval(120)
        var log = PrayerLog()
        XCTAssertEqual(widgetCountdown(now, p, log: log)?.phase, .iqama)
        log.set(day, .asr, .onTime)
        XCTAssertEqual(widgetCountdown(now, p, log: log)?.prayer, .maghrib)
        var off = p
        off.prayerLog = false
        XCTAssertEqual(widgetCountdown(now, off, log: log)?.prayer, .asr)
    }
    func testRemindersAndContinueReading() {
        var p = Preferences()
        XCTAssertFalse(p.anyReminder)
        p.suhoorReminder = true
        XCTAssertTrue(p.anyReminder)
        p.ramadanMode = false
        XCTAssertFalse(p.anyReminder)
        var q = QuranState()
        XCTAssertEqual(q.resume, 1)
        q.page = 604
        XCTAssertEqual(q.resume, 604)
        q.viewed = 50
        XCTAssertEqual(q.resume, 50)
    }
    func testSurahNamesAsTyped() {
        let s = Mushaf.Surah(number: 18, start: 0, verses: 110, name: "الكهف", latin: "Al-Kahf", meccan: true, page: 293)
        for q in ["كهف", "الكهف", "kahf", "al kahf", "AL-KAHF"] { XCTAssertTrue(s.matches(q), q) }
        for q in ["", "k", "بقرة", "baqara"] { XCTAssertFalse(s.matches(q), q) }
    }
    func testTasbeehCountsInTheAdhkarAfterThePrayer() {
        var s = WorshipState()
        s.tasbeeh.sequence = true
        for _ in 0..<99 { s.tapTasbeeh(day, after: .asr) }
        XCTAssertEqual(s.left(.after, day), Adhkar.afterPrayer.count)
        XCTAssertEqual(s.tapTasbeeh(day, after: .asr), .sequence)
        XCTAssertEqual(s.afterLeft(.asr, day), Adhkar.afterPrayer.count - 3)
        XCTAssertTrue(s.afterIsForAnother(.maghrib, day))
        s.undoTasbeeh(day)
        XCTAssertEqual(s.left(.after, day), Adhkar.afterPrayer.count)
        // Away from any prayer it stays a tasbeeh alone.
        s.tapTasbeeh(day)
        XCTAssertEqual(s.left(.after, day), Adhkar.afterPrayer.count)
    }
    func testReviewsOfMemorisedPagesSpreadOut() {
        var s = WorshipState()
        s.reviewed(50, day, well: true)
        XCTAssertEqual(s.memoDue(day), [])
        XCTAssertEqual(s.memoDue(day.adding(days: 1)), [50])
        s.reviewed(50, day, well: true)
        XCTAssertEqual(s.quran.memo[50]?.step, 0, "twice in a day is one review")
        s.reviewed(50, day.adding(days: 1), well: true)
        XCTAssertEqual(s.quran.memo[50]?.due, day.adding(days: 4).description)
        s.reviewed(50, day.adding(days: 4), well: false)
        XCTAssertEqual(s.quran.memo[50]?.due, day.adding(days: 5).description)
        for k in 1...20 { s.reviewed(7, day.adding(days: k), well: true) }
        XCTAssertEqual(s.quran.memo[7]?.step, QuranState.Memo.gaps.count - 1)
        s.reviewed(605, day, well: true)
        XCTAssertNil(s.quran.memo[605])
    }
    func testFastedDaysOfTheHijriMonth() {
        var s = WorshipState()
        let first = (0..<31).map { day.adding(days: -$0) }.first { Hijri.day($0) == 1 }!
        s.setFasted(first, true); s.setFasted(first.adding(days: 3), true); s.setFasted(first.adding(days: -1), true)
        XCTAssertEqual(s.fastedInMonth(first.adding(days: 10), offset: 0), 2)
        s.setFasted(first, false)
        XCTAssertEqual(s.fastedInMonth(first, offset: 0), 1)
    }
    func testTheRitesOfEachKindOfHajj() {
        var s = ManasikState()
        XCTAssertEqual(Manasik.steps(s).map(\.rite), [.ihram, .enter, .tawaf, .maqam, .sai, .hair])
        s.hajj = true
        for kind in Manasik.Kind.allCases {
            s.kind = kind; s.done = []
            let steps = Manasik.steps(s), ids = steps.map(\.id)
            XCTAssertEqual(Set(ids).count, ids.count)
            XCTAssertEqual(ids.compactMap { Manasik.Step(id: $0) }, steps)
            // In order of the days, with the farewell last.
            let order = steps.map { Manasik.Part.allCases.firstIndex(of: $0.part)! }
            XCTAssertEqual(order, order.sorted())
            XCTAssertEqual(steps.last?.rite, .farewell)
            XCTAssertEqual(steps.contains { $0.rite == .hady }, kind != .ifrad)
            XCTAssertEqual(steps.contains { $0.part == .umrah }, kind == .tamattu)
            XCTAssertTrue(ids.contains("day10.sai"))
            s.done = ["arrival.sai"]
            XCTAssertEqual(Manasik.steps(s).contains { $0.id == "day10.sai" }, kind == .tamattu, "one sa'i is enough in ifrad and qiran")
        }
        s.late = true
        XCTAssertTrue(Manasik.steps(s).contains { $0.id == "day13.jamarat" })
    }
    func testCountingRoundsAndPebbles() {
        var s = ManasikState()
        let tawaf = Manasik.Step(.umrah, .tawaf)
        for _ in 1...6 { XCTAssertFalse(s.tap(tawaf)) }
        XCTAssertFalse(s.done.contains(tawaf.id))
        XCTAssertTrue(s.tap(tawaf)); XCTAssertTrue(s.done.contains(tawaf.id))
        XCTAssertFalse(s.tap(tawaf)); XCTAssertEqual(s.count(tawaf), 7)
        s.untap(tawaf)
        XCTAssertEqual(s.count(tawaf), 6); XCTAssertFalse(s.done.contains(tawaf.id))
        let stones = Manasik.Step(.day11, .jamarat)
        for _ in 1...20 { XCTAssertFalse(s.tap(stones)) }
        XCTAssertTrue(s.tap(stones))
        XCTAssertFalse(s.tap(Manasik.Step(.umrah, .hair)), "nothing to count")
        s.done.insert("x.y"); s.counts["umrah.sai"] = 900; s.counts["bad"] = 3
        s.sanitize()
        XCTAssertFalse(s.done.contains("x.y")); XCTAssertEqual(s.counts["umrah.sai"], 7); XCTAssertNil(s.counts["bad"])
        s.restart(); XCTAssertFalse(s.started)
    }
    func testTheEighthOfDhuAlHijjah() {
        for back in stride(from: 0, through: 350, by: 25) {
            let from = day.adding(days: back), d = Manasik.eighth(from, offset: 0)!
            XCTAssertEqual(Hijri.day(d), 8); XCTAssertEqual(Hijri.month(d), 12)
            XCTAssertEqual(Manasik.eighth(d.adding(days: 3), offset: 0), d, "the same Hajj until its days end")
            XCTAssertNotEqual(Manasik.eighth(d.adding(days: 6), offset: 0), d)
        }
    }
    func testTheGuideWaitsForItsReview() {
        var p = Preferences()
        XCTAssertEqual(Manasik.visible(p), Manasik.approved)
        p.manasikTrial = true
        XCTAssertTrue(Manasik.visible(p))
    }
    func testTheJourneyIsKeptAndOldFilesStillOpen() throws {
        var s = WorshipState()
        s.manasik.hajj = true; s.manasik.kind = .qiran; s.manasik.tap(.init(.arrival, .tawaf))
        XCTAssertEqual(Tolerant.decode(try JSONEncoder().encode(s), WorshipState())?.manasik, s.manasik)
        XCTAssertEqual(Tolerant.decode(Data("{}".utf8), WorshipState())?.manasik, ManasikState())
    }
}

/// The mushaf's index, the shared khatma and the days of excuse.
final class ReadingTests: XCTestCase {
    private let day = CivilDate(year: 2026, month: 12, day: 15)
    private func mushaf() throws -> Mushaf {
        try XCTUnwrap(Mushaf(folder: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../../../app/src/main/assets/quran").standardizedFileURL))
    }
    private func verse(_ m: Mushaf, _ s: Int, _ a: Int) -> Int { m.surahs[s - 1].start + a - 1 }

    func testTheQuartersAreThoseMarkedInTheText() throws {
        let m = try mushaf(), starts = m.quarterStarts
        XCTAssertEqual(starts.count, 240)
        XCTAssertEqual(starts, starts.sorted())
        let marked = Set(m.verses.indices.filter { m.verses[$0].text.contains("\u{06DE}") })
        XCTAssertTrue(marked.isSubset(of: Set(starts)), "every printed mark is in the table")
        for i in Set(starts).subtracting(marked) { XCTAssertEqual(m.verses[i].aya, 1, "only an opening has no mark") }
        for j in 1...30 { XCTAssertEqual(m.page(ofJuz: j), m.page(ofVerse: starts[(j - 1) * 8])) }
        XCTAssertEqual(m.hizb(of: 1), 1); XCTAssertEqual(m.hizb(of: 604), 60)
        XCTAssertEqual(m.page(ofHizb: 60), m.page(ofVerse: verse(m, 87, 1)))
    }
    func testThePlacesOfSajdah() throws {
        let m = try mushaf()
        XCTAssertEqual(m.sajdahs.count, 15)
        XCTAssertTrue(m.sajdahs.contains(verse(m, 32, 15))); XCTAssertTrue(m.sajdahs.contains(verse(m, 96, 19)))
        XCTAssertTrue(m.hasSajdah(m.page(ofVerse: verse(m, 41, 38)))); XCTAssertFalse(m.hasSajdah(1))
    }
    func testThePagesOfAJuzNeedNoText() throws {
        let m = try mushaf()
        for j in 1...30 {
            let end = j == 30 ? m.verses.count - 1 : m.quarterStarts[j * 8] - 1
            XCTAssertEqual(Mushaf.juzPages(j), m.page(ofJuz: j)...m.page(ofVerse: end), "juz \(j)")
        }
    }
    func testGoingSomewhereByName() throws {
        let m = try mushaf()
        XCTAssertEqual(m.jumps("18:10"), [.verse(verse(m, 18, 10))])
        XCTAssertEqual(m.jumps("الكهف ١٠").first, .verse(verse(m, 18, 10)))
        XCTAssertEqual(m.jumps("سورة الكهف 10").first, .verse(verse(m, 18, 10)))
        XCTAssertEqual(m.jumps("جزء ٥"), [.juz(5)]); XCTAssertEqual(m.jumps("juz 30"), [.juz(30)])
        XCTAssertEqual(m.jumps("حزب 12"), [.hizb(12)]); XCTAssertEqual(m.jumps("صفحة ٣٠٠"), [.page(300)])
        XCTAssertEqual(m.jumps("18"), [.surah(18), .page(18), .juz(18)]); XCTAssertEqual(m.jumps("604"), [.page(604)])
        for bad in ["", " ", "0", "605", "2:287", "115:1", "جزء 31", "حزب 61", "1:2:3", "99999999999999999999"] { XCTAssertEqual(m.jumps(bad), [], bad) }
        XCTAssertEqual(m.surahs(named: "سورة الكهف").map(\.number), [18])
    }
    func testWhatWasFoundIsShownInItsVerse() throws {
        let m = try mushaf()
        for q in ["الرحمن", "الصلاة", "الزكاة", "الحياة الدنيا", "يا أيها الذين آمنوا", "الليل", "النبيين", "السماوات", "رب العالمين"] {
            let found = m.search(q)
            XCTAssertFalse(found.isEmpty, q)
            for i in found { XCTAssertNotNil(Mushaf.match(q, in: m.verses[i].text), "\(q) in \(m.verses[i])") }
        }
        XCTAssertNil(Mushaf.match("ا", in: m.verses[0].text)); XCTAssertNil(Mushaf.match("زلزلة", in: m.verses[0].text))
    }

    // MARK: The shared khatma

    private func family(_ names: [String] = ["أحمد", "سارة", "Omar"]) -> FamilyKhatma { FamilyKhatma(name: "ختمة العائلة", end: "2027-01-10", shares: FamilyKhatma.split(names), mine: 0) }
    func testThirtyJuzDivideAmongAnyNumber() {
        for n in 1...30 {
            let shares = FamilyKhatma.split((1...n).map { "p\($0)" }), sizes = shares.map(\.juz.count)
            XCTAssertEqual(shares.flatMap(\.juz), Array(1...30)); XCTAssertLessThanOrEqual(sizes.max()! - sizes.min()!, 1)
        }
    }
    func testTheLinkCarriesTheKhatmaAndNotThePages() throws {
        var k = family()
        k.set(3, done: true); k.read = [1, 2]
        let back = try XCTUnwrap(FamilyKhatma.decode("السلام عليكم\n" + k.link + "\nمن نجوى"))
        XCTAssertEqual(back.id, k.id); XCTAssertEqual(back.name, k.name); XCTAssertEqual(back.end, k.end); XCTAssertEqual(back.shares, k.shares); XCTAssertEqual(back.done, [3])
        XCTAssertNil(back.mine); XCTAssertTrue(back.read.isEmpty)
        XCTAssertEqual(FamilyKhatma.decode(k.code)?.id, k.id)
        XCTAssertNil(URL(string: k.link)?.query, "nothing in a query")
    }
    func testABadLinkIsRefused() {
        func code(_ raw: String) -> String { Data(raw.utf8).base64EncodedString().replacingOccurrences(of: "=", with: "") }
        let all = (1...30).map(String.init).joined(separator: ",")
        XCTAssertNotNil(FamilyKhatma.decode(code("K1|abcdef|x|||a=\(all)")))
        for raw in ["", "K2|abcdef|x|||a=\(all)", "K1|abcdef|x|||a=1,2", "K1|abcdef|x|||a=\(all),30", "K1|a|x|||a=\(all)", "K1|abcdef||||a=\(all)", "K1|abcdef|x|2026-99-01||a=\(all)", "K1|abcdef|x||31|a=\(all)", "K1|abcdef|x|||=\(all)"] {
            XCTAssertNil(FamilyKhatma.decode(code(raw)), raw)
        }
        XCTAssertNil(FamilyKhatma.decode(String(repeating: "A", count: 50_000)))
        XCTAssertFalse(FamilyKhatma.plain("a|b~c=d\u{202E}", 40).contains { "|~=\u{202E}".contains($0) })
    }
    func testAnUpdateAddsAndNeverRemoves() {
        var mine = family(), theirs = mine
        mine.set(1, done: true); theirs.set(11, done: true); theirs.mine = 1
        mine.merge(theirs)
        XCTAssertEqual(mine.done, [1, 11]); XCTAssertEqual(mine.mine, 0)
        mine.merge(family()); XCTAssertEqual(mine.done, [1, 11], "another khatma changes nothing")
        let next = mine.nextRound()
        XCTAssertNotEqual(next.id, mine.id); XCTAssertTrue(next.isValid); XCTAssertTrue(next.done.isEmpty); XCTAssertEqual(next.shares[0].juz, mine.shares[1].juz)
    }
    func testReadingForTheFamilyLeavesOnesOwnKhatma() {
        var s = WorshipState()
        s.readPage(1, day)
        let k = family(); s.families = [k]
        s.readShared(5, day, family: k.id)
        XCTAssertEqual(s.quran.page, 1); XCTAssertEqual(s.pagesToday(day), 2); XCTAssertEqual(s.families[0].read, [5])
        s.undoRead(day)
        XCTAssertEqual(s.quran.page, 1); XCTAssertEqual(s.pagesToday(day), 1); XCTAssertTrue(s.families[0].read.isEmpty)
        for p in Mushaf.juzPages(1) { s.readShared(p, day, family: k.id) }
        XCTAssertEqual(s.families[0].done, [1]); XCTAssertEqual(s.quran.page, 1)
        s.unreadShared(7, day, family: k.id)
        XCTAssertFalse(s.families[0].done.contains(1)); XCTAssertEqual(s.families[0].left.first, 7)
        XCTAssertEqual(s.pagesToday(day), Mushaf.juzPages(1).count)
        s.readShared(5, day, family: "nobody"); XCTAssertEqual(s.pagesToday(day), Mushaf.juzPages(1).count)
    }
    func testNewThingsAreKeptAndOldFilesOpen() throws {
        var s = WorshipState()
        s.families = [family()]; s.quran.note(5, "  ملاحظة "); s.quran.opened(18); s.quran.opened(2); s.quran.opened(18); s.log.startExcuse(day)
        XCTAssertEqual(s.quran.notes[5], "ملاحظة"); XCTAssertEqual(s.quran.recent, [18, 2])
        let back = try XCTUnwrap(Tolerant.decode(try JSONEncoder().encode(s), WorshipState()))
        XCTAssertEqual(back.families, s.families); XCTAssertEqual(back.quran.notes, s.quran.notes); XCTAssertEqual(back.log.excusedSince, day.description)
        let old = try XCTUnwrap(Tolerant.decode(Data(#"{"quran":{"page":12}}"#.utf8), WorshipState()))
        XCTAssertEqual(old.quran.page, 12); XCTAssertTrue(old.families.isEmpty); XCTAssertNil(old.log.excusedSince)
        s.quran.note(5, " "); XCTAssertNil(s.quran.notes[5])
    }
    func testTheLongestRunOfReading() {
        var s = WorshipState()
        for i in [1, 2, 3, 4, 8, 9] { s.quran.days[day.adding(days: -i).description] = 2 }
        XCTAssertEqual(s.quranBest(day), 4); XCTAssertEqual(s.pages(day, last: 7), 8)
    }

    // MARK: Days of excuse

    private func pray(_ log: inout PrayerLog, _ d: CivilDate) { for p in Prayer.daily { log.set(d, p, .onTime) } }
    func testAnExcuseNeitherBreaksNorAddsToAStreak() {
        var log = PrayerLog()
        for i in [1, 2, 6, 7] { pray(&log, day.adding(days: -i)) }
        XCTAssertEqual(log.streak(day), 2)
        for i in 3...5 { log.setExcused(day.adding(days: -i), true, today: day) }
        XCTAssertEqual(log.streak(day), 4); XCTAssertEqual(log.prayerStreak(.fajr, day), 4)
        XCTAssertEqual(log.expected(day, 7), 20)
        log.setExcused(day.adding(days: -4), false, today: day)
        XCTAssertEqual(log.streak(day), 2)
    }
    func testAnExcuseFromItsStartToItsEnd() {
        var log = PrayerLog()
        log.startExcuse(day.adding(days: -3))
        XCTAssertTrue(log.excusedNow(day)); XCTAssertFalse(log.isExcused(day.adding(days: -4)))
        log.endExcuse(day)
        XCTAssertNil(log.excusedSince); XCTAssertFalse(log.excusedNow(day), "its remaining prayers are asked about")
        XCTAssertTrue(log.isExcused(day)); XCTAssertTrue(log.isExcused(day.adding(days: -3))); XCTAssertFalse(log.isExcused(day.adding(days: 1)))
        // On and off in one day is a slip.
        var slip = PrayerLog()
        slip.startExcuse(day); slip.endExcuse(day)
        XCTAssertEqual(slip, PrayerLog())
    }
    func testADayTakenOutOfAnExcuseThatGoesOn() {
        var log = PrayerLog()
        log.startExcuse(day.adding(days: -4))
        log.setExcused(day.adding(days: -2), false, today: day)
        XCTAssertFalse(log.isExcused(day.adding(days: -2))); XCTAssertTrue(log.isExcused(day.adding(days: -3))); XCTAssertTrue(log.isExcused(day.adding(days: -1))); XCTAssertTrue(log.excusedNow(day))
    }
}
