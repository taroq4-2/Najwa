import XCTest
import SwiftUI
import WidgetKit
import NajwaCore
@testable import Najwa

/// The prayer's own time in the Lock Screen's widgets and in the challenge, as the app itself holds them.
@MainActor final class PrayerLinkAppTests: XCTestCase {
    private let d = SettingsStore.defaults
    private let keys = ["najwa.silence.active", "najwa.silence.automation", "najwa.silence.automation.lang", "najwa.silence.tried", "najwa.silence.missed", "najwa.silence.expected", "najwa.silence.byalert"]
    private var kept: [String: Any] = [:]
    override func setUp() async throws { kept = [:]; for k in keys { kept[k] = d.object(forKey: k); d.removeObject(forKey: k) } }
    override func tearDown() async throws { SilenceWatch.stop(); for k in keys { if let v = kept[k] { d.set(v, forKey: k) } else { d.removeObject(forKey: k) } } }

    private func prefs() -> Preferences {
        var p = Preferences()
        p.city = City(name: "الرياض", latitude: 24.7136, longitude: 46.6753, zone: "Asia/Riyadh"); p.method = .ummAlQura; p.adhanNotifications = true; p.showIqamaCountdown = false
        return p
    }
    private func noon(_ iso: String, _ p: Preferences) throws -> PrayerNow {
        PrayerNow(try XCTUnwrap(PrayerCalculator().calculate(CivilDate(iso: iso)!, p).prayers.first { $0.prayer == .dhuhr }), p)
    }
    /// An entry as the widget makes it.
    private func data(_ design: LockDesign, _ at: Date, _ p: Preferences, _ silence: SilenceState, _ state: WorshipState = WorshipState()) -> LockData {
        var x = LockData.make(design, DayEntry.make(at: at, prefs: LockData.prefs(p, for: design), state: state, mushaf: nil))
        x.silence = silence; return x
    }

    /// The widget reads the silence by itself; it must never say other than the silence's own page.
    func testTheWidgetAndTheSilencePageAgree() {
        let now = Date().timeIntervalSince1970, here = Bundle.main.preferredLocalizations.first ?? "ar"
        var yes = 0, no = 0
        for last in [nil, now - 60, now - 5000, now - 2 * 86_400, now - 4 * 86_400] as [Double?] {
            for lang in [nil, here, "xx"] as [String?] {
                for tried in [nil, now - 30, now - 4000] as [Double?] {
                    for missed in [nil, now - 3000] as [Double?] {
                        for (alert, expected) in [(false, [now - 1000]), (true, []), (true, [now - 1000]), (true, [now - 20]), (true, [now + 500, now - 90_000])] as [(Bool, [Double])] {
                            for (k, v) in [("automation", last), ("automation.lang", lang), ("tried", tried), ("missed", missed), ("byalert", alert), ("expected", expected)] as [(String, Any?)] {
                                if let v { d.set(v, forKey: "najwa.silence." + k) } else { d.removeObject(forKey: "najwa.silence." + k) }
                            }
                            let page = PrayerSilence.automationSeen
                            XCTAssertEqual(SilenceState.automatic(Date()), page, "\(String(describing: last)) \(lang ?? "-") \(String(describing: tried)) \(String(describing: missed)) \(alert) \(expected)")
                            if page { yes += 1 } else { no += 1 }
                        }
                    }
                }
            }
        }
        XCTAssertGreaterThan(yes, 10); XCTAssertGreaterThan(no, 10)
    }
    /// A timeline made at any hour is right at every minute until it ends, without the app being opened.
    func testEveryMinuteOfTheTimelineIsTrue() throws {
        let design = try XCTUnwrap(LockDesign.ready.first { $0.id == "silence" })
        for (iso, before) in [("2026-12-24", 7200.0), ("2026-12-24", -300), ("2026-12-25", 600), ("2026-12-25", -9 * 3600)] {
            let p = prefs(), n = try noon(iso, p), from = n.event.time.addingTimeInterval(-before)
            let state = SilenceState(until: before < 0 && before > -1000 ? n.end : nil, automatic: true, answered: before < 0 && before > -1000 ? n.event.time : nil)
            for family in [WidgetFamily.accessoryRectangular, .accessoryCircular, .accessoryInline] {
                let points = LockClock.moments(from: from, design, design.day(from, p, WorshipState()), family, p, state), last = try XCTUnwrap(points.last)
                XCTAssertEqual(points, points.sorted()); XCTAssertEqual(points.first, from); XCTAssertGreaterThan(last.timeIntervalSince(from), 6 * 3600); XCTAssertLessThan(points.count, 90)
                let entries = points.map { data(design, $0, p, state) }
                var t = from, seen = Set<String>(), i = 0
                while t < last {
                    while i + 1 < points.count, points[i + 1] <= t { i += 1 }
                    let truth = data(design, t, p, state), shown = entries[i]
                    XCTAssertEqual(shown.silenceValue, truth.silenceValue, "\(iso) \(t)")
                    XCTAssertEqual(shown.facing(design), truth.facing(design), "\(iso) \(t)")
                    XCTAssertEqual(shown.link(shown.facing(design), family), truth.link(truth.facing(design), family))
                    seen.insert(shown.silenceValue.label); t += 60
                }
                XCTAssertTrue(seen.contains(T("lock_silence_next")) && seen.contains(T("lock_silence_due")), iso)
                XCTAssertEqual(seen.contains(T("lock_silence_on")), state.until != nil)
            }
        }
    }
    /// The counting to the iqama comes in a design that turns even where the other places leave it out, and nothing counts in the prayer.
    func testADesignInThePrayer() throws {
        var design = LockDesign.ready[1]; design.id = "mine"
        let p = prefs(), n = try noon("2026-12-24", p), wait = n.event.time.addingTimeInterval(60), pray = n.iqama.addingTimeInterval(60)
        XCTAssertEqual(data(design, wait, p, SilenceState()).facing(design), design)
        design.turns = true
        XCTAssertEqual(data(design, wait, p, SilenceState()).facing(design).slots[1], .countdown)
        let calm = data(design, pray, p, SilenceState(until: n.end)).facing(design)
        XCTAssertEqual(calm.slots, [.prayer, .none, .silence, .none]); XCTAssertEqual(data(design, pray, p, SilenceState(automatic: true)).facing(design).slots, [.prayer, .none, .none, .none], "silence is told only when the phone has it")
        XCTAssertEqual(data(design, n.end, p, SilenceState()).facing(design), design)
        // Recorded, or excused: as the person made it.
        var q = p; q.prayerLog = true
        var done = WorshipState(); done.log.set(WorshipDay.today(wait, q), .dhuhr, .jamaah)
        XCTAssertEqual(data(design, wait, q, SilenceState(), done).facing(design), design)
        var rest = WorshipState(); rest.log.startExcuse(WorshipDay.today(wait, q))
        XCTAssertEqual(data(design, wait, q, SilenceState(), rest).facing(design), design)
    }
    func testTheSilenceIsSaidAsItIsAndHidesNoPrayer() throws {
        var p = prefs(); let n = try noon("2026-12-24", p), design = LockDesign.ready[0]
        func say(_ at: Date, _ s: SilenceState) -> LockValue { data(design, at, p, s).value(.silence) }
        XCTAssertEqual(say(n.event.time, SilenceState()).text, T("settings_off"))
        let next = say(n.event.time.addingTimeInterval(-600), SilenceState(automatic: true))
        XCTAssertEqual(next.label, T("lock_silence_next")); XCTAssertEqual(next.text, NajwaFormat.time(n.event.time, p))
        XCTAssertEqual(say(n.iqama, SilenceState(until: n.end)).label, T("lock_silence_on"))
        XCTAssertEqual(say(n.iqama, SilenceState(automatic: true)).label, T("lock_silence_due"))
        p.silencePausedUntil = n.event.time.addingTimeInterval(86_400).timeIntervalSince1970
        XCTAssertEqual(say(n.iqama, SilenceState(automatic: true)).label, T("lock_silence_paused"))
        p = prefs(); p.hideDetails = true
        XCTAssertFalse([say(n.iqama, SilenceState(until: n.end))].contains { ($0.label + $0.text).contains(T("prayer.DHUHR")) })
        XCTAssertEqual(data(design, n.iqama, p, SilenceState()).value(.rawatib).text, data(design, n.iqama, p, SilenceState()).value(.prayed).text, "hidden like the rest of the worship")
        p.hideDetails = false; var w = WorshipState(); w.log.setRatiba(WorshipDay.today(n.iqama, p), .fajrBefore, true)
        let r = data(design, n.iqama, p, SilenceState(), w).value(.rawatib)
        XCTAssertEqual(r.text, NajwaFormat.number(2, p) + "/" + NajwaFormat.number(12, p)); XCTAssertEqual(r.share ?? 0, 1.0 / 6, accuracy: 0.001)
    }
    /// Every place opens the page of what it shows, and the link is one the app knows.
    func testATouchOpensWhatIsShown() throws {
        let p = prefs(), at = try noon("2026-12-24", p).event.time.addingTimeInterval(-3600)
        func link(_ slots: [LockSlot], _ p: Preferences, _ at: Date, rect: LockRect = .hero) -> String {
            var x = LockDesign.ready[0]; x.rect = rect; x.slots = slots + Array(repeating: .none, count: 4 - slots.count)
            return data(x, at, p, SilenceState()).link(x, .accessoryRectangular)?.absoluteString ?? ""
        }
        let model = AppModel()
        func open(_ s: String) throws { model.homePath = []; model.settingsPath = []; model.tab = .mushaf; model.open(try XCTUnwrap(URL(string: s))) }
        for s in LockSlot.allCases {
            let url = link([s], p, at)
            if let page = s.page { XCTAssertEqual(url, "najwa://" + page) } else { XCTAssertEqual(url, "najwa://home") }
            try open(url)
            if s.page != nil { XCTAssertTrue(model.tab != .mushaf || s == .pages || s == .kahf, "\(url) opens nothing"); XCTAssertFalse(model.tab == .home && model.homePath.isEmpty && model.settingsPath.isEmpty, "\(url) stops at home") }
        }
        XCTAssertEqual(link([.prayer, .countdown, .prayed], p, at), "najwa://log"); XCTAssertEqual(link([.prayer], p, at, rect: .times), "najwa://timetable")
        var hidden = p; hidden.hideDetails = true
        XCTAssertEqual(link([.prayed, .hasanat], hidden, at), "najwa://home"); XCTAssertEqual(link([.prayed, .silence], hidden, at), "najwa://quiet")
        // The adhkar of the adhan open on their own page.
        let n = try noon("2026-12-24", p)
        XCTAssertEqual(link([.dhikr], p, n.event.time), "najwa://adhkar/adhan")
        XCTAssertEqual(link([.dhikr], p, n.end), "najwa://adhkar/after")
        try open(link([.dhikr], p, n.event.time)); XCTAssertEqual(model.tab, .adhkar); XCTAssertEqual(model.adhkarCategory, .adhan)
    }
    /// From the adhan the dhikr's widget shows what is said after it, whole, and the same as its page.
    func testTheAdhkarOfThePrayerInTheWidget() throws {
        var p = prefs(); let n = try noon("2026-12-24", p)
        for minutes in [1, 60] {
            p.dhikr.minutes = minutes
            let m = DhikrClock.moments(from: n.event.time.addingTimeInterval(-90), p)
            XCTAssertTrue(m.contains(n.event.time)); XCTAssertTrue(m.contains(n.iqama)); XCTAssertTrue(m.contains(n.end)); XCTAssertLessThan(m.count, 200)
            for f in [WidgetFamily.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular] {
                let shown = DhikrEntry.list(m, prefs: p, family: f)
                for e in shown { XCTAssertTrue(DhikrFace.fits(e.dhikr, f, plan: p.dhikr) || Adhkar.shortDhikr.contains { $0.text == e.dhikr.text }) }
                let adhan = shown.filter { $0.date >= n.event.time && $0.date < n.iqama }.map(\.dhikr), after = shown.filter { $0.date >= n.end && $0.date < n.end.addingTimeInterval(1200) }.map(\.dhikr)
                let a = Set(adhan.filter { Adhkar.adhan.contains($0) }.map(\.text)).count, b = Set(after.filter { Adhkar.afterPrayer.contains($0) }.map(\.text)).count
                print("L3 \(minutes) \(f) adhan \(a)/3 in \(adhan.count), after \(b) in \(after.count)")
                XCTAssertGreaterThan(a, 0, "\(f)"); XCTAssertGreaterThan(b, 1, "\(f)")
            }
        }
        p.dhikr.aroundPrayer = false; p.dhikr.minutes = 1
        XCTAssertEqual(DhikrClock.moments(from: n.event.time, p), DhikrClock.moments(from: n.event.time, p.dhikr))
    }
    /// The silence starts or ends: the Lock Screen is drawn again once, and not for anything else that is written.
    func testTheLockScreenHearsOfTheSilence() async throws {
        nonisolated(unsafe) var told = 0
        SilenceWatch.start { told += 1 }
        SilenceNote.keep(Date().addingTimeInterval(1500)); XCTAssertEqual(told, 1)
        d.set(1, forKey: "najwa.tests.other"); d.removeObject(forKey: "najwa.tests.other"); XCTAssertEqual(told, 1)
        SilenceNote.keep(Date().addingTimeInterval(1800)); XCTAssertEqual(told, 2)
        SilenceNote.clear(); XCTAssertEqual(told, 3); SilenceNote.clear(); XCTAssertEqual(told, 3)
    }
    /// The clock of a question waits, the question can still be answered, and no time is counted for it.
    func testAQuestionWaitsThroughThePrayer() async throws {
        let quiz = QuizModel.shared, before = QuizStore.load(); defer { quiz.restore(before) }
        var s = QuizState(); s.count = 10; s.seconds = 30; quiz.restore(s)
        let begun = await quiz.begin(.easy, mushaf: nil); XCTAssertTrue(begun)
        quiz.resume(.test, limited: true); XCTAssertNotNil(quiz.deadline)
        // The adhan.
        quiz.pause(.test); XCTAssertNil(quiz.deadline)
        let left = try XCTUnwrap(quiz.runs[.test]?.left), spent = try XCTUnwrap(quiz.runs[.test]?.spent); XCTAssertGreaterThan(left, 25)
        try await Task.sleep(for: .milliseconds(1200)); quiz.pause(.test)
        XCTAssertEqual(quiz.runs[.test]?.left, left); XCTAssertEqual(quiz.runs[.test]?.spent, spent)
        // Answered all the same while the clock waits; the next one has its whole time.
        quiz.answer(.test, 0); XCTAssertEqual(quiz.runs[.test]?.answers.count, 1); XCTAssertEqual(quiz.runs[.test]?.spent, spent)
        quiz.next(.test); quiz.resume(.test, limited: true)
        XCTAssertEqual(try XCTUnwrap(quiz.deadline).timeIntervalSinceNow, 30, accuracy: 1)
    }
    func testThePrayerNowOfTheApp() throws {
        let model = AppModel(), old = model.prefs; defer { model.prefs = old }
        var p = prefs(); p.prayerLog = false; model.prefs = p
        let e = try XCTUnwrap(PrayerCalculator().around(model.now, p).flatMap(\.events).last { $0.prayer.isPrayer && $0.time <= model.now }), n = PrayerNow(e, p)
        XCTAssertEqual(model.prayerNow, model.now < n.end ? n : nil)
    }
}
