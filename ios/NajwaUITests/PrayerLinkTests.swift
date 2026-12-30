import XCTest

/// The challenge and the Lock Screen's studio while it is time to pray, used as a person would use them.
final class PrayerLinkTests: FeatureBase {
    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func labelled(_ s: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", s)).firstMatch }
    @discardableResult private func press(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        _ = el(id).waitForExistence(timeout: 5)
        for turn in 0..<14 {
            let e = el(id)
            if e.exists, e.frame.height > 1, e.frame.midY > 110, e.frame.midY < app.frame.maxY - (app.tabBars.firstMatch.exists ? 175 : 40) { e.tap(); return true }
            scroll(turn + 1)
        }
        XCTFail("cannot press \(id)", file: file, line: line); shot("missing-" + id); return false
    }
    /// It invites to nothing, no clock runs, and who wants to go on can.
    func test1TheChallengeWaitsForThePrayer() {
        start(["-NajwaPraying"]); tab("Challenge")
        XCTAssertTrue(el("quiz.prayer").waitForExistence(timeout: 8), "it says the prayer has come"); shot("praying-quiz")
        press("quiz.level.1"); sleep(1); app.buttons["20 seconds"].firstMatch.tap(); press("quiz.start")
        XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 8)); XCTAssertTrue(el("quiz.prayer.later").exists); shot("praying-question")
        // The twenty seconds pass, and nothing was answered for the person.
        sleep(23)
        XCTAssertFalse(labelled("seconds left").exists); XCTAssertFalse(el("quiz.next").exists, "the time ran out")
        press("quiz.option.0"); XCTAssertTrue(el("quiz.next").waitForExistence(timeout: 6), "one can still go on"); press("quiz.next")
        XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 6))
        el("quiz.prayer.later").tap()
        XCTAssertTrue(el("quiz.prayer").waitForExistence(timeout: 5)); XCTAssertFalse(el("quiz.option.0").exists, "back at the challenge"); shot("praying-put-off")
    }
    /// Away from the prayer the same clock runs, as before.
    func test2TheClockRunsAtOtherTimes() {
        start(["-NajwaAfternoon"]); tab("Challenge"); sleep(1)
        XCTAssertFalse(el("quiz.prayer").exists)
        press("quiz.level.1"); sleep(1); app.buttons["20 seconds"].firstMatch.tap(); press("quiz.start")
        XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 8)); XCTAssertFalse(el("quiz.prayer.later").exists)
        XCTAssertTrue(el("quiz.next").waitForExistence(timeout: 30), "the time ran out")
    }
    func test3TheHomeQuestionWaits() {
        start(["-NajwaPraying"]); sleep(2)
        for i in 0..<8 where !el("home.quiz").exists { scroll(i + 1) }
        XCTAssertTrue(el("home.quiz").waitForExistence(timeout: 5)); XCTAssertTrue(labelled("Waiting for you after the prayer").exists); shot("praying-home")
    }
    func test4ADesignTurnsToThePrayer() {
        start(); app.open(URL(string: "najwa://studio")!); sleep(2)
        press("studio.use")
        let make = app.alerts.buttons["Create"].firstMatch
        if make.waitForExistence(timeout: 5) { make.tap() } else { app.alerts.buttons.element(boundBy: 1).tap() }
        sleep(2); expect("lockDesigns", "1")
        let s = app.switches["studio.moments"].firstMatch
        for i in 0..<10 where !(s.exists && s.frame.midY < app.frame.maxY - 160) { scroll(min(i + 1, 6)) }
        XCTAssertTrue(s.exists); XCTAssertEqual(s.value as? String, "0", "a design of before stays as it was")
        s.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.5)).tap(); sleep(1)
        XCTAssertEqual(s.value as? String, "1"); shot("studio-prayer-on")
        // The rows below are made as they come into sight.
        let row = app.switches["studio.moment.PRAYER"].firstMatch
        for i in 0..<4 where !row.exists { scroll(i + 1) }
        XCTAssertTrue(row.exists); XCTAssertEqual(row.value as? String, "1", "the prayer is among its moments"); shot("studio-prayer")
    }
}
