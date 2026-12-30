import XCTest

/// iPad held sideways and upright: two facing pages, two columns, and the keyboard.
final class TabletTests: FeatureBase {
    override func tearDown() { XCUIDevice.shared.orientation = .portrait; super.tearDown() }

    func test40TwoFacingPages() throws {
        start()
        try XCTSkipUnless(app.frame.width >= 700, "for iPad")
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(3)
        app.open(URL(string: "najwa://page/50")!); sleep(4); shot("pad-two")
        XCTAssertTrue(app.buttons["Record both pages"].waitForExistence(timeout: 6))
        tap("Record both pages"); expect("pages", "2")
        tap("Read today"); expect("pages", "0")
        app.swipeRight(); sleep(2); expect("viewed", "51")
        app.swipeLeft(); sleep(2); expect("viewed", "49")
        app.typeKey(.leftArrow, modifierFlags: []); sleep(2); expect("viewed", "51")
        XCUIDevice.shared.orientation = .portrait; sleep(3); shot("pad-one")
        XCTAssertTrue(app.buttons["Record page"].waitForExistence(timeout: 6), "one page when upright")
        expect("viewed", "51")
        tap("Large reading"); sleep(2); app.swipeUp(); sleep(1); shot("pad-large")
    }

    /// The same pages in Arabic with the demo's day, for looking at.
    func test41EveryPageSideways() throws {
        XCUIDevice.shared.orientation = .landscapeLeft
        func show(_ name: String, _ args: [String]) {
            app = XCUIApplication()
            app.launchArguments = ["-AppleLanguages", "(ar)", "-AppleLocale", "ar", "-NajwaDemo"] + args
            app.launch(); sleep(7); shot(name)
            XCTAssertEqual(app.state, .runningForeground, name)
        }
        show("pad-home", [])
        try XCTSkipUnless(app.frame.width >= 900, "for iPad")
        show("pad-mushaf", ["-NajwaTab", "mushaf"])
        show("pad-spread", ["-NajwaPage", "293", "-NajwaReading", "PAPER"])
        show("pad-spread-first", ["-NajwaPage", "1"])
        show("pad-spread-tajweed", ["-NajwaPage", "50", "-NajwaTajweed", "-NajwaReading", "NIGHT"])
        show("pad-adhkar", ["-NajwaAdhkar", "evening"])
        show("pad-log", ["-NajwaRoute", "log"])
        show("pad-settings", ["-NajwaTab", "settings"])
        show("pad-family", ["-NajwaScreen", "familyone"])
        show("pad-stats", ["-NajwaScreen", "stats"])
        show("pad-setup", ["-NajwaSetup"])
    }
}
