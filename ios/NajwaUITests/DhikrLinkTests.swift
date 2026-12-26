import XCTest

/// From the widget's dhikr to its page, its counter, the changing adhkar and the Lock Screen, as a person would go.
final class DhikrLinkTests: FeatureBase {
    private func el(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }
    /// By the system, into the app as it is: `app.open` would start it afresh, its data wiped by the launch arguments, and nothing left open.
    private func open(_ url: String) {
        XCUIDevice.shared.system.open(URL(string: url)!)
        let ask = springboard.buttons.matching(NSPredicate(format: "label IN {'Open', 'فتح', 'Aç', 'کھولیں'}")).firstMatch
        if ask.waitForExistence(timeout: 1.5) { ask.tap() }
        _ = app.wait(for: .runningForeground, timeout: 8); sleep(2)
    }
    /// Scrolls the page until it can be touched, and touches it.
    private func press(_ id: String, file: StaticString = #filePath, line: UInt = #line) {
        _ = el(id).waitForExistence(timeout: 6)
        for turn in 0..<10 {
            // The adhkar stand side by side: the one on the screen, not the next card's.
            let all = app.descendants(matching: .any).matching(identifier: id).allElementsBoundByIndex.filter { $0.exists }
            if let e = all.first(where: { let f = $0.frame; return f.height > 1 && f.midX > 0 && f.midX < app.frame.maxX && f.midY > 110 && f.midY < app.frame.maxY - 60 }) { e.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); return }
            scroll(turn + 1)
        }
        XCTFail("cannot press \(id)", file: file, line: line); shot("missing-" + id)
    }
    /// The plan shows a dhikr, opens it, and its page leads back to the plan.
    func test1ThePlanAndTheDhikrLeadToEachOther() {
        start(["-NajwaAfternoon"]); open("najwa://dhikr"); press("dhikr.open")
        XCTAssertTrue(el("dhikr.text").waitForExistence(timeout: 6)); shot("dhikr-page")
        XCTAssertFalse((probe()["dhikrOpen"] ?? "").isEmpty)
        // The link a widget would carry opens the very same one, from another tab.
        let key = probe()["dhikrOpen"] ?? "", words = el("dhikr.text").label
        el("dhikr.close").tap(); sleep(1); expect("dhikrOpen", ""); tab("Home"); open("najwa://dhikr/" + key)
        XCTAssertTrue(el("dhikr.text").waitForExistence(timeout: 6)); XCTAssertEqual(el("dhikr.text").label, words)
        press("dhikr.plan"); sleep(2); expect("dhikrOpen", ""); expect("tab", "settings"); XCTAssertTrue(el("dhikr.next").waitForExistence(timeout: 6))
    }
    /// Chosen in the adhkar page, it is in the changing adhkar; its design is made in one step.
    func test2FromTheAdhkarPage() {
        start(["-NajwaAfternoon"]); open("najwa://adhkar"); sleep(1); shot("adhkar-card")
        let was = (number("dhikrPicked"), number("dhikrHidden"))
        press("dhikr.more"); sleep(1); shot("dhikr-menu")
        XCTAssertFalse(app.buttons["Undo"].firstMatch.exists && app.buttons["Undo"].firstMatch.isEnabled, "opening the menu counts nothing")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add to the changing' OR label BEGINSWITH 'Take out of the changing'")).firstMatch.tap(); usleep(700_000); shot("dhikr-note")
        until("the plan changed") { self.number("dhikrPicked") != was.0 || self.number("dhikrHidden") != was.1 }
        // One that no list brings: said before sleep, chosen by hand, and found again in the plan.
        open("najwa://adhkar/sleep"); sleep(1); for _ in 0..<2 { press("dhikr.more"); sleep(1); let add = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add to the changing'")).firstMatch
            if add.exists { add.tap(); usleep(700_000); shot("dhikr-added"); break }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap(); sleep(1); app.swipeLeft(); sleep(1) }
        expect("dhikrPicked", "1")
        open("najwa://dhikr"); expect("dhikrPicked", "1"); press("dhikr.contents"); sleep(1); press("dhikr.picked"); sleep(1); shot("dhikr-picked")
        let out = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Take out of the changing adhkar'")).firstMatch
        XCTAssertTrue(out.waitForExistence(timeout: 5), "what was chosen stands in the plan"); if out.exists { out.tap() }; expect("dhikrPicked", "0")
    }
    func test3LockScreenInOneStep() {
        start(["-NajwaAfternoon"]); open("najwa://dhikr"); press("dhikr.open"); press("dhikr.lock"); sleep(2); shot("dhikr-lock")
        expect("lockDesigns", "1"); XCTAssertTrue(el("dhikr.lock.edit").waitForExistence(timeout: 5) || app.staticTexts["Your design is ready"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1)
        press("dhikr.lock"); sleep(1); expect("lockDesigns", "1")
    }
    /// The count opened from the dhikr's page is the tasbeeh itself.
    func test4CountedOnTheTasbeeh() {
        start(["-NajwaAfternoon"]); open("najwa://dhikr/1bkylprhhudnz"); XCTAssertTrue(el("dhikr.text").waitForExistence(timeout: 6))
        let words = el("dhikr.text").label
        press("dhikr.count"); sleep(2); shot("dhikr-tasbeeh")
        expect("dhikrOpen", ""); expect("tasbeehWords", words); expect("tab", "home")
        // The longest it takes, whole in the ring.
        open("najwa://dhikr/y4wck2mlfq4t"); press("dhikr.count"); sleep(2); shot("dhikr-tasbeeh-long"); expect("tab", "home")
        // One of this hour's adhkar is counted in its own page, at its own place there.
        open("najwa://dhikr/j8ip81xpkzxa"); shot("dhikr-of-the-hour"); press("dhikr.count"); sleep(2); shot("dhikr-in-its-page"); expect("tab", "adhkar"); expect("dhikrOpen", "")
    }
    /// The widget is touched while the mushaf, or another dhikr, is open.
    func test6OverWhatIsOpen() {
        start(["-NajwaAfternoon", "-NajwaSample"]); open("najwa://reading"); sleep(2); shot("mushaf-open")
        open("najwa://dhikr/1bkylprhhudnz"); XCTAssertTrue(el("dhikr.text").waitForExistence(timeout: 8)); shot("dhikr-after-mushaf")
        let first = el("dhikr.text").label
        open("najwa://dhikr"); sleep(1); XCTAssertTrue(el("dhikr.next").waitForExistence(timeout: 6), "the plan, with no page over it"); expect("dhikrOpen", "")
        press("dhikr.open"); XCTAssertTrue(el("dhikr.text").waitForExistence(timeout: 6))
        open("najwa://dhikr/1bkylprhhudnz"); XCTAssertEqual(el("dhikr.text").label, first)
        // Over another sheet, which steps aside.
        el("dhikr.close").tap(); sleep(1); tab("Home"); el("home.customize").tap(); sleep(1); shot("sheet-open")
        open("najwa://dhikr/1bkylprhhudnz"); XCTAssertTrue(el("dhikr.text").waitForExistence(timeout: 8)); shot("dhikr-after-sheet")
    }
    /// The same pages in Arabic with large text, in Turkish and in Urdu, light and dark: pictures to be looked at.
    func test5Pictures() {
        defer { XCUIDevice.shared.appearance = .light }
        let large = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        for (name, args, dark) in [("ar-large", ["-AppleLanguages", "(ar)", "-AppleLocale", "ar_SA"] + large, true), ("tr", ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"], false), ("ur", ["-AppleLanguages", "(ur)", "-AppleLocale", "ur_PK"], true)] {
            XCUIDevice.shared.appearance = dark ? .dark : .light
            start(["-NajwaAfternoon", "-NajwaSample"] + args); open("najwa://dhikr/1bkylprhhudnz"); shot(name + "-1-page"); app.swipeUp(); sleep(1); shot(name + "-2-ways")
            press("dhikr.lock"); sleep(2); shot(name + "-3-lock"); app.swipeUp(); sleep(1); shot(name + "-4-steps")
            el("dhikr.close").firstMatch.exists ? el("dhikr.close").tap() : app.navigationBars.buttons.element(boundBy: 0).tap(); sleep(1)
            if el("dhikr.close").exists { el("dhikr.close").tap(); sleep(1) }
            open("najwa://dhikr"); shot(name + "-5-plan")
            open("najwa://adhkar"); sleep(1); shot(name + "-7-card"); press("dhikr.more"); sleep(1); shot(name + "-8-menu")
        }
    }
}
