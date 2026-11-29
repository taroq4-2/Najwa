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
        sleep(4)
        shot("island-compact")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.028)).press(forDuration: 1.4)
        sleep(2)
        shot("island-expanded")
        XCUIDevice.shared.press(.home)
        sleep(2)
        let top = springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.08, dy: 0.004))
        top.press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.1, dy: 0.75)))
        sleep(3)
        shot("island-lockscreen")
    }
}
