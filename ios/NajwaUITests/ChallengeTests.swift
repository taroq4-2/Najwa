import XCTest

/// The challenge, the Lock Screen studio and the changing adhkar, used as a person would use them.
final class ChallengeTests: FeatureBase {
    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    /// Scrolls until it can be touched, clear of the bars, and touches it.
    @discardableResult private func press(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        _ = el(id).waitForExistence(timeout: 5)
        for turn in 0..<14 {
            let e = el(id)
            if e.exists, e.frame.height > 1, e.frame.midY > 110, e.frame.midY < app.frame.maxY - (app.tabBars.firstMatch.exists ? 175 : 40) { e.tap(); return true }
            scroll(turn + 1)
        }
        XCTFail("cannot press \(id)", file: file, line: line); shot("missing-" + id); return false
    }
    private func answerAll(_ n: Int) {
        for i in 0..<n {
            XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 8), "question \(i + 1)")
            press("quiz.option.\(i % 4)")
            // The answer is locked, its source shown, and the way on open.
            let on = i == n - 1 ? "quiz.finish" : "quiz.next"
            XCTAssertTrue(el(on).waitForExistence(timeout: 6), "\(on) after question \(i + 1)")
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Source'")).firstMatch.exists || app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Source'")).firstMatch.exists, "the source of question \(i + 1)")
            if i < 3 { shot("quiz-answer-\(i + 1)") }
            press(on)
        }
    }
    func test1ChallengeToTheCertificate() {
        start(); tab("Challenge"); sleep(2); shot("quiz-home")
        press("quiz.level.1"); sleep(1); shot("quiz-options")
        press("quiz.start")
        answerAll(10)
        sleep(2); shot("quiz-result")
        expect("quizResults", "1")
        press("quiz.name"); app.typeText("Sara Al-Harbi\n"); sleep(1)
        press("quiz.share.pdf"); sleep(4); shot("quiz-share-pdf")
        let sheet = app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10) || springboard.otherElements["ActivityListView"].exists, "the share sheet")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.05)).tap(); sleep(2)
        expect("quizName", "Sara Al-Harbi")
    }
    /// Leaving the tab, and the app itself, does not lose a test under way.
    func test2TestSurvivesLeaving() {
        start(); tab("Challenge"); sleep(1); press("quiz.level.2"); sleep(1); press("quiz.start")
        XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 8)); press("quiz.option.0"); press("quiz.next")
        XCUIDevice.shared.press(.home); sleep(2); app.activate(); sleep(2)
        XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 8), "still in the test")
        // The way out stands in the bar at the top.
        el("quiz.leave").tap(); sleep(1); shot("quiz-leave")
    }
    func test3QuestionOfTheDay() {
        start(); tab("Challenge"); sleep(1); press("quiz.daily"); sleep(1); shot("quiz-daily")
        if el("quiz.option.1").waitForExistence(timeout: 5) { press("quiz.option.1") }
        sleep(1); shot("quiz-daily-answered"); expect("quizDaily", "1")
    }
    func test4StudioMakesADesign() {
        start(); app.open(URL(string: "najwa://studio")!); sleep(2); shot("studio")
        press("studio.use")
        // It asks for a name, already filled in.
        let make = app.alerts.buttons["Create"].firstMatch
        if make.waitForExistence(timeout: 5) { make.tap() } else { app.alerts.buttons.element(boundBy: 1).tap() }
        sleep(2); shot("studio-editor"); expect("lockDesigns", "1")
    }
    func test5AdhkarPlan() {
        start(); app.open(URL(string: "najwa://dhikr")!); sleep(2); shot("dhikr-plan")
        for i in 0..<4 { scroll(i + 1); shot("dhikr-plan-\(i + 1)") }
    }
}
