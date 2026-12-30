import XCTest
import NajwaCore
@testable import Najwa

/// A link may come from anywhere: without the person's touch it opens a page or asks, and changes nothing.
@MainActor final class HostileLinksTests: XCTestCase {
    func testNoLinkChangesAnythingByItself() async throws {
        let model = AppModel(), d = SettingsStore.defaults
        await model.loadMushaf()
        let prefs = model.prefs, worship = model.worship, quiz = QuizModel.shared.state, learn = LearnModel.shared.state, ready = PrayerSilence.ready
        let long = String(repeating: "A", count: 200_000)
        let hosts = ["home", "mushaf", "reading", "adhkar", "tasbeeh", "log", "qibla", "timetable", "hasanat", "silence", "quiet", "silenced", "silence-missing", "learn", "quiz", "daily", "studio", "dhikr", "settings",
                     "page", "surah", "rawatib", "hifz", "zakat", "manasik", "mosque", "khatma", "design", "restore", "backup", "erase", "nothing", ""]
        let tails = ["", "/", "/0", "/-1", "/99999999999999999999999", "/%00", "/%F0%9F%8C%99", "/../../erase", "/x/y/z", "?t=1&m=1", "?t=&m=999999", "#", "#!!!!", "#" + long, "/" + long, "?m=1&t=" + long]
        for h in hosts { for t in tails { if let u = URL(string: "najwa://" + h + t) { model.open(u) } } }
        try await Task.sleep(for: .seconds(2))
        XCTAssertEqual(model.prefs, prefs); XCTAssertEqual(model.worship, worship); XCTAssertEqual(PrayerSilence.ready, ready)
        XCTAssertEqual(QuizModel.shared.state, quiz); XCTAssertEqual(LearnModel.shared.state, learn)
        XCTAssertNil(model.pendingMosque); XCTAssertNil(model.pendingFamily); XCTAssertNil(model.pendingDesign)
        XCTAssertNil(d.object(forKey: "najwa.silence.minutes"), "no silence is started")
        model.reader = nil; model.notice = nil; model.pendingSilence = nil; model.tab = .home
    }
    /// Codes that are well written and wrong inside.
    func testCodesWrongInsideAreRefused() {
        func code(_ s: String) -> String { Data(s.utf8).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "") }
        let all = Array(1...30).map(String.init).joined(separator: ",")
        for s in ["N1|x|0,1,1,1,1", "N1|x|1,2,3", "N1||5,5,5,5,5", "N1|x|999999999999999999999,1,1,1,1", "N2|x|5,5,5,5,5"] { XCTAssertNil(Mosque.decode(code(s)), s) }
        for s in ["K1|abc|n|||a=\(all)", "K1|abcdefgh|n|2026-99-99||a=\(all)", "K1|abcdefgh|n||31|a=\(all)", "K1|abcdefgh|n|||a=1,1,2", "K1|abcdefgh|n|||" + String(repeating: "a=1~", count: 40)] { XCTAssertNil(FamilyKhatma.decode(code(s)), s) }
        for s in ["L1", "L1|" + String(repeating: "|", count: 12), "L1|x|a|b|c|d|e|f|g|99999|9||n|w"] { XCTAssertNil(LockDesign.decode(code(s)), s) }
    }
}
