import Combine
import SwiftUI
import UserNotifications
import NajwaCore

// The challenge beside the rest of Najwa: its question opened from an alert, a link or Siri, its daily reminder, its week in one
// line, and its place in the settings' search.

extension AppModel {
    /// The civil day in the person's city, as the question of the day counts it.
    var questionDay: CivilDate { CivilDate(now, in: prefs.city.timeZone) }
    /// The question of the day itself; once answered, the challenge, where its answer stands. A test under way stays waiting there.
    func openQuestion() {
        reader = nil; tab = .quiz
        Task {
            let quiz = QuizModel.shared, day = questionDay
            await quiz.load()
            if quiz.state.daily[day.description] == nil { quiz.openDaily(day) } else { quiz.path = [] }
        }
    }
}

// MARK: The reminder

enum QuizReminder {
    private static let bank = QuizBank.inNajwa()
    /// The alert's words; false when that day's question is already answered.
    static func write(_ c: UNMutableNotificationContent, _ day: CivilDate, _ p: Preferences) -> Bool {
        guard QuizStore.load().daily[day.description] == nil else { return false }
        c.title = T("quiz_daily_title")
        // A question about a verse needs its verse in the mushaf's script, which an alert cannot draw.
        c.body = bank?.daily(day).flatMap { $0.quote == nil && $0.scripture != true ? NajwaFormat.render($0.text, p.digits, locale: Locale(identifier: "ar")) : nil } ?? T("quiz_reminder_text")
        return true
    }

    @MainActor private static var watch: AnyCancellable?
    /// Answered, wherever it was opened from: its alert goes at once, and those of days gone by with it.
    @MainActor static func follow() {
        watch = QuizModel.shared.$state.map(\.daily).removeDuplicates().dropFirst().sink { daily in
            let zone = SettingsStore.load().city.timeZone, today = CivilDate(Date(), in: zone)
            NotificationScheduler.drop { id in
                guard id.hasPrefix("quiz:"), let at = id.split(separator: ":").last.flatMap({ Double($0) }) else { return false }
                let day = CivilDate(Date(timeIntervalSince1970: at), in: zone)
                return day < today || daily[day.description] != nil
            }
        }
    }
}

/// The hour of the reminder, and today's own when a prayer moves it.
struct QuizReminderTime: View {
    @EnvironmentObject private var model: AppModel
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = model.prefs.city.timeZone; return c }
    private var chosen: Date { calendar.date(bySettingHour: model.prefs.quizReminderAt / 60, minute: model.prefs.quizReminderAt % 60, second: 0, of: model.now) ?? model.now }
    var body: some View {
        DatePicker(T("quiz_reminder_time"), selection: Binding(get: { chosen }, set: { d in
            let t = calendar.dateComponents([.hour, .minute], from: d)
            model.prefs.quizReminderAt = (t.hour ?? 0) * 60 + (t.minute ?? 0)
        }), displayedComponents: .hourAndMinute).environment(\.timeZone, model.prefs.city.timeZone).accessibilityIdentifier("quiz.reminder.time")
        if let at = quizMoment(model.questionDay, model.days.flatMap(\.prayers), model.prefs), abs(at.timeIntervalSince(chosen)) > 60 {
            Text(T("quiz_reminder_moved", model.time(at))).font(.footnote).foregroundStyle(Ui.amber).accessibilityIdentifier("quiz.reminder.moved")
        }
    }
}

// MARK: The week

/// The challenge's week in one line, beside the week's worship and never counted with it; nil when nothing was done.
func quizWeekText(_ p: Preferences, _ s: QuizState, _ day: CivilDate) -> String? {
    let w = QuizWeek.build(s, day, zone: p.city.timeZone)
    guard !w.isEmpty else { return nil }
    let parts = [w.answered > 0 ? T("quiz_week_daily", NajwaFormat.number(w.answered, p), NajwaFormat.number(7, p)) : nil, w.right > 0 ? T("quiz_week_right", NajwaFormat.number(w.right, p)) : nil,
                 w.tests > 0 ? T("quiz_week_tests", NajwaFormat.number(w.tests, p)) : nil, w.best.map { T("quiz_week_best", quizPercent($0, p)) }]
    return T("tab_quiz") + ": " + parts.compactMap { $0 }.joined(separator: " · ")
}

struct QuizWeekLine: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    var body: some View {
        if let text = quizWeekText(model.prefs, quiz.state, model.questionDay) {
            Divider()
            Button { model.open(.quiz) } label: {
                Label { Text(text).foregroundStyle(Ui.secondary) } icon: { Image(systemName: "trophy").foregroundStyle(Ui.amber) }
                    .font(.subheadline).multilineTextAlignment(.leading).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityIdentifier("log.quizweek")
        }
    }
}

// MARK: The search

/// The challenge has a tab and no settings page: the search leads to it all the same.
struct QuizSearchRow: View {
    let open: () -> Void
    private static let keys = ["tab_quiz", "quiz_daily_title", "quiz_levels_title"]
    static func matches(_ wanted: String, _ terms: [String]) -> Bool {
        let text = NajwaFormat.searchKey(keys.flatMap { [T($0), SettingsPage.english($0)] }.joined(separator: " ") + " تحدي اختبار اسئلة مسابقة سؤال شهادة معلومات quiz test questions certificate")
        return text.contains(wanted) || !terms.isEmpty && terms.allSatisfy { SettingsPage.found($0, in: text) }
    }
    var body: some View { SearchedPlace(symbol: "trophy.fill", title: T("tab_quiz"), text: T("new_quiz_text"), id: "tool.tab_quiz", open: open) }
}
/// One of the bar's places, found from the settings' search.
struct SearchedPlace: View {
    let symbol: String, title: String, text: String, id: String, open: () -> Void
    var body: some View {
        Button(action: open) {
            HStack(spacing: 14) {
                IconBadge(symbol: symbol, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(Ui.text)
                    Text(text).font(.caption).foregroundStyle(Ui.secondary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading).padding(.horizontal, 14).padding(.vertical, 12).contentShape(Rectangle())
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22, style: .continuous))
        }.buttonStyle(.plain).accessibilityIdentifier(id)
    }
}
