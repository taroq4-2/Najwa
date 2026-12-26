import XCTest
import NajwaCore
@testable import Najwa

/// Najwa opened over an older one: 1.12.0 from the App Store, or the last build. The files are those of `NajwaCoreTests/Resources/old`,
/// written by the code of those versions.
@MainActor final class UpgradeAppTests: XCTestCase {
    private static let old = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("NajwaCore/Tests/NajwaCoreTests/Resources/old")
    private func old(_ name: String) throws -> Data { try Data(contentsOf: Self.old.appendingPathComponent(name + ".json")) }

    /// People's Shortcuts and widgets call these by name: none of 1.12.0's may be missing, nor one of its choices.
    func testEverythingShortcutsAndWidgetsCallIsStillThere() throws {
        struct Actions: Decodable {
            struct Action: Decodable { struct P: Decodable { let name: String }; let parameters: [P] }
            struct Choice: Decodable { struct Case: Decodable { let identifier: String }; let identifier: String, cases: [Case] }
            struct Spoken: Decodable { let actionIdentifier: String }
            let actions: [String: Action], enums: [Choice], autoShortcuts: [Spoken]?
        }
        func read(_ b: URL) throws -> Actions { try JSONDecoder().decode(Actions.self, from: Data(contentsOf: b.appendingPathComponent("Metadata.appintents/extract.actionsdata"))) }
        let widget = try XCTUnwrap(Bundle.main.builtInPlugInsURL).appendingPathComponent("NajwaWidget.appex")
        let app = try read(Bundle.main.bundleURL), shown = try read(widget)
        let intents: [String: Set<String>] = ["NajwaFocusFilter": ["quietReminders", "sleepAdhkar"], "MarkPrayerIntent": ["prayer", "jamaah"], "PrayedFromTimerIntent": ["prayer", "at", "jamaah"], "AdhkarTapIntent": ["category"],
            "TasbeehIntent": [], "NextPrayerIntent": [], "SilenceMinutesIntent": [], "SilenceNowIntent": [], "OpenAdhkarIntent": ["category"], "OpenPageIntent": ["page"], "PrepareTimersIntent": [], "NajwaWidgetIntent": ["row", "side"], "RefreshWidgetsIntent": []]
        for (id, names) in intents {
            let a = try XCTUnwrap(app.actions[id], id); XCTAssertTrue(names.isSubset(of: a.parameters.map(\.name)), id)
            if id != "NajwaFocusFilter" { XCTAssertNotNil(shown.actions[id], id) }
        }
        let choices: [String: Set<String>] = ["PrayerChoice": ["FAJR", "DHUHR", "ASR", "MAGHRIB", "ISHA"], "SpotRow": ["top", "middle", "bottom"], "SpotSide": ["right", "left"], "AdhkarChoice": ["morning", "evening", "after", "sleep", "waking", "mosque"], "NajwaPage": ["home", "mushaf", "reading", "adhkar", "tasbeeh", "log", "qibla", "timetable", "hasanat", "silence", "settings"]]
        for (id, cases) in choices { XCTAssertTrue(cases.isSubset(of: try XCTUnwrap(app.enums.first { $0.identifier == id }, id).cases.map(\.identifier)), id) }
        let spoken = Set((app.autoShortcuts ?? []).map(\.actionIdentifier))
        XCTAssertTrue(spoken.isSuperset(of: ["NextPrayerIntent", "TasbeehIntent", "MarkPrayerIntent", "OpenPageIntent", "OpenAdhkarIntent", "PrepareTimersIntent", "SilenceNowIntent"])); XCTAssertLessThanOrEqual(spoken.count, 10, "iOS takes ten")
        // The widgets by their kinds, as the extension itself holds them.
        let code = try FileManager.default.contentsOfDirectory(at: widget, includingPropertiesForKeys: nil).filter { $0.lastPathComponent.hasPrefix("NajwaWidget") }.map { try Data(contentsOf: $0) }
        for k in ["Adhkar", "Clear", "Day", "Hasanat", "List", "Log", "Now", "Prayer", "Quran", "Tasbeeh", "Verse"].map({ "Najwa\($0)Widget" }) + ["Adhkar", "Mushaf", "Prayed", "Qibla", "Silence", "Tasbeeh"].map({ "Najwa\($0)Control" }) {
            XCTAssertTrue(code.contains { $0.range(of: Data(k.utf8)) != nil }, k)
        }
    }
    /// The keys of 1.12.0's own stores, read by this version's.
    func testTheStoresOfTheStoreVersionOpen() throws {
        let d = SettingsStore.defaults, keys = ["najwa.preferences.v1", "najwa.zakat", "najwa.tahfiz"], kept = keys.map { d.object(forKey: $0) }
        defer { for (k, v) in zip(keys, kept) { d.set(v, forKey: k) } }
        let file = try XCTUnwrap(JSONSerialization.jsonObject(with: old("backup112")) as? [String: Any])
        d.set(try old("prefs112"), forKey: keys[0]); d.set(try old("zakat112"), forKey: keys[1]); d.set(try JSONSerialization.data(withJSONObject: XCTUnwrap(file["tahfiz"])), forKey: keys[2])
        let p = SettingsStore.load(); XCTAssertEqual(p.silenceShortcutName, "هدوئي"); XCTAssertEqual(p.iqamaMinutes[.fajr], 27); XCTAssertEqual(p.city.name, "بيتي")
        let z = ZakatStore.load(); XCTAssertEqual(z.cash, 12_500.5); XCTAssertEqual(z.basis, .gold); XCTAssertEqual(z.currency, "ر.س"); XCTAssertEqual(z.debts, 700)
        let t = try XCTUnwrap(TahfizFile.stored()), s = try XCTUnwrap(t.students.first); XCTAssertEqual(t.hash, "cd"); XCTAssertEqual(s.name, "سارة"); XCTAssertEqual(s.pages[1]?.lastScore, 97); XCTAssertEqual(s.slips, [9: 2]); XCTAssertEqual(s.sessions.count, 1)
    }
    func testBackupsOfTheStoreVersionOpen() throws {
        let prefs = try XCTUnwrap(Preferences.decode(old("prefs112"))), worship = try XCTUnwrap(Tolerant.decode(old("worship112"), WorshipState()))
        XCTAssertThrowsError(try Backup.open(old("backup112-locked"), password: nil, current: Preferences(), worship: WorshipState())) { XCTAssertEqual($0 as? Backup.Failure, .needsPassword) }
        XCTAssertThrowsError(try Backup.open(old("backup112-locked"), password: "najwa-113", current: Preferences(), worship: WorshipState())) { XCTAssertEqual($0 as? Backup.Failure, .wrongPassword) }
        for a in [try Backup.open(old("backup112"), password: nil, current: Preferences(), worship: WorshipState()), try Backup.open(old("backup112-locked"), password: "najwa-112", current: Preferences(), worship: WorshipState())] {
            var want = AdhanFiles.heal(prefs.sanitized()); want.silenceShortcutName = Preferences().silenceShortcutName
            XCTAssertEqual(a.prefs, want); XCTAssertEqual(a.worship.log, worship.log); XCTAssertEqual(a.worship.records, worship.records); XCTAssertEqual(a.worship.quran, worship.quran)
            XCTAssertEqual(a.worship.adhkarDone, worship.adhkarDone); XCTAssertEqual(a.worship.tasbeeh.days, worship.tasbeeh.days); XCTAssertEqual(a.worship.fasts, worship.fasts); XCTAssertEqual(a.worship.families, worship.families); XCTAssertEqual(a.worship.manasik, worship.manasik)
            XCTAssertEqual(a.tahfiz?.students.first?.name, "سارة"); XCTAssertNil(a.quiz); XCTAssertNil(a.learn); XCTAssertNil(a.zakat)
        }
    }
    /// 1.12.0 knew neither the studio nor the changing adhkar: its copy takes nothing of them away.
    func testAnOlderCopyKeepsWhatItNeverKnew() throws {
        var now = Preferences(); var d = LockDesign(); d.id = "mine"; d.name = "تصميمي"; now.lockDesigns = [d.sanitized()]; now.dhikr.own = ["اللهم بارك"]; now.dhikr.perDay = 7
        let a = try Backup.open(old("backup112"), password: nil, current: now, worship: WorshipState())
        XCTAssertEqual(a.prefs.lockDesigns, now.lockDesigns); XCTAssertEqual(a.prefs.dhikr, now.dhikr); XCTAssertEqual(a.prefs.iqamaMinutes[.fajr], 27)
        // One that knows them, and holds none, takes their place as before.
        let b = try Backup.open(Backup.make(Preferences(), WorshipState(), password: nil), password: nil, current: now, worship: WorshipState())
        XCTAssertEqual(b.prefs.lockDesigns, []); XCTAssertEqual(b.prefs.dhikr, Preferences().dhikr)
    }
    /// The challenge of the last build with a test on the way: it goes on from its fourth question to its result.
    func testARunningTestOfTheLastBuildGoesOn() throws {
        let d = SettingsStore.defaults, key = "najwa.quiz.runs.v1", kept = d.object(forKey: key); defer { d.set(kept, forKey: key) }
        d.set(try old("runsmain"), forKey: key)
        let runs = QuizRun.load(), t = try XCTUnwrap(runs[.test]); XCTAssertEqual(Set(runs.keys), [.test, .review])
        XCTAssertEqual(t.at, 3); XCTAssertEqual(t.answers.count, 3); XCTAssertEqual(t.left, 12.25); XCTAssertEqual(t.spent, 41.5); XCTAssertNil(t.answer); XCTAssertEqual(t.questions.count, 10); XCTAssertEqual(t.level, .expert)
        // A run no version could have written is left out, never the other.
        var list = try XCTUnwrap(JSONSerialization.jsonObject(with: old("runsmain")) as? [[String: Any]]); list[0]["at"] = 99
        d.set(try JSONSerialization.data(withJSONObject: list + [["kind": "duel"]]), forKey: key); XCTAssertEqual(Array(QuizRun.load().keys), [list[0]["kind"] as? String == "test" ? .review : .test])
        d.set(Data("[{".utf8), forKey: key); XCTAssertTrue(QuizRun.load().isEmpty)
    }
    /// A test begun again in the middle of another does not ask what was answered a minute ago.
    func testANewTestDoesNotRepeatTheOneLeft() async throws {
        let quiz = QuizModel.shared, before = QuizStore.load(); defer { quiz.restore(before) }
        var s = QuizState(); s.topics = [.fiqh]; s.count = 10; quiz.restore(s); await quiz.load()
        // Ten that are left in this subject and level, and all the rest already asked.
        let all = try XCTUnwrap(quiz.bank).questions.filter { $0.topic == .fiqh && $0.level == .easy }; XCTAssertGreaterThan(all.count, 30)
        quiz.state.seen = all.dropFirst(20).map(\.id)
        let one = await quiz.begin(.easy, mushaf: nil); XCTAssertTrue(one)
        let first = try XCTUnwrap(quiz.runs[.test]).questions.map(\.id)
        for _ in 0..<9 { quiz.answer(.test, quiz.runs[.test]?.question.answer); quiz.next(.test) }
        let two = await quiz.begin(.easy, mushaf: nil); XCTAssertTrue(two)
        let second = Set(try XCTUnwrap(quiz.runs[.test]).questions.map(\.id))
        XCTAssertEqual(first.prefix(9).filter(second.contains), [])
    }
}
