import XCTest

/// The Lock Screen studio's newer ways, used as a person would: by surprise, with the day, to the real Lock Screen, and from someone else.
final class LockStudioLinkTests: FeatureBase {
    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    /// Scrolls until it can be touched, clear of the bars, and touches it.
    private func press(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        _ = el(id).waitForExistence(timeout: 5)
        for turn in 0..<14 {
            let e = el(id)
            if e.exists, e.frame.height > 1, e.frame.midY > 110, e.frame.midY < app.frame.maxY - (app.tabBars.firstMatch.exists ? 175 : 40) { e.tap(); return }
            scroll(turn + 1)
        }
        XCTFail("cannot press \(id)", file: file, line: line); shot("missing-" + id)
    }
    func test1SurpriseTheDayAndTheGuide() {
        start(); app.open(URL(string: "najwa://studio")!); sleep(2)
        press("studio.use")
        let make = app.alerts.buttons["Create"].firstMatch
        if make.waitForExistence(timeout: 5) { make.tap() } else { app.alerts.buttons.element(boundBy: 1).tap() }
        sleep(2); expect("lockDesigns", "1")
        let undo = el("studio.undo")
        XCTAssertTrue(undo.waitForExistence(timeout: 5)); XCTAssertFalse(undo.isEnabled, "nothing to undo yet")
        press("studio.surprise"); sleep(1); shot("studio-surprise")
        XCTAssertTrue(undo.isEnabled, "a surprise can be undone")
        undo.tap(); sleep(1); XCTAssertFalse(undo.isEnabled, "one step back is the design as it was")
        // Off at first; on, its times and how they look appear.
        XCTAssertFalse(el("studio.moment.NIGHT").exists)
        flip("Changes with your day"); sleep(1)
        press("studio.see.NIGHT"); sleep(1); shot("studio-moments")
        // Back from the first design: the way to the Lock Screen, once.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(el("studio.way.next").waitForExistence(timeout: 6), "the guide after the first design")
        for i in 1...4 { shot("studio-way-\(i)"); el("studio.way.next").tap(); sleep(1) }
        XCTAssertFalse(el("studio.way.next").exists, "closed after its last step")
    }
    func test2ADesignFromSomeoneWaitsForAYes() {
        start(); expect("lockDesigns", "0")
        // «The night», named Moon, without words of its own.
        let raw = "L1|NIGHT|LAST_THIRD,NONE,NONE,NONE|MOON|HIJRI,NONE|PRAYER,ADHAN|SERIF|REGULAR|LEADING|100|3|FRIDAY,NIGHT|Moon|"
        let code = Data(raw.utf8).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        XCUIDevice.shared.system.open(URL(string: "najwa://design#" + code)!); sleep(2); shot("studio-incoming")
        XCTAssertTrue(app.staticTexts["Moon"].firstMatch.waitForExistence(timeout: 6))
        expect("lockDesigns", "0")
        let add = el("studio.incoming.add"); XCTAssertTrue(add.waitForExistence(timeout: 6) && add.isHittable, "the button is on the sheet, with no scrolling"); add.tap(); expect("lockDesigns", "1"); sleep(2); shot("studio-arrived")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Moon'")).firstMatch.waitForExistence(timeout: 6), "the studio opens on it")
        // One that is not whole says so, and adds nothing.
        XCUIDevice.shared.system.open(URL(string: "najwa://design#" + code.prefix(40))!); sleep(2); shot("studio-bad-link")
        XCTAssertFalse(el("studio.incoming.add").exists); expect("lockDesigns", "1")
    }
}
