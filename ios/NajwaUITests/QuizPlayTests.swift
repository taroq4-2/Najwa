import XCTest

/// Playing the challenge: the family's turns, practice in one subject, and telling of a mistake.
final class QuizPlayTests: FeatureBase {
    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    @discardableResult private func press(_ id: String, file: StaticString = #filePath, line: UInt = #line) -> Bool {
        _ = el(id).waitForExistence(timeout: 6)
        for turn in 0..<14 {
            let e = el(id)
            if e.exists, e.frame.height > 1, e.frame.midY > 110, e.frame.midY < app.frame.maxY - (app.tabBars.firstMatch.exists ? 175 : 40) { e.tap(); return true }
            scroll(turn + 1)
        }
        XCTFail("cannot press \(id)", file: file, line: line); shot("missing-" + id); return false
    }
    /// Three people, three questions each, in turns; a break in the middle keeps the place; and a warm end.
    func test1FamilyInTurns() {
        start(); let before = number("quizResults"); tab("Challenge"); sleep(1); press("quiz.family"); sleep(1); shot("family-sheet")
        app.buttons["3"].firstMatch.tap()
        el("quiz.family.name.0").tap(); app.typeText("Sara\n"); app.typeText("Omar\n"); app.typeText("\n"); sleep(1)
        // Three questions each: the second «3» on the page.
        app.buttons.matching(NSPredicate(format: "label == '3'")).element(boundBy: 1).tap(); shot("family-ready")
        el("quiz.family.start").tap()
        for i in 0..<9 {
            XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 12), "question \(i + 1)")
            let name = ["Sara", "Omar", "Player 3"][i % 3]
            XCTAssertTrue(el("quiz.family.turn").label.contains(name), "\(el("quiz.family.turn").label) is not \(name)")
            if i == 4 {
                el("quiz.leave").tap(); sleep(1); app.buttons["Finish it later"].firstMatch.exists ? app.buttons["Finish it later"].firstMatch.tap() : app.buttons.element(matching: NSPredicate(format: "label CONTAINS[c] 'later'")).tap()
                sleep(1); press("quiz.resume.family"); XCTAssertTrue(el("quiz.family.turn").waitForExistence(timeout: 6)); XCTAssertTrue(el("quiz.family.turn").label.contains(name), "the place is kept")
            }
            press("quiz.option.\(i % 4)"); let on = i == 8 ? "quiz.finish" : "quiz.next"
            XCTAssertTrue(el(on).waitForExistence(timeout: 6)); if i == 1 { shot("family-answer") }
            press(on)
        }
        XCTAssertTrue(el("quiz.family.end").waitForExistence(timeout: 8)); sleep(1); shot("family-end")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Omar'")).firstMatch.exists)
        // Counted for nobody's results.
        expect("quizResults", "\(before)")
    }
    /// From the subjects to a practice of ten and back, with the subject's page telling what is known now.
    func test2PracticeInOneSubject() {
        start(); let before = number("quizResults"); tab("Challenge"); sleep(1); press("quiz.daily"); if el("quiz.option.1").waitForExistence(timeout: 6) { press("quiz.option.1") }
        press("quiz.finish"); sleep(1); press("quiz.topic.seerah"); sleep(1); shot("topic")
        press("quiz.practise")
        for i in 0..<10 {
            XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 12), "question \(i + 1)"); press("quiz.option.\(i % 4)")
            let on = i == 9 ? "quiz.finish" : "quiz.next"; XCTAssertTrue(el(on).waitForExistence(timeout: 6)); press(on)
        }
        XCTAssertTrue(el("quiz.practised").waitForExistence(timeout: 8)); sleep(2); shot("topic-done"); expect("quizResults", "\(before)")
    }
    /// The message holds the question's code and source, and waits for the person to send it.
    func test3TellingOfAMistake() {
        start(); tab("Challenge"); sleep(1); press("quiz.daily"); if el("quiz.option.1").waitForExistence(timeout: 6) { press("quiz.option.1") }
        sleep(1); press("quiz.report"); XCTAssertTrue(el("quiz.report.source").waitForExistence(timeout: 6)); el("quiz.report.source").tap()
        app.staticTexts["What will be sent"].firstMatch.tap(); sleep(1); shot("report")
        let message = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Question code' AND label CONTAINS 'In the source'")).firstMatch
        XCTAssertTrue(message.waitForExistence(timeout: 4), "the message can be read before it goes")
        el("quiz.report.share").tap(); sleep(3); shot("report-share")
        XCTAssertTrue(app.otherElements["ActivityListView"].firstMatch.waitForExistence(timeout: 10) || springboard.otherElements["ActivityListView"].exists, "the share sheet")
    }
}
