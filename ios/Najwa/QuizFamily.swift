import SwiftUI
import NajwaCore

// The family's challenge: two to four people on one phone, in turns, each with as many questions of the same level. It is
// counted for nobody's results, and it ends with what everyone gained.

extension QuizFamily {
    /// The name written, or the person's place among them.
    static func name(_ names: [String], _ i: Int, _ prefs: Preferences) -> String {
        let n = names.indices.contains(i) ? names[i].trimmingCharacters(in: .whitespacesAndNewlines) : ""
        return n.isEmpty ? T("quiz_family_player", NajwaFormat.number(i + 1, prefs)) : n
    }
    /// Each person's colour among the identity's four, as the orbits have them.
    static func color(_ i: Int) -> Color { QuizLevel.allCases[i % 4].color }
}

/// A finished family challenge: who played, and every answer in the order it was given.
struct QuizFamilyEnd: Hashable { let players: [String], result: QuizResult }

/// The way in, among the levels.
struct QuizFamilyCard: View {
    @EnvironmentObject private var model: AppModel
    @State private var open = false
    var body: some View {
        Button { open = true } label: {
            GlassCard(interactive: true) {
                HStack(spacing: 13) {
                    SoftBadge(symbol: "person.3.fill", size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "quiz_family_title").font(.headline).foregroundStyle(Ui.text)
                        Text(t: "quiz_family_text").font(.caption).foregroundStyle(Ui.secondary)
                    }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(QuizPress()).accessibilityIdentifier("quiz.family")
        .sheet(isPresented: $open) { QuizFamilySheet() }
        // Another page asked for from outside: the choices step aside.
        .onChange(of: model.arrivals) { _, _ in open = false }
    }
}

struct QuizFamilySheet: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @State private var people = 2
    @State private var names = ["", "", "", ""]
    @State private var level = QuizLevel.easy
    @State private var each = 5
    @State private var nothing = false
    @FocusState private var typing: Int?
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    VStack(spacing: 4) {
                        // An orbit for each person.
                        QuizOrbits(orbits: Array(QuizLevel.allCases.prefix(people)), lit: Set(QuizLevel.allCases.prefix(people)), glides: true).frame(width: 92, height: 92).padding(.top, -34).animation(.smooth, value: people)
                        Text(t: "quiz_family_title").font(.system(.title, weight: .bold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                        Text(t: "quiz_family_fair").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
                    }
                    QuizPills(title: "quiz_family_who", values: QuizFamily.people.map { n in (n, model.number(n), model.number(n)) }, choice: $people)
                    VStack(alignment: .leading, spacing: 9) {
                        Text(t: "quiz_family_names").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: type.isAccessibilitySize ? 1 : 2), spacing: 6) {
                            ForEach(0..<people, id: \.self) { field($0) }
                        }
                    }
                    QuizPills(title: "quiz_fact_level", values: QuizLevel.allCases.map { ($0, $0.title, $0.title) }, choice: $level)
                    QuizPills(title: "quiz_family_each", values: QuizFamily.lengths.map { n in (n, model.number(n), model.number(n)) }, choice: $each)
                    if quiz.runs[.family] != nil { note("arrow.triangle.swap", T("quiz_replaces")) }
                    if nothing { note("questionmark.circle", T("quiz_none")) }
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 22).padding(.bottom, 24).frame(maxWidth: 620).frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize).scrollDismissesKeyboard(.interactively)
            .background { BrandBackground() }
            .safeAreaInset(edge: .bottom) {
                Button(action: start) {
                    HStack(spacing: 9) {
                        if quiz.preparing { ProgressView().tint(.white) }
                        Text(t: quiz.preparing ? "quiz_preparing" : "quiz_family_start").font(.headline)
                    }.frame(maxWidth: .infinity, minHeight: 38)
                }
                .prominent().allowsHitTesting(!quiz.preparing).accessibilityIdentifier("quiz.family.start").quizFoot()
            }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
            .onChange(of: [people, each, level.rawValue]) { _, _ in nothing = false; Haptic.tap(model.prefs.haptics) }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .onAppear {
            let f = quiz.state.family
            people = min(max(f.names.count, 2), 4); level = f.level; each = f.each
            for (i, n) in f.names.prefix(4).enumerated() { names[i] = n }
        }
    }
    private func field(_ i: Int) -> some View {
        HStack(spacing: 9) {
            Circle().fill(QuizFamily.color(i)).frame(width: 9, height: 9).accessibilityHidden(true)
            TextField(T("quiz_family_player", model.number(i + 1)), text: $names[i]).font(.body.weight(.medium)).textContentType(.givenName).autocorrectionDisabled()
                .submitLabel(i + 1 < people ? .next : .done).focused($typing, equals: i).onSubmit { typing = i + 1 < people ? i + 1 : nil }
                .onChange(of: names[i]) { _, n in if n.unicodeScalars.count > 24 { names[i] = String(String.UnicodeScalarView(n.unicodeScalars.prefix(24))) } }
                .accessibilityLabel(T("quiz_family_player", model.number(i + 1))).accessibilityIdentifier("quiz.family.name.\(i)")
        }
        .padding(.horizontal, 13).frame(minHeight: 48).background(Ui.surface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Ui.border, lineWidth: 1) }
    }
    private func start() {
        typing = nil
        var f = QuizFamily()
        f.names = names.prefix(people).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }; f.level = level; f.each = each
        Task {
            await model.loadMushaf()
            if await quiz.play(f, mushaf: model.mushaf) { dismiss() } else { nothing = true }
        }
    }
    private func note(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol).font(.footnote).foregroundStyle(Ui.amber).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Above the question: whose turn it is, and each person's own way so far.
struct QuizFamilyStrip: View {
    @Environment(\.dynamicTypeSize) private var type
    let run: QuizRun, names: [String], prefs: Preferences
    var body: some View {
        let n = max(names.count, 1), now = run.at % n, rounds = run.questions.count / n, shares = QuizFamily.shares(run.answers, of: n)
        VStack(alignment: .leading, spacing: 9) {
            let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
            line {
                Text(T("quiz_family_turn", QuizFamily.name(names, now, prefs))).font(.headline).foregroundStyle(QuizFamily.color(now)).lineLimit(1).minimumScaleFactor(0.7).id(now).transition(.opacity).accessibilityAddTraits(.isHeader).accessibilityIdentifier("quiz.family.turn")
                if !type.isAccessibilitySize { Spacer(minLength: 6) }
                Text(T("quiz_family_round", NajwaFormat.number(run.at / n + 1, prefs), NajwaFormat.number(rounds, prefs))).font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).lineLimit(1).minimumScaleFactor(0.7).contentTransition(.numericText())
            }
            if !type.isAccessibilitySize {
                HStack(spacing: 6) {
                    ForEach(0..<n, id: \.self) { i in
                        let on = i == now, color = QuizFamily.color(i), shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(QuizFamily.name(names, i, prefs)).font(.caption.weight(on ? .bold : .medium)).foregroundStyle(on ? Ui.text : Ui.secondary).lineLimit(1).minimumScaleFactor(0.7)
                            HStack(spacing: rounds > 5 ? 2 : 3) {
                                ForEach(0..<rounds, id: \.self) { r in
                                    // What was missed is only quieter: nobody is marked in red before the others.
                                    let a = shares[i].indices.contains(r) ? shares[i][r] : nil
                                    Capsule().fill(a?.right == true ? color : a != nil ? Ui.secondary.opacity(0.45) : color.opacity(on && r == run.at / n ? 0.42 : 0.16)).frame(height: 4)
                                }
                            }
                        }
                        .padding(.horizontal, 10).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                        .background(on ? color.opacity(0.12) : Ui.surface.opacity(0.7), in: shape)
                        .overlay { shape.strokeBorder(on ? color.opacity(0.8) : Ui.border.opacity(0.7), lineWidth: on ? 1.5 : 1) }
                        .accessibilityElement(children: .ignore).accessibilityLabel(QuizFamily.name(names, i, prefs))
                        .accessibilityValue(T("quiz_right_count", NajwaFormat.number(shares[i].count(where: \.right), prefs), NajwaFormat.number(shares[i].count, prefs)))
                    }
                }
            }
        }
        .padding(.horizontal, 20).padding(.vertical, 8).frame(maxWidth: 720).dynamicTypeSize(...DynamicTypeSize.accessibility3)
    }
}

/// The end: what they reached together first, then each one's own harvest, in the order they played.
struct QuizFamilyEndView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    @Environment(\.colorScheme) private var scheme
    let end: QuizFamilyEnd
    @State private var nothing = false
    var body: some View {
        let n = end.players.count, shares = QuizFamily.shares(end.result.answers, of: n), leaders = QuizFamily.leaders(end.result.answers, of: n)
        QuizPage {
            together(n, even: end.result.right > 0 && Set(shares.map { $0.count(where: \.right) }).count == 1)
            GlassCard {
                VStack(spacing: 14) {
                    ForEach(0..<n, id: \.self) { i in
                        person(i, shares[i], most: leaders.contains(i))
                        if i < n - 1 { Divider() }
                    }
                }
            }
            VStack(spacing: 10) {
                Button(action: again) {
                    HStack(spacing: 9) { if quiz.preparing { ProgressView().tint(.white) }; Text(t: quiz.preparing ? "quiz_preparing" : "quiz_family_again").font(.headline) }.frame(maxWidth: .infinity, minHeight: 36)
                }.prominent().allowsHitTesting(!quiz.preparing).accessibilityIdentifier("quiz.family.again")
                QuizAnswersLink(result: end.result)
                if nothing { Text(t: "quiz_none").font(.footnote).foregroundStyle(Ui.amber) }
            }.padding(.top, 4)
            Text(t: "quiz_family_note").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).padding(.horizontal, 12).padding(.top, 4)
        }
        .navigationTitle(T("quiz_family_title")).navigationBarTitleDisplayMode(.inline)
    }
    private func together(_ n: Int, even: Bool) -> some View {
        let palette = WidgetPalette(light: scheme == .light), accent = palette.accent(.adhan)
        return VStack(spacing: 6) {
            QuizOrbits(orbits: Array(QuizLevel.allCases.prefix(n)), lit: Set(QuizLevel.allCases.prefix(n)), glides: true).frame(width: 168, height: 168).padding(.vertical, -14)
            Text(t: "quiz_family_end_title").font(.system(.title, weight: .bold)).foregroundStyle(accent).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader).accessibilityIdentifier("quiz.family.end")
            Text(T("quiz_family_end_text", model.number(end.result.right), model.number(end.result.total))).font(.headline).foregroundStyle(palette.text)
            Text(t: even ? "quiz_family_even" : "quiz_family_gain").font(.callout).foregroundStyle(palette.secondary)
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity).padding(.horizontal, 18).padding(.vertical, 22).quizSky(.adhan, radius: 34)
    }
    private func person(_ i: Int, _ own: [QuizAnswer], most: Bool) -> some View {
        let right = own.filter(\.right), topics = QuizTopic.allCases.filter { t in right.contains { $0.question.topic == t } }.map(\.title), color = QuizFamily.color(i)
        return HStack(alignment: .center, spacing: 13) {
            ZStack {
                Ring(value: own.isEmpty ? 0 : Double(right.count) / Double(own.count), color: color, width: 4)
                // Whoever found none has no number put beside their name.
                if right.isEmpty { Image(systemName: "leaf.fill").font(.footnote).foregroundStyle(color) } else { Text(model.number(right.count)).font(.system(.headline, design: .rounded, weight: .bold)).foregroundStyle(Ui.text).minimumScaleFactor(0.6) }
            }.frame(width: 46, height: 46).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            VStack(alignment: .leading, spacing: 3) {
                Text(QuizFamily.name(end.players, i, model.prefs)).font(.headline).foregroundStyle(Ui.text)
                Text(topics.isEmpty ? T("quiz_family_took") : T("quiz_family_harvest", topics.formatted(.list(type: .and, width: .narrow)))).font(.caption).foregroundStyle(Ui.secondary)
                if most { Label(T("quiz_family_most"), systemImage: "rosette").font(.caption.weight(.semibold)).foregroundStyle(Ui.goldInk).labelIconToTitleSpacing(4).padding(.top, 1) }
            }.fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
    /// The same people, with other questions.
    private func again() {
        var f = quiz.state.family
        f.names = end.players; f.level = end.result.level
        f.each = max(end.result.total / max(end.players.count, 1), 1)
        Task { await model.loadMushaf(); nothing = !(await quiz.play(f, mushaf: model.mushaf)) }
    }
}
