import XCTest
@testable import NajwaCore

/// Files written by the code of the versions people have: 1.12.0 from the App Store (`…112`) and the last build before
/// this one (`…main`). Opened here, every value in them must still be there.
final class UpgradeTests: XCTestCase {
    private func old(_ name: String) throws -> Data { try Data(contentsOf: XCTUnwrap(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "old"))) }
    /// Every value of the old file that the new one lost or changed, by its path. Sets have no order.
    private func lost(_ old: Any?, _ new: Any?, _ path: String = "", sets: Set<String> = []) -> [String] {
        if let a = old as? [String: Any] {
            guard let b = new as? [String: Any] else { return [path] }
            return a.keys.sorted().flatMap { lost(a[$0], b[$0], path + "." + $0) }
        }
        if let a = old as? [Any] {
            guard let b = new as? [Any], a.count == b.count else { return [path] }
            if a.allSatisfy({ $0 is String }), let x = a as? [String], let y = b as? [String] { return Set(x) == Set(y) ? [] : [path] }
            // Kept as pairs, or a set of numbers: compared without their order.
            if a.allSatisfy({ !($0 is [String: Any]) }) { return Set(a.map { "\($0)" }) == Set(b.map { "\($0)" }) ? [] : [path] }
            return zip(a, b).enumerated().flatMap { lost($1.0, $1.1, path + "[\($0)]") }
        }
        return (old as? NSObject) == (new as? NSObject) ? [] : [path]
    }
    private func json<T: Encodable>(_ v: T) throws -> Any { try JSONSerialization.jsonObject(with: JSONEncoder().encode(v)) }

    func testSettingsOfTheStoreVersion() throws {
        let d = try old("prefs112"), p = try XCTUnwrap(Preferences.decode(d)).sanitized()
        XCTAssertEqual(lost(try JSONSerialization.jsonObject(with: d), try json(p)), [])
        XCTAssertNil(p.city.countryCode); XCTAssertEqual(p.iqamaMinutes[.fajr], 27); XCTAssertEqual(p.iqamaClock, [.dhuhr: 780]); XCTAssertEqual(p.offsets, [.fajr: 2, .sunrise: -1, .isha: 3])
        XCTAssertEqual(p.prayerMinutes[.isha], 33); XCTAssertEqual(p.homeOrder.filter { HomeBlock.allCases.contains($0) }.count, p.homeOrder.count); XCTAssertEqual(p.silenceShortcutName, "هدوئي")
        // What is new begins with its own default.
        XCTAssertEqual(p.dhikr, DhikrPlan().sanitized()); XCTAssertEqual(p.lockDesigns, []); XCTAssertEqual(p.quizReminder, Preferences().quizReminder)
        // Written again by this version, they stay as they are.
        XCTAssertEqual(p, try XCTUnwrap(Preferences.decode(JSONEncoder().encode(p))).sanitized())
    }
    func testRecordsOfTheStoreVersion() throws {
        let d = try old("worship112"), r = try XCTUnwrap(Tolerant.read(d, WorshipState()))
        XCTAssertTrue(r.whole, "nothing of it left out")
        XCTAssertEqual(lost(try JSONSerialization.jsonObject(with: d), try json(r.value)), [])
        XCTAssertEqual(r.value.quran.highlights, [7: 2, 300: 0]); XCTAssertEqual(r.value.tasbeeh.total, 80 * 34); XCTAssertEqual(r.value.families.first?.read, [301])
        // And through the file itself: the first thing recorded by this version keeps all of it.
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        WorshipFile.overrideURL = folder.appendingPathComponent("worship.json"); defer { WorshipFile.overrideURL = nil; try? FileManager.default.removeItem(at: folder) }
        try d.write(to: WorshipFile.url)
        let day = CivilDate(year: 2026, month: 12, day: 25)
        WorshipFile.mutate { $0.setPrayer(day, .fajr, .jamaah) }
        var want = r.value; want.setPrayer(day, .fajr, .jamaah)
        XCTAssertEqual(WorshipFile.load(), want)
    }
    func testZakatOfTheStoreVersion() throws {
        let d = try old("zakat112"), z = try JSONDecoder().decode(ZakatInput.self, from: d).sanitized()
        XCTAssertEqual(lost(try JSONSerialization.jsonObject(with: d), try json(z)), [])
    }
    func testSettingsOfTheLastBuild() throws {
        let d = try old("prefsmain"), p = try XCTUnwrap(Preferences.decode(d)).sanitized()
        XCTAssertEqual(lost(try JSONSerialization.jsonObject(with: d), try json(p)), [])
        XCTAssertEqual(p.lockDesigns.count, 24); XCTAssertEqual(p.dhikr.seed, .max - 5)
    }
    func testChallengeOfTheLastBuild() throws {
        let d = try old("quizmain"), s = try XCTUnwrap(Tolerant.decode(d, QuizState())).sanitized()
        // All six subjects of before are all of them now: that one grows.
        XCTAssertEqual(lost(try JSONSerialization.jsonObject(with: d), try json(s)), [".topics"]); XCTAssertEqual(s.topics, Set(QuizTopic.allCases))
        XCTAssertEqual(s.results.map(\.id), ["old-0", "old-1", "old-2", "old-3"]); XCTAssertEqual(s.streak(CivilDate(year: 2026, month: 12, day: 22)), 3)
        // Two chosen subjects stay the two chosen.
        let two = try XCTUnwrap(Tolerant.decode(old("quizmain-two"), QuizState())).sanitized()
        XCTAssertEqual(two.topics, [.fiqh, .adab]); XCTAssertEqual(two.name, "عبد الله"); XCTAssertEqual(two.seconds, 30)
        // A new test after it, with everything remembered.
        var more = s, rng = SeededRandom(3)
        let q = QuizBank(s.missed + s.results.flatMap { $0.answers.map(\.question) }).pick(more, level: .easy, mushaf: nil, using: &rng)
        more.record(QuizResult(date: Date(), level: .easy, name: more.name, answers: q.map { QuizAnswer(question: $0, chosen: $0.answer) }, seconds: 9))
        XCTAssertEqual(more.results.count, 5)
    }
}
