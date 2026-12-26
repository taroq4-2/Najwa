import SwiftUI
import NajwaCore

// The challenge and «بصيرة» together: from a question to its lesson and its page, from a lesson to its questions, and a child's own ten.

/// Under a source: the page it was taken from, and the lesson that explains it.
struct QuizWayOn: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.openURL) private var openURL
    let question: QuizQuestion
    var body: some View {
        if let page = question.page {
            Button { openURL(page) } label: { line(T("quiz_open_page"), "arrow.up.forward.square") }.buttonStyle(.plain).accessibilityHint(T("learn_open_page")).accessibilityIdentifier("quiz.page")
        }
        // Already reading that very lesson: the way back is at the end.
        if let id = question.lesson, QuizModel.shared.runs[.lesson]?.lesson != id {
            Button { model.readLesson(id) } label: { line(T("learn_lesson_open"), "graduationcap") }.buttonStyle(.plain).accessibilityIdentifier("quiz.lesson")
        }
    }
    private func line(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 46)
            .background(Ui.mint.opacity(0.11), in: RoundedRectangle(cornerRadius: 15, style: .continuous)).contentShape(Rectangle())
    }
}

/// Ten easy questions for a child, without time or grade.
struct QuizKidsCard: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    var body: some View {
        if quiz.runs[.children] == nil || model.tab == .learn {
            Button { if quiz.runs[.children] != nil { quiz.path = [.run(.children)]; model.tab = .quiz } else { model.askAbout(lesson: nil) } } label: {
                GlassCard(tint: Madar.gold, interactive: true) {
                    HStack(spacing: 13) {
                        SoftBadge(symbol: "star.fill", color: Ui.amber, size: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t: "quiz_kids_title").font(.headline).foregroundStyle(Ui.text)
                            Text(t: "quiz_kids_text").font(.caption).foregroundStyle(Ui.secondary)
                        }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
                    }
                }
            }
            .buttonStyle(QuizPress()).disabled(quiz.preparing).accessibilityIdentifier("quiz.kids")
            .task { await quiz.load() }
        }
    }
}

/// Three stars over the emblem: one is lit for every beginning, all of them when nearly all was right.
struct QuizStars: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @ScaledMetric(relativeTo: .title) private var size = 44.0
    let lit: Int
    @State private var shown = 0
    var body: some View {
        HStack(alignment: .bottom, spacing: 10) {
            ForEach(0..<3, id: \.self) { i in
                let on = i < (still ? lit : shown), big = i == 1
                Image(systemName: on ? "star.fill" : "star").font(.system(size: min(size, 72) * (big ? 1.3 : 1))).foregroundStyle(on ? AnyShapeStyle(LinearGradient(colors: [Madar.gold, Ui.amber], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Ui.border))
                    .scaleEffect(on || still ? 1 : 0.8).padding(.bottom, big ? 12 : 0)
            }
        }
        .onAppear {
            guard !still else { return }
            for i in 0..<lit { withAnimation(.spring(duration: 0.5, bounce: 0.45).delay(0.25 + Double(i) * 0.28)) { shown = i + 1 } }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(T("quiz_kids_stars", NajwaFormat.number(lit, SettingsStore.load())))
    }
    static func of(_ r: QuizResult) -> Int { r.percent >= 90 ? 3 : r.percent >= 60 ? 2 : 1 }
}

/// After questions about a lesson, or a child's ten: no grade, what is worth reading again, and the way on.
struct QuizLearnt: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var learn = LearnModel.shared
    let result: QuizResult, lesson: String?
    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if lesson == nil { child } else { QuizDoneCard(result: result, title: title) }
                QuizMissedVerses(result: result)
                VStack(spacing: 10) {
                    if let lesson {
                        Button { model.readLesson(lesson) } label: { Text(t: "learn_back_lesson").font(.headline).frame(maxWidth: .infinity, minHeight: 36) }.prominent().accessibilityIdentifier("quiz.back.lesson")
                        if (QuizModel.shared.bank?.about(lesson).count ?? 0) > result.total { more } else if let next = learn.library?.after(lesson) {
                            Button { model.readLesson(next.id) } label: { Text(T("learn_after") + ": " + next.title).font(.headline).foregroundStyle(Ui.mint).multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("quiz.next.lesson")
                        }
                    } else {
                        Button { model.askAbout(lesson: nil) } label: { Text(t: "quiz_kids_again").font(.headline).frame(maxWidth: .infinity, minHeight: 36) }.prominent().accessibilityIdentifier("quiz.kids.again")
                    }
                    NavigationLink(value: QuizRoute.answers(result)) { Text(t: "quiz_answers").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("quiz.answers")
                }
            }
            .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 30).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background { BrandBackground() }
        .navigationTitle(lesson == nil ? T("quiz_kids_title") : T("tab_learn")).navigationBarTitleDisplayMode(.inline)
        .task { if lesson != nil { await learn.load() } }
    }
    private var title: String { lesson.flatMap { learn.library?.lesson($0)?.title } ?? T("tab_learn") }
    private var more: some View {
        Button { model.askAbout(lesson: lesson) } label: { Text(t: "link_more").font(.headline).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("quiz.more")
    }
    private var child: some View {
        GlassCard(tint: Madar.gold) {
            VStack(spacing: 12) {
                QuizStars(lit: QuizStars.of(result)).padding(.top, 6)
                Text(t: "quiz_kids_end_\(QuizStars.of(result))").font(.title2.weight(.bold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                Text(T("quiz_right_count", model.number(result.right), model.number(result.total))).font(.callout).foregroundStyle(Ui.secondary)
            }.multilineTextAlignment(.center).frame(maxWidth: .infinity)
        }
    }
}

/// Under today's question at home, for who has begun: the lesson that comes next.
struct LearnHomeLine: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var learn = LearnModel.shared
    var body: some View {
        ZStack {
            if learn.state.last != nil, let l = learn.library?.next(learn.state) {
                Button { model.readLesson(l.id) } label: {
                    GlassCard(padding: 14, interactive: true) {
                        HStack(spacing: 13) {
                            SoftBadge(symbol: "graduationcap.fill", color: Ui.amber)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(t: learn.state.done[learn.state.last ?? ""] == nil ? "learn_continue" : "learn_next").font(.caption.weight(.semibold)).foregroundStyle(Ui.goldInk)
                                Text(quizArabic(l.title, model.prefs)).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text).lineLimit(2)
                            }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
                        }
                    }
                }.buttonStyle(QuizPress()).accessibilityElement(children: .combine).accessibilityIdentifier("home.learn")
            }
        }
        // Only who learns here waits for the lessons to be read.
        .task(id: learn.state.last == nil) { if learn.state.last != nil { await learn.load() } }
    }
}

/// «بصيرة» in the settings' search.
struct LearnSearchRow: View {
    let open: () -> Void
    static func matches(_ wanted: String, _ terms: [String]) -> Bool {
        let text = NajwaFormat.searchKey(["tab_learn", "learn_kicker", "learn_doors"].flatMap { [T($0), SettingsPage.english($0)] }.joined(separator: " ") + " بصيرة تعلم تعليم دروس درس دين فقه توحيد انبياء سيرة learn lesson islam")
        return text.contains(wanted) || !terms.isEmpty && terms.allSatisfy { SettingsPage.found($0, in: text) }
    }
    var body: some View { SearchedPlace(symbol: "graduationcap.fill", title: T("tab_learn"), text: T("new_learn_text"), id: "tool.tab_learn", open: open) }
}
