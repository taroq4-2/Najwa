import AppIntents
import UserNotifications
import NajwaCore

// Only the app declares its Siri phrases and Focus filter (the widget extension shares the intents themselves).

struct NajwaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextPrayerIntent(), phrases: ["Next prayer in \(.applicationName)", "متى الصلاة القادمة في \(.applicationName)",
                                                          "How long until iqama in \(.applicationName)", "كم بقي على الإقامة في \(.applicationName)"],
                    shortTitle: "intent_next_title", systemImageName: "clock")
        AppShortcut(intent: TasbeehIntent(), phrases: ["Tasbeeh in \(.applicationName)", "تسبيحة في \(.applicationName)"],
                    shortTitle: "intent_tasbeeh_title", systemImageName: "circle.dotted.circle")
        AppShortcut(intent: MarkPrayerIntent(), phrases: ["Mark prayer in \(.applicationName)", "سجّل صلاتي في \(.applicationName)",
                                                          "Mark \(\.$prayer) in \(.applicationName)", "سجّل \(\.$prayer) في \(.applicationName)"],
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
    /// Chosen for the Sleep Focus: when it begins, the adhkar of sleep are offered once.
    @Parameter(title: "focus_filter_sleep_ios", default: false) var sleepAdhkar: Bool
    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: LocalizedStringResource("focus_filter_title"),
                              subtitle: quietReminders ? LocalizedStringResource("focus_filter_quiet") : LocalizedStringResource("focus_filter_all"))
    }
    var appContext: FocusFilterAppContext {
        FocusFilterAppContext(notificationFilterPredicate: quietReminders ? NSPredicate(format: "SELF IN %@", ["prayer"]) : nil)
    }
    func perform() async throws -> some IntentResult {
        // Run with its defaults when the Focus ends, so nothing is offered then.
        guard sleepAdhkar else { return .result() }
        let prefs = SettingsStore.load(), day = WorshipDay.today(Date(), prefs), state = WorshipFile.load()
        guard state.left(.sleep, day) > 0 else { return .result() }
        let c = UNMutableNotificationContent()
        c.title = T("sleep_adhkar_title"); c.body = T("reminder_adhkar_text")
        c.userInfo = ["page": "adhkar/sleep"]; c.sound = nil; c.filterCriteria = "prayer"
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "focus:sleep:\(day)", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)))
        return .result()
    }
}
