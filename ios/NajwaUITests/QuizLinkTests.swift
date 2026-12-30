import XCTest

/// The challenge and the mushaf, gone between as a person would.
final class QuizLinkTests: FeatureBase {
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
    private func close() { app.buttons["Close"].firstMatch.tap(); sleep(2) }

    /// From a surah's menu to its questions, to a verse with its tafsir and in the mushaf, and back to the very question.
    func test1SurahToQuestionsAndBack() {
        start(["-NajwaAfternoon", "-NajwaSample"]); tab("Mushaf"); sleep(1)
        app.buttons["Surahs"].firstMatch.tap(); sleep(2)
        let viewed = probe()["viewed"]
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Baqara'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 6)); row.press(forDuration: 1.2); sleep(1); shot("surah-menu")
        XCTAssertTrue(el("surah.quiz").waitForExistence(timeout: 4)); el("surah.quiz").tap()
        XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 8)); expect("tab", "quiz"); shot("surah-question")
        var read = false, asked = 0
        while el("quiz.option.0").waitForExistence(timeout: 4), asked < 12 {
            asked += 1; press("quiz.option.0"); sleep(1)
            let on = el("quiz.finish").exists ? "quiz.finish" : "quiz.next"
            if !read, el("quiz.verse.read").exists {
                read = true
                let question = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Question \(asked) '")).firstMatch
                press("quiz.verse.read"); XCTAssertTrue(el("tafsir.mushaf").waitForExistence(timeout: 5)); shot("verse-tafsir")
                app.buttons["Done"].firstMatch.tap(); sleep(1); XCTAssertTrue(question.exists, "still on the question")
                press("quiz.verse.read"); XCTAssertTrue(el("tafsir.mushaf").waitForExistence(timeout: 5)); el("tafsir.mushaf").tap(); sleep(3); shot("verse-mushaf")
                XCTAssertTrue(app.buttons["Close"].firstMatch.exists); close()
                XCTAssertTrue(el(on).exists, "back on the question"); XCTAssertTrue(question.exists)
                press("quiz.verse.mushaf"); sleep(3); close(); XCTAssertTrue(question.exists)
                XCTAssertEqual(probe()["viewed"], viewed, "looking a verse up does not move the place of reading")
            }
            press(on)
        }
        XCTAssertTrue(read); XCTAssertEqual(asked, 10)
        XCTAssertTrue(el("quiz.back.mushaf").waitForExistence(timeout: 6)); shot("surah-done"); expect("quizResults", "0")
        press("quiz.missed.verse"); XCTAssertTrue(el("tafsir.mushaf").waitForExistence(timeout: 5)); app.buttons["Done"].firstMatch.tap(); sleep(1)
        press("quiz.back.mushaf"); sleep(3); shot("surah-read"); expect("tab", "mushaf")
        expect("viewed", "2")   // Al-Baqara opens on page 2: the surah asked about, not the one before it.
        // From a verse in the reader, the same questions.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).press(forDuration: 0.9); sleep(2); shot("verse-sheet")
        if el("verse.quiz").waitForExistence(timeout: 4) { el("verse.quiz").tap(); XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 8)) } else { XCTFail("no questions from the verse") }
    }
    /// The day's portion done leads to the day's question, once; an open portion is one touch from the answered question.
    func test2PortionAndQuestionOfTheDay() {
        start(["-NajwaAfternoon", "-NajwaSample"]); tab("Mushaf"); sleep(2)
        for t in 1..<5 { scroll(t) }
        XCTAssertFalse(el("wird.quiz").exists, "the portion is still open")
        tab("Challenge"); sleep(1); press("quiz.daily"); press("quiz.option.0"); sleep(1); press("quiz.finish"); sleep(2)
        XCTAssertTrue(el("quiz.wird").waitForExistence(timeout: 5)); shot("daily-wird")
        press("quiz.wird"); sleep(3); expect("tab", "mushaf"); XCTAssertTrue(app.buttons["Close"].firstMatch.exists, "the reader is open")

        start(["-NajwaAfternoon", "-NajwaSample"]); tab("Mushaf"); sleep(1)
        tap("+2"); sleep(1); expect("pages", "5"); shot("wird-done")
        press("wird.quiz"); XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 6)); expect("tab", "quiz")
        press("quiz.option.1"); sleep(1); press("quiz.finish"); sleep(2); expect("quizDaily", "1")
        XCTAssertFalse(el("quiz.wird").exists, "nothing is left of the portion")
        tab("Mushaf"); sleep(2); XCTAssertFalse(el("wird.quiz").exists, "answered: the line has gone")
    }
    /// Pages recited from memory give questions of their own.
    func test3MemorisedPages() {
        start(["-NajwaAfternoon", "-NajwaSample"])
        // Opening a link may launch the app anew, with these arguments: what was kept must stay.
        app.launchArguments.removeAll { ["-NajwaReset", "-NajwaSample"].contains($0) }
        for p in [582, 583] {
            app.open(URL(string: "najwa://page/\(p)")!); sleep(3)
            app.buttons["Memorization mode"].firstMatch.tap(); sleep(1); app.buttons["I know it"].firstMatch.tap(); sleep(2); close()
        }
        app.buttons["Hifz"].firstMatch.tap(); sleep(2); shot("hifz-part")
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'memorized pages: 2'")).firstMatch.exists, "both pages are kept")
        press("hifz.quiz"); XCTAssertTrue(el("quiz.option.0").waitForExistence(timeout: 8)); shot("hifz-question")
        press("quiz.option.0"); XCTAssertTrue(el("quiz.next").waitForExistence(timeout: 5))
        // Left for later, it waits in the tab.
        el("quiz.leave").tap(); sleep(1); app.buttons["Finish it later"].firstMatch.tap(); sleep(2)
        XCTAssertTrue(el("quiz.resume.mushaf").waitForExistence(timeout: 5)); shot("hifz-waits")
    }
}
