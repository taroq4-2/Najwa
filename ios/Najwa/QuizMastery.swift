import SwiftUI
import NajwaCore

// What is known of each subject at each level, from the answers this phone remembers, and practice where it is wanted.

/// The six subjects on the challenge's page: each with its four levels, opening its own page.
struct QuizMasteryCard: View {
    let state: QuizState, goals: [QuizTopic: [Int]], prefs: Preferences
    var body: some View {
        let all = state.mastery(goals)
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                SectionTitle(key: "quiz_strengths_title")
                Text(t: "quiz_strengths_hint").font(.caption).foregroundStyle(Ui.secondary)
            }
            GlassCard(padding: 14) {
                VStack(spacing: 4) {
                    ForEach(QuizTopic.allCases) { t in
                        let known = all[t] ?? [], goal = goals[t] ?? [], sum = known.reduce(0, +), most = goal.reduce(0, +), asked = state.tally[t.rawValue]?.last ?? 0
                        NavigationLink(value: QuizRoute.topic(t, nil)) {
                            HStack(spacing: 12) {
                                SoftBadge(symbol: t.symbol, color: asked == 0 ? Ui.secondary : Ui.mint, size: 36)
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(alignment: .firstTextBaseline) {
                                        Text(t.title).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                                        Spacer(minLength: 6)
                                        Text(asked == 0 ? T("quiz_topic_waiting") : T("day_of_five", NajwaFormat.number(sum, prefs), NajwaFormat.number(most, prefs))).font(.caption).foregroundStyle(Ui.secondary)
                                    }
                                    QuizLevelBars(known: known, goals: goal)
                                }
                                Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
                            }
                            .frame(minHeight: 52).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(t.title).accessibilityAddTraits(.isButton)
                        .accessibilityValue(asked == 0 ? T("quiz_topic_waiting") : T("quiz_known_of", NajwaFormat.number(sum, prefs), NajwaFormat.number(most, prefs))).accessibilityIdentifier("quiz.topic." + t.rawValue)
                        if t != QuizTopic.allCases.last { Divider() }
                    }
                }
            }
        }
        .multilineTextAlignment(.leading)
    }
}

/// Four short bars, one for each level in its own colour, in the order of the levels.
struct QuizLevelBars: View {
    let known: [Int], goals: [Int]
    var body: some View {
        HStack(spacing: 4) {
            ForEach(QuizLevel.allCases.filter { goals.indices.contains($0.rawValue - 1) && known.indices.contains($0.rawValue - 1) }) { l in
                let n = known[l.rawValue - 1]
                StageBar(value: Double(n) / Double(max(goals[l.rawValue - 1], 1)), color: n == 0 ? .clear : l.color, track: l.color.opacity(0.17), height: 5, dot: false)
            }
        }
    }
}

/// One subject: how far each level is known, and practice in it without time or grade.
struct QuizTopicView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    let topic: QuizTopic
    /// The practice just finished, when coming from it.
    let done: QuizResult?
    @State private var full = false
    @State private var nothing = false
    @State private var chosen: QuizLevel?

    var body: some View {
        let all = quiz.bank?.goals ?? [:], goals = all[topic] ?? [], known = quiz.state.mastery(all)[topic] ?? [], next = QuizState.nextLevel(known, of: goals)
        QuizPage {
            if let done { finished(done) }
            head(known, goals, next)
            VStack(spacing: 10) {
                SectionTitle(key: "quiz_levels_title")
                ForEach(QuizLevel.allCases.filter { goals.indices.contains($0.rawValue - 1) && goals[$0.rawValue - 1] > 0 }) { l in row(l, known[l.rawValue - 1], goals[l.rawValue - 1]) }
            }.padding(.top, 8)
            Text(t: "quiz_mastery_how").font(.footnote).foregroundStyle(Ui.secondary).lineSpacing(3).multilineTextAlignment(.center).padding(.horizontal, 12).padding(.top, 6)
        }
        .navigationTitle(topic.title).navigationBarTitleDisplayMode(.inline)
        .task { await quiz.load() }
        .onAppear { withAnimation(still ? nil : .smooth(duration: 1).delay(0.15)) { full = true } }
    }

    private func finished(_ r: QuizResult) -> some View {
        GlassCard(tint: Madar.green) {
            VStack(spacing: 12) {
                HStack(spacing: 13) {
                    SoftBadge(symbol: "checkmark.seal.fill", size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "quiz_practised").font(.headline).foregroundStyle(Ui.text)
                        Text(T("quiz_right_count", model.number(r.right), model.number(r.total))).font(.subheadline).foregroundStyle(Ui.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.accessibilityElement(children: .combine).accessibilityIdentifier("quiz.practised")
                QuizAnswersLink(result: r)
            }
        }
    }
    private func head(_ known: [Int], _ goals: [Int], _ next: QuizLevel) -> some View {
        let palette = WidgetPalette(light: scheme == .light), accent = palette.accent(.adhan), tally = quiz.state.tally[topic.rawValue] ?? [0, 0]
        let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
        return VStack(alignment: .leading, spacing: 14) {
            line {
                VStack(alignment: .leading, spacing: 5) {
                    Image(systemName: topic.symbol).font(.title3.weight(.semibold)).foregroundStyle(accent).accessibilityHidden(true)
                    Text(topic.title).font(.system(.title, weight: .bold)).foregroundStyle(palette.text).accessibilityAddTraits(.isHeader)
                    Text(known.allSatisfy { $0 == 0 } ? T("quiz_mastery_new") : T("quiz_known_of", model.number(known.reduce(0, +)), model.number(goals.reduce(0, +)))).font(.subheadline.weight(.medium)).foregroundStyle(palette.text)
                    if tally.last ?? 0 > 0 { Text(T("quiz_right_count", model.number(tally.first ?? 0), model.number(tally.last ?? 0))).font(.caption).foregroundStyle(palette.secondary) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                QuizOrbits(lit: Set(QuizLevel.allCases.filter { l in known.indices.contains(l.rawValue - 1) && QuizState.wellKnown(known[l.rawValue - 1], of: goals[l.rawValue - 1]) }), glides: true).frame(width: 122, height: 122)
            }
            VStack(spacing: 7) {
                Button { practise(next) } label: { wait(quiz.preparing && chosen == next, "quiz_practise").font(.headline).frame(maxWidth: .infinity, minHeight: 36) }.prominent().allowsHitTesting(!quiz.preparing).accessibilityIdentifier("quiz.practise")
                Text(T("quiz_practise_text", next.title)).font(.caption).foregroundStyle(palette.secondary).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity)
            if nothing { Label(T("quiz_none"), systemImage: "questionmark.circle").font(.footnote).foregroundStyle(Ui.amber) }
        }
        .multilineTextAlignment(.leading).padding(.horizontal, 20).padding(.vertical, 18).quizSky(.adhan, radius: 32)
    }
    private func row(_ l: QuizLevel, _ n: Int, _ goal: Int) -> some View {
        Button { practise(l) } label: {
            GlassCard(radius: 22, padding: 14, interactive: true) {
                HStack(spacing: 13) {
                    if !type.isAccessibilitySize { QuizOrbits(orbits: QuizLevel.allCases.filter { $0 <= l }, lit: QuizState.wellKnown(n, of: goal) ? Set(QuizLevel.allCases.filter { $0 <= l }) : [], tint: l.color).frame(width: 62, height: 62).padding(-5) }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(l.title).font(.headline).foregroundStyle(Ui.text)
                            Spacer(minLength: 4)
                            Text(t: standing(n, goal)).font(.caption.weight(.semibold)).foregroundStyle(n == 0 ? Ui.secondary : l.color)
                        }
                        StageBar(value: full ? Double(n) / Double(goal) : 0, color: n == 0 ? .clear : l.color, track: l.color.opacity(0.17), height: 5, dot: false)
                        Text(n == 0 ? T("quiz_practise_level") : T("quiz_known_of", model.number(n), model.number(goal))).font(.caption).foregroundStyle(Ui.secondary)
                    }
                    ZStack {
                        if quiz.preparing, chosen == l { ProgressView() } else { Image(systemName: "play.fill").font(.footnote).foregroundStyle(l.color) }
                    }.frame(width: 36, height: 36).background(l.color.opacity(0.12), in: Circle())
                }
            }
        }
        .buttonStyle(QuizPress()).allowsHitTesting(!quiz.preparing)
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityLabel(l.title).accessibilityHint(T("quiz_practise_level"))
        .accessibilityValue(T(standing(n, goal)) + " · " + T("quiz_known_of", model.number(n), model.number(goal))).accessibilityIdentifier("quiz.practise.\(l.rawValue)")
    }
    private func standing(_ n: Int, _ goal: Int) -> String { n == 0 ? "quiz_mastery_new" : QuizState.wellKnown(n, of: goal) ? "quiz_mastery_good" : n * 5 >= goal * 2 ? "quiz_mastery_half" : "quiz_mastery_some" }
    private func wait(_ on: Bool, _ key: String) -> some View { HStack(spacing: 9) { if on { ProgressView().tint(.white) }; Text(t: on ? "quiz_preparing" : key) } }
    private func practise(_ l: QuizLevel) {
        nothing = false; chosen = l
        Task { await model.loadMushaf(); if await !quiz.practise(topic, l, mushaf: model.mushaf) { nothing = true } }
    }
}

/// The way to the questions just answered, with their answers and sources.
struct QuizAnswersLink: View {
    let result: QuizResult
    var body: some View {
        NavigationLink(value: QuizRoute.answers(result)) {
            Label(T("quiz_answers"), systemImage: "text.book.closed.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).lineLimit(2).minimumScaleFactor(0.8).frame(maxWidth: .infinity, minHeight: 46)
                .background(Ui.mint.opacity(0.11), in: RoundedRectangle(cornerRadius: 15, style: .continuous)).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("quiz.answers")
    }
}

extension QuizRun.Kind {
    /// What a card says of it while it waits.
    var waiting: String { switch self { case .review: "quiz_resume_review"; case .practice: "quiz_practise_resume"; case .family: "quiz_family_resume"; default: "quiz_resume_title" } }
}
