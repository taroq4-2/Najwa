import XCTest
import SwiftUI
import NajwaCore
@testable import Najwa

/// «بصيرة» as the app holds it: every lesson whole and with its source, and joined with the challenge both ways.
@MainActor final class LearnAppTests: XCTestCase {
    private func library() throws -> Library { try XCTUnwrap(Bundle.main.resourceURL.flatMap { Library(file: $0.appendingPathComponent("learn.json")) }) }
    private func mushaf() async throws -> Mushaf { let m = AppModel(); await m.loadMushaf(); return try XCTUnwrap(m.mushaf) }

    /// «Sources and tools» names every book the lessons and the questions cite.
    func testTheSourcesPageNamesEveryBook() throws {
        func plain(_ s: String) -> String { s.replacingOccurrences(of: " (", with: "،").components(separatedBy: CharacterSet(charactersIn: "،:"))[0].trimmingCharacters(in: .whitespaces) }
        let known = SourceBooks.all.map { plain($0.title) } + ["سنن الترمذي", "شرح النووي على صحيح مسلم", "مثاله في صحيح مسلم", "مقدمة صحيح مسلم", "نخبة الفكر", "سورة", "فتح الباري", "تفسير ابن كثير", "صحّحه الألباني", "حسّنه الألباني", "قال الألباني"]
        XCTAssertEqual(Set(SourceBooks.all).count, SourceBooks.all.count)
        for b in try library().doors.flatMap(\.lessons).flatMap({ $0.books ?? [] }) { XCTAssertTrue(known.contains { b.book.hasPrefix($0) }, b.book + " is not on the page") }
        for q in QuizBank.inNajwa()?.questions ?? [] {
            for part in q.source.components(separatedBy: " · ") where !part.allSatisfy({ $0.isNumber || $0 == " " }) { XCTAssertTrue(known.contains { part.hasPrefix($0) }, part + " is not on the page") }
        }
    }
    func testEveryLessonIsWholeAndEverySourceIsFound() async throws {
        let l = try library(), m = try await mushaf(), p = Preferences()
        XCTAssertGreaterThanOrEqual(l.doors.count, 18); XCTAssertGreaterThanOrEqual(l.order.count, 200)
        for id in l.order {
            let x = try XCTUnwrap(l.lesson(id))
            XCTAssertFalse(x.kid.isEmpty || x.act.isEmpty, id)
            XCTAssertTrue(x.body.contains { $0.verse != nil || $0.hadith != nil }, "\(id) rests on nothing")
            for b in x.body {
                if let v = b.verse { XCTAssertNotNil(m.passage(v, words: b.words), "\(id) \(v)") }
                for r in [b.verse, b.hadith].compactMap(\.self) + (b.refs ?? []) { XCTAssertNotNil(LearnCitation(r, lesson: x, library: l, mushaf: m, prefs: p), "\(id) \(r)") }
                // Outside the two Sahihs, the grade is always said.
                if let h = b.hadith, !h.hasPrefix("bukhari"), !h.hasPrefix("muslim") { XCTAssertNotNil(l.grades[h], "\(id) \(h)") }
            }
            for s in x.books ?? [] { XCTAssertNotNil(s.page, "\(id) \(s.book)") }
            XCTAssertNil((x.title + x.kid + x.act + x.body.compactMap(\.text).joined()).rangeOfCharacter(from: CharacterSet(charactersIn: "0123456789")), id)
        }
        for d in l.doors { XCTAssertNotNil(UIImage(systemName: d.symbol), d.symbol) }
        // Each door once, under its own heading, with a sign no other door has.
        let shelves = LearnShelf.of(l.doors); XCTAssertEqual(shelves.flatMap(\.doors).map(\.id).sorted(), l.doors.map(\.id).sorted()); XCTAssertEqual(shelves.count, 7)
        XCTAssertEqual(Set(LearnShelf.all.flatMap(\.1)), Set(l.doors.map(\.id)), "every door has its heading"); XCTAssertEqual(Set(l.doors.map(\.symbol)).count, l.doors.count)
    }
    /// One citation in the language of the page, a range inside its bracket, and the narrator in the case that «عن» asks for.
    /// Two pages of one book under a paragraph are told apart, by eye and by VoiceOver.
    func testNoTwoSourcesOfAParagraphLookTheSame() async throws {
        let m = try await mushaf(), l = try library()
        var repeated = 0
        for lesson in l.doors.flatMap(\.lessons) {
            for b in lesson.body {
                let cites = (b.refs ?? []).compactMap { LearnCitation($0, lesson: lesson, library: l, mushaf: m, prefs: Preferences()) }, chips = cites.chips
                XCTAssertEqual(Set(chips).count, chips.count, lesson.id + ": " + chips.joined(separator: " | "))
                if Set(cites.map(\.title)).count < cites.count { repeated += 1 }
            }
        }
        XCTAssertGreaterThan(repeated, 0)
    }
    func testSourcesAreCitedOnceInOneLanguage() async throws {
        let m = try await mushaf(), taha = m.surahs[19], ar = Locale(identifier: "ar_SA"), en = Locale(identifier: "en_US")
        XCTAssertEqual(citation(taha, 14, locale: ar), "[طه: ١٤]"); XCTAssertEqual(citation(taha, 14, to: 16, locale: ar), "[طه: ١٤–١٦]"); XCTAssertEqual(citation(taha, 14, to: 14, locale: ar), "[طه: ١٤]")
        XCTAssertEqual(citation(taha, 14, to: 16, locale: en), "\(taha.latin) 20:14–16"); XCTAssertEqual(citation(taha, 14, locale: en), "\(taha.latin) 20:14")
        XCTAssertEqual(LessonHadith.told("أبو هريرة رضي الله عنه"), "عن أبي هريرة رضي الله عنه"); XCTAssertEqual(LessonHadith.told("عائشة رضي الله عنها"), "عن عائشة رضي الله عنها")
        XCTAssertEqual(LessonHadith.told("من قول ابن عمر رضي الله عنهما"), "من قول ابن عمر رضي الله عنهما")
        let l = try library()
        XCTAssertTrue(Set(l.grades.values).isSubset(of: ["صحيح", "حسن", "حسن صحيح"]), "every grade has its word in the seven languages")
    }
    func testQuestionsLeadToLessonsThatAreThere() throws {
        let l = try library(), bank = try XCTUnwrap(QuizBank.inNajwa())
        var asked = Set<String>()
        for q in bank.questions { if let k = q.lesson { XCTAssertNotNil(l.lesson(k), "\(q.id) → \(k)"); asked.insert(k) } }
        XCTAssertGreaterThan(asked.count, 100)
        XCTAssertGreaterThanOrEqual(bank.questions.count { $0.forChildren }, 100)
        for q in bank.questions where q.link != nil { XCTAssertNotNil(q.page, q.id) }
        // A child's ten: easy, from many subjects, and new ones the next time.
        var rng = SeededRandom(4), s = QuizState()
        let ten = bank.forChildren(s, using: &rng)
        XCTAssertEqual(ten.count, 10); XCTAssertTrue(ten.allSatisfy(\.forChildren)); XCTAssertGreaterThanOrEqual(Set(ten.map(\.topic)).count, 5)
        XCTAssertEqual(ten.map(\.level), ten.map(\.level).sorted())
        ten.forEach { s.note(QuizAnswer(question: $0, chosen: $0.answer)) }
        XCTAssertTrue(Set(bank.forChildren(s, using: &rng).map(\.id)).isDisjoint(with: ten.map(\.id)))
        let id = try XCTUnwrap(asked.sorted().first { bank.about($0).count > 1 }), about = bank.ask(about: id, s, using: &rng)
        XCTAssertEqual(Set(about.map(\.lesson)), [id]); XCTAssertEqual(Set(about.map(\.id)).count, min(10, bank.about(id).count))
        XCTAssertTrue(bank.ask(about: "nothing", s, using: &rng).isEmpty)
    }
    /// Through a lesson's questions to their end, and back to the lesson.
    func testALessonIsAskedAboutAndReturnedTo() async throws {
        let quiz = QuizModel.shared, learn = LearnModel.shared, before = QuizStore.load(), read = LearnStore.load()
        defer { quiz.restore(before); learn.restore(read) }
        quiz.restore(QuizState()); learn.restore(LearnState()); await learn.load(); await quiz.load()
        let id = try XCTUnwrap(learn.library?.order.first { quiz.bank?.about($0).isEmpty == false })
        let done = await quiz.learn(id); XCTAssertTrue(done)
        XCTAssertEqual(quiz.path, [.run(.lesson)]); XCTAssertEqual(quiz.runs[.lesson]?.heading(nil), learn.library?.lesson(id)?.title)
        while quiz.runs[.lesson] != nil { quiz.answer(.lesson, 0); quiz.next(.lesson) }
        guard case .learnt(let r, id)? = quiz.path.last else { return XCTFail("\(quiz.path)") }
        XCTAssertTrue(quiz.state.results.isEmpty, "no grade, and no certificate"); XCTAssertEqual(Set(quiz.state.seen), Set(r.answers.map(\.question.id)))
        let kids = await quiz.learn(nil), none = await quiz.learn("not there")
        XCTAssertTrue(kids); XCTAssertFalse(none); XCTAssertEqual(quiz.runs[.children]?.questions.count, 10)
        let model = AppModel(); model.readLesson(id)
        for _ in 0..<40 where model.tab != .learn { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(model.tab, .learn); XCTAssertEqual(learn.path.last, .lesson(id))
    }
    func testWhatWasReadIsInTheBackupAndLeavesWithTheRecords() throws {
        let read = LearnStore.load(); defer { LearnModel.shared.restore(read) }
        var s = LearnState(); s.finish("tawhid.1.1", CivilDate(year: 2026, month: 12, day: 25)); s.toggleSaved("salah.1.2"); s.kids = true
        LearnModel.shared.restore(s)
        let data = try Backup.make(Preferences(), WorshipState(), password: nil)
        XCTAssertEqual(try Backup.open(data, password: nil, current: Preferences(), worship: WorshipState()).learn, s)
        LearnModel.shared.restore(LearnState()); XCTAssertEqual(LearnStore.load(), LearnState())
        // A copy from before the lessons, or one spoiled, takes nothing away.
        var o = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any]); o["learn"] = nil
        XCTAssertNil(try Backup.open(JSONSerialization.data(withJSONObject: o), password: nil, current: Preferences(), worship: WorshipState()).learn)
        o["learn"] = ["done": 7, "saved": ["salah.1.2", 3]]
        XCTAssertNoThrow(try Backup.open(JSONSerialization.data(withJSONObject: o), password: nil, current: Preferences(), worship: WorshipState()))
    }
    func testLinksOpenTheLessons() async throws {
        let model = AppModel(); model.openPath("learn", nil); XCTAssertEqual(model.tab, .learn)
        model.tab = .home; model.open(try XCTUnwrap(URL(string: "najwa://learn/salah.1.1")))
        XCTAssertEqual(model.tab, .learn)
        for _ in 0..<40 where LearnModel.shared.path.isEmpty { try await Task.sleep(for: .milliseconds(50)) }
        XCTAssertEqual(LearnModel.shared.path, [.door("salah"), .lesson("salah.1.1")])
        LearnModel.shared.path = []; model.openPath("learn", "gone"); XCTAssertEqual(model.tab, .learn)
    }
    func testAMistakeInALessonIsToldWithItsPlace() throws {
        let l = try library(), x = try XCTUnwrap(l.lesson(l.order[0])), text = QuizReport.text(QuizReportItem(x, place: "الباب"), place: .source, details: "الصواب كذا")
        for part in [x.id, x.title, "الباب", "الصواب كذا"] { XCTAssertTrue(text.contains(part), part) }
        XCTAssertNotNil(QuizReport.mail(text, x.id))
    }
    /// All subjects chosen before there were nine of them are all subjects still.
    func testOldChoicesOfSubjectsTakeTheNewOnes() throws {
        var s = QuizState(); let coder = JSONEncoder()
        var o = try XCTUnwrap(JSONSerialization.jsonObject(with: coder.encode(s)) as? [String: Any])
        o["topics"] = ["quran", "aqeedah", "hadith", "fiqh", "seerah", "adab"]
        XCTAssertEqual(try JSONDecoder().decode(QuizState.self, from: JSONSerialization.data(withJSONObject: o)).topics.count, 9)
        o["topics"] = ["quran", "fiqh"]; XCTAssertEqual(try JSONDecoder().decode(QuizState.self, from: JSONSerialization.data(withJSONObject: o)).topics, [.quran, .fiqh])
        s.topics = [.quran, .aqeedah, .hadith, .fiqh, .seerah, .adab]
        XCTAssertEqual(try JSONDecoder().decode(QuizState.self, from: coder.encode(s)).topics, s.topics, "chosen now, it is kept as chosen")
    }

    // MARK: Pictures, to be looked at

    private func picture<V: View>(_ name: String, _ size: CGSize, _ view: V) throws {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first), w = UIWindow(windowScene: scene)
        w.frame = CGRect(origin: .zero, size: size)
        let host = UIHostingController(rootView: view); w.rootViewController = host; w.isHidden = false
        host.view.frame = w.bounds; host.view.layoutIfNeeded(); RunLoop.main.run(until: Date().addingTimeInterval(2))
        let image = UIGraphicsImageRenderer(size: size).image { _ in w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
        w.isHidden = true
        let a = XCTAttachment(image: image); a.name = "l-" + name; a.lifetime = .keepAlways; add(a)
        XCTAssertEqual(image.size, size)
    }
    /// The iPad's width, and the largest words on a phone.
    func testLessonPagesOnIPadAndWithLargeWords() async throws {
        let quiz = QuizModel.shared, learn = LearnModel.shared, before = QuizStore.load(), read = LearnStore.load()
        defer { quiz.restore(before); learn.restore(read) }
        quiz.restore(QuizState()); learn.restore(LearnState()); await learn.load(); await quiz.load()
        let model = AppModel(); await model.loadMushaf()
        let l = try XCTUnwrap(learn.library), door = try XCTUnwrap(l.doors.first { $0.id == "tahara" } ?? l.doors.last)
        for id in door.lessons.prefix(4).map(\.id) { learn.state.finish(id, CivilDate(year: 2026, month: 12, day: 25)); learn.state.toggleSaved(id) }
        // The lesson with the most in it: books, a graded hadith, points and a verse.
        let full = try XCTUnwrap(l.order.compactMap(l.lesson).max { a, b in weight(a) < weight(b) })
        let asked = try XCTUnwrap(quiz.bank).forChildren(quiz.state, using: &rng).enumerated().map { QuizAnswer(question: $1, chosen: $0 < 7 ? $1.answer : ($1.answer + 1) % 4) }
        let result = QuizResult(date: Date(), level: .easy, name: "", answers: asked, seconds: 0)
        func pages(_ tag: String, _ size: CGSize, _ type: DynamicTypeSize, _ width: UserInterfaceSizeClass, _ scheme: ColorScheme) throws {
            func dress<V: View>(_ v: V) -> some View { NavigationStack { v }.environmentObject(model).environment(\.dynamicTypeSize, type).environment(\.horizontalSizeClass, width).environment(\.layoutDirection, .rightToLeft).environment(\.colorScheme, scheme) }
            learn.state.kids = false
            try picture(tag + "-door", size, dress(LearnDoorView(door: door)))
            try picture(tag + "-lesson", size, dress(LessonView(lesson: full)))
            try picture(tag + "-saved", size, dress(LearnSavedView()))
            try picture(tag + "-learnt", size, dress(QuizLearnt(result: result, lesson: full.id)))
            try picture(tag + "-child", size, dress(QuizLearnt(result: result, lesson: nil)))
            learn.state.kids = true
            try picture(tag + "-kid", size, dress(LessonView(lesson: full)))
        }
        try pages("pad", CGSize(width: 1024, height: 1366), .large, .regular, .light)
        try pages("wide", CGSize(width: 1366, height: 1024), .large, .regular, .dark)
        try pages("big", CGSize(width: 390, height: 2400), .accessibility5, .compact, .light)
    }
    private var rng = SeededRandom(3)
    private func weight(_ x: Lesson) -> Int { (x.books ?? []).count * 3 + x.body.reduce(0) { $0 + ($1.hadith == nil ? 0 : 2) + ($1.verse == nil ? 0 : 2) + ($1.points?.count ?? 0) } }
}
