import SwiftUI
import NajwaCore

// The challenge and the mushaf as one: from a surah to questions about it, from a question to its verse and tafsir without
// leaving the page, and between the day's portion and the day's question. Nothing here asks for attention by itself.

/// What joins the two tabs: which surahs have enough to ask about, and the verse being read over the challenge.
@MainActor final class QuizLinks: ObservableObject {
    static let shared = QuizLinks()
    /// Surahs with enough questions; empty until worked out, so nothing is offered too early.
    @Published private(set) var surahs: Set<Int> = []
    /// The pages being memorised hold enough verses to go on from.
    @Published private(set) var hifz = false
    /// Read over the challenge, by its place in the mushaf.
    @Published var verse: Place?
    struct Place: Identifiable { let id: Int }
    /// The verse in front of the person when they asked for questions about its surah.
    fileprivate var from: Int?
    /// To open in the mushaf once the sheet has closed.
    fileprivate var next: ReaderTarget?
    private var weighed: Set<Int>?

    /// Worked out once, away from the page.
    func load(_ m: Mushaf?) async {
        guard let m, surahs.isEmpty else { return }
        await QuizModel.shared.load()
        guard let bank = QuizModel.shared.bank else { return }
        let found = await Task.detached(priority: .utility) { MushafQuiz.surahs(bank, m) }.value
        if surahs.isEmpty { surahs = found }
    }
    func weigh(_ pages: Set<Int>, _ m: Mushaf?) async {
        guard let m, weighed != pages else { return }
        let enough = await Task.detached(priority: .utility) { MushafQuiz.enough(pages, m) }.value
        guard !Task.isCancelled else { return }
        weighed = pages; if hifz != enough { hifz = enough }
    }
}

/// The two ways to the verse a question rests on: here with its tafsir, or in the mushaf.
struct QuizVerseDoor { let read: () -> Void, mushaf: () -> Void }

extension AppModel {
    /// A "sura:aya" as its place in the mushaf.
    func verseIndex(_ place: String) -> Int? {
        let p = place.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2, let m = mushaf, m.surahs.indices.contains(p[0] - 1), (1...m.surahs[p[0] - 1].verses).contains(p[1]) else { return nil }
        return m.surahs[p[0] - 1].start + p[1] - 1
    }
    /// The verse with its tafsir, over the page one is on.
    func readQuizVerse(_ place: String) {
        Task { await loadMushaf(); if let i = verseIndex(place) { QuizLinks.shared.verse = .init(id: i) } }
    }
    /// Questions about a surah, from wherever it is in front of the person.
    func askAbout(surah n: Int, from verse: Int? = nil) {
        QuizLinks.shared.from = verse
        ask(surah: n) { bank, m, seen in var r = SystemRandomNumberGenerator(); return MushafQuiz.ask(surah: n, bank, m, seen: seen, using: &r) }
    }
    /// Questions about a lesson of «بصيرة»; nil for a child's ten.
    func askAbout(lesson id: String?) {
        Task { if await QuizModel.shared.learn(id) { arrivals += 1; reader = nil; tab = .quiz } }
    }
    /// From a question to the lesson that explains it: the question waits where it is.
    func readLesson(_ id: String) {
        Task { await LearnModel.shared.load(); guard LearnModel.shared.library?.lesson(id) != nil else { return }; arrivals += 1; reader = nil; LearnModel.shared.open(id); tab = .learn }
    }
    /// Which verse comes next, from the pages being memorised.
    func askHifz() {
        let pages = Set(worship.quran.memo.keys)
        ask(surah: nil) { _, m, seen in var r = SystemRandomNumberGenerator(); return MushafQuiz.ask(pages: pages, m, seen: seen, using: &r) }
    }
    private func ask(surah: Int?, _ pick: @escaping @Sendable (QuizBank, Mushaf, [String]) -> [QuizQuestion]) {
        Task {
            await loadMushaf(); await QuizModel.shared.load()
            guard let m = mushaf, let bank = QuizModel.shared.bank else { return }
            let seen = QuizModel.shared.state.seen
            let picked = await Task.detached(priority: .userInitiated) { pick(bank, m, seen) }.value
            guard !picked.isEmpty else { return }
            arrivals += 1; reader = nil
            QuizModel.shared.begin(picked, surah: surah)
            tab = .quiz
        }
    }
    /// The question of the day still waits, and is known.
    var dailyWaits: Bool { let q = QuizModel.shared; return q.state.daily[quizDay.description] == nil && q.question(of: quizDay) != nil }
    /// Pages left of a portion that is really kept; nil when it is done, was never begun, or on a day of excuse.
    var wirdLeft: Int? {
        let w = worship, s = summary, kept = w.quran.page > 0 || w.quran.planEnd != nil || w.pages(day, last: 7) > 0
        return kept && s.goal > s.pages && !w.log.excusedNow(day) ? s.goal - s.pages : nil
    }
}

extension QuizRun {
    /// The surah's name, or the memorisation it is for; nil for the challenge's own tests.
    @MainActor func heading(_ m: Mushaf?) -> String? {
        if kind == .children { return T("quiz_kids_title") }
        if kind == .lesson { return lesson.flatMap { LearnModel.shared.library?.lesson($0)?.title } ?? T("tab_learn") }
        guard kind == .mushaf else { return nil }
        return surah.flatMap { n in m.flatMap { $0.surahs.indices.contains(n - 1) ? T("h21_m_surah", $0.surahs[n - 1].title) : nil } } ?? T(surah == nil ? "link_hifz_title" : "quiz_topic_quran")
    }
}

// MARK: From the mushaf to the challenge

/// In a surah's menu: questions about it, only where enough of them exist.
struct QuizSurahButton: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var links = QuizLinks.shared
    let surah: Int
    var body: some View {
        if links.surahs.contains(surah) { Button { model.askAbout(surah: surah) } label: { Label(T("link_surah_ask"), systemImage: "trophy") }.accessibilityIdentifier("surah.quiz") }
    }
}

/// Under a verse in its sheet: a quiet way to be asked about its surah.
struct QuizVerseLine: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var links = QuizLinks.shared
    let verse: Int
    var body: some View {
        if let m = model.mushaf, m.verses.indices.contains(verse), links.surahs.contains(m.verses[verse].sura) {
            let n = m.verses[verse].sura
            Button { model.askAbout(surah: n, from: verse) } label: {
                Label(T("link_surah_test", m.surahs[n - 1].title), systemImage: "trophy").font(.footnote.weight(.semibold)).foregroundStyle(Ui.mint).frame(minHeight: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("verse.quiz")
        }
    }
}

/// Among the pages being memorised: asked which verse comes next in them.
struct QuizHifzCard: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var links = QuizLinks.shared
    var body: some View {
        if links.hifz, !model.worship.quran.memo.isEmpty {
            Button { model.askHifz() } label: {
                GlassCard(radius: 22, padding: 14, interactive: true) {
                    HStack(spacing: 12) {
                        IconBadge(symbol: "trophy.fill", color: Color(hex: 0x8A5CD0), size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t: "link_hifz_title").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                            Text(t: "link_hifz_text").font(.caption).foregroundStyle(Ui.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary)
                    }.multilineTextAlignment(.leading)
                }
            }.buttonStyle(.plain).accessibilityIdentifier("hifz.quiz")
        }
    }
}

// MARK: The day's portion and the day's question

/// One line, in the look of the rows around it.
private struct QuizLinkLine: View {
    let text: String, symbol: String
    var body: some View {
        HStack(spacing: 8) {
            Label(text, systemImage: symbol).multilineTextAlignment(.leading)
            Spacer(minLength: 4)
            Image(systemName: "chevron.forward").font(.caption2).accessibilityHidden(true)
        }.font(.caption.weight(.semibold)).foregroundStyle(Ui.mint).frame(minHeight: 44).contentShape(Rectangle())
    }
}
/// Under a finished portion: today's question, only while it waits.
struct QuizAfterWird: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    var body: some View {
        if model.summary.goal > 0, model.summary.pages >= model.summary.goal, model.dailyWaits {
            Button { quiz.openDaily(model.quizDay); model.tab = .quiz } label: { QuizLinkLine(text: T("link_wird_done"), symbol: "sun.horizon") }.buttonStyle(.plain).accessibilityIdentifier("wird.quiz")
        }
    }
}
/// Under an answered question of the day: what is left of the portion, for who keeps one.
struct QuizToWird: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        if let left = model.wirdLeft {
            Button { model.openPage = min(model.worship.quran.page + 1, Mushaf.pages); model.tab = .mushaf } label: { QuizLinkLine(text: T("link_wird_left", T("quran_pages", model.number(left))), symbol: "book") }.buttonStyle(.plain).accessibilityIdentifier("quiz.wird")
        }
    }
}

// MARK: From a question to its verse

/// Holds the verse and its tafsir over the challenge; closing it leaves everything as it was.
struct QuizVerseHost: ViewModifier {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var links = QuizLinks.shared
    /// The place it lies over: the challenge, or the lessons.
    var over = AppTab.quiz
    func body(content: Content) -> some View {
        content.background {
            Color.clear.sheet(item: Binding(get: { model.tab == over ? links.verse : nil }, set: { links.verse = $0 }), onDismiss: { if let t = links.next { links.next = nil; model.reader = t } }) { v in
                TafsirView(index: v.id) { i in
                    // One page at a time: the mushaf opens when this sheet has gone.
                    if let m = model.mushaf { links.next = ReaderTarget(page: m.page(ofVerse: i), verse: i, look: true) }
                    links.verse = nil
                }
            }
        }
        .onChange(of: model.arrivals) { _, _ in links.next = nil; links.verse = nil }
    }
}

/// The verses behind the questions missed, each opening with its tafsir over the page.
struct QuizMissedVerses: View {
    @EnvironmentObject private var model: AppModel
    let result: QuizResult
    @State private var all = false
    var body: some View {
        let places = result.answers.filter { !$0.right && $0.question.restsOnVerse }.compactMap { $0.question.verse.flatMap(model.verseIndex) }
        let list = places.enumerated().filter { places.firstIndex(of: $0.element) == $0.offset }.map(\.element)
        if let m = model.mushaf, !list.isEmpty {
            GlassCard {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 13) {
                        SoftBadge(symbol: "book.pages", color: Ui.amber, size: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t: "link_verses_title").font(.headline).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                            Text(t: "link_verses_text").font(.caption).foregroundStyle(Ui.secondary)
                        }.fixedSize(horizontal: false, vertical: true)
                    }.padding(.bottom, 4)
                    ForEach(all ? list : Array(list.prefix(3)), id: \.self) { i in
                        if i != list.first { Divider() }
                        row(m, i)
                    }
                    if !all, list.count > 3 {
                        Button { withAnimation(.snappy) { all = true } } label: { Text(T("link_show_rest", model.number(list.count - 3))).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                    }
                }.multilineTextAlignment(.leading)
            }
        }
    }
    private func row(_ m: Mushaf, _ i: Int) -> some View {
        let v = m.verses[i]
        return Button { QuizLinks.shared.verse = .init(id: i) } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(quizArabic(v.text, model.prefs, scripture: true)).font(.custom(MushafFont.name, size: 20)).foregroundStyle(Ui.text).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
                HStack(spacing: 6) {
                    Text(m.surahs[v.sura - 1].title + " · " + model.number(v.aya)).font(.caption).foregroundStyle(Ui.secondary)
                    Spacer(minLength: 6)
                    Text(t: "link_read_verse").font(.caption.weight(.semibold)).foregroundStyle(Ui.mint)
                    Image(systemName: "chevron.forward").font(.caption2).foregroundStyle(Ui.mint).accessibilityHidden(true)
                }
            }.padding(.vertical, 6).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("quiz.missed.verse")
    }
}

/// After questions about a surah or one's memorisation: no grade, the verses to go back to, and the way back to the mushaf.
struct QuizMushafDone: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    let result: QuizResult, surah: Int?
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                QuizDoneCard(result: result, title: title)
                QuizMissedVerses(result: result)
                VStack(spacing: 10) {
                    Button(action: back) { Text(way).font(.headline).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 36) }.prominent().accessibilityIdentifier("quiz.back.mushaf")
                    Button { if let surah { model.askAbout(surah: surah, from: QuizLinks.shared.from) } else { model.askHifz() } } label: { Text(t: "link_more").font(.headline).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 36) }.buttonStyle(.glass).accessibilityIdentifier("quiz.more")
                    NavigationLink(value: QuizRoute.answers(result)) { Text(t: "quiz_answers").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 30).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background { BrandBackground() }
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
    }
    private var chapter: Mushaf.Surah? { surah.flatMap { n in model.mushaf.flatMap { $0.surahs.indices.contains(n - 1) ? $0.surahs[n - 1] : nil } } }
    private var title: String { chapter.map { T("h21_m_surah", $0.title) } ?? T("link_hifz_title") }
    /// The page to recite again: that of the first verse missed.
    private var weak: Int? { surah == nil ? result.answers.first { !$0.right }.flatMap { $0.question.verse.flatMap(model.verseIndex) }.flatMap { i in model.mushaf?.page(ofVerse: i) } : nil }
    private var way: String { chapter.map { T("link_read_surah", $0.title) } ?? weak.map { T("link_hifz_review", model.number($0)) } ?? T("memo_title_ios") }
    /// To the verse one came from, the surah's beginning, or the page to recite.
    private func back() {
        quiz.path = []; model.tab = .mushaf
        if let s = chapter, let m = model.mushaf {
            let v = QuizLinks.shared.from.flatMap { m.verses.indices.contains($0) && m.verses[$0].sura == s.number ? $0 : nil } ?? s.start
            model.record(quiet: true) { $0.quran.opened(s.number) }
            model.reader = ReaderTarget(page: m.page(ofVerse: v), verse: v)
        } else {
            UserDefaults.standard.set(QuranPart.hifz.rawValue, forKey: "quran.part")
            if let weak { model.prefs.mushafFlow = false; model.reader = ReaderTarget(page: weak, memorise: true) }
        }
    }
}

/// How many were right, without a grade.
struct QuizDoneCard: View {
    @EnvironmentObject private var model: AppModel
    @ScaledMetric(relativeTo: .title) private var size = 112.0
    let result: QuizResult, title: String
    var body: some View {
        GlassCard(tint: Madar.green) {
            VStack(spacing: 10) {
                ZStack {
                    Ring(value: Double(result.right) / Double(max(result.total, 1)), color: Madar.green, width: 9)
                    Text(T("day_of_five", model.number(result.right), model.number(result.total))).font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(Ui.text).lineLimit(1).minimumScaleFactor(0.5).padding(18)
                }.frame(width: min(size, 170), height: min(size, 170)).accessibilityElement(children: .ignore).accessibilityLabel(T("quiz_right_count", model.number(result.right), model.number(result.total)))
                Text(title).font(.title2.weight(.bold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                Text(t: result.right == result.total ? "quiz_practice_all" : "quiz_practice_left").font(.callout).foregroundStyle(Ui.secondary)
            }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
    }
}
