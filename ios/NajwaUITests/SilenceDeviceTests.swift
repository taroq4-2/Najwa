import XCTest

/// The phone's silence at prayer, end to end, on a real iPhone: the shortcut added from the silence page, the one-minute
/// trial, iPhone's questions answered, Do Not Disturb on, and off again by itself. Not run in CI: a simulator has no Focus.
final class SilenceDeviceTests: FeatureBase {
    let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
    let safari = XCUIApplication(bundleIdentifier: "com.apple.mobilesafari")

    /// Taps the first of these labels that appears in any of the apps, within the time given.
    @discardableResult
    private func press(_ labels: [String], in apps: [XCUIApplication], _ seconds: Double = 10) -> String? {
        let end = Date().addingTimeInterval(seconds)
        let p = NSPredicate(format: "label IN %@", labels)
        while Date() < end {
            for a in apps {
                let b = a.buttons.matching(p).firstMatch
                if b.exists && b.isHittable { let l = b.label; b.tap(); return l }
            }
            usleep(500_000)
        }
        return nil
    }
    private func dump(_ name: String, _ a: XCUIApplication) {
        let t = XCTAttachment(string: a.debugDescription)
        t.name = "tree-" + name
        t.lifetime = .keepAlways
        add(t)
    }
    /// Control Center, photographed and read: the Focus tile says which Focus is on.
    private func controlCenter(_ name: String) -> String {
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.005)).press(forDuration: 0.1, thenDragTo: springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.6)))
        sleep(2)
        shot(name)
        let focus = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'Focus' OR label CONTAINS[c] 'Disturb' OR label CONTAINS 'التركيز' OR label CONTAINS 'الإزعاج'")).allElementsBoundByIndex
            .map { $0.label + "=" + (($0.value as? String) ?? "") }.joined(separator: " | ")
        dump(name, springboard)
        XCUIDevice.shared.press(.home); sleep(1)
        return focus
    }

    func testSilenceFromAddingToTheEnd() throws {
        start()
        settings("silence"); sleep(1); shot("dev-silence-page")

        // 1. Add the shortcut: one tap here, one in Shortcuts.
        tap("Add silence in one tap"); sleep(3)
        shot("dev-share-sheet"); dump("share-sheet", app)
        // The copy inside Najwa: the share sheet offers Shortcuts.
        if shortcuts.state != .runningForeground {
            let target = app.descendants(matching: .any).matching(NSPredicate(format: "label IN {'Shortcuts', 'الاختصارات'}")).firstMatch
            if target.waitForExistence(timeout: 8) { target.tap() }
            else {
                // Further along the row of apps.
                app.collectionViews.firstMatch.swipeLeft(); sleep(1)
                if target.waitForExistence(timeout: 4) { target.tap() }
            }
            sleep(4)
        }
        if safari.state == .runningForeground { press(["Get Shortcut", "الحصول على الاختصار", "Open", "فتح"], in: [safari], 10); sleep(4) }
        XCTAssertTrue(shortcuts.wait(for: .runningForeground, timeout: 30), "Shortcuts opens the shared shortcut")
        sleep(3); shot("dev-shortcut-offer"); dump("shortcut-offer", shortcuts)
        let added = press(["Add Shortcut", "إضافة اختصار", "Add Untrusted Shortcut", "إضافة اختصار غير موثوق به", "Replace", "استبدال"], in: [shortcuts], 20)
        XCTAssertNotNil(added, "the shortcut is added")
        sleep(2)
        // A shortcut of the same name already there: it is replaced by this one.
        press(["Replace", "استبدال"], in: [shortcuts], 4)
        sleep(2); shot("dev-shortcut-added")

        // 2. Back to Najwa, and the one-minute trial.
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        sleep(2)
        tap("Test the shortcut (one minute)")
        // iPhone asks, the first time, whether the shortcut may run Najwa's step and change the Focus.
        var asked: [String] = []
        let end = Date().addingTimeInterval(90)
        while Date() < end {
            if let l = press(["Always Allow", "السماح دائمًا", "السماح دومًا", "Allow", "السماح", "سماح", "OK", "حسنًا", "Allow Always"], in: [shortcuts, springboard, app], 3) { asked.append(l); sleep(1); continue }
            if app.state == .runningForeground, app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Test done'")).firstMatch.exists { break }
            if app.state != .runningForeground, shortcuts.state == .runningForeground { shot("dev-shortcuts-running") }
            sleep(1)
        }
        print("iPhone asked: \(asked)")
        shot("dev-after-trial"); dump("after-trial", app.state == .runningForeground ? app : shortcuts)
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 20), "the shortcut comes back to Najwa")
        let done = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Test done'")).firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 10), "Najwa says the trial ran")
        let left = number("silenceLeft")
        XCTAssertTrue(probe()["silenceReady"] == "true", "the silence is ready: \(probe())")
        XCTAssertTrue((1...65).contains(left), "the silence ends within a minute: \(left) s")

        // 3. Do Not Disturb is on now…
        let on = controlCenter("dev-focus-on")
        print("Focus during the trial: " + on)
        // …and off again by itself once the minute is over.
        sleep(UInt32(max(left, 0) + 20))
        let off = controlCenter("dev-focus-off")
        print("Focus after the trial: " + off)
        let note = XCTAttachment(string: "asked=\(asked)\nduring=\(on)\nafter=\(off)")
        note.name = "focus-states"; note.lifetime = .keepAlways; add(note)
    }

    /// The shortcut already added: the one-minute trial alone, reading Shortcuts as little as possible.
    func testTrialRunsAndComesBack() throws {
        start()
        settings("silence"); sleep(1)
        tap("Test the shortcut (one minute)")
        let always = ["Always Allow", "السماح دومًا", "السماح دائمًا"]
        let end = Date().addingTimeInterval(100)
        var asked: [String] = []
        while Date() < end {
            if app.state == .runningForeground, app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Test done'")).firstMatch.exists { break }
            if shortcuts.state == .runningForeground {
                for l in always { let b = shortcuts.buttons[l]; if b.exists { b.tap(); asked.append(l); break } }
            }
            sleep(2)
        }
        shot("trial-back")
        XCTAssertTrue(app.state == .runningForeground, "Shortcuts comes back to Najwa (asked \(asked))")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Test done'")).firstMatch.waitForExistence(timeout: 10), "Najwa says the trial ran")
        let left = number("silenceLeft")
        XCTAssertEqual(probe()["silenceReady"], "true")
        XCTAssertTrue((1...130).contains(left), "the silence ends within the trial: \(left) s")
        let note = XCTAttachment(string: "asked=\(asked) left=\(left)"); note.name = "trial"; note.lifetime = .keepAlways; add(note)
    }

    /// Najwa as it is now, not launched again: what the last trial left.
    func testStateAfterTrial() {
        app = XCUIApplication()
        app.activate(); sleep(2)
        let p = probe()
        let note = XCTAttachment(string: "silenceReady=\(p["silenceReady"] ?? "?") silenceLeft=\(p["silenceLeft"] ?? "?")"); note.name = "state"; note.lifetime = .keepAlways; add(note)
        print("STATE silenceReady=\(p["silenceReady"] ?? "?") silenceLeft=\(p["silenceLeft"] ?? "?")")
        shot("state-now")
    }
}
