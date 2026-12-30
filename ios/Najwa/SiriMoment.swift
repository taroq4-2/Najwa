import AppIntents
import SwiftUI
import NajwaCore

// «ذكر من نجوى» and «سؤال اليوم في نجوى»: said by Siri with their source, without opening the app. One shortcut for both,
// as iOS takes ten from an app and Najwa had nine.

enum NajwaMoment: String, AppEnum {
    case dhikr, question
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "intent_moment_what")
    static let caseDisplayRepresentations: [NajwaMoment: DisplayRepresentation] = [.dhikr: "moment_dhikr", .question: "quiz_daily_title"]
}

struct MomentIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_moment_title"
    static let description = IntentDescription("intent_moment_help")
    @Parameter(title: "intent_moment_what", default: .dhikr) var what: NajwaMoment
    init() {}
    init(_ what: NajwaMoment) { self.what = what }

    @MainActor func perform() async throws -> some IntentResult & ReturnsValue<String> & ProvidesDialog & ShowsSnippetView {
        let prefs = SettingsStore.load(), now = Date()
        if what == .dhikr {
            let d = Self.dhikr(prefs, now: now, skip: Int.random(in: 0..<5_000))
            return .result(value: d.text, dialog: IntentDialog(stringLiteral: Self.said(d)), view: MomentCard(text: d.text, source: d.source, prefs: prefs).eraseToAnyView())
        }
        let quiz = QuizModel.shared, day = CivilDate(now, in: prefs.city.timeZone)
        await quiz.load()
        guard let q = quiz.question(of: day) else { return .result(value: "", dialog: IntentDialog(stringLiteral: T("moment_question_none")), view: EmptyView().eraseToAnyView()) }
        // Details hidden: the question is anyone's, whether it was answered is the person's own.
        let answered = quiz.state.daily[day.description] != nil && !prefs.hideDetails
        return .result(value: q.text, dialog: IntentDialog(stringLiteral: Self.said(q, answered: answered)),
                       view: MomentCard(text: q.text, quote: q.quote, options: answered ? [q.options[q.answer]] : q.options, source: answered ? q.source : "", answer: !answered, prefs: prefs).eraseToAnyView())
    }

    /// One of the person's changing adhkar, another at each asking, and short enough to be listened to.
    /// With the details hidden, the words the person wrote are left out: Siri answers on the Lock Screen too.
    static func dhikr(_ p: Preferences, now: Date, skip: Int) -> Dhikr {
        var plan = p.dhikrForAll
        let zone = p.city.timeZone, moment = plan.moment ? DhikrDeck.moment(now, p, WorshipFile.load().log) : nil
        for i in 0..<30 { let d = DhikrDeck.at(now, plan: plan, zone: zone, skip: skip + i, moment: moment); if d.text.count <= 220 { return d } }
        plan.sources = [.short]; plan.hidden = []
        return DhikrDeck.at(now, plan: plan, zone: zone, skip: skip)
    }
    static func said(_ d: Dhikr) -> String { d.source.isEmpty ? d.text : d.text + "\n" + T("quiz_source") + ": " + d.source }
    static func said(_ q: QuizQuestion, answered: Bool) -> String {
        let asked = [q.text, q.quote].compactMap { $0 }.joined(separator: "\n")
        return answered ? T("moment_question_done", asked, q.options[q.answer], q.source) : T("quiz_daily_title") + ": " + asked + "\n" + q.options.joined(separator: "، ")
    }
}

/// The dhikr or the question under Siri's answer, on Najwa's own night.
struct MomentCard: View {
    let text: String
    var quote: String?
    var options: [String] = []
    let source: String
    var answer = false
    let prefs: Preferences
    var body: some View {
        let ink = WidgetPalette(light: false)
        VStack(spacing: 12) {
            VStack(spacing: 10) {
                if options.isEmpty { Text(text).font(DhikrFont.font(.naskh, 23)).lineSpacing(6) } else { Text(quizArabic(text, prefs)).font(.headline) }
                if let quote { Text(quote).font(DhikrFont.font(.naskh, 21)).lineSpacing(6) }
                ForEach(options, id: \.self) { o in
                    Text(quizArabic(o, prefs, scripture: true)).font(.subheadline).padding(.vertical, 8).padding(.horizontal, 12).frame(maxWidth: .infinity)
                        .background(ink.chip, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .environment(\.layoutDirection, .rightToLeft)
            if !source.isEmpty { Text(source).font(.caption).foregroundStyle(ink.secondary) }
            if answer { Button(intent: OpenPageIntent(.daily)) { Text(t: "quiz_daily_answer").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity, minHeight: 32) }.tint(ink.mark) }
        }
        .multilineTextAlignment(.center).foregroundStyle(ink.text).padding(16).frame(maxWidth: .infinity).background(ink.background)
    }
}
