import XCTest
@testable import NajwaCore

/// The Lock Screen designs, the changing adhkar and the challenge.
final class ChallengeTests: XCTestCase {
    private static let mushaf: Mushaf = {
        var u = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { u.deleteLastPathComponent() }
        return Mushaf(folder: u.appendingPathComponent("app/src/main/assets/quran"))!
    }()
    private let zone = TimeZone(identifier: "Asia/Riyadh")!
    private func day(_ n: Int) -> CivilDate { CivilDate(iso: "2026-12-24")!.adding(days: n) }

    // MARK: Changing adhkar

    func testEachDayHasTheNumberChosenWithNoRepeat() {
        var p = DhikrPlan(); p.moment = false
        for n in [1, 3, 10, 40] {
            p.perDay = n
            for d in 0..<40 {
                let list = DhikrDeck.today(p, day: day(d))
                XCTAssertEqual(list.count, min(n, DhikrDeck.pool(p).count)); XCTAssertEqual(Set(list.map(\.id)).count, list.count)
            }
        }
    }
    func testTheSameAdhkarComeRoundWhenAsked() {
        var p = DhikrPlan(); p.perDay = 5; p.start = day(0).epochDay
        for (cycle, length) in [(DhikrCycle.day, 1), (.week, 7), (.month, 30), (.custom, 4)] {
            p.cycle = cycle; p.customDays = 4
            XCTAssertEqual(DhikrDeck.today(p, day: day(0)), DhikrDeck.today(p, day: day(length)))
            XCTAssertEqual(DhikrDeck.today(p, day: day(2)), DhikrDeck.today(p, day: day(2 + 3 * length)))
            if length > 1 { XCTAssertNotEqual(DhikrDeck.today(p, day: day(0)), DhikrDeck.today(p, day: day(1))) }
        }
    }
    func testTheWholeListIsSeenBeforeAnythingReturns() {
        var p = DhikrPlan(); p.perDay = 6; p.start = day(0).epochDay
        let all = DhikrDeck.pool(p).count, days = all / 6
        let seen = (0..<days).flatMap { DhikrDeck.today(p, day: day($0)) }
        XCTAssertEqual(Set(seen.map(\.id)).count, days * 6)
    }
    func testAnotherDhikrEveryMinuteAndAtEveryTap() {
        var p = DhikrPlan(); p.minutes = 1; p.moment = false
        let t = Date(timeIntervalSince1970: 1_798_000_000)
        for m in 0..<600 { XCTAssertNotEqual(DhikrDeck.at(t.addingTimeInterval(Double(m) * 60), plan: p, zone: zone), DhikrDeck.at(t.addingTimeInterval(Double(m + 1) * 60), plan: p, zone: zone), "minute \(m)") }
        for s in 0..<50 { XCTAssertNotEqual(DhikrDeck.at(t, plan: p, zone: zone, skip: s), DhikrDeck.at(t, plan: p, zone: zone, skip: s + 1)) }
        // Only the day's own are shown.
        let own = Set(DhikrDeck.today(p, day: CivilDate(t, in: zone)).map(\.id))
        for m in 0..<200 { XCTAssertTrue(own.contains(DhikrDeck.at(t.addingTimeInterval(Double(m)), plan: p, zone: zone).id)) }
    }
    func testTheMomentsAdhkarComeBetweenTheDays() {
        var p = DhikrPlan(); p.minutes = 1
        let t = Date(timeIntervalSince1970: 1_798_000_020), morning = Set(Adhkar.morning.map(\.id))
        let shown = (0..<20).map { DhikrDeck.at(t.addingTimeInterval(Double($0) * 60), plan: p, zone: zone, moment: .morning) }
        XCTAssertGreaterThanOrEqual(shown.filter { morning.contains($0.id) }.count, 10)
        XCTAssertTrue(shown.contains { !morning.contains($0.id) })
        p.moment = false
        XCTAssertFalse(DhikrDeck.at(t, plan: p, zone: zone, moment: .morning).text.contains("أَصْبَحْنَا"))
    }
    func testOwnWordsAndHiddenOnes() {
        var p = DhikrPlan(); p.sources = [.own]; p.own = ["  دعائي  ", "دعائي", "", "دعاء آخر"]
        p = p.sanitized()
        XCTAssertEqual(p.own, ["دعائي", "دعاء آخر"])
        XCTAssertEqual(Set(DhikrDeck.today(p, day: day(0)).map(\.text)), ["دعائي", "دعاء آخر"])
        p.hidden = ["دعائي", "دعاء آخر"]
        XCTAssertFalse(DhikrDeck.today(p, day: day(0)).isEmpty, "never an empty widget")
        p.perDay = 9_999; p.minutes = -4; p.scale = .nan; p.customDays = 0
        let s = p.sanitized(); XCTAssertEqual(s.perDay, 60); XCTAssertEqual(s.minutes, 1); XCTAssertEqual(s.scale, 1); XCTAssertEqual(s.customDays, 2)
    }
    /// Every verse among the duas is letter for letter in the mushaf.
    func testQuranDuasAreInTheMushaf() {
        func bare(_ s: String) -> String {
            Mushaf.searchKey(s.replacingOccurrences(of: "ءَا", with: "آ")).replacingOccurrences(of: "ا", with: "").replacingOccurrences(of: "ء", with: "").replacingOccurrences(of: "  ", with: " ")
        }
        let m = Self.mushaf
        for d in Adhkar.quranDuas {
            let parts = d.source.split(separator: " "), digits = NajwaFormat.normalizedNumber(String(parts.last!)).split(separator: "–").compactMap { Int($0) }
            let name = parts.dropLast().joined(separator: " ")
            guard let s = m.surahs.first(where: { $0.name == name }), let from = digits.first else { XCTFail("no surah for \(d.source)"); continue }
            // Only the spelling differs: ٱلصَّلَوٰةَ is الصلاة, and مَوۡلَىٰنَا is مولانا.
            func today(_ s: String) -> String { s.replacingOccurrences(of: "[\u{0648}]\u{0670}|\u{0649}\u{0670}(?=[\u{0621}-\u{064A}])", with: "", options: .regularExpression) }
            let text = (from...(digits.last ?? from)).map { bare(today(m.verses[s.start + $0 - 1].text)).trimmingCharacters(in: .whitespaces) }.joined(separator: " ")
            XCTAssertTrue(text.contains(bare(d.text).trimmingCharacters(in: .whitespaces)), d.source)
        }
    }

    // MARK: Lock Screen designs

    func testDesignsAreMendedAndSaved() throws {
        var d = LockDesign(); d.slots = [.prayer]; d.roundSlots = []; d.scale = .infinity; d.name = String(repeating: "ن", count: 300)
        var p = Preferences(); p.lockDesigns = [d, d]
        p = p.sanitized()
        XCTAssertEqual(p.lockDesigns.count, 1); XCTAssertEqual(p.lockDesigns[0].slots.count, 4); XCTAssertEqual(p.lockDesigns[0].scale, 1); XCTAssertEqual(p.lockDesigns[0].name.count, 40)
        XCTAssertEqual(Preferences.decode(try JSONEncoder().encode(p)), p)
        XCTAssertEqual(Set(LockDesign.ready.map(\.id)).count, LockDesign.ready.count)
        for r in LockDesign.ready { XCTAssertEqual(r.sanitized(), r) }
        // Settings from before this version read with the new parts at their defaults.
        var old = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(Preferences())) as? [String: Any]); old["dhikr"] = nil; old["lockDesigns"] = nil; old["digits"] = "LATIN"
        let read = try XCTUnwrap(Preferences.decode(JSONSerialization.data(withJSONObject: old)))
        XCTAssertEqual(read.dhikr, DhikrPlan())
    }

    // MARK: The challenge

    private func bank(_ n: Int = 40) -> QuizBank {
        QuizBank(QuizLevel.allCases.flatMap { l in QuizTopic.allCases.flatMap { t in (0..<n).map { QuizQuestion(id: "\(t.rawValue)-\(l.rawValue)-\($0)", topic: t, level: l, text: "س\($0)", options: ["أ", "ب", "ج", "د"], answer: $0 % 4, source: "م") } } })
    }
    func testATestHasItsNumberItsLevelAndNoRepeat() {
        var rng = SeededRandom(5), s = QuizState(); let b = bank()
        for level in QuizLevel.allCases { for count in [10, 20] {
            s.count = count
            let q = b.pick(s, level: level, mushaf: Self.mushaf, using: &rng)
            XCTAssertEqual(q.count, count); XCTAssertEqual(Set(q.map(\.id)).count, count); XCTAssertTrue(q.allSatisfy { $0.level == level && $0.isValid })
            XCTAssertEqual(q.filter { $0.id.hasPrefix("m-") }.count, min(count * 3 / 10, count - QuizTopic.allCases.count))
            XCTAssertEqual(Set(q.map(\.topic)), Set(QuizTopic.allCases), "every subject is asked about")
        } }
        s.topics = [.seerah]; s.count = 10
        XCTAssertTrue(b.pick(s, level: .easy, mushaf: Self.mushaf, using: &rng).allSatisfy { $0.topic == .seerah })
    }
    func testQuestionsDoNotComeBackBeforeTheRest() {
        var rng = SeededRandom(9), s = QuizState(), seen = Set<String>(); let b = bank(20); s.topics = [.fiqh]
        for _ in 0..<2 { let q = b.pick(s, level: .medium, mushaf: nil, using: &rng); for x in q { XCTAssertTrue(seen.insert(x.id).inserted); s.note(QuizAnswer(question: x, chosen: x.answer)) } }
        XCTAssertEqual(seen.count, 20)
        XCTAssertEqual(b.pick(s, level: .medium, mushaf: nil, using: &rng).count, 10, "then the oldest come round")
    }
    func testAnswersMoveAboutAndStayRight() {
        var rng = SeededRandom(1); let q = QuizQuestion(id: "x", topic: .adab, level: .easy, text: "؟", options: ["١", "٢", "٣", "٤"], answer: 2, source: "م"); var places = Set<Int>()
        for _ in 0..<60 { let m = q.mixed(using: &rng); XCTAssertEqual(m.options[m.answer], "٣"); places.insert(m.answer) }
        XCTAssertEqual(places, [0, 1, 2, 3])
    }
    func testQuestionsMadeFromTheMushafAreTrue() {
        let m = Self.mushaf; var rng = SeededRandom(3), kinds = Set<Character>(), ids = Set<String>()
        for level in QuizLevel.allCases {
            for q in QuizMaker.make(120, level: level, mushaf: m, avoiding: [:], using: &rng) {
                XCTAssertTrue(q.isValid, q.id); ids.insert(q.id)
                let k = q.id.dropFirst(2).first!, right = q.options[q.answer]; kinds.insert(k)
                let place = q.verse!.split(separator: ":").compactMap { Int($0) }, s = m.surahs[place[0] - 1]
                switch k {
                case "s": XCTAssertEqual(right, s.name); XCTAssertEqual(q.quote, m.verses[s.start + place[1] - 1].text); XCTAssertEqual(Set(m.verses.filter { $0.text == q.quote }.map(\.sura)), [place[0]])
                case "n": XCTAssertEqual(right, s.name)
                case "v":
                    XCTAssertEqual(right, m.verses[s.start + place[1] - 1].text); XCTAssertEqual(q.quote, m.verses[s.start + place[1] - 2].text)
                    XCTAssertTrue(q.options.allSatisfy { o in m.verses.contains { $0.text == o } }, "every option is a verse as it is")
                case "c": XCTAssertEqual(right, Mushaf.arabicDigits(s.verses))
                case "p": XCTAssertEqual(right, Mushaf.arabicDigits(s.number))
                case "j": XCTAssertEqual(right, Mushaf.arabicDigits((1...30).last { m.verseIndex(ofJuz: $0) <= s.start }!))
                default: XCTFail(q.id)
                }
            }
        }
        XCTAssertEqual(kinds, ["s", "n", "v", "c", "p", "j"]); XCTAssertGreaterThan(ids.count, 300)
    }
    func testGradesAndRecords() {
        XCTAssertEqual([100, 90, 89, 80, 70, 60, 59, 0].map(QuizGrade.of), [.excellent, .excellent, .veryGood, .veryGood, .good, .pass, .tryAgain, .tryAgain])
        let q = (0..<10).map { QuizQuestion(id: "\($0)", topic: .hadith, level: .easy, text: "؟", options: ["١", "٢", "٣", "٤"], answer: 0, source: "م") }
        let r = QuizResult(date: Date(), level: .easy, name: "اسم", answers: q.enumerated().map { QuizAnswer(question: $0.element, chosen: $0.offset < 7 ? 0 : $0.offset == 7 ? nil : 1) }, seconds: 60)
        XCTAssertEqual(r.percent, 70); XCTAssertTrue(r.passed); XCTAssertEqual(r.grade, .good); XCTAssertEqual(r.serial, r.serial); XCTAssertEqual(r.serial.count, 11)
        var s = QuizState(); s.record(r)
        XCTAssertEqual(s.missed.count, 3); XCTAssertEqual(s.tally["hadith"], [7, 10]); XCTAssertEqual(s.best(.easy), 70); XCTAssertNil(s.best(.expert))
        s.note(QuizAnswer(question: q[9], chosen: 0)); XCTAssertEqual(s.missed.count, 2, "answered right, it leaves the mistakes")
        s.daily = [day(0).description: true, day(-1).description: false, day(-3).description: true]
        XCTAssertEqual(s.streak(day(0)), 2); XCTAssertEqual(s.streak(day(1)), 2); XCTAssertEqual(s.streak(day(2)), 0)
    }
    func testTheDailyQuestionIsOneForEveryoneAndChanges() {
        let b = bank(3), a = b.daily(day(0)), n = b.questions.filter { $0.level <= .advanced }.count
        XCTAssertEqual(a, b.daily(day(0)))
        let start = -(day(0).epochDay % n), lap = (0..<n).compactMap { b.daily(day(start + $0))?.id }
        XCTAssertEqual(Set(lap).count, n, "none returns within a round of the list")
    }
    func testBengaliHijriDatesSayHijri() {
        let text = NajwaFormat.hijri(Date(timeIntervalSince1970: 1_798_000_000), zone: TimeZone(identifier: "UTC")!, locale: Locale(identifier: "bn_BD"))
        XCTAssertTrue(text.contains("হিজরি") && !text.contains("যুগ"), text)
    }
}
