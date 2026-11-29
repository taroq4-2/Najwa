import AppIntents
import NajwaCore

// Only the app declares its Siri phrases and Focus filter (the widget extension shares the intents themselves).

struct NajwaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextPrayerIntent(), phrases: ["Next prayer in \(.applicationName)", "متى الصلاة القادمة في \(.applicationName)"],
                    shortTitle: "intent_next_title", systemImageName: "clock")
        AppShortcut(intent: TasbeehIntent(), phrases: ["Tasbeeh in \(.applicationName)", "تسبيحة في \(.applicationName)"],
                    shortTitle: "intent_tasbeeh_title", systemImageName: "circle.dotted.circle")
        AppShortcut(intent: PrepareTimersIntent(), phrases: ["Prepare timers in \(.applicationName)", "جهّز مؤقتات \(.applicationName)"],
                    shortTitle: "intent_timers_title", systemImageName: "timer")
        AppShortcut(intent: SilenceMinutesIntent(), phrases: ["Prayer silence in \(.applicationName)", "صمت الصلاة في \(.applicationName)"],
                    shortTitle: "intent_silence_title", systemImageName: "moon.fill")
    }
}

/// Focus filter: while a chosen Focus is on (a "Prayer" Focus, say), Najwa holds back its gentle reminders.
struct NajwaFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "focus_filter_title"
    static let description: IntentDescription? = IntentDescription("focus_filter_help")
    @Parameter(title: "focus_filter_quiet", default: true) var quietReminders: Bool
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource("focus_filter_title"),
                              subtitle: quietReminders ? LocalizedStringResource("focus_filter_quiet") : LocalizedStringResource("focus_filter_all"))
    }
    func perform() async throws -> some IntentResult {
        SettingsStore.defaults.set(quietReminders, forKey: "najwa.focus.quiet")
        return .result()
    }
}
