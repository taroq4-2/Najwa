import SwiftUI
import UIKit
import NajwaCore

// The challenge: a question for each day, tests in four levels, what was missed gone over again, and every answer with its
// source. No hasanat are counted for it and nobody is ranked: knowledge is for acting on.

extension AppModel {
    /// The civil day in the person's city, as the dua of the day counts it.
    var quizDay: CivilDate { CivilDate(now, in: prefs.city.timeZone) }
    /// Opens a "sura:aya" in the mushaf, over the page.
    func openQuizVerse(_ place: String) {
        let p = place.split(separator: ":").compactMap { Int($0) }
        guard p.count == 2 else { return }
        Task {
            await loadMushaf()
            guard let m = mushaf, m.surahs.indices.contains(p[0] - 1), (1...m.surahs[p[0] - 1].verses).contains(p[1]) else { return }
            let i = m.surahs[p[0] - 1].start + p[1] - 1
            reader = ReaderTarget(page: m.page(ofVerse: i), verse: i, look: true)
        }
    }
    /// None for a question that rests on no verse.
    func quizVerse(_ q: QuizQuestion) -> QuizVerseDoor? { q.verse.map { v in QuizVerseDoor(read: { self.readQuizVerse(v) }, mushaf: { self.openQuizVerse(v) }) } }
}

/// A calm press for the large cards.
struct QuizPress: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var still
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed && !still ? 0.98 : 1).opacity(configuration.isPressed ? 0.86 : 1).animation(still ? nil : .snappy(duration: 0.2), value: configuration.isPressed)
    }
}

/// A page of the challenge: the identity's paper, and a readable column on iPad.
struct QuizPage<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            VStack(spacing: 16) { content }.padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 30).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background { BrandBackground() }
    }
}

// MARK: The tab

struct QuizView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    @Environment(\.dynamicTypeSize) private var type
    @State private var chosen: QuizLevel?
    @State private var wide = false

    var body: some View {
        NavigationStack(path: $quiz.path) {
            let day = model.quizDay, streak = quiz.state.streak(day)
            QuizPage {
                hero(streak)
                if let p = model.prayerNow { QuizPrayerNote(prayer: p) }
                if let r = quiz.runs[.test] { waiting(r) }
                if let r = quiz.runs[.review] { waiting(r) }
                if let r = quiz.runs[.practice] { waiting(r) }
                if let r = quiz.runs[.family] { waiting(r) }
                if let r = quiz.runs[.mushaf] { waiting(r) }
                if let r = quiz.runs[.lesson] { waiting(r) }
                if let r = quiz.runs[.children] { waiting(r) }
                daily(day, streak)
                levels
                QuizFamilyCard()
                QuizKidsCard()
                if !quiz.state.missed.isEmpty, quiz.runs[.review] == nil { missed }
                if !quiz.state.tally.isEmpty, let goals = quiz.bank?.goals {
                    QuizMasteryCard(state: quiz.state, goals: goals, prefs: model.prefs).padding(.top, 8)
                }
                if !quiz.state.results.isEmpty { results }
                VStack(spacing: 6) {
                    Text(t: "quiz_motto").font(.footnote.weight(.medium)).foregroundStyle(Ui.text)
                    Text(t: "quiz_private").font(.caption).foregroundStyle(Ui.secondary)
                }
                .multilineTextAlignment(.center).padding(.horizontal, 12).padding(.top, 10)
            }
            .onGeometryChange(for: Bool.self) { $0.size.width >= 680 } action: { wide = $0 }
            .navigationTitle(T("tab_quiz")).navigationBarTitleDisplayMode(.inline)
            // On iPad the bar of the tabs stands where the title would; the page names itself in its first card.
            .toolbar { if UIDevice.current.userInterfaceIdiom == .pad { ToolbarItem(placement: .principal) { Color.clear.frame(width: 1, height: 1).accessibilityHidden(true) } } }
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button { model.tab = .learn } label: { Image(systemName: "chevron.backward") }.accessibilityLabel(T("tab_learn")).accessibilityIdentifier("quiz.close") } }
            // Back with a finger from the edge, as from any other page.
            .overlay(alignment: .leading) { Color.clear.frame(width: 16).contentShape(Rectangle()).gesture(DragGesture(minimumDistance: 24).onEnded { if abs($0.translation.width) > 70, abs($0.translation.width) > abs($0.translation.height) * 1.5 { model.tab = .learn } }).accessibilityHidden(true) }
            .navigationDestination(for: QuizRoute.self) { route in
                switch route {
                case .run(let kind): QuizRunView(kind: kind)
                case .result(let r): QuizResultView(given: r)
                case .practice(let r): QuizResultView(given: r, practice: true)
                case .answers(let r): QuizAnswersView(result: r)
                case .history: QuizHistoryView()
                case .topic(let t, let r): QuizTopicView(topic: t, done: r)
                case .family(let e): QuizFamilyEndView(end: e)
                case .shelf: QuizShelfView()
                case .paper(let id): QuizPaperView(id: id)
                case .mushaf(let r, let n): QuizMushafDone(result: r, surah: n)
                case .learnt(let r, let id): QuizLearnt(result: r, lesson: id)
                }
            }
            .sheet(item: $chosen) { QuizStartSheet(level: $0) }
        }
        .modifier(QuizVerseHost())
        .task { await quiz.load() }
        // Another page asked for from outside: the choices step aside.
        .onChange(of: model.arrivals) { _, _ in chosen = nil }
    }

    /// «وقل رب زدني علمًا», read from the mushaf itself, never typed.
    @ViewBuilder private func hero(_ streak: Int) -> some View {
        if let m = model.mushaf, m.surahs.count == 114, m.verses.indices.contains(m.surahs[19].start + 113) {
            QuizHero(state: quiz.state, prefs: model.prefs, streak: streak, verse: m.verses[m.surahs[19].start + 113].text.split(separator: " ").suffix(4).joined(separator: " "), place: citation(m.surahs[19], 114))
        } else { QuizHero(state: quiz.state, prefs: model.prefs, streak: streak) }
    }
    private func waiting(_ r: QuizRun) -> some View {
        Button { quiz.path = [.run(r.kind)] } label: {
            GlassCard(tint: Madar.green, interactive: true) {
                QuizResumeLine(title: r.heading(model.mushaf) ?? T(r.kind.waiting),
                               detail: [r.kind == .test ? r.level.title : r.kind == .practice ? r.question.topic.title : nil, T("quiz_question_of", model.number(r.at + 1), model.number(r.questions.count))].compactMap { $0 }.joined(separator: " · "),
                               done: r.answers.count, total: r.questions.count, stage: r.kind == .test ? r.level.stage : .adhan, prefs: model.prefs)
            }
        }.buttonStyle(QuizPress()).accessibilityIdentifier("quiz.resume." + r.kind.rawValue)
    }
    @ViewBuilder private func daily(_ day: CivilDate, _ streak: Int) -> some View {
        if let q = quiz.question(of: day) {
            let answered = quiz.state.daily[day.description]
            GlassCard {
                VStack(spacing: 14) {
                    QuizDailyFace(question: q, prefs: model.prefs, streak: streak, answered: answered)
                    if answered == nil {
                        Button { quiz.openDaily(day) } label: { Text(t: "quiz_daily_answer").font(.headline).frame(maxWidth: .infinity, minHeight: 32) }.inviting(model.prayerNow == nil).accessibilityIdentifier("quiz.daily")
                    } else { QuizToWird() }
                }
            }
        }
    }
    private var levels: some View {
        VStack(spacing: 12) {
            VStack(spacing: 3) {
                SectionTitle(key: "quiz_levels_title")
                if Locale.current.language.languageCode?.identifier != "ar" { Text(t: "quiz_arabic_note").font(.caption).foregroundStyle(Ui.secondary).frame(maxWidth: .infinity, alignment: .leading) }
            }
            let columns = type.isAccessibilitySize ? 1 : wide ? 4 : 2
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                ForEach(Array(stride(from: 0, to: 4, by: columns)), id: \.self) { row in
                    GridRow {
                        ForEach(QuizLevel.allCases[row..<min(row + columns, 4)]) { l in
                            Button { chosen = l } label: { QuizLevelCard(level: l, best: quiz.state.best(l), prefs: model.prefs) }.buttonStyle(QuizPress())
                                .accessibilityLabel(l.title).accessibilityValue(QuizLevelCard.spoken(quiz.state.best(l), model.prefs)).accessibilityHint(l.help).accessibilityIdentifier("quiz.level.\(l.rawValue)")
                        }
                    }
                }
            }
        }
        .padding(.top, 8)
    }
    private var missed: some View {
        Button { quiz.review() } label: {
            GlassCard(tint: Madar.gold, interactive: true) {
                HStack(spacing: 13) {
                    SoftBadge(symbol: "arrow.trianglehead.2.clockwise", color: Ui.amber, size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "quiz_review_title").font(.headline).foregroundStyle(Ui.text)
                        Text(T("quiz_review_text", model.number(quiz.state.missed.count))).font(.caption).foregroundStyle(Ui.secondary)
                    }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
                }
            }
        }.buttonStyle(QuizPress()).accessibilityIdentifier("quiz.mistakes")
    }
    private var results: some View {
        VStack(spacing: 10) {
            HStack {
                SectionTitle(key: "quiz_results_title")
                Button { quiz.path.append(.history) } label: { Text(t: "quiz_results_all").font(.footnote.weight(.semibold)).foregroundStyle(Ui.mint) }.buttonStyle(.glass).accessibilityIdentifier("quiz.history")
            }
            GlassCard { QuizResultList(list: Array(quiz.state.results.suffix(3).reversed())) }
            if !quiz.state.certificates.isEmpty { QuizShelfLink() }
        }
        .padding(.top, 8)
    }
}

/// Finished tests, the latest first, each opening its result and its certificate.
private struct QuizResultList: View {
    @EnvironmentObject private var model: AppModel
    let list: [QuizResult]
    var body: some View {
        VStack(spacing: 6) {
            ForEach(list) { r in
                NavigationLink(value: QuizRoute.result(r)) { QuizResultRow(result: r, prefs: model.prefs) }.buttonStyle(.plain)
                if r.id != list.last?.id { Divider() }
            }
        }
    }
}

private struct QuizHistoryView: View {
    @ObservedObject private var quiz = QuizModel.shared
    @State private var ask = false
    var body: some View {
        QuizPage {
            if !quiz.state.results.isEmpty { QuizProgressCard(results: quiz.state.results) }
            GlassCard { QuizResultList(list: quiz.state.results.reversed()) }
            Text(t: "quiz_private").font(.caption).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
            Button(role: .destructive) { ask = true } label: { Text(t: "quiz_erase").font(.footnote.weight(.semibold)).frame(minHeight: 44).contentShape(Rectangle()) }.accessibilityIdentifier("quiz.erase")
                .confirmationDialog(T("quiz_erase"), isPresented: $ask, titleVisibility: .visible) {
                    Button(T("quiz_erase"), role: .destructive) { quiz.restore(QuizState()) }
                } message: { Text(t: "quiz_erase_text") }
        }
        .navigationTitle(T("quiz_results_title")).navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Before a test

private struct QuizStartSheet: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @Environment(\.accessibilitySwitchControlEnabled) private var switched
    let level: QuizLevel
    @State private var nothing = false
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    VStack(spacing: 4) {
                        QuizOrbits(orbits: QuizLevel.allCases.filter { $0 <= level }, lit: Set(QuizLevel.allCases.filter { $0 <= level }), tint: level.color, glides: true).frame(width: 104, height: 104).padding(.top, -26)
                        Text(level.title).font(.system(.title, weight: .bold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                        Text(level.help).font(.subheadline).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
                    }
                    QuizPills(title: "quiz_count_title", values: [10, 20].map { n in let t = T("quiz_count_\(n)", model.number(n)); return (n, t, t) }, choice: $quiz.state.count)
                    VStack(alignment: .leading, spacing: 8) {
                        QuizPills(title: "quiz_time_title", values: [0, 20, 30, 45].map { s in s == 0 ? (0, T("quiz_time_none"), T("quiz_time_none")) : (s, T("quiz_time_s", model.number(s)), T("seconds_ios", model.number(s))) }, choice: $quiz.state.seconds)
                        // Nobody who listens or moves by switches is hurried.
                        if spoken || switched { Text(t: "quiz_time_voiceover").font(.caption).foregroundStyle(Ui.secondary) }
                    }
                    QuizTopics(topics: $quiz.state.topics)
                    if !model.worship.quran.memo.isEmpty { Text(t: "link_hifz_first").font(.caption).foregroundStyle(Ui.secondary).frame(maxWidth: .infinity, alignment: .leading) }
                    if let n = quiz.available(level, mushaf: model.mushaf != nil), n < quiz.state.count { note("tray", T("quiz_available", model.number(n))) }
                    if quiz.runs[.test] != nil { note("arrow.triangle.swap", T("quiz_replaces")) }
                    if nothing { note("questionmark.circle", T("quiz_none")) }
                }
                .padding(.horizontal, 22).padding(.bottom, 24).frame(maxWidth: 620).frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
            .background { BrandBackground() }
            .safeAreaInset(edge: .bottom) {
                Button(action: start) {
                    HStack(spacing: 9) {
                        if quiz.preparing { ProgressView().tint(.white) }
                        Text(t: quiz.preparing ? "quiz_preparing" : "quiz_start").font(.headline)
                    }.frame(maxWidth: .infinity, minHeight: 38)
                }
                .prominent().allowsHitTesting(!quiz.preparing).accessibilityIdentifier("quiz.start").quizFoot()
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
            .onChange(of: quiz.state.topics) { _, _ in nothing = false; Haptic.tap(model.prefs.haptics) }
            .onChange(of: [quiz.state.count, quiz.state.seconds]) { _, _ in Haptic.tap(model.prefs.haptics) }
        }
        .presentationDetents([.fraction(0.86), .large]).presentationDragIndicator(.visible)
    }
    private func start() {
        Task {
            await model.loadMushaf()
            if await quiz.begin(level, mushaf: model.mushaf) { dismiss() } else { nothing = true }
        }
    }
    private func note(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol).font(.footnote).foregroundStyle(Ui.amber).frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: One question at a time

struct QuizRunView: View {
    private enum Focus { case question, verdict }
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.accessibilityVoiceOverEnabled) private var spoken
    @Environment(\.accessibilitySwitchControlEnabled) private var switched
    @AccessibilityFocusState private var focus: Focus?
    let kind: QuizRun.Kind
    @State private var asking = false
    @State private var visible = false
    /// The last question stays drawn while the page turns to the result.
    @State private var last: QuizRun?

    var body: some View {
        ZStack {
            BrandBackground()
            if let run = quiz.runs[kind] ?? last { page(run) }
        }
        .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button { if kind == .daily { quiz.end(kind); quiz.path = [] } else { asking = true } } label: { Image(systemName: "xmark") }
                    .accessibilityLabel(T(kind == .daily ? "common_close" : "quiz_leave")).accessibilityIdentifier("quiz.leave")
                    .confirmationDialog(T(kind == .practice || kind == .family ? "quiz_stop_title" : "quiz_leave_title"), isPresented: $asking, titleVisibility: .visible) {
                        Button(T("quiz_leave_later")) { quiz.path = [] }
                        Button(T(kind == .practice || kind == .family ? "quiz_stop_end" : "quiz_leave_end"), role: .destructive) { quiz.end(kind); quiz.path = [] }
                        Button(T("quiz_leave_stay"), role: .cancel) {}
                    } message: { Text(t: "quiz_leave_text") }
            }
        }
        .onAppear { last = quiz.runs[kind] ?? last; visible = true; clock() }
        .onDisappear { visible = false; quiz.pause(kind) }
        .onChange(of: quiz.runs[kind]) { _, r in if let r { last = r } }
        // No time runs while the app is put away, or while leaving is being asked about.
        .onChange(of: phase) { _, _ in clock() }
        .onChange(of: asking) { _, _ in clock() }
        // The adhan was called, or the prayer has ended.
        .onChange(of: model.prayerNow?.event) { _, _ in clock() }
        .onChange(of: model.tab) { _, _ in clock() }
        .onChange(of: spoken || switched) { _, _ in quiz.pause(kind); clock() }
        .task(id: quiz.deadline) {
            guard let end = quiz.deadline else { return }
            try? await Task.sleep(for: .seconds(max(end.timeIntervalSinceNow, 0)))
            if !Task.isCancelled, quiz.deadline == end { choose(nil) }
        }
    }
    private var title: String {
        switch kind { case .test: (quiz.runs[kind] ?? last)?.level.title ?? T("tab_quiz"); case .review: T("quiz_review_title"); case .daily: T("quiz_daily_title"); case .practice: (quiz.runs[kind] ?? last)?.question.topic.title ?? T("tab_quiz"); case .family: T("quiz_family_title"); case .mushaf, .lesson, .children: (quiz.runs[kind] ?? last)?.heading(model.mushaf) ?? T("tab_quiz") }
    }
    /// Time runs only for a question that is really in front of the person, and never for who listens to it.
    private func clock() {
        if visible, model.tab == .quiz, phase == .active, !asking, model.prayerNow == nil { quiz.resume(kind, limited: !spoken && !switched) } else { quiz.pause(kind) }
    }

    private func page(_ run: QuizRun) -> some View {
        VStack(spacing: 0) {
            if let names = run.players { QuizFamilyStrip(run: run, names: names, prefs: model.prefs) } else if kind != .daily { head(run) }
            ZStack {
                ScrollViewReader { proxy in
                    ScrollView {
                        if let p = model.prayerNow { QuizPrayerNote(prayer: p) { if kind == .daily { quiz.end(kind) }; quiz.path = [] }.padding(.horizontal, 18).padding(.top, 8).frame(maxWidth: 720) }
                        question(run).padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 26).frame(maxWidth: 720).frame(maxWidth: .infinity)
                    }
                    .onChange(of: run.answer) { _, a in if a != nil { reveal(proxy) } }
                }
                .id(run.at)
                .transition(still ? .opacity : .push(from: .trailing))
            }
        }
        .safeAreaInset(edge: .bottom) {
            if run.answer != nil {
                Button { advance() } label: { Text(onward(run)).font(.headline).frame(maxWidth: .infinity, minHeight: 38) }
                    .prominent().keyboardShortcut(.defaultAction)
                    .padding(.horizontal, 18).padding(.vertical, 8).frame(maxWidth: 720).accessibilityIdentifier(run.isLast ? "quiz.finish" : "quiz.next")
                    .transition(still ? .opacity : .move(edge: .bottom).combined(with: .opacity))
            }
        }
    }
    /// The way on: in a family, it names the one the phone goes to.
    private func onward(_ run: QuizRun) -> String {
        if let names = run.players, !run.isLast { return T("quiz_family_turn", QuizFamily.name(names, (run.at + 1) % names.count, model.prefs)) }
        return T(kind == .daily ? "mushaf_done" : run.isLast ? "quiz_see_result" : "quiz_next")
    }
    /// Missed before, and here again after a while.
    private func returned(_ q: QuizQuestion) -> Bool { (kind == .test || kind == .practice) && quiz.state.missed.contains { $0.id == q.id } }
    private func head(_ run: QuizRun) -> some View {
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(T("quiz_question_of", model.number(run.at + 1), model.number(run.questions.count))).font(.footnote.weight(.semibold)).foregroundStyle(Ui.text).contentTransition(.numericText())
                    Spacer(minLength: 6)
                    Label(model.number(run.answers.count(where: \.right)), systemImage: "checkmark").font(.footnote.weight(.semibold)).foregroundStyle(Ui.mint).labelIconToTitleSpacing(4)
                }.accessibilityHidden(true)
                QuizSteps(marks: run.questions.indices.map { run.answers.indices.contains($0) ? run.answers[$0].right : nil }, at: run.at, prefs: model.prefs)
            }
            if let end = quiz.deadline { QuizTimer(deadline: end, total: run.seconds, prefs: model.prefs).transition(.opacity) }
        }
        .padding(.horizontal, 20).padding(.vertical, 8).frame(minHeight: 52).frame(maxWidth: 720)
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }
    private func question(_ run: QuizRun) -> some View {
        let q = run.question, a = run.answer, back = returned(q)
        return VStack(spacing: 12) {
            QuizQuestionCard(question: q, prefs: model.prefs, back: back).accessibilityFocused($focus, equals: .question).padding(.bottom, 4)
            ForEach(q.options.indices, id: \.self) { i in
                let said = verdict(i, q, a)
                Button { choose(i) } label: { QuizOption(index: i, text: q.options[i], scripture: q.scripture == true, verdict: said, prefs: model.prefs) }
                    .buttonStyle(QuizPress()).allowsHitTesting(a == nil).accessibilityRespondsToUserInteraction(a == nil)
                    .keyboardShortcut(KeyEquivalent(Character(String(i + 1))), modifiers: [])
                    .accessibilityLabel(QuizOption.spoken(i, q.options[i], model.prefs)).accessibilityValue(said.key.map { T($0) } ?? "").accessibilityIdentifier("quiz.option.\(i)")
            }
            if let a {
                GlassCard(tint: a.right ? Madar.green : Madar.gold) {
                    VStack(spacing: 14) {
                        QuizVerdict(answer: a, prefs: model.prefs, turn: run.at, back: back).accessibilityFocused($focus, equals: .verdict)
                        QuizSource(question: q, prefs: model.prefs, open: model.quizVerse(q))
                    }
                }
                .padding(.top, 4).id("verdict")
                .transition(still ? .opacity : .offset(y: 24).combined(with: .opacity))
            }
        }
    }
    private func verdict(_ i: Int, _ q: QuizQuestion, _ a: QuizAnswer?) -> QuizOption.Verdict {
        guard let a else { return .waiting }
        if i == q.answer { return a.right ? .rightChosen : .right }
        return i == a.chosen ? .wrong : .other
    }

    private func choose(_ i: Int?) {
        guard let run = quiz.runs[kind], run.answer == nil else { return }
        withAnimation(still ? .easeOut(duration: 0.15) : .snappy(duration: 0.4)) { quiz.answer(kind, i) }
        // Found: a glad touch. Missed: a light one, never a buzz of fault.
        if i == run.question.answer { Haptic.done(model.prefs.haptics) } else { Haptic.tap(model.prefs.haptics) }
    }
    /// The verdict and its source come into sight, and VoiceOver moves to them.
    private func reveal(_ proxy: ScrollViewProxy) {
        Task {
            try? await Task.sleep(for: .milliseconds(380))
            withAnimation(still ? nil : .smooth(duration: 0.55)) { proxy.scrollTo("verdict", anchor: type.isAccessibilitySize ? .top : .bottom) }
            focus = .verdict
        }
    }
    private func advance() {
        // A touch at each step, and a firmer one at the end of the way.
        if quiz.runs[kind]?.isLast == true, kind != .daily { Haptic.step(model.prefs.haptics) } else { Haptic.tap(model.prefs.haptics) }
        withAnimation(still ? .easeOut(duration: 0.15) : .smooth(duration: 0.45)) { quiz.next(kind) }
        guard quiz.runs[kind] != nil else { return }
        clock()
        Task { try? await Task.sleep(for: .milliseconds(500)); focus = .question }
    }
}

// MARK: The result

struct QuizResultView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    let given: QuizResult
    var practice = false
    /// As kept, with the name written since.
    private var result: QuizResult { quiz.state.results.first { $0.id == given.id } ?? given }
    /// The certificate for all four levels, when this test was the last one it waited for.
    private var whole: QuizCompletion? { quiz.state.completions.last { c in c.steps.max { $0.date < $1.date }?.result == given.id } }

    var body: some View {
        let r = result
        QuizPage {
            QuizScore(result: r, prefs: model.prefs, practice: practice)
            if !practice, let whole { QuizLinkCard(route: .paper(whole.id), symbol: "seal.fill", title: T("quiz_all_title"), detail: T("quiz_all_ready"), color: Ui.goldInk, tint: Madar.gold).accessibilityIdentifier("quiz.whole") }
            if !practice, r.passed { QuizCertificateCard(given: .test(r)) }
            QuizLinkCard(route: .answers(r), symbol: "text.book.closed.fill", title: T("quiz_answers"), detail: T("quiz_right_count", model.number(r.right), model.number(r.total))).accessibilityIdentifier("quiz.answers")
            QuizMissedVerses(result: r)
            VStack(spacing: 10) {
                if !practice {
                    Button { Task { await model.loadMushaf(); _ = await quiz.begin(r.level, mushaf: model.mushaf) } } label: {
                        HStack(spacing: 9) { if quiz.preparing { ProgressView().tint(.white) }; Text(t: quiz.preparing ? "quiz_preparing" : "quiz_again").font(.headline) }.frame(maxWidth: .infinity, minHeight: 36)
                    }.inviting(model.prayerNow == nil).allowsHitTesting(!quiz.preparing).accessibilityIdentifier("quiz.again")
                }
                if !quiz.state.missed.isEmpty {
                    Button { quiz.review() } label: { Text(t: "quiz_review_title").font(.headline).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 36) }.buttonStyle(.glass).accessibilityIdentifier("quiz.result.review")
                }
            }.padding(.top, 4)
            // Not passed yet: the way on comes first, then a record of having taken part.
            if !practice, !r.passed {
                Text(T("quiz_pass_note", quizPercent(60, model.prefs))).font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
                QuizCertificateCard(given: .test(r))
            }
            Text(t: "quiz_motto").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).padding(.horizontal, 12).padding(.top, 6)
        }
        .navigationTitle(T(practice ? "quiz_review_title" : "quiz_result_title")).navigationBarTitleDisplayMode(.inline)
    }
}

/// Every question of a test with what was chosen, what is right, and its source.
private struct QuizAnswersView: View {
    @EnvironmentObject private var model: AppModel
    let result: QuizResult
    @State private var missedOnly = false
    var body: some View {
        let list = Array(result.answers.enumerated()).filter { !missedOnly || !$0.element.right }
        ScrollView {
            LazyVStack(spacing: 14) {
                if result.right > 0, result.right < result.total {
                    Toggle(T("quiz_answers_missed"), isOn: $missedOnly).font(.subheadline.weight(.medium)).tint(Ui.solid).padding(.horizontal, 6).frame(minHeight: 44)
                }
                ForEach(list, id: \.element.question.id) { i, a in
                    GlassCard { QuizAnswerCard(index: i, answer: a, prefs: model.prefs, open: model.quizVerse(a.question)) }
                }
            }
            .padding(.horizontal, 18).padding(.top, 6).padding(.bottom, 30).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background { BrandBackground() }
        .navigationTitle(T("quiz_answers")).navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Home

/// Today's question on the home page: waiting, or answered, and the days in a row.
struct QuizDailyCard: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    var body: some View {
        let day = model.quizDay, answered = quiz.state.daily[day.description]
        ZStack {
            if let q = quiz.question(of: day) {
                Button {
                    // A test on the way is not lost: it waits in the tab.
                    if answered == nil { quiz.openDaily(day) }
                    model.tab = .quiz
                } label: {
                    GlassCard(padding: 14, interactive: true) {
                        if answered == nil, model.prayerNow != nil { QuizPrayerLine() } else { QuizDailyLine(question: q, prefs: model.prefs, streak: quiz.state.streak(day), answered: answered) }
                    }
                }.buttonStyle(QuizPress()).accessibilityIdentifier("home.quiz")
            }
        }
        .task { await quiz.load() }
    }
}
