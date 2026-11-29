import XCTest

/// Puts Najwa's widgets on the real Home Screen and photographs them there.
final class WidgetTests: XCTestCase {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private func shot(_ name: String) {
        let a = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        a.name = "w-" + name
        a.lifetime = .keepAlways
        add(a)
    }
    private func dump(_ name: String) {
        let a = XCTAttachment(string: springboard.debugDescription)
        a.name = "w-" + name
        a.lifetime = .keepAlways
        add(a)
    }

    func testWidgetsOnTheHomeScreen() {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(ar)", "-AppleLocale", "ar", "-NajwaReset", "-NajwaReady", "-NajwaSample"]
        app.launch()
        sleep(6)
        XCUIDevice.shared.press(.home); sleep(2)
        // My day, large: the fourth kind in the gallery; its large size is the second page.
        add(pages: 5)
        shot("large")
        add(pages: 4)
        shot("second")
        dump("home-tree")
    }

    /// Adds the widget found after `pages` turns of Najwa's gallery.
    private func add(pages: Int) {
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.70)).press(forDuration: 2.2); sleep(1)
        if springboard.buttons["Edit"].waitForExistence(timeout: 4) { springboard.buttons["Edit"].tap() }
        sleep(1)
        let menu = springboard.buttons["Add Widget"].firstMatch
        if menu.waitForExistence(timeout: 4) { menu.tap() } else { dump("no-add"); shot("no-add"); return }
        sleep(2)
        let field = springboard.searchFields.firstMatch
        guard field.waitForExistence(timeout: 6) else { dump("no-search"); shot("no-search"); return }
        field.tap(); sleep(1); field.typeText("Najwa"); sleep(2)
        shot("gallery-search")
        var entry = springboard.cells.matching(NSPredicate(format: "label BEGINSWITH 'Najwa' OR label BEGINSWITH 'نجوى'")).firstMatch
        if !entry.waitForExistence(timeout: 4) { entry = springboard.staticTexts.matching(NSPredicate(format: "label == 'Najwa' OR label == 'نجوى'")).firstMatch }
        guard entry.waitForExistence(timeout: 4) else { dump("no-entry"); shot("no-entry"); return }
        entry.tap(); sleep(2)
        for i in 0..<pages {
            shot("gallery-\(i)")
            springboard.swipeLeft(velocity: .slow); sleep(1)
        }
        shot("gallery-last")
        let button = springboard.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
        if button.waitForExistence(timeout: 4) { button.tap() } else { dump("no-button"); shot("no-button") }
        sleep(2)
        XCUIDevice.shared.press(.home); sleep(3)
    }
}
