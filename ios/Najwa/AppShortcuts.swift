import AppIntents
import NajwaCore

// Only the app declares its Siri phrases and Focus filter (the widget extension shares the intents themselves).

struct NajwaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextPrayerIntent(), phrases: ["Next prayer in \(.applicationName)", "متى الصلاة القادمة في \(.applicationName)"],
                    shortTitle: "intent_next_title", systemImageName: "clock")
        AppShortcut(intent: TasbeehIntent(), phrases: ["Tasbeeh in \(.applicationName)", "تسبيحة في \(.applicationName)"],
                    shortTitle: "intent_tasbeeh_title", systemImageName: "circle.dotted.circle")
        AppShortcut(intent: MarkPrayerIntent(), phrases: ["Mark prayer in \(.applicationName)", "سجّل صلاتي في \(.applicationName)"],
                    shortTitle: "intent_mark_title", systemImageName: "checkmark.circle")
        AppShortcut(intent: OpenPageIntent(), phrases: ["Open \(.applicationName)", "افتح \(.applicationName)", "Open \(\.$page) in \(.applicationName)", "افتح \(\.$page) في \(.applicationName)"],
                    shortTitle: "intent_open_title", systemImageName: "book")
        AppShortcut(intent: OpenAdhkarIntent(), phrases: ["\(\.$category) adhkar in \(.applicationName)", "أذكار \(\.$category) في \(.applicationName)"],
                    shortTitle: "tab_adhkar", systemImageName: "circle.dotted.circle")
        AppShortcut(intent: PrepareTimersIntent(), phrases: ["Prepare timers in \(.applicationName)", "جهّز مؤقتات \(.applicationName)"],
                    shortTitle: "intent_timers_title", systemImageName: "timer")
        AppShortcut(intent: SilenceNowIntent(), phrases: ["Prayer silence in \(.applicationName)", "صمت الصلاة في \(.applicationName)"],
                    shortTitle: "notify.silence_action", systemImageName: "moon.fill")
    }
}

/// Focus filter: while a chosen Focus is on (a "Prayer" Focus, say), prayers come through and gentle reminders wait in silence.
struct NajwaFocusFilter: SetFocusFilterIntent {
    static let title: LocalizedStringResource = "focus_filter_title"
    static let description: IntentDescription? = IntentDescription("focus_filter_help")
    /// iOS runs the filter with its defaults when the Focus ends, so the default lets everything through.
    @Parameter(title: "focus_filter_quiet", default: false) var quietReminders: Bool
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource("focus_filter_title"),
                              subtitle: quietReminders ? LocalizedStringResource("focus_filter_quiet") : LocalizedStringResource("focus_filter_all"))
    }
    var appContext: FocusFilterAppContext {
        FocusFilterAppContext(notificationFilterPredicate: quietReminders ? NSPredicate(format: "SELF IN %@", ["prayer"]) : nil)
    }
    func perform() async throws -> some IntentResult { .result() }
}
