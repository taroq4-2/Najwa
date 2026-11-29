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
        app.launchArguments = ["-NajwaReset", "-NajwaReady", "-NajwaSample"]
        app.launch()
        sleep(6)
        XCUIDevice.shared.press(.home); sleep(2)
        add(pages: 7)                                  // My day, large
        sleep(20); shot("day-large")
        add(pages: 9)                                  // Hasanat, medium
        sleep(15); shot("hasanat")
        add(pages: 1)                                  // Next prayer, medium
        sleep(15); shot("prayer-medium")
        appearance()
    }

    private func any(_ labels: [String]) -> XCUIElement {
        springboard.buttons.matching(NSPredicate(format: labels.map { "label CONTAINS '\($0)'" }.joined(separator: " OR "))).firstMatch
    }
    /// Adds the widget found after `pages` turns of Najwa's gallery.
    private func add(pages: Int) {
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.80)).press(forDuration: 2.2); sleep(1)
        let edit = any(["Edit", "تعديل", "تحرير"])
        if edit.waitForExistence(timeout: 4) { edit.tap() }
        sleep(1)
        let menu = any(["Add Widget", "إضافة ويدجت", "إضافة أداة", "إضافة"])
        if menu.waitForExistence(timeout: 4) { menu.tap() } else { dump("no-add"); shot("no-add"); return }
        sleep(2)
        let field = springboard.searchFields.firstMatch
        guard field.waitForExistence(timeout: 6) else { dump("no-search"); shot("no-search"); return }
        field.tap(); sleep(1); field.typeText("نجوى"); sleep(3)
        var entry = springboard.cells.matching(NSPredicate(format: "label BEGINSWITH 'Najwa' OR label BEGINSWITH 'نجوى'")).firstMatch
        if !entry.waitForExistence(timeout: 4) { entry = springboard.staticTexts.matching(NSPredicate(format: "label == 'Najwa' OR label == 'نجوى'")).firstMatch }
        guard entry.waitForExistence(timeout: 4) else { dump("no-entry"); shot("no-entry"); return }
        entry.tap(); sleep(2)
        for _ in 0..<pages { springboard.coordinate(withNormalizedOffset: rtl ? CGVector(dx: 0.25, dy: 0.6) : CGVector(dx: 0.75, dy: 0.6)).press(forDuration: 0.05, thenDragTo: springboard.coordinate(withNormalizedOffset: rtl ? CGVector(dx: 0.85, dy: 0.6) : CGVector(dx: 0.15, dy: 0.6))); sleep(1) }
        sleep(8); shot("gallery-\(pages)")
        let button = any(["Add Widget", "إضافة ويدجت", "إضافة أداة"])
        if button.waitForExistence(timeout: 4) { button.tap() } else { dump("no-button"); shot("no-button") }
        sleep(2)
        XCUIDevice.shared.press(.home); sleep(3)
    }
    private var rtl: Bool { any(["تعديل", "إضافة"]).exists || ProcessInfo.processInfo.environment["NAJWA_RTL"] == "1" || Locale.current.language.characterDirection == .rightToLeft }

    /// Apple's own Clear look: the widgets become Liquid Glass.
    private func appearance() {
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.86)).press(forDuration: 2.2); sleep(1)
        let edit = any(["Edit", "تعديل", "تحرير"])
        if edit.waitForExistence(timeout: 4) { edit.tap() }
        sleep(1); shot("edit-menu")
        let customise = any(["Customize", "تخصيص"])
        guard customise.waitForExistence(timeout: 4) else { dump("no-customise"); return }
        customise.tap(); sleep(2); shot("customise")
        let clear = any(["Clear", "شفاف"])
        guard clear.waitForExistence(timeout: 4) else { dump("no-clear"); return }
        clear.tap(); sleep(3); shot("clear-sheet")
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap(); sleep(2)
        XCUIDevice.shared.press(.home); sleep(4); shot("clear")
    }
}
