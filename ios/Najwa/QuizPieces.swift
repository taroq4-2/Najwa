import SwiftUI
import NajwaCore

// The challenge's own pieces, drawn from what they are given: each level is one more orbit around Najwa's mark, in one of
// the identity's four colours, and what is right or wrong is always said by a sign and by words, never by colour alone.

extension QuizLevel {
    /// The identity's colour of each orbit: jade, sky, gold, coral.
    var stage: Stage { switch self { case .easy: .adhan; case .medium: .prayer; case .advanced: .iqama; case .expert: .soon } }
    var title: String { T("quiz_level_\(rawValue)") }
    var help: String { T("quiz_level_\(rawValue)_help") }
    /// On the app's own pages.
    var color: Color { Madar.deepAccent(stage) }
}
extension QuizTopic {
    var title: String { T("quiz_topic_" + rawValue) }
    var symbol: String {
        switch self { case .quran: "book.closed.fill"; case .aqeedah: "heart.fill"; case .prophets: "sparkles"; case .seasons: "moon.stars.fill"; case .sahaba: "person.2.fill"; case .hadith: "text.quote"; case .fiqh: "checklist"; case .seerah: "map.fill"; case .adab: "leaf.fill" }
    }
}
extension QuizGrade {
    var title: String { T("quiz_grade_" + rawValue) }
    /// A kind and truthful word for each result.
    var words: String { T("quiz_say_" + rawValue) }
    /// Never the colour of a fault: a first try is a calm sky.
    var stage: Stage { switch self { case .excellent: .iqama; case .veryGood, .good: .adhan; case .pass, .tryAgain: .prayer } }
}

/// The questions are Arabic in every language: spoken by VoiceOver in Arabic, in the digits chosen.
func quizArabic(_ text: String, _ prefs: Preferences, scripture: Bool = false) -> AttributedString {
    // A verse is never rewritten, not even its digits.
    var a = AttributedString(scripture ? text : NajwaFormat.render(text, prefs.digits, locale: Locale(identifier: "ar")))
    a.languageIdentifier = "ar"
    return a
}
func quizPercent(_ n: Int, _ prefs: Preferences) -> String { T("quiz_percent", NajwaFormat.number(n, prefs)) }
/// Minutes and seconds, as a clock shows them.
func quizClock(_ seconds: Int, _ prefs: Preferences) -> String { NajwaFormat.render(String(format: "%d:%02d", max(seconds, 0) / 60, max(seconds, 0) % 60), prefs.digits) }

// MARK: Orbits

/// Najwa's mark with the four levels around it: an orbit is lit once its level has been passed.
struct QuizOrbits: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    var orbits: [QuizLevel] = QuizLevel.allCases
    var lit: Set<QuizLevel> = []
    /// In an even colour, as on a card of one level.
    var tint: Color?
    /// The planets glide to their places once, when the page opens.
    @State private var arrived = false
    var glides = false
    var body: some View {
        let palette = WidgetPalette(light: scheme == .light)
        GeometryReader { g in
            let d = min(g.size.width, g.size.height)
            ZStack {
                ForEach(orbits) { l in
                    let on = lit.contains(l), color = tint ?? palette.accent(l.stage), r = d * (0.185 + 0.073 * CGFloat(l.rawValue)), dot = d * (on ? 0.066 : 0.048)
                    Circle().stroke(color.opacity(on ? 0.62 : 0.24), style: StrokeStyle(lineWidth: on ? 1.6 : 1, dash: on ? [] : [2, 4])).frame(width: r * 2, height: r * 2)
                    ZStack {
                        if on { Circle().fill(color.opacity(0.22)).frame(width: dot * 2.1, height: dot * 2.1) }
                        Circle().fill(on ? color : color.opacity(0.42)).frame(width: dot, height: dot)
                    }
                    .offset(y: -r).rotationEffect(.degrees(angle(l) - (glides && !arrived && !still ? 150 : 0)))
                }
                Circle().fill(LinearGradient(colors: [Color(hex: AccentStyle.current.fill), Color(hex: AccentStyle.current.nightStart)], startPoint: .top, endPoint: .bottom)).frame(width: d * 0.33, height: d * 0.33)
                    .overlay { Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
                    .shadow(color: Color(hex: AccentStyle.current.fill).opacity(0.35), radius: d * 0.06)
                NajwaMark().fill(LinearGradient(colors: [.white, Color(hex: AccentStyle.current.dark)], startPoint: .top, endPoint: .bottom)).frame(width: d * 0.115, height: d * 0.14)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .environment(\.layoutDirection, .leftToRight)
        .onAppear { withAnimation(.smooth(duration: 1.4)) { arrived = true } }
        .accessibilityHidden(true)
    }
    private func angle(_ l: QuizLevel) -> Double { [38, 292, 138, 218][l.rawValue - 1] }
}

/// The card's sky for a level: the identity's gradient and quiet orbits in the level's colour, as on the card of the next prayer.
private struct QuizSky: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let stage: Stage, radius: CGFloat
    func body(content: Content) -> some View {
        let light = scheme == .light, accent = WidgetPalette(light: light).accent(stage)
        content
            .background { HeroSurface(stage: stage, light: light).clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous)) }
            .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(LinearGradient(colors: [accent.opacity(0.5), accent.opacity(0.10), accent.opacity(0.26)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1).allowsHitTesting(false) }
            .shadow(color: light ? accent.opacity(0.12) : .black.opacity(0.28), radius: 14, y: 7)
    }
}
extension View {
    func quizSky(_ stage: Stage, radius: CGFloat = 30) -> some View { modifier(QuizSky(stage: stage, radius: radius)) }
}

// MARK: The tab

/// The head of the tab: the prayer for more knowledge, in the mushaf's own words, and the orbits passed so far.
struct QuizHero: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var type
    let state: QuizState, prefs: Preferences, streak: Int
    /// From the mushaf Najwa carries, with its place.
    var verse: String?, place: String?
    @ScaledMetric(relativeTo: .title2) private var orbit = 132.0
    var body: some View {
        let palette = WidgetPalette(light: scheme == .light), accent = palette.accent(.adhan)
        let lit = Set(QuizLevel.allCases.filter { (state.best($0) ?? 0) >= 60 })
        VStack(alignment: .leading, spacing: 0) {
            let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
            line {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Circle().fill(accent).frame(width: 7, height: 7).accessibilityHidden(true)
                        Text(t: "quiz_title").font(.footnote.weight(.semibold)).foregroundStyle(accent)
                    }
                    Text(t: "quiz_headline").font(.system(.title, weight: .bold)).foregroundStyle(palette.text).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text(t: "quiz_tagline").font(.footnote).foregroundStyle(palette.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                QuizOrbits(lit: lit, glides: true).frame(width: min(orbit, 170), height: min(orbit, 170))
            }
            if let verse {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) { words(verse, palette); Spacer(minLength: 0); citation(palette) }
                    VStack(spacing: 4) { words(verse, palette).minimumScaleFactor(0.5); citation(palette) }.frame(maxWidth: .infinity)
                }
                .environment(\.layoutDirection, .rightToLeft).padding(.top, 8).accessibilityElement(children: .combine)
            }
            Rectangle().fill(accent.opacity(0.16)).frame(height: 1).padding(.top, verse == nil ? 14 : 8).padding(.bottom, 14)
            if state.results.isEmpty, state.tally.isEmpty {
                Label { Text(t: "quiz_orbit_hint").foregroundStyle(palette.text) } icon: { Image(systemName: "circle.dotted.circle").foregroundStyle(accent) }.font(.footnote)
            } else {
                let facts = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                facts {
                    fact("quiz_stat_tests", NajwaFormat.number(state.results.count, prefs), palette)
                    fact("quiz_stat_right", NajwaFormat.number(state.tally.values.reduce(0) { $0 + ($1.first ?? 0) }, prefs), palette)
                    fact("quiz_stat_orbits", T("day_of_five", NajwaFormat.number(lit.count, prefs), NajwaFormat.number(4, prefs)), palette)
                    if streak > 1 { fact("quiz_stat_streak", NajwaFormat.number(streak, prefs), palette) }
                }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 20).padding(.vertical, 18)
        .quizSky(.adhan, radius: 32)
    }
    private func words(_ verse: String, _ palette: WidgetPalette) -> some View {
        // The mushaf's script stands in a tall line: the room it leaves is given back.
        Text(quizArabic(verse, prefs, scripture: true)).font(DhikrFont.font(.naskh, 27)).foregroundStyle(palette.text).lineLimit(1).padding(.vertical, -6)
    }
    @ViewBuilder private func citation(_ palette: WidgetPalette) -> some View { if let place { Text(place).font(.caption).foregroundStyle(palette.secondary).lineLimit(1) } }
    private func fact(_ key: String, _ value: String, _ palette: WidgetPalette) -> some View {
        let number = Text(value).font(.system(.title3, design: .rounded, weight: .bold)).foregroundStyle(palette.text), name = Text(t: key).font(.caption2).foregroundStyle(palette.secondary)
        return Group {
            if type.isAccessibilitySize { HStack { name; Spacer(minLength: 8); number } }
            else { VStack(alignment: .leading, spacing: 1) { number.lineLimit(1).minimumScaleFactor(0.6); name.lineLimit(2).minimumScaleFactor(0.7) } }
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}

/// The question of the day: waiting, or answered with what is right and its source.
struct QuizDailyFace: View {
    let question: QuizQuestion, prefs: Preferences, streak: Int
    /// Whether it was answered rightly; nil while it waits.
    let answered: Bool?
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 11) {
                SoftBadge(symbol: "sun.horizon.fill", color: Ui.amber, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t: "quiz_daily_title").font(.headline).foregroundStyle(Ui.text)
                    Text(t: answered == nil ? "quiz_daily_text" : "quiz_daily_tomorrow").font(.caption).foregroundStyle(Ui.secondary)
                }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if streak > 1 { QuizStreak(days: streak, prefs: prefs) }
            }
            Text(quizArabic(question.text, prefs)).font(.system(.title3, weight: .semibold)).foregroundStyle(Ui.text).lineSpacing(4).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
            if let quote = question.quote { QuizVerse(text: quote, prefs: prefs, size: 21) }
            if let answered {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: answered ? "checkmark.seal.fill" : "lightbulb.fill").font(.title3).foregroundStyle(answered ? Ui.mint : Ui.amber).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t: answered ? "quiz_daily_right" : "quiz_daily_wrong").font(.subheadline.weight(.semibold)).foregroundStyle(answered ? Ui.mint : Ui.amber)
                        Text(quizArabic(question.options[question.answer], prefs, scripture: question.scripture == true)).font(question.scripture == true ? DhikrFont.font(.naskh, 20) : .body.weight(.semibold)).foregroundStyle(Ui.text)
                        Text(quizArabic(question.source, prefs)).font(.caption).foregroundStyle(Ui.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(13).background(answered ? Ui.selected.opacity(0.75) : Ui.goldTint.opacity(0.8), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityElement(children: .combine)
            }
        }
        .multilineTextAlignment(.leading)
    }
}

/// The same question in the small card of the home page.
struct QuizDailyLine: View {
    let question: QuizQuestion, prefs: Preferences, streak: Int, answered: Bool?
    var body: some View {
        HStack(spacing: 13) {
            SoftBadge(symbol: answered == nil ? "sun.horizon.fill" : answered == true ? "checkmark.seal.fill" : "lightbulb.fill", color: answered == true ? Ui.mint : Ui.amber, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(t: answered == nil ? "quiz_daily_title" : answered == true ? "quiz_daily_right" : "quiz_daily_wrong").font(answered == nil ? .caption.weight(.semibold) : .headline).foregroundStyle(answered == nil ? Ui.amber : Ui.text)
                if answered == nil { Text(quizArabic(question.text, prefs)).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text).lineLimit(3).multilineTextAlignment(.leading).environment(\.layoutDirection, .rightToLeft) }
                else { Text(t: "quiz_daily_tomorrow").font(.caption).foregroundStyle(Ui.secondary) }
            }
            .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            if streak > 1 { QuizStreak(days: streak, prefs: prefs) }
            Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A test left on the way: how far it went, and the way back to it.
struct QuizResumeLine: View {
    let title: String, detail: String, done: Int, total: Int, stage: Stage, prefs: Preferences
    var body: some View {
        HStack(spacing: 13) {
            ZStack {
                Ring(value: total > 0 ? Double(done) / Double(total) : 0, color: Madar.deepAccent(stage), width: 4)
                Image(systemName: "play.fill").font(.footnote).foregroundStyle(Madar.deepAccent(stage))
            }.frame(width: 44, height: 44).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Ui.text)
                Text(detail).font(.caption).foregroundStyle(Ui.secondary)
            }
            .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            Text(t: "quiz_resume").font(.subheadline.weight(.semibold)).foregroundStyle(.white).lineLimit(1).padding(.horizontal, 15).frame(minHeight: 38).background(Ui.solid, in: Capsule())
        }
        .accessibilityElement(children: .combine)
    }
}

/// Days in a row, said in full to VoiceOver.
struct QuizStreak: View {
    let days: Int, prefs: Preferences
    var body: some View {
        Label(NajwaFormat.number(days, prefs), systemImage: "flame.fill").font(.footnote.weight(.bold)).foregroundStyle(Ui.coral).labelIconToTitleSpacing(4)
            .padding(.horizontal, 10).padding(.vertical, 6).background(Ui.coral.opacity(0.11), in: Capsule()).fixedSize()
            .accessibilityElement(children: .ignore).accessibilityLabel(T("streak_days", NajwaFormat.number(days, prefs)))
    }
}

/// One of the four levels: its own orbits and colour, and the best of what was reached in it.
struct QuizLevelCard: View {
    @Environment(\.colorScheme) private var scheme
    let level: QuizLevel, best: Int?, prefs: Preferences
    var body: some View {
        let palette = WidgetPalette(light: scheme == .light), accent = palette.accent(level.stage), passed = (best ?? 0) >= 60
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 6) {
                QuizOrbits(orbits: QuizLevel.allCases.filter { $0 <= level }, lit: passed ? Set(QuizLevel.allCases.filter { $0 <= level }) : [], tint: accent).frame(width: 78, height: 78).padding(-7)
                Spacer(minLength: 0)
                if passed { Image(systemName: "checkmark.seal.fill").font(.title3).foregroundStyle(accent).accessibilityHidden(true) }
            }
            Text(level.title).font(.system(.title3, weight: .bold)).foregroundStyle(palette.text).lineLimit(1).minimumScaleFactor(0.6).padding(.top, 12)
            Text(level.help).font(.caption).foregroundStyle(palette.secondary).lineLimit(3).minimumScaleFactor(0.8).padding(.top, 2)
            Spacer(minLength: 10)
            if let best {
                StageBar(value: Double(best) / 100, color: accent, track: accent.opacity(0.2), height: 4, dot: false)
                HStack(spacing: 4) {
                    Text(quizPercent(best, prefs)).font(.system(.footnote, design: .rounded, weight: .bold)).foregroundStyle(accent)
                    Text(QuizGrade.of(best).title).font(.caption).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.7)
                }.padding(.top, 7)
            } else {
                HStack(spacing: 5) {
                    Text(t: "quiz_not_tried").font(.footnote.weight(.semibold)).foregroundStyle(accent).lineLimit(1).minimumScaleFactor(0.7)
                    Image(systemName: "arrow.forward").font(.caption2.weight(.bold)).foregroundStyle(accent)
                }
            }
        }
        .multilineTextAlignment(.leading)
        .padding(16).frame(maxWidth: .infinity, minHeight: 206, maxHeight: .infinity, alignment: .topLeading)
        .quizSky(level.stage, radius: 28)
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
    /// For the button that holds the card.
    static func spoken(_ best: Int?, _ prefs: Preferences) -> String { best.map { T("quiz_best", quizPercent($0, prefs)) + " · " + QuizGrade.of($0).title } ?? T("quiz_not_tried") }
}

/// How each subject stands, from every question asked in it.
struct QuizStrengths: View {
    let tally: [String: [Int]], prefs: Preferences
    var body: some View {
        VStack(spacing: 13) {
            ForEach(QuizTopic.allCases) { t in
                let v = tally[t.rawValue] ?? [0, 0], right = v.first ?? 0, asked = v.last ?? 0
                HStack(spacing: 11) {
                    Image(systemName: t.symbol).font(.footnote.weight(.semibold)).foregroundStyle(asked == 0 ? Ui.secondary : Ui.mint).frame(width: 22).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(t.title).font(.subheadline.weight(.medium)).foregroundStyle(Ui.text)
                            Spacer(minLength: 6)
                            Text(asked == 0 ? T("quiz_topic_waiting") : T("day_of_five", NajwaFormat.number(right, prefs), NajwaFormat.number(asked, prefs))).font(.caption).foregroundStyle(Ui.secondary)
                        }
                        StageBar(value: asked == 0 ? 0 : Double(right) / Double(asked), color: asked == 0 ? .clear : Ui.mint, track: Ui.track, height: 5, dot: false)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// A finished test in one line.
struct QuizResultRow: View {
    let result: QuizResult, prefs: Preferences
    var body: some View {
        HStack(spacing: 13) {
            QuizRing(percent: result.percent, stage: result.level.stage, prefs: prefs, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(result.level.title + " · " + result.grade.title).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text).lineLimit(2)
                Text(NajwaFormat.weekdayDate(result.day, zone: .current, digits: prefs.digits)).font(.caption).foregroundStyle(Ui.secondary)
            }
            Spacer(minLength: 4)
            if result.passed { Image(systemName: "rosette").foregroundStyle(Ui.goldInk).accessibilityLabel(T("quiz_cert_title")) }
            Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
        }
        .multilineTextAlignment(.leading).frame(minHeight: 52).contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}
private struct QuizRing: View {
    let percent: Int, stage: Stage, prefs: Preferences, size: CGFloat
    var body: some View {
        ZStack {
            Ring(value: Double(percent) / 100, color: Madar.deepAccent(stage), width: size * 0.09)
            Text(quizPercent(percent, prefs)).font(.system(size: size * 0.27, weight: .bold, design: .rounded)).foregroundStyle(Ui.text).lineLimit(1).minimumScaleFactor(0.6).padding(size * 0.13)
        }.frame(width: size, height: size)
    }
}

// MARK: Choices before a test

extension View {
    /// The main button at the foot of a page of choices: what passes under it fades into the page.
    func quizFoot() -> some View {
        padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 10).frame(maxWidth: 620).frame(maxWidth: .infinity)
            .background { VStack(spacing: 0) { LinearGradient(colors: [Ui.bg.opacity(0), Ui.bg], startPoint: .top, endPoint: .bottom).frame(height: 18); Ui.bg }.ignoresSafeArea().allowsHitTesting(false) }
    }
}

/// Equal choices side by side, or one above the other in the largest sizes.
struct QuizPills<Value: Hashable>: View {
    @Environment(\.dynamicTypeSize) private var type
    let title: String, values: [(value: Value, text: String, spoken: String)]
    @Binding var choice: Value
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Text(t: title).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
            let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
            line {
                ForEach(values, id: \.value) { v in
                    let on = v.value == choice
                    Button { choice = v.value } label: { QuizChip(text: v.text, on: on) }.buttonStyle(.plain).accessibilityLabel(v.spoken).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }
}
/// A choice: filled and ticked when taken.
struct QuizChip: View {
    let text: String, on: Bool
    var symbol: String?
    var body: some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: on ? "checkmark" : symbol).font(.caption.weight(.semibold)).foregroundStyle(on ? .white : Ui.mint) }
            Text(text).font(.subheadline.weight(on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.65)
        }
        .foregroundStyle(on ? .white : Ui.text)
        .padding(.horizontal, 8).frame(maxWidth: .infinity, minHeight: 46)
        .background(on ? Ui.solid : Ui.surface.opacity(0.85), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay { if !on { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Ui.border.opacity(0.8), lineWidth: 1) } }
        .contentShape(Rectangle())
    }
}
/// The six subjects. All of them at first; the first touch keeps that one alone, the next ones add or take away.
struct QuizTopics: View {
    @Environment(\.dynamicTypeSize) private var type
    @Binding var topics: Set<QuizTopic>
    var body: some View {
        let all = topics.count == QuizTopic.allCases.count
        VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(t: "quiz_topics_title").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 6)
                Button { topics = Set(QuizTopic.allCases) } label: {
                    HStack(spacing: 5) { if all { Image(systemName: "checkmark").font(.caption.weight(.bold)) }; Text(t: "quiz_topics_all") }
                        .font(.subheadline.weight(.semibold)).foregroundStyle(all ? Ui.secondary : Ui.mint).frame(minWidth: 44, minHeight: 44, alignment: .trailing).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityAddTraits(all ? .isSelected : []).padding(.vertical, -10)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: type.isAccessibilitySize ? 1 : type > .xLarge ? 2 : 3), spacing: 6) {
                ForEach(QuizTopic.allCases) { t in
                    let on = topics.contains(t)
                    Button { touch(t) } label: { QuizChip(text: t.title, on: on && !all, symbol: t.symbol) }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
        }
    }
    private func touch(_ t: QuizTopic) {
        if topics.count == QuizTopic.allCases.count { topics = [t] }
        else if topics == [t] { topics = Set(QuizTopic.allCases) }
        else { topics.formSymmetricDifference([t]) }
    }
}

// MARK: A question

/// Where one is in the test: a mark for each question, right ones full, missed ones hollow.
struct QuizSteps: View {
    let marks: [Bool?], at: Int, prefs: Preferences
    var body: some View {
        HStack(spacing: marks.count > 12 ? 3 : 5) {
            ForEach(marks.indices, id: \.self) { i in
                Group {
                    switch marks[i] {
                    case true?: Capsule().fill(Ui.mint)
                    case false?: Capsule().strokeBorder(Ui.coral, lineWidth: 1.5)
                    case nil: Capsule().fill(i == at ? Ui.mint.opacity(0.42) : Ui.track)
                    }
                }.frame(height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("quiz_question_of", NajwaFormat.number(at + 1, prefs), NajwaFormat.number(marks.count, prefs)))
        .accessibilityValue(T("quiz_right_count", NajwaFormat.number(marks.count { $0 == true }, prefs), NajwaFormat.number(marks.count { $0 != nil }, prefs)))
    }
}

/// The seconds left for a question: a ring that empties, and the number itself.
struct QuizTimer: View {
    let deadline: Date, total: Int, prefs: Preferences
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { c in
            let left = max(Int(deadline.timeIntervalSince(c.date).rounded(.up)), 0)
            QuizTimerFace(left: left, total: total, prefs: prefs).animation(.linear(duration: 1), value: left)
        }
    }
}
struct QuizTimerFace: View {
    let left: Int, total: Int, prefs: Preferences
    var body: some View {
        let color = left <= 5 ? Ui.coral : Ui.mint
        ZStack {
            Ring(value: total > 0 ? Double(left) / Double(total) : 0, color: color, width: 3.5)
            Text(NajwaFormat.number(left, prefs)).font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(color).contentTransition(.numericText(countsDown: true))
        }
        .frame(width: 36, height: 36)
        .accessibilityElement(children: .ignore).accessibilityLabel(T("quiz_time_left", T("seconds_ios", NajwaFormat.number(left, prefs))))
    }
}

/// A verse in the script of the mushaf, on its own quiet page.
struct QuizVerse: View {
    let text: String, prefs: Preferences
    var size: CGFloat = 25
    var body: some View {
        Text(quizArabic(text, prefs, scripture: true)).font(DhikrFont.font(.naskh, size)).foregroundStyle(Ui.text).lineSpacing(size * 0.34).multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity)
            .padding(.horizontal, 14).padding(.vertical, 14)
            .background(Ui.surface.opacity(0.72), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Ui.amber.opacity(0.34), lineWidth: 1)
                RoundedRectangle(cornerRadius: 16.5, style: .continuous).strokeBorder(Ui.amber.opacity(0.16), lineWidth: 1).padding(3.5)
            }
            .environment(\.layoutDirection, .rightToLeft)
    }
}

/// The question on its level's sky.
struct QuizQuestionCard: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var wide
    let question: QuizQuestion, prefs: Preferences
    /// Missed before, and asked again.
    var back = false
    var body: some View {
        let palette = WidgetPalette(light: scheme == .light), accent = palette.accent(question.level.stage)
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 8) {
                tag(question.topic.title, question.topic.symbol, accent)
                Spacer(minLength: 4)
                if back { tag(T("quiz_back"), "arrow.trianglehead.2.clockwise", accent) } else { tag(question.level.title, nil, accent) }
            }
            Text(quizArabic(question.text, prefs)).font(.system(wide == .regular ? .title : .title2, weight: .semibold)).foregroundStyle(palette.text).lineSpacing(7).multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
                .accessibilityAddTraits(.isHeader)
            if let quote = question.quote { QuizVerse(text: quote, prefs: prefs, size: wide == .regular ? 30 : 25) }
        }
        .padding(20)
        .quizSky(question.level.stage)
        .accessibilityElement(children: .combine)
    }
    private func tag(_ text: String, _ symbol: String?, _ accent: Color) -> some View {
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(text).lineLimit(1).minimumScaleFactor(0.7)
        }
        .font(.footnote.weight(.semibold)).foregroundStyle(accent).padding(.horizontal, 11).padding(.vertical, 6).background(accent.opacity(0.12), in: Capsule())
    }
}

/// One answer: a large card that tells, once chosen, what it was by sign, words and colour together.
struct QuizOption: View {
    enum Verdict {
        case waiting, right, rightChosen, wrong, other
        var key: String? { switch self { case .right: "quiz_option_right"; case .rightChosen: "quiz_option_yours_right"; case .wrong: "quiz_option_yours"; default: nil } }
    }
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.horizontalSizeClass) private var wide
    let index: Int, text: String, scripture: Bool, verdict: Verdict, prefs: Preferences
    @ScaledMetric(relativeTo: .body) private var badge = 34.0
    var body: some View {
        // Once answered, the ones that no longer matter draw in, and the answer stays in sight above its source.
        let ink = color, done = verdict == .right || verdict == .rightChosen, aside = verdict == .other, badge = self.badge * (aside ? 0.76 : 1)
        HStack(spacing: 13) {
            ZStack {
                Circle().fill(ink.opacity(verdict == .waiting || verdict == .other ? 0.12 : 0)).overlay { Circle().strokeBorder(ink.opacity(verdict == .waiting ? 0.28 : 0), lineWidth: 1) }
                if done || verdict == .wrong {
                    Image(systemName: done ? "checkmark.circle.fill" : "xmark.circle.fill").resizable().scaledToFit().foregroundStyle(ink).transition(still ? .opacity : .scale(scale: 0.4).combined(with: .opacity))
                } else { Text(verbatim: Self.letters[index % 4]).font(.system(size: badge * 0.47, weight: .bold)).foregroundStyle(ink) }
            }
            .frame(width: badge, height: badge)
            // One ripple of light, as an orbit opening, around the answer that was found.
            .background { if verdict == .rightChosen, !still { QuizRipple(color: ink) } }
            VStack(alignment: .leading, spacing: 3) {
                Text(quizArabic(text, prefs, scripture: scripture)).font(scripture ? DhikrFont.font(.naskh, wide == .regular ? 25 : 22) : .system(wide == .regular ? .title3 : .body, weight: done ? .bold : .medium))
                    .foregroundStyle(Ui.text).lineSpacing(scripture ? 8 : 3).fixedSize(horizontal: false, vertical: true)
                if let key { Text(t: key).font(.caption.weight(.semibold)).foregroundStyle(ink).transition(.opacity) }
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 15).padding(.vertical, aside ? 5 : scripture ? 10 : 13).frame(minHeight: aside ? 40 : 62)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Ui.surface)
            RoundedRectangle(cornerRadius: 22, style: .continuous).fill(done ? Ui.mint.opacity(0.13) : verdict == .wrong ? Ui.coral.opacity(0.10) : .clear)
        }
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(done ? Ui.mint : verdict == .wrong ? Ui.coral : Ui.border, lineWidth: done || verdict == .wrong ? 1.8 : 1) }
        .opacity(verdict == .other ? 0.62 : 1)
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .environment(\.layoutDirection, .rightToLeft)
    }
    /// For the button that holds the answer.
    static func spoken(_ index: Int, _ text: String, _ prefs: Preferences) -> Text { Text(quizArabic(letters[index % 4] + "، " + text, prefs, scripture: true)) }
    /// The questions are Arabic, and so are the letters of their answers.
    private static let letters = ["أ", "ب", "ج", "د"]
    private var color: Color { switch verdict { case .waiting, .right, .rightChosen: Ui.mint; case .wrong: Ui.coral; case .other: Ui.secondary } }
    private var key: String? { verdict.key }
}
private struct QuizRipple: View {
    let color: Color
    @State private var open = false
    var body: some View {
        Circle().stroke(color.opacity(open ? 0 : 0.55), lineWidth: 2).scaleEffect(open ? 2.3 : 0.9)
            .onAppear { withAnimation(.easeOut(duration: 0.9)) { open = true } }.accessibilityHidden(true)
    }
}

/// What the answer was, in kind words; one element, for VoiceOver to land on.
struct QuizVerdict: View {
    let answer: QuizAnswer, prefs: Preferences
    /// Which of the kind words is said, so they are not the same each time.
    var turn = 0
    /// Missed before: getting it now has its own word.
    var back = false
    var body: some View {
        let q = answer.question, ink = answer.right ? Ui.mint : Ui.amber
        HStack(spacing: 11) {
            Image(systemName: answer.right ? "checkmark.seal.fill" : answer.chosen == nil ? "hourglass" : "lightbulb.fill").font(.title2).foregroundStyle(ink).frame(width: 30).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(t: answer.right ? (back ? "quiz_back_right" : "quiz_right_\(turn % 3 + 1)") : answer.chosen == nil ? "quiz_timeup" : "quiz_wrong").font(.headline).foregroundStyle(ink)
                if !answer.right {
                    Text(t: "quiz_option_right").font(.caption).foregroundStyle(Ui.secondary)
                    Text(quizArabic(q.options[q.answer], prefs, scripture: q.scripture == true)).font(q.scripture == true ? DhikrFont.font(.naskh, 21) : .body.weight(.semibold)).foregroundStyle(Ui.text).fixedSize(horizontal: false, vertical: true)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
        .multilineTextAlignment(.leading).accessibilityElement(children: .combine)
    }
}
/// The source, and the line that teaches why.
struct QuizSource: View {
    let question: QuizQuestion, prefs: Preferences
    var open: QuizVerseDoor?
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            if !question.note.isEmpty {
                Text(quizArabic(question.note, prefs)).font(.callout).foregroundStyle(Ui.text).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
                Rectangle().fill(Ui.border.opacity(0.7)).frame(height: 1)
            }
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "text.book.closed.fill").font(.footnote).foregroundStyle(Ui.goldInk).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(t: "quiz_source").font(.caption.weight(.semibold)).foregroundStyle(Ui.goldInk)
                    Text(quizArabic(question.source, prefs)).font(.subheadline).foregroundStyle(Ui.text).fixedSize(horizontal: false, vertical: true)
                    // The very words that settle it.
                    if let p = question.proof { Text(quizArabic("«" + p + "»", prefs)).font(.subheadline).foregroundStyle(Ui.secondary).lineSpacing(4).fixedSize(horizontal: false, vertical: true).environment(\.layoutDirection, .rightToLeft).padding(.top, 3) }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityElement(children: .combine)
            if let open {
                HStack(spacing: 8) {
                    // Here with its tafsir, without leaving the question; or in the mushaf.
                    Button(action: open.read) {
                        Label(T("link_read_verse"), systemImage: "text.book.closed").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 46)
                            .background(Ui.mint.opacity(0.11), in: RoundedRectangle(cornerRadius: 15, style: .continuous)).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("quiz.verse.read")
                    Button(action: open.mushaf) {
                        Image(systemName: "book.pages").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(width: 52).frame(minHeight: 46, maxHeight: .infinity)
                            .background(Ui.mint.opacity(0.11), in: RoundedRectangle(cornerRadius: 15, style: .continuous)).contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityLabel(T("quiz_open_verse")).accessibilityIdentifier("quiz.verse.mushaf")
                }.fixedSize(horizontal: false, vertical: true)
            }
            QuizWayOn(question: question)
            QuizReportButton(question: question, prefs: prefs)
        }
        .multilineTextAlignment(.leading)
        .padding(15).background(Ui.surface.opacity(0.75), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Ui.border.opacity(0.7), lineWidth: 1) }
    }
}

// MARK: The result

/// The result: a great ring among the orbits, the grade and a kind word.
struct QuizScore: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type
    let result: QuizResult, prefs: Preferences
    /// Missed questions gone over again: no grade, and no level.
    var practice = false
    /// For a picture, already full.
    var full = false
    @State private var shown = 0.0
    @ScaledMetric(relativeTo: .largeTitle) private var size = 176.0
    var body: some View {
        let stage: Stage = practice ? .adhan : result.grade.stage, palette = WidgetPalette(light: scheme == .light), accent = palette.accent(stage)
        let value = full || still ? Double(result.percent) : shown, d = min(size, 230)
        VStack(spacing: 0) {
            ZStack {
                Ring(value: value / 100, color: accent, width: d * 0.075)
                QuizCount(value: value, prefs: prefs).font(.system(size: d * 0.28, weight: .bold, design: .rounded)).foregroundStyle(palette.text).padding(d * 0.13)
            }
            .frame(width: d, height: d)
            // Behind the ring, and fading before they reach the words.
            .background {
                ZStack {
                    ForEach(0..<3, id: \.self) { i in
                        let r = d * (0.62 + 0.13 * CGFloat(i))
                        Circle().stroke(accent.opacity(0.26 - 0.07 * Double(i)), lineWidth: 1).frame(width: r * 2, height: r * 2)
                        Circle().fill(accent.opacity(0.75 - 0.18 * Double(i))).frame(width: 9 - CGFloat(i), height: 9 - CGFloat(i)).offset(y: -r).rotationEffect(.degrees([52, 300, 78][i] - (100 - value) * 0.9))
                    }
                }
                .frame(width: d * 1.9, height: d * 1.9)
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.5), .init(color: .clear, location: 0.86)], startPoint: .top, endPoint: .bottom) }
            }
            .padding(.vertical, d * 0.09).environment(\.layoutDirection, .leftToRight).accessibilityHidden(true)
            Text(practice ? T("quiz_practice_title") : result.grade.title).font(.system(.largeTitle, weight: .bold)).foregroundStyle(accent).fixedSize(horizontal: false, vertical: true).padding(.top, 10).accessibilityAddTraits(.isHeader)
                .accessibilityValue(quizPercent(result.percent, prefs))
            Text(practice ? T(result.right == result.total ? "quiz_practice_all" : "quiz_practice_left") : result.grade.words).font(.callout).foregroundStyle(palette.text).lineSpacing(4).padding(.top, 6).padding(.horizontal, 6).fixedSize(horizontal: false, vertical: true)
            let facts = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 14)) : AnyLayout(HStackLayout(alignment: .top, spacing: 0))
            facts {
                fact("checkmark.circle", T("day_of_five", NajwaFormat.number(result.right, prefs), NajwaFormat.number(result.total, prefs)), "quiz_fact_right", palette, accent)
                fact("clock", quizClock(result.seconds, prefs), "quiz_fact_time", palette, accent, spoken: NajwaFormat.spoken(result.seconds))
                if !practice { fact("circle.dotted.circle", result.level.title, "quiz_fact_level", palette, accent) }
            }
            .padding(.vertical, 12).background(accent.opacity(0.09), in: RoundedRectangle(cornerRadius: 20, style: .continuous)).padding(.top, 18)
        }
        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
        .padding(.horizontal, 18).padding(.top, 26).padding(.bottom, 18)
        .clipShape(RoundedRectangle(cornerRadius: 34, style: .continuous))
        .quizSky(stage, radius: 34)
        .onAppear { withAnimation(.smooth(duration: 1.3).delay(0.15)) { shown = Double(result.percent) } }
    }
    private func fact(_ symbol: String, _ value: String, _ key: String, _ palette: WidgetPalette, _ accent: Color, spoken: String? = nil) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.footnote.weight(.semibold)).foregroundStyle(accent).accessibilityHidden(true)
            Text(value).font(.subheadline.weight(.bold)).foregroundStyle(palette.text).lineLimit(1).minimumScaleFactor(0.6)
            Text(t: key).font(.caption2).foregroundStyle(palette.secondary).lineLimit(2).minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 4).frame(maxWidth: .infinity).accessibilityElement(children: .ignore).accessibilityLabel(T(key)).accessibilityValue(spoken ?? value)
    }
}
/// A percentage that counts up with its ring.
private struct QuizCount: View, Animatable {
    var value: Double
    let prefs: Preferences
    var animatableData: Double { get { value } set { value = newValue } }
    var body: some View { Text(quizPercent(Int(value.rounded()), prefs)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5) }
}

/// A question gone over after the test: what was chosen, what is right, and its source.
struct QuizAnswerCard: View {
    let index: Int, answer: QuizAnswer, prefs: Preferences
    var open: QuizVerseDoor?
    var body: some View {
        let q = answer.question
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: answer.right ? "checkmark.circle.fill" : answer.chosen == nil ? "hourglass.circle.fill" : "xmark.circle.fill").font(.title3).foregroundStyle(answer.right ? Ui.mint : answer.chosen == nil ? Ui.amber : Ui.coral)
                Text(T("quiz_question_n", NajwaFormat.number(index + 1, prefs)) + " · " + T(answer.right ? "quiz_option_yours_right" : answer.chosen == nil ? "quiz_unanswered" : "quiz_answer_missed")).font(.footnote.weight(.semibold)).foregroundStyle(answer.right ? Ui.mint : answer.chosen == nil ? Ui.amber : Ui.coral)
                Spacer(minLength: 4)
                Label(q.topic.title, systemImage: q.topic.symbol).font(.caption).foregroundStyle(Ui.secondary).lineLimit(1).labelIconToTitleSpacing(4)
            }
            .accessibilityElement(children: .combine)
            Text(quizArabic(q.text, prefs)).font(.headline).foregroundStyle(Ui.text).lineSpacing(4).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
            if let quote = q.quote { QuizVerse(text: quote, prefs: prefs, size: 21) }
            VStack(alignment: .leading, spacing: 9) {
                if let c = answer.chosen, !answer.right, q.options.indices.contains(c) { line("xmark", "quiz_option_yours", q.options[c], Ui.coral, q) }
                line("checkmark", "quiz_option_right", q.options[q.answer], Ui.mint, q)
            }
            QuizSource(question: q, prefs: prefs, open: open)
        }
        .multilineTextAlignment(.leading)
    }
    private func line(_ symbol: String, _ key: String, _ text: String, _ color: Color, _ q: QuizQuestion) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Image(systemName: symbol).font(.caption.weight(.bold)).foregroundStyle(color).frame(width: 16).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(t: key).font(.caption).foregroundStyle(color)
                Text(quizArabic(text, prefs, scripture: q.scripture == true)).font(q.scripture == true ? DhikrFont.font(.naskh, 20) : .body.weight(.medium)).foregroundStyle(Ui.text).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).accessibilityElement(children: .combine)
    }
}
