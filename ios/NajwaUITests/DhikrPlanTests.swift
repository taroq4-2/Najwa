import XCTest

/// The page of the changing adhkar, as a person goes through it: choose a plan, keep one, count, look for a picture.
final class DhikrPlanTests: FeatureBase {
    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func open() { start(); app.open(URL(string: "najwa://dhikr")!); XCTAssertTrue(element("dhikr.next").waitForExistence(timeout: 12)) }
    /// The state once it says what is awaited, or as it is after a few seconds.
    private func state(_ key: String, _ value: String) -> String {
        let end = Date().addingTimeInterval(8)
        while Date() < end { if probe()[key] == value { break }; usleep(400_000) }
        return probe()[key] ?? ""
    }
    private func reach(_ id: String) -> XCUIElement {
        let e = element(id)
        // Clear of the bar at the foot, which would take the touch.
        for _ in 0..<6 where !(e.exists && e.isHittable && e.frame.midY < app.frame.maxY - 175) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(e.exists && e.isHittable, id)
        return e
    }

    func test1PlansAndTheLoved() {
        open(); shot("dhikr-first")
        XCTAssertEqual(state("dhikrReady", "mixed"), "mixed")
        // The kind is chosen on the first screen, with no scrolling.
        let quran = element("dhikr.ready.quran")
        XCTAssertTrue(quran.isHittable, "the ready plans are on the first screen"); quran.tap()
        XCTAssertEqual(state("dhikrReady", "quran"), "quran")
        // Nothing loved yet, so its plan waits.
        XCTAssertFalse(element("dhikr.ready.loved").isEnabled)
        element("dhikr.love").tap(); XCTAssertEqual(state("dhikrLoved", "1"), "1")
        element("dhikr.next").tap(); sleep(1)
        element("dhikr.love").tap(); XCTAssertEqual(state("dhikrLoved", "2"), "2")
        reach("dhikr.ready.loved").tap(); XCTAssertEqual(state("dhikrReady", "loved"), "loved"); shot("dhikr-loved")
        // What was kept is still there after the app is opened again.
        app.terminate(); start(fresh: false); XCTAssertEqual(state("dhikrLoved", "2"), "2"); XCTAssertEqual(probe()["dhikrReady"], "loved")
    }
    func test2TheFoldedPages() {
        open()
        reach("dhikr.contents").tap(); XCTAssertTrue(element("dhikr.list").waitForExistence(timeout: 6)); shot("dhikr-contents")
        for id in ["dhikr.source.QURAN", "dhikr.source.SUNNAH", "dhikr.source.SHORT"] { XCTAssertTrue(element(id).exists, id) }
        _ = reach("dhikr.add"); _ = reach("dhikr.mix")
        app.navigationBars.buttons.firstMatch.tap()
        reach("dhikr.time").tap(); shot("dhikr-time")
        let count = app.buttons["Count the dhikr"].firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 6)); count.tap(); XCTAssertEqual(state("dhikrTap", "COUNT"), "COUNT"); shot("dhikr-count")
        _ = reach("dhikr.cycle.WEEK")
        app.navigationBars.buttons.firstMatch.tap()
        reach("dhikr.look").tap(); sleep(1); shot("dhikr-look"); _ = reach("dhikr.size")
    }
    /// The person's own language, by day, by night and with large letters: what is chosen first is there in each.
    func test4ArabicDarkAndLarge() {
        defer { XCUIDevice.shared.appearance = .light }
        for (name, look, more) in [("light", XCUIDevice.Appearance.light, [String]()), ("dark", .dark, []), ("large", .light, ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])] {
            XCUIDevice.shared.appearance = look
            app = XCUIApplication(); app.launchArguments = ["-NajwaReset", "-NajwaReady", "-NajwaDemo", "-NajwaScreen", "dhikr", "-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"] + more; app.launch()
            XCTAssertTrue(element("dhikr.next").waitForExistence(timeout: 12), name); sleep(1); shot("dhikr-ar-" + name)
            XCTAssertTrue(reach("dhikr.ready.hours").isEnabled); _ = reach("dhikr.look"); shot("dhikr-ar-\(name)-2")
            if look == .dark { element("dhikr.look").tap(); sleep(2); shot("dhikr-ar-dark-look") }
        }
    }
    func test3ThePicture() {
        open(); element("dhikr.picture").tap()
        XCTAssertTrue(element("dhikr.picture.send").waitForExistence(timeout: 8)); shot("dhikr-picture")
        element("dhikr.picture.send").tap(); sleep(3); shot("dhikr-picture-share")
    }
}
