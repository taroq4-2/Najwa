import XCTest

/// Starts the real timer and photographs it where people see it: the Dynamic Island, expanded, and the lock-screen card.
final class IslandTests: XCTestCase {
    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    /// The island's four stages, closed, opened and on the lock screen.
    @MainActor func test1EachStageInTheIsland() throws {
        let app = XCUIApplication(), springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for stage in ["adhan", "now", "iqama", "pray"] {
            app.launchArguments = ["-NajwaReset", "-NajwaDemo", "-NajwaTimer", "-NajwaStage", stage, "-AppleLanguages", "(ar)", "-AppleLocale", "ar"]
            app.launch()
            sleep(9)
            XCUIDevice.shared.press(.home)
            sleep(6)
            if stage == "adhan" {
                // The first timer asks once, on the lock screen, whether Najwa may show Live Activities.
                springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.004)).press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.8)))
                sleep(2)
                let allow = springboard.buttons.matching(NSPredicate(format: "label IN {'Allow', 'السماح', 'سماح'}")).firstMatch
                if allow.waitForExistence(timeout: 8) { allow.tap() }
                sleep(4)
                shot("island-lock-" + stage)
                XCUIDevice.shared.press(.home)
                sleep(3)
            }
            XCTAssertTrue(springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'نجوى' OR identifier CONTAINS 'Najwa' OR label CONTAINS 'العصر' OR label CONTAINS 'المغرب' OR label CONTAINS 'الظهر' OR label CONTAINS 'العشاء'")).firstMatch.waitForExistence(timeout: 8), "the timer is shown: " + stage)
            shot("island-compact-" + stage)
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.028)).press(forDuration: 1.5)
            sleep(2)
            shot("island-open-" + stage)
            XCUIDevice.shared.press(.home)
            sleep(2)
            app.terminate()
        }
    }

    private let plain = ["-NajwaPlain", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    /// Launches, lets the hook listen, leaves the app; again if no alert came.
    @MainActor private func alert(_ arguments: [String]) -> XCUIElement? {
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN {'Allow', 'السماح', 'سماح'}")).firstMatch
        let row = springboard.descendants(matching: .any).matching(identifier: "NotificationShortLookView").firstMatch
        for _ in 0..<3 {
            let app = XCUIApplication()
            app.launchArguments = ["-NajwaReset", "-NajwaReady", "-NajwaAsk"] + arguments
            app.launch()
            guard app.wait(for: .runningForeground, timeout: 30) else { continue }
            if allow.waitForExistence(timeout: 10) { allow.tap() }
            sleep(14)
            XCUIDevice.shared.press(.home)
            if row.waitForExistence(timeout: 30) { return row }
            // Sometimes it went straight to the list: look there before trying again.
            springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.004)).press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7)))
            if row.waitForExistence(timeout: 6) { return row }
            XCUIDevice.shared.press(.home)
        }
        return nil
    }

    /// The prayer alert in Arabic, as it arrives and opened.
    @MainActor func testAlertInArabic() throws {
        let arabic = ["-AppleLanguages", "(ar)", "-AppleLocale", "ar"]
        var found = alert(arabic)
        if found == nil {
            // A plain alert tells the app's fault from a simulator that shows no alerts at all;
            // the first alerts after the island's timers are sometimes held back, so Najwa's is asked for once more.
            if alert(plain) == nil { throw XCTSkip("the simulator shows no alerts, not even a plain one") }
            found = alert(arabic)
        }
        guard let row = found else { XCTFail("a plain alert is shown and Najwa's is not, twice"); return }
        shot("island-alert")
        usleep(1_200_000); shot("island-alert2")
        if row.exists { row.press(forDuration: 2) }
        sleep(20); shot("island-alert-card")
        sleep(20); shot("island-alert-card2")
        XCUIDevice.shared.press(.home); sleep(2)
    }

    /// An alert of nothing but a title and a picture, to compare.
    @MainActor func testPlainAlertWithPicture() throws {
        guard let row = alert(plain) else { throw XCTSkip("the simulator shows no alerts, not even a plain one") }
        usleep(1_500_000)
        shot("island-plain")
        if row.exists { row.press(forDuration: 2) }
        sleep(8); shot("island-plain-open")
    }
}
