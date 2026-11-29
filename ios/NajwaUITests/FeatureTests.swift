import XCTest

/// Uses Najwa as a person would, feature by feature, and checks what was really recorded, planned or changed.
final class FeatureTests: XCTestCase {
    private var app: XCUIApplication!
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() { continueAfterFailure = true }

    // MARK: Helpers

    private func start(_ extra: [String] = [], fresh: Bool = true, ready: Bool = true) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-NajwaProbe"] + (fresh ? ["-NajwaReset"] : []) + (ready ? ["-NajwaReady"] : []) + extra
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
    }
    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = "f-" + name
        a.lifetime = .keepAlways
        add(a)
    }
    /// The app's own account of its state (debug builds only).
    private func probe() -> [String: String] {
        let e = app.descendants(matching: .any)["najwa.probe"].firstMatch
        _ = e.waitForExistence(timeout: 5)
        let raw = (e.value as? String) ?? ""
        return Dictionary(raw.split(separator: ";").map { p in let f = p.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).map(String.init); return (f[0], f.count > 1 ? f[1] : "") }, uniquingKeysWith: { a, _ in a })
    }
    private func expect(_ key: String, _ value: String, _ seconds: Double = 8, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { if probe()[key] == value { return }; usleep(400_000) }
        XCTAssertEqual(probe()[key], value, "\(key)", file: file, line: line)
    }
    private func number(_ key: String) -> Int { Int(probe()[key] ?? "") ?? -1 }
    private func until(_ what: String, _ seconds: Double = 12, file: StaticString = #filePath, line: UInt = #line, _ ok: () -> Bool) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { if ok() { return }; usleep(500_000) }
        XCTAssertTrue(ok(), "\(what): \(probe())", file: file, line: line)
    }
    /// Taps what carries this label, scrolling down to it when the page is long.
    @discardableResult private func tap(_ label: String, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        let exact = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@ AND (elementType == 9 OR elementType == 40 OR elementType == 75 OR elementType == 48)", label))
        let begins = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", label))
        for turn in 0..<9 {
            for q in [exact, begins] {
                let list = q.allElementsBoundByIndex.prefix(6)
                if let e = list.first(where: { $0.exists && $0.isHittable && $0.frame.minY > 60 && $0.frame.maxY < app.frame.maxY - 70 }) ?? (turn > 5 ? list.first { $0.exists && $0.isHittable } : nil) { e.tap(); return true }
            }
            if turn == 0 { sleep(1) } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.34))); usleep(700_000) }
        }
        XCTFail("cannot tap “\(label)”", file: file, line: line)
        shot("missing-" + label.prefix(20).replacingOccurrences(of: " ", with: "-"))
        return false
    }
    /// The search field, brought into view.
    private func searchField() -> XCUIElement {
        let f = app.searchFields.firstMatch
        for _ in 0..<3 where !(f.exists && f.isHittable) { app.swipeDown(); sleep(1) }
        return f
    }
    private func tab(_ name: String) { app.tabBars.buttons[name].firstMatch.tap() }
    private func settings(_ page: String) { tab("Settings"); sleep(1); tap(page); sleep(1) }
    private func back() { app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1) }
    private func allow() { let b = springboard.buttons["Allow"]; if b.waitForExistence(timeout: 6) { b.tap() } }

    // MARK: Tests

    func test01SetupPermissionsAndPlan() {
        start(ready: false)
        XCTAssertTrue(app.buttons["Next"].waitForExistence(timeout: 10))
        shot("setup1")
        app.buttons["Next"].tap(); sleep(1); shot("setup2")
        app.buttons["Next"].tap(); sleep(1)
        tap("Allow notifications"); allow(); sleep(2); shot("setup3")
        XCTAssertTrue(app.staticTexts["✓ Allowed"].waitForExistence(timeout: 6) || app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Allowed'")).firstMatch.exists, "the permission shows as given")
        app.buttons["Next"].tap(); sleep(1); shot("setup4")
        tap("Start using Najwa")
        expect("setup", "1")
        until("the week's adhans are planned", 20) { number("pendAdhan") >= 30 }
        XCTAssertGreaterThan(number("pendIqama"), 5)
        XCTAssertEqual(number("pendRenew"), 1)
        XCTAssertLessThanOrEqual(number("pendAll"), 64)
        until("timers are scheduled", 15) { number("timers") >= 1 }
        shot("home")
    }

    func test02LoggingLinksEverything() {
        start()
        tap("Prayed Fajr")
        expect("prayed", "1")
        until("hasanat follow") { number("hasanat") > 0 }
        let one = number("hasanat")
        app.swipeDown(); app.swipeDown(); app.swipeDown()
        tap("My prayer log"); sleep(1); shot("log")
        app.buttons["In congregation"].firstMatch.tap()
        expect("jamaah", "1")
        app.buttons["In congregation"].firstMatch.tap()
        expect("prayed", "0")
        app.buttons["On time"].firstMatch.tap()
        expect("prayed", "1")
        XCTAssertEqual(number("hasanat"), one)
        back()
    }

    func test03Adhkar() {
        start()
        tab("Adhkar"); sleep(2)
        app.buttons["Morning"].firstMatch.tap(); sleep(1)
        let counter = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Count the dhikr'")).firstMatch
        XCTAssertTrue(counter.waitForExistence(timeout: 5))
        counter.tap(); sleep(1)
        expect("adhkar", "1")
        let earned = number("hasanat")
        XCTAssertGreaterThan(earned, 0)
        shot("adhkar")
        app.buttons["Undo"].firstMatch.tap()
        expect("adhkar", "0")
        counter.tap(); sleep(1)
        expect("adhkar", "1")
    }

    func test04Tasbeeh() {
        start()
        tap("Tasbeeh"); sleep(1)
        let circle = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Dhikr, count'")).firstMatch
        XCTAssertTrue(circle.waitForExistence(timeout: 5))
        for _ in 0..<3 { circle.tap(); usleep(400_000) }
        expect("tasbeeh", "3")
        tap("Undo")
        expect("tasbeeh", "2")
        shot("tasbeeh")
    }

    func test05Mushaf() {
        start()
        tab("Mushaf"); sleep(3)
        let first = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Al-Fatihah' OR label CONTAINS 'Al-Faatiha' OR label CONTAINS 'Fatiha'")).firstMatch
        if first.waitForExistence(timeout: 5) { first.tap() } else { XCTFail("no surah in the index") }
        sleep(2); shot("reader")
        tap("Record page"); sleep(1)
        XCTAssertTrue(app.buttons["Read today"].waitForExistence(timeout: 4))
        tap("Bookmark")
        tap("Memorization mode"); sleep(1); shot("memorise")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); usleep(500_000)
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); usleep(500_000)
        shot("memorise2")
        tap("Memorization mode")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).press(forDuration: 1.2); sleep(1); shot("verse")
        if app.buttons["Copy verse"].waitForExistence(timeout: 3) { app.buttons["Copy verse"].tap() } else { XCTFail("a long press opens the verse") }
        sleep(1)
        tap("Read today"); sleep(1)
        XCTAssertTrue(app.buttons["Record page"].waitForExistence(timeout: 4))
        tap("Record page"); sleep(1)
        tap("Close"); sleep(1)
        expect("page", "1"); expect("pages", "1"); expect("bookmarks", "1")
        XCTAssertGreaterThan(number("hasanat"), 1000, "letters of the page")
        // search
        let field = searchField()
        if field.waitForExistence(timeout: 3) {
            field.tap(); field.typeText("الرحمن"); sleep(3)
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ENDSWITH 'results'")).firstMatch.waitForExistence(timeout: 6))
            shot("search")
        } else { XCTFail("search") }
    }

    func test06SettingsChangeTheApp() {
        start()
        settings("Appearance")
        tap("Larger prayer times"); expect("large", "1"); back()
        settings("Widgets")
        let slider = app.sliders["widget.transparency"].firstMatch
        if slider.waitForExistence(timeout: 4) { slider.adjust(toNormalizedSliderPosition: 0.6); sleep(1); until("transparency is kept") { (20...65).contains(number("opacity")) }; shot("transparency") } else { XCTFail("slider") }
        back()
        settings("Ramadan and sunnah")
        shot("reminders"); back()
        // search
        let field = searchField()
        if field.waitForExistence(timeout: 4) {
            field.tap(); field.typeText("Suhoor"); sleep(1)
            XCTAssertTrue(app.staticTexts["Ramadan and sunnah"].waitForExistence(timeout: 3), "search finds a page by what is inside it")
            shot("settings-search")
        } else { XCTFail("settings search") }
    }

    func test07MosqueChangesIqamaEverywhere() {
        start()
        settings("My mosque and iqama")
        tap("Add a mosque"); sleep(1)
        let name = app.textFields["Mosque name"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 4))
        name.tap(); name.typeText("Test Mosque\n")
        let plus = app.steppers.firstMatch.buttons["Increment"].firstMatch
        if plus.waitForExistence(timeout: 2) { for _ in 0..<3 { plus.tap() } } else { XCTFail("stepper") }
        tap("Save and use"); sleep(1)
        expect("mosque", "Test Mosque"); expect("iqamaFajr", "23")
        shot("mosque")
        app.buttons["Share"].firstMatch.tap(); sleep(2); shot("mosque-qr")
    }

    func test08SecondCity() {
        start()
        settings("Prayer times and city")
        tap("Second city"); sleep(3)
        shot("city-picker")
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap(); field.typeText("Makkah"); sleep(3)
        var cell = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'مكة' OR label BEGINSWITH 'Makkah' OR label BEGINSWITH 'Mecca'")).firstMatch
        if !cell.waitForExistence(timeout: 3) { cell = app.collectionViews.buttons.element(boundBy: 1) }
        cell.tap(); sleep(1)
        until("a second city") { !(probe()["second"] ?? "").isEmpty }
    }

    func test09DeepLinks() {
        start()
        func open(_ s: String) { app.open(URL(string: s)!); sleep(2) }
        open("najwa://log"); expect("route", "log")
        open("najwa://adhkar/sleep"); expect("tab", "adhkar")
        open("najwa://page/293"); sleep(2); shot("page-link")
        open("najwa://qibla"); expect("route", "qibla")
        shot("qibla-after-reader")
        // A mosque is only shown until the person agrees.
        let raw = Data("N1|Link Mosque|30,15,15,10,20|75".utf8).base64EncodedString().replacingOccurrences(of: "=", with: "")
        open("najwa://mosque#" + raw); sleep(1); shot("mosque-link")
        XCTAssertNotEqual(probe()["mosque"], "Link Mosque")
        tap("Save and use")
        expect("mosque", "Link Mosque"); expect("iqamaFajr", "30"); expect("friday", "75")
    }

    func test10ToolsOpen() {
        start()
        tap("Monthly timetable"); sleep(3)
        XCTAssertTrue(app.buttons["Share as image"].waitForExistence(timeout: 8), "the image is ready")
        XCTAssertTrue(app.buttons["Print or PDF"].exists)
        shot("timetable"); back()
        tap("Qibla direction"); sleep(1); shot("qibla"); back()
        tap("Upcoming days"); sleep(1); shot("upcoming")
        tap("Close")
    }

    func test11TimerRunsThroughItsStages() {
        start()
        settings("Prayer timer")
        tap("Try the timer now"); sleep(2)
        XCUIDevice.shared.press(.home); sleep(2)
        lockscreenAllow()
        XCUIDevice.shared.press(.home); sleep(3); shot("timer-adhan")
        sleep(62); shot("timer-iqama-compact")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.028)).press(forDuration: 1.5); sleep(1)
        shot("timer-iqama")
    }
    private func lockscreenAllow() {
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.004)).press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.8)))
        sleep(2)
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 6) { allow.tap() }
        sleep(2)
    }

    func test12TestAlertArrives() {
        start()
        settings("Prayer alerts")
        tap("Test adhan"); sleep(1)
        XCUIDevice.shared.press(.home)
        let banner = springboard.otherElements.matching(NSPredicate(format: "label CONTAINS 'NAJWA' OR label CONTAINS 'Najwa' OR identifier == 'NotificationShortLookView'")).firstMatch
        _ = banner.waitForExistence(timeout: 7)
        shot("alert")
        sleep(2)
        app.activate()
        until("the test adhan was delivered") { number("delivered") >= 1 }
    }

    func test13AlarmIsSetAndFollowsTheSwitch() {
        start()
        settings("Prayer timer")
        tap("At adhan")
        allow(); sleep(3)
        until("a week of Fajr alarms", 15) { number("alarms") >= 6 }
        shot("alarm")
        tap("At adhan")
        until("switching off cancels them", 15) { number("alarms") == 0 }
    }

    func test14RemindersFollowWhatIsDone() {
        start(["-NajwaReminders"])
        until("planned", 20) { number("pendMorning") >= 1 }
        XCTAssertGreaterThan(number("pendWird"), 0)
        XCTAssertGreaterThan(number("pendCheck"), 0)
        XCTAssertGreaterThan(number("pendWeekly"), 0)
    }

    func test15NothingIsLostWhenReopened() {
        start()
        tap("Prayed Fajr"); expect("prayed", "1")
        app.terminate()
        start(fresh: false)
        expect("prayed", "1")
    }

    func test16GoalAndBackup() {
        start()
        settings("Worship companion")
        tap("Daily goal"); sleep(1)
        tap("Quran pages")
        expect("goal", "QURAN_PAGES")
        back()
        settings("Data and automation")
        tap("Save settings to a file"); sleep(3); shot("backup")
    }

    /// The real thing: a scheduled timer appears by itself, the adhan alert comes, and the timer goes on to the iqama.
    func test17ScheduledTimerAppearsByItself() {
        start(["-NajwaSoon"])
        until("the timer is scheduled ahead", 20) { number("timers") >= 1 }
        let left = number("next")
        XCTAssertTrue((60...260).contains(left), "noon in \(left) seconds")
        XCUIDevice.shared.press(.home)
        sleep(UInt32(max(left - 100, 1)))
        shot("soon-appears")
        lockscreenAllow(); shot("soon-lock")
        XCUIDevice.shared.press(.home); sleep(3); shot("soon-island")
        sleep(UInt32(max(100 - 12, 1)))
        shot("soon-adhan")
        sleep(14)
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.028)).press(forDuration: 1.5); sleep(1); shot("soon-after-adhan")
        app.activate()
        until("the adhan alert was delivered", 10) { number("delivered") >= 1 }
        XCTAssertGreaterThanOrEqual(number("timers"), 1)
    }

    func test18ReaderZoomsBothWays() {
        start()
        app.open(URL(string: "najwa://page/50")!); sleep(4)
        shot("zoom-page")
        app.pinch(withScale: 2.2, velocity: 2); sleep(2); shot("zoom-flow")
        tap("Larger text"); tap("Larger text"); sleep(1); shot("zoom-larger")
        tap("Close"); sleep(1)
        expect("flow", "1")
        XCTAssertGreaterThan(Double(probe()["scale"] ?? "0") ?? 0, 1.2)
        app.open(URL(string: "najwa://page/50")!); sleep(4)
        for _ in 0..<3 { app.pinch(withScale: 0.4, velocity: -2); sleep(1) }
        shot("zoom-back")
        tap("Close"); sleep(1)
        expect("flow", "0")
    }

    func test19ReadingColoursAndTajweed() {
        start()
        settings("Reading and mushaf")
        shot("reading")
        tap("Night"); expect("reading", "NIGHT")
        tap("My colours"); expect("reading", "CUSTOM")
        tap("Tajweed colours"); sleep(1)
        until("tajweed") { probe()["tajweed"] == "1" }
        shot("reading-custom")
        tap("Paper"); expect("reading", "PAPER")
    }

    func test20AdhkarLookAndHomeOrder() {
        start()
        settings("Adhkar and fonts")
        shot("adhkar-settings")
        let s = app.sliders["adhkar.size"].firstMatch
        if s.waitForExistence(timeout: 4) { s.adjust(toNormalizedSliderPosition: 0.8); sleep(1); until("size") { (Double(probe()["fontScale"] ?? "0") ?? 0) > 1.5 } } else { XCTFail("size slider") }
        tap("Font"); sleep(1); tap("Damascus"); expect("font", "DAMASCUS")
        back()
        settings("Home layout")
        shot("home-layout")
        tap("Quick tools"); sleep(1)
        until("a part is hidden") { number("hidden") >= 1 }
        tab("Home"); sleep(1); shot("home-without-tools")
        XCTAssertFalse(app.buttons["Monthly timetable"].exists)
    }

    func test21ColourAndDigits() {
        start()
        settings("Appearance")
        tap("Violet"); expect("accent", "VIOLET")
        tab("Home"); sleep(1); shot("violet")
        settings("Appearance")
    }

    func test22IqamaPageAndSounds() {
        start()
        settings("Iqama and prayer length"); shot("iqama-page")
        let plus = app.steppers.firstMatch.buttons["Increment"].firstMatch
        if plus.waitForExistence(timeout: 3) { plus.tap(); expect("iqamaFajr", "21") } else { XCTFail("stepper") }
        back()
        settings("Adhan and sounds"); shot("sounds-page")
        tap("Iqama alert sound"); sleep(1); tap("Adhan 1"); expect("iqamaSound", "ADHAN_1")
    }

    func test23AlarmRings() {
        start(["-NajwaSoon", "-NajwaAlarm"], ready: true)
        settings("Prayer timer")
        tap("At adhan"); allow(); sleep(2)      // off
        tap("At adhan"); allow(); sleep(3)      // on, with the system's permission
        until("the noon alarm is set", 15) { number("alarms") >= 1 }
        let left = number("next")
        XCUIDevice.shared.press(.home)
        sleep(UInt32(max(left + 4, 1)))
        shot("alarm-rings")
    }
}
