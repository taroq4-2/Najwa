import XCTest

/// «شهاداتي» as a person uses it: a certificate found again, renamed for a child, dressed and shared.
final class CertificateShelfTests: FeatureBase {
    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func press(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        _ = el(id).waitForExistence(timeout: 5)
        for turn in 0..<14 {
            let e = el(id)
            if e.exists, e.frame.height > 1, e.frame.midY > 110, e.frame.midY < app.frame.maxY - 150 { e.tap(); return }
            scroll(turn + 1)
        }
        XCTFail("cannot press \(id)", file: file, line: line); shot("missing-" + id)
    }
    func test1ShelfKeepsAndShares() {
        start(["-NajwaQuizSample"]); tab("Challenge"); sleep(2)
        press("quiz.shelf"); sleep(3); shot("shelf")
        XCTAssertTrue(el("quiz.paper.all").exists, "the certificate for all four levels")
        press("quiz.paper.3"); sleep(2)
        let number = el("quiz.serial")
        for i in 0..<6 where !number.isHittable { scroll(i + 1) }
        let before = number.label; XCTAssertTrue(before.contains("NJ-"), before)
        press("quiz.name"); app.typeText(" Omar\n"); sleep(1)
        app.buttons["Night"].firstMatch.tap(); sleep(2); shot("paper-night")
        XCTAssertEqual(el("quiz.serial").label, before, "the same number")
        XCTAssertTrue(el("quiz.cert.picture").label.contains("Omar"), el("quiz.cert.picture").label)
        press("quiz.share.pdf"); sleep(3); shot("paper-share")
        XCTAssertTrue(app.otherElements["ActivityListView"].firstMatch.waitForExistence(timeout: 10) || springboard.otherElements["ActivityListView"].exists, "the share sheet")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2)).tap()
        XCTAssertTrue(app.otherElements["ActivityListView"].firstMatch.waitForNonExistence(timeout: 6), "the share sheet closed"); sleep(1)
        app.navigationBars.buttons["BackButton"].firstMatch.tap(); sleep(2); shot("shelf-after")
        XCTAssertTrue(app.navigationBars["My certificates"].exists, "one press goes back to the shelf")
        press("quiz.paper.all"); sleep(2); shot("paper-all")
        XCTAssertTrue(el("quiz.serial").waitForExistence(timeout: 5))
    }
    func test2ProgressIsDrawnOnlyFromEnough() {
        start(["-NajwaQuizSample"]); tab("Challenge"); sleep(2)
        press("quiz.history"); sleep(2); shot("progress")
        // The latest test was the only one of its level.
        XCTAssertTrue(el("quiz.progress.few").waitForExistence(timeout: 5))
        app.buttons["Medium"].firstMatch.tap(); sleep(1); shot("progress-medium")
        XCTAssertTrue(el("quiz.progress.chart").waitForExistence(timeout: 5))
    }
}
