import XCTest
import UserNotifications
import NajwaCore
@testable import Najwa

/// What ties the challenge, the Lock Screen studio and the changing adhkar to the rest of Najwa.
@MainActor final class LinksAppTests: XCTestCase {
    private func bank() throws -> QuizBank { try XCTUnwrap(QuizBank.inNajwa()) }
    /// What the phone held before a test is put back after it.
    private func keeping(_ body: () throws -> Void) rethrows {
        let prefs = SettingsStore.load(), worship = WorshipFile.load(), quiz = QuizStore.load(), zakat = ZakatStore.load(), karat = ZakatStore.karat, paid = ZakatStore.paid
        defer { SettingsStore.save(prefs); _ = WorshipFile.replace(worship); QuizModel.shared.restore(quiz); ZakatStore.save(zakat); ZakatStore.karat = karat; ZakatStore.paid = paid }
        try body()
    }

    /// Everything filled, saved in a protected copy, erased, brought back: the same to the letter.
    func testEverythingTravelsAndTheRecordsLeave() throws {
        try keeping {
            let day = CivilDate(year: 2026, month: 12, day: 15), model = AppModel()
            var p = Preferences()
            p.quizReminder = true; p.quizReminderAt = 20 * 60 + 40; p.weeklySummary = true; p.homeHidden = [.quiz]
            var mine = LockDesign.ready[2]; mine.id = "mine-1"; mine.name = "تصميمي"; mine.text = "كلماتي"; mine.scale = 1.2; mine.ground.toggle()
            var second = LockDesign.ready[0]; second.id = "mine-2"; second.name = "الثاني"
            p.lockDesigns = [mine, second]
            p.dhikr.sources = [.sunnah, .own]; p.dhikr.own = ["اللهم اغفر لوالدي", "رب اشرح لي صدري"]; p.dhikr.hidden = [Adhkar.sunnahDuas[0].text]
            p.dhikr.perDay = 7; p.dhikr.cycle = .custom; p.dhikr.customDays = 12; p.dhikr.minutes = 15; p.dhikr.moment = false; p.dhikr.seed = 4_242; p.dhikr.start = 20_000
            p.dhikr.scale = 1.1; p.dhikr.showSource = false; p.dhikr.showMark = false; p.dhikr.accent = .sky
            XCTAssertEqual(p, p.sanitized(), "a sample the app itself could have kept")
            var w = WorshipState()
            w.setPrayer(day, .fajr, .jamaah); w.addPages(9, day); w.quran.verses = [3, 4]; w.setFasted(day, true); w.fastQada = 5; w.tasbeeh.count = 21
            var q = QuizState(), rng = SeededRandom(5)
            q.name = "سارة"; q.level = .advanced; q.count = 20; q.seconds = 30; q.topics = [.quran, .fiqh]
            let asked = try bank().pick(q, level: .advanced, mushaf: nil, using: &rng)
            q.record(QuizResult(date: Date(timeIntervalSince1970: 1_798_000_000), level: .advanced, name: q.name, answers: asked.enumerated().map { QuizAnswer(question: $1, chosen: $0 < 14 ? $1.answer : ($1.answer + 1) % 4) }, seconds: 200))
            q.daily = [day.description: true, day.adding(days: -1).description: false]
            XCTAssertFalse(q.missed.isEmpty || q.seen.isEmpty || q.tally.isEmpty || q.results.isEmpty)
            var z = ZakatInput(); z.cash = 90_000; z.currency = "SAR"

            model.prefs = p; XCTAssertTrue(model.replaceWorship(w)); QuizModel.shared.restore(q)
            ZakatStore.save(z); ZakatStore.karat = 21; ZakatStore.paid = [ZakatStore.Paid(date: 1_790_000_000, amount: 2_250, currency: "SAR")]
            let file = try Backup.make(SettingsStore.load(), WorshipFile.load(), password: "secret-12")

            // «Erase my records»: the worship and the challenge go, the settings and the designs are no record.
            model.eraseWorship()
            XCTAssertEqual(WorshipFile.load(), WorshipState()); XCTAssertEqual(QuizStore.load(), QuizState()); XCTAssertTrue(QuizRun.load().isEmpty)
            // And a phone that never saw any of it.
            model.prefs = Preferences(); ZakatStore.save(ZakatInput()); ZakatStore.karat = 24; ZakatStore.paid = []
            XCTAssertTrue(SettingsStore.load().lockDesigns.isEmpty); XCTAssertEqual(SettingsStore.load().dhikr, DhikrPlan())

            let a = try Backup.open(file, password: "secret-12", current: model.prefs, worship: model.worship)
            XCTAssertTrue(Backup.restore(a, into: model))
            // `persist` writes a moment later; what the file brought is compared as the app holds it.
            XCTAssertEqual(model.prefs, p); XCTAssertEqual(model.prefs.lockDesigns, [mine, second]); XCTAssertEqual(model.prefs.dhikr, p.dhikr)
            XCTAssertEqual(WorshipFile.load(), w); // What was missed is kept as the bank words it today, its answers in the bank's own order: they are mixed anew when asked.
            for got in [QuizStore.load(), QuizModel.shared.state] {
                XCTAssertEqual(got.missed.map(\.id), q.missed.map(\.id)); XCTAssertEqual(got.missed.map { $0.options[$0.answer] }, q.missed.map { $0.options[$0.answer] })
                var same = got; same.missed = q.missed; XCTAssertEqual(same, q)
            }
            XCTAssertEqual(ZakatStore.load(), z); XCTAssertEqual(ZakatStore.karat, 21); XCTAssertEqual(ZakatStore.paid.map(\.amount), [2_250])
        }
    }

    func testLinksLeadToTheThreePagesAndTheQuestion() async throws {
        let before = QuizStore.load(); defer { QuizModel.shared.restore(before) }
        QuizModel.shared.restore(QuizState())
        for link in ["najwa://quiz/daily", "najwa://daily"] {
            let model = AppModel(); QuizModel.shared.path = []
            model.open(try XCTUnwrap(URL(string: link)))
            XCTAssertEqual(model.tab, .quiz)
            for _ in 0..<50 where QuizModel.shared.path.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
            XCTAssertEqual(QuizModel.shared.path, [.run(.daily)], link)
        }
        // Answered: the challenge itself, where the answer stands.
        let model = AppModel(); var s = QuizState(); s.daily[model.questionDay.description] = true; QuizModel.shared.restore(s)
        QuizModel.shared.path = [.history]; model.openPath("quiz", "daily")
        for _ in 0..<50 where !QuizModel.shared.path.isEmpty { try await Task.sleep(for: .milliseconds(100)) }
        XCTAssertEqual(QuizModel.shared.path, [])
        // From Siri, Shortcuts and Control Center, by the page's name.
        for (page, want) in [(NajwaPage.studio, SettingsPage.lockScreen), (.dhikr, .dhikr)] {
            SettingsStore.defaults.set(page.rawValue, forKey: "najwa.open.page"); model.takePendingPage()
            XCTAssertEqual(model.tab, .settings); XCTAssertEqual(model.settingsPath, [want])
        }
        XCTAssertEqual(NajwaPage.caseDisplayRepresentations.count, NajwaPage.allCases.count)
    }

    func testTheAlertAsksTheDaysQuestionAndRestsOnceAnswered() throws {
        let before = QuizStore.load(); defer { QuizModel.shared.restore(before) }
        QuizModel.shared.restore(QuizState())
        var p = Preferences(); p.quizReminder = true
        let now = Date(), list = upcomingAlerts(from: now, prefs: p).filter { $0.kind == .quiz }
        let today = WorshipDay.today(now, p)
        func content(_ a: ScheduledAlert, _ p: Preferences) -> UNMutableNotificationContent? { NotificationScheduler.content(a, p, WorshipState(), today) }
        XCTAssertGreaterThanOrEqual(list.count, 2)
        for a in list {
            let c = try XCTUnwrap(content(a, p)), day = CivilDate(a.event.time, in: p.city.timeZone)
            XCTAssertEqual(CivilDate(a.at, in: p.city.timeZone), day)
            XCTAssertEqual(c.userInfo["page"] as? String, "quiz/daily"); XCTAssertEqual(c.title, T("quiz_daily_title")); XCTAssertFalse(c.body.isEmpty)
            let q = try XCTUnwrap(try bank().daily(day))
            if q.quote != nil || q.scripture == true { XCTAssertEqual(c.body, T("quiz_reminder_text")) }
            XCTAssertFalse(c.body.contains(q.options[q.answer]) && !q.text.contains(q.options[q.answer]), "the answer is not given away")
            var hidden = p; hidden.hideDetails = true
            XCTAssertEqual(content(a, hidden)?.body, T("system_private_alert")); XCTAssertEqual(content(a, hidden)?.title, T("system_brand"))
        }
        var s = QuizState(); s.daily[CivilDate(list[0].event.time, in: p.city.timeZone).description] = false; QuizStore.save(s)
        XCTAssertNil(content(list[0], p)); XCTAssertNotNil(content(list[1], p))
    }

    func testSiriSaysADhikrWithItsSource() async throws {
        var p = Preferences()
        p.dhikr.sources = [.quran, .sunnah, .short, .own]; p.dhikr.own = ["كلمات كتبتها لنفسي"]; p.dhikr.perDay = 60
        let now = Date(timeIntervalSince1970: 1_798_000_030)
        var open = Set<String>()
        for skip in 0..<300 {
            let d = MomentIntent.dhikr(p, now: now, skip: skip); open.insert(d.text)
            XCTAssertLessThanOrEqual(d.text.count, 220)
            if d.text == p.dhikr.own[0] { XCTAssertEqual(MomentIntent.said(d), d.text) } else { XCTAssertFalse(d.source.isEmpty); XCTAssertTrue(MomentIntent.said(d).contains(d.source), d.text) }
        }
        XCTAssertGreaterThan(open.count, 20, "another at each asking")
        // Details hidden: never the person's own words, not even when they chose nothing else.
        p.hideDetails = true
        for skip in 0..<300 { XCTAssertNotEqual(MomentIntent.dhikr(p, now: now, skip: skip).text, p.dhikr.own[0]) }
        p.dhikr.sources = [.own]
        XCTAssertFalse(MomentIntent.dhikr(p, now: now, skip: 3).source.isEmpty)
        let q = try XCTUnwrap(try bank().daily(CivilDate(year: 2026, month: 12, day: 15)))
        XCTAssertTrue(q.options.allSatisfy(MomentIntent.said(q, answered: false).contains)); XCTAssertFalse(MomentIntent.said(q, answered: false).contains(q.source))
        XCTAssertTrue(MomentIntent.said(q, answered: true).contains(q.source))
        _ = try await MomentIntent(.dhikr).perform(); _ = try await MomentIntent(.question).perform()
    }

    func testWhatIsNewIsMetOnce() throws {
        let d = try XCTUnwrap(UserDefaults(suiteName: "links-test")); d.removePersistentDomain(forName: "links-test"); defer { d.removePersistentDomain(forName: "links-test") }
        let now = Date(timeIntervalSince1970: 1_798_000_000), p = Preferences(), none = QuizState()
        let read = LearnStore.load(); LearnStore.save(LearnState()); defer { LearnStore.save(read) }
        var it = Discover(d)
        XCTAssertEqual(it.left(p, none, now: now), [.learn, .quiz, .studio, .dhikr])
        it.offered(now); it.meet(.studio)
        it = Discover(d)
        XCTAssertEqual(it.left(p, none, now: now), [.learn, .quiz, .dhikr])
        var used = p; used.dhikr.perDay = 3; var played = none; played.daily["2026-12-15"] = true
        XCTAssertEqual(it.left(used, played, now: now).filter { $0 != .learn }, [], "used already, on this phone or before it")
        XCTAssertEqual(it.left(p, none, now: now.addingTimeInterval(8 * 86_400)), [], "a week, and no more")
        var simple = p; simple.simpleMode = true; XCTAssertEqual(it.left(simple, none, now: now), [])
        it.close(); XCTAssertEqual(Discover(d).left(p, none, now: now), [])
        // New to Najwa: from the second day.
        d.removePersistentDomain(forName: "links-test"); it = Discover(d); it.later(now)
        XCTAssertEqual(it.left(p, none, now: now), []); XCTAssertEqual(it.left(p, none, now: now.addingTimeInterval(90_000)).count, 4)
    }

    func testTheWeekSaysTheChallengeApart() {
        var p = Preferences(); p.digits = .latin
        let day = CivilDate(year: 2026, month: 12, day: 15)
        XCTAssertNil(quizWeekText(p, QuizState(), day))
        var s = QuizState(); s.daily = [day.description: true, day.adding(days: -2).description: false]
        let line = quizWeekText(p, s, day) ?? ""
        XCTAssertTrue(line.hasPrefix(T("tab_quiz")) && line.contains(T("quiz_week_right", "1")) && line.contains(T("quiz_week_daily", "2", "7")), line)
        XCTAssertFalse(line.contains(T("quiz_week_tests", "0")))
        XCTAssertTrue(QuizSearchRow.matches(NajwaFormat.searchKey("مسابقة"), SettingsPage.terms("مسابقة"))); XCTAssertTrue(QuizSearchRow.matches(NajwaFormat.searchKey("Challenge"), SettingsPage.terms("Challenge")))
        XCTAssertFalse(QuizSearchRow.matches(NajwaFormat.searchKey("قبلة"), SettingsPage.terms("قبلة")))
    }
}
