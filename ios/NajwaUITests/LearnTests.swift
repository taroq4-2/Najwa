import XCTest

/// «بصيرة» on the screen: a door, a lesson, its questions, and the way back.
final class LearnTests: FeatureBase {
    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    private func press(_ id: String, _ turns: Int = 14, file: StaticString = #filePath, line: UInt = #line) {
        for _ in 0..<turns {
            let e = el(id)
            if e.exists, e.frame.height > 1, e.frame.midY > 110, e.frame.midY < app.frame.maxY - (app.tabBars.firstMatch.exists ? 175 : 60) { e.tap(); return }
            app.swipeUp(velocity: 700)
        }
        XCTFail("no \(id)", file: file, line: line)
    }
    func test1ALessonFromItsDoorToItsQuestions() {
        start(); tab("Insight"); XCTAssertTrue(el("learn.next").waitForExistence(timeout: 10)); shot("learn-home")
        press("learn.door.salah"); XCTAssertTrue(el("learn.lesson.salah.1.1").waitForExistence(timeout: 5)); shot("learn-door")
        press("learn.lesson.salah.1.1"); XCTAssertTrue(el("lesson.save").waitForExistence(timeout: 5)); shot("learn-lesson"); el("lesson.save").tap()
        press("lesson.finish"); sleep(1); shot("learn-finished")
        press("lesson.ask"); XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 8)); expect("tab", "quiz")
        for _ in 0..<12 where !el("quiz.back.lesson").exists {
            press("quiz.option.0"); sleep(1)
            if el("quiz.next").exists { press("quiz.next") } else { press("quiz.finish") }
            sleep(1)
        }
        shot("learn-asked"); press("quiz.back.lesson"); expect("tab", "learn"); XCTAssertTrue(el("lesson.save").waitForExistence(timeout: 5))
    }
    func test2AChildsTen() {
        start(); tab("Challenge"); press("quiz.kids"); XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 8)); shot("kids-question")
        for _ in 0..<12 where !el("quiz.kids.again").exists {
            press("quiz.option.0"); sleep(1)
            if el("quiz.next").exists { press("quiz.next") } else { press("quiz.finish") }
            sleep(1)
        }
        XCTAssertTrue(el("quiz.kids.again").waitForExistence(timeout: 5)); shot("kids-stars")
    }
    func test3SearchAndTheChildsWords() {
        start(); tab("Insight"); XCTAssertTrue(el("learn.kids").waitForExistence(timeout: 10)); el("learn.kids").switches.firstMatch.exists ? el("learn.kids").switches.firstMatch.tap() : el("learn.kids").tap()
        press("learn.next"); XCTAssertTrue(el("lesson.save").waitForExistence(timeout: 5)); shot("learn-kid")
        app.navigationBars.buttons.firstMatch.tap(); sleep(1); app.navigationBars.buttons.firstMatch.tap(); sleep(1)
        app.swipeDown(); let f = app.searchFields.firstMatch; XCTAssertTrue(f.waitForExistence(timeout: 5)); f.tap(); f.typeText("الوضوء"); sleep(1); shot("learn-search")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'learn.found.' OR identifier BEGINSWITH 'learn.lesson.'")).firstMatch.waitForExistence(timeout: 5))
    }
}
