import XCTest

/// The challenge, the studio and the changing adhkar, reached from the rest of Najwa as a person would reach them.
final class ChallengeLinkTests: FeatureBase {
    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    /// The card of what is new shows each page once, and is gone when all are met.
    func test1NewIsMetOnce() {
        start(["-NajwaNew"]); XCTAssertTrue(el("new.quiz").waitForExistence(timeout: 8)); shot("new-card")
        el("new.studio").tap(); sleep(2); expect("tab", "settings"); shot("new-studio")
        tab("Home"); sleep(1); XCTAssertFalse(el("new.studio").exists); XCTAssertTrue(el("new.dhikr").exists)
        el("new.quiz").tap(); expect("tab", "quiz")
        tab("Home"); sleep(1); el("new.close").tap(); sleep(1); XCTAssertFalse(el("new.dhikr").exists); shot("new-closed")
    }
    /// The question by its link, then the week's line and the settings' search.
    func test2QuestionThenTheWeek() {
        start(["-NajwaAfternoon", "-NajwaSample"]); app.open(URL(string: "najwa://quiz/daily")!)
        XCTAssertTrue(el("quiz.option.1").waitForExistence(timeout: 12)); shot("link-question")
        el("quiz.option.1").tap(); expect("quizDaily", "1")
        // A link opened by a test starts the app anew, with everything put back: from here on, by touch.
        tab("Home"); tap("My prayer log"); sleep(2)
        for turn in 1..<12 where !(el("log.quizweek").exists && el("log.quizweek").frame.maxY < app.frame.maxY - 90) { scroll(min(turn, 6)) }
        XCTAssertTrue(el("log.quizweek").exists); XCTAssertTrue(el("log.quizweek").label.contains("question of the day"), el("log.quizweek").label); shot("week-line")
        tab("Settings"); let f = searchField(); f.tap(); f.typeText("quiz"); sleep(2); shot("search-quiz")
        XCTAssertTrue(el("tool.tab_quiz").waitForExistence(timeout: 5)); el("tool.tab_quiz").tap(); expect("tab", "quiz")
    }
    /// Off by itself; on, it is planned once a day within iOS's limit, and its time can be chosen.
    func test3TheReminder() throws {
        start(["-NajwaAfternoon"]); try needAlerts(); expect("pendQuiz", "0")
        tab("Settings"); tap("Ramadan and sunnah"); flip("Question of the day reminder"); sleep(2); shot("reminder-on")
        XCTAssertTrue(app.datePickers.firstMatch.exists || el("quiz.reminder.time").exists)
        until("the question is planned", 40) { number("pendQuiz") >= 2 && number("pendAll") <= 64 }
    }
}
