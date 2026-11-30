import XCTest

/// Starts the real timer and photographs it where people see it: the Dynamic Island, expanded, and the lock-screen card.
final class IslandTests: XCTestCase {
    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = name
        a.lifetime = .keepAlways
        add(a)
    }

    @MainActor func testTimerInTheDynamicIsland() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-NajwaDemo", "-NajwaTimer", "-AppleLanguages", "(ar)", "-AppleLocale", "ar"]
        app.launch()
        sleep(6)
        XCUIDevice.shared.press(.home)
        sleep(3)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        // The first timer asks once, on the lock screen, whether Najwa may show Live Activities.
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.004)).press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.8)))
        sleep(2)
        shot("island-first")
        let allow = springboard.buttons["Allow"]
        if allow.waitForExistence(timeout: 8) { allow.tap() }
        sleep(6)
        shot("island-lockscreen")
        XCUIDevice.shared.press(.home)
        sleep(4)
        shot("island-compact")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.028)).press(forDuration: 1.5)
        sleep(1)
        shot("island-expanded")
        sleep(2)
        shot("island-expanded2")
    }

    /// The prayer alert in Arabic, as it arrives and opened.
    @MainActor func testAlertInArabic() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-NajwaReset", "-NajwaReady", "-NajwaAsk", "-AppleLanguages", "(ar)", "-AppleLocale", "ar"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons.matching(NSPredicate(format: "label == 'Allow' OR label == 'السماح' OR label == 'سماح'")).firstMatch
        if allow.waitForExistence(timeout: 60) { allow.tap() }
        sleep(2)
        XCUIDevice.shared.press(.home)
        let banner = springboard.otherElements.matching(NSPredicate(format: "identifier == 'NotificationShortLookView'")).firstMatch
        _ = banner.waitForExistence(timeout: 25)
        shot("island-alert")
        if banner.exists { banner.press(forDuration: 1.6) } else { springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.10)).press(forDuration: 1.6) }
        sleep(4); shot("island-alert-card")
    }
}
