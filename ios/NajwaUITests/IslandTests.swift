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
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.004)).press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.8)))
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
        if allow.waitForExistence(timeout: 15) { allow.tap() }
        sleep(1)
        XCUIDevice.shared.press(.home)
        let row = springboard.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'NotificationShortLookView'")).firstMatch
        _ = row.waitForExistence(timeout: 45)
        shot("island-alert")
        usleep(1_500_000); shot("island-alert2")
        if row.exists { row.press(forDuration: 2) }
        sleep(15); shot("island-alert-card")
    }

    /// An alert of nothing but a title and a picture, to compare.
    @MainActor func testPlainAlertWithPicture() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-NajwaReset", "-NajwaReady", "-NajwaAsk", "-NajwaPlain", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        sleep(12)
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let row = springboard.descendants(matching: .any).matching(NSPredicate(format: "identifier == 'NotificationShortLookView'")).firstMatch
        _ = row.waitForExistence(timeout: 45)
        usleep(1_500_000)
        shot("island-plain")
        if row.exists { row.press(forDuration: 2) }
        sleep(8); shot("island-plain-open")
    }
}
