import XCTest

/// The qibla on a real iPhone: the page, permission for the location, and what it then shows.
final class QiblaDeviceTests: FeatureBase {
    private func card() -> String {
        app.staticTexts.allElementsBoundByIndex.prefix(40).map(\.label).filter { $0.contains("°") || $0.contains("km") || $0.contains("location") || $0.contains("Jeddah") || $0.contains("Makkah") || $0.contains("Turn") || $0.contains("Facing") || $0.contains("isn't") }.joined(separator: " | ")
    }
    func testQiblaFindsTheLocation() {
        start()
        tab("Home")
        tap("Qibla direction"); sleep(3)
        // The page may ask for the location by itself.
        for _ in 0..<3 { let b = springboard.buttons.matching(NSPredicate(format: "label IN {'Allow While Using App', 'السماح أثناء استخدام التطبيق', 'Allow Once', 'السماح مرة واحدة'}")).firstMatch; if b.waitForExistence(timeout: 3) { b.tap() } }
        sleep(2); shot("qibla-open")
        let before = card()
        print("QIBLA before: " + before)
        let use = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More precise'")).firstMatch
        if use.exists { use.tap() }
        for _ in 0..<3 { let b = springboard.buttons.matching(NSPredicate(format: "label IN {'Allow While Using App', 'السماح أثناء استخدام التطبيق', 'Allow Once', 'السماح مرة واحدة'}")).firstMatch; if b.waitForExistence(timeout: 4) { b.tap() } }
        sleep(12); shot("qibla-located")
        let after = card()
        print("QIBLA after: " + after)
        let note = XCTAttachment(string: "before: \(before)\nafter: \(after)"); note.name = "qibla"; note.lifetime = .keepAlways; add(note)
        XCTAssertTrue(after.contains("Your current location"), "the qibla uses the phone's own location: " + after)
    }
}
