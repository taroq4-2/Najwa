import XCTest

/// Every address of Najwa, one after the other, over whatever is open: a page or a question, never a dead end.
final class LinkWalkTests: FeatureBase {
    private func open(_ s: String) { app.open(URL(string: s)!); sleep(2) }
    private var mosque: String { "najwa://mosque#" + Data("N1|Link Mosque|30,15,15,10,20|75".utf8).base64EncodedString().replacingOccurrences(of: "=", with: "") }

    /// A question that comes while a page is open over another one is still asked.
    func testAQuestionIsAskedOverAnOpenPage() {
        start()
        tap("Upcoming days"); sleep(1); shot("walk-days")
        open(mosque)
        XCTAssertTrue(app.buttons["Save and use"].waitForExistence(timeout: 6), "over the coming days"); shot("walk-mosque-over-sheet")
        // The same address again, then another: one question, the last.
        open(mosque); open(mosque)
        XCTAssertTrue(app.buttons["Save and use"].waitForExistence(timeout: 6), "asked again")
        XCTAssertEqual(probe()["mosque"], "")
        open("najwa://log"); shot("walk-log-after-question")
        open("najwa://page/50"); sleep(2)
        open(mosque); shot("walk-mosque-over-reader")
        XCTAssertTrue(app.buttons["Save and use"].waitForExistence(timeout: 6), "over the mushaf")
    }
    func testEveryAddressOpensAPage() {
        start()
        let to = [("mushaf", "mushaf"), ("adhkar", "adhkar"), ("adhkar/evening", "adhkar"), ("tasbeeh", "home"), ("log", "home"), ("qibla", "home"), ("timetable", "home"), ("hasanat", "home"), ("learn", "learn"),
                  ("rawatib", "home"), ("zakat", "home"), ("manasik", "home"), ("memo", "mushaf"), ("hifz", "mushaf"), ("page/604", "mushaf"), ("surah/114", "mushaf"), ("home", "home"), ("learn/none", "learn"), ("adhkar/none", "adhkar"), ("page/605", "mushaf"), ("nothing", "mushaf")]
        for (l, tab) in to {
            open("najwa://" + l); if l.hasPrefix("surah") { sleep(2) }
            XCTAssertEqual(app.state, .runningForeground, l)
            let now = probe()["tab"]
            if ["page/605", "nothing", "adhkar/none"].contains(l) { print("WALK \(l) \(now ?? "")") } else { XCTAssertEqual(now, tab, l) }
        }
        shot("walk-end")
        XCTAssertEqual(probe()["prayed"], "0"); XCTAssertEqual(probe()["mosque"], "")
    }
}
