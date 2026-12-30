import AppIntents
import UserNotifications
import NajwaCore

// Only the app declares its Siri phrases and Focus filter (the widget extension shares the intents themselves).

struct NajwaShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextPrayerIntent(), phrases: ["Next prayer in \(.applicationName)", "متى الصلاة القادمة في \(.applicationName)",
                                                          "How long until iqama in \(.applicationName)", "كم بقي على الإقامة في \(.applicationName)"],
                    shortTitle: "intent_next_title", systemImageName: "clock")
        AppShortcut(intent: PrayerTimeIntent(), phrases: ["When is \(\.$prayer) in \(.applicationName)", "متى \(\.$prayer) في \(.applicationName)"],
                    shortTitle: "intent_time_title_ios", systemImageName: "clock.badge.questionmark")
        AppShortcut(intent: TasbeehIntent(), phrases: ["Tasbeeh in \(.applicationName)", "تسبيحة في \(.applicationName)"],
                    shortTitle: "intent_tasbeeh_title", systemImageName: "hand.tap")
        AppShortcut(intent: MarkPrayerIntent(), phrases: ["Mark prayer in \(.applicationName)", "سجّل صلاتي في \(.applicationName)",
                                                          "Mark \(\.$prayer) in \(.applicationName)", "سجّل \(\.$prayer) في \(.applicationName)"],
                    shortTitle: "intent_mark_title", systemImageName: "checkmark.circle")
        AppShortcut(intent: OpenPageIntent(), phrases: ["Open \(.applicationName)", "افتح \(.applicationName)", "Open \(\.$page) in \(.applicationName)", "افتح \(\.$page) في \(.applicationName)"],
                    shortTitle: "intent_open_title", systemImageName: "book")
        AppShortcut(intent: OpenSurahIntent(), phrases: ["Open surah \(\.$surah) in \(.applicationName)", "افتح سورة \(\.$surah) في \(.applicationName)"],
                    shortTitle: "intent_surah_title_ios", systemImageName: "text.book.closed")
        AppShortcut(intent: OpenAdhkarIntent(), phrases: ["\(\.$category) adhkar in \(.applicationName)", "أذكار \(\.$category) في \(.applicationName)"],
                    shortTitle: "tab_adhkar", systemImageName: "circle.dotted.circle")
        AppShortcut(intent: PrepareTimersIntent(), phrases: ["Prepare timers in \(.applicationName)", "جهّز مؤقتات \(.applicationName)"],
                    shortTitle: "intent_timers_title", systemImageName: "timer")
        AppShortcut(intent: SilenceNowIntent(), phrases: ["Prayer silence in \(.applicationName)", "صمت الصلاة في \(.applicationName)"],
                    shortTitle: "notify.silence_action", systemImageName: "moon.fill")
        // The tenth, and iOS takes no more.
        AppShortcut(intent: MomentIntent(), phrases: ["\(\.$what) in \(.applicationName)", "\(\.$what) from \(.applicationName)", "\(\.$what) في \(.applicationName)", "\(\.$what) من \(.applicationName)"],
                    shortTitle: "intent_moment_title", systemImageName: "text.quote")
    }
}

/// A surah, by its Arabic or Latin name.
struct SurahEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "surah_ios")
    static let defaultQuery = SurahQuery()
    let id: Int
    let name: String
    let latin: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(Locale.current.language.languageCode?.identifier == "ar" ? name : latin)", subtitle: "\(Locale.current.language.languageCode?.identifier == "ar" ? latin : name)", synonyms: ["\(name)", "\(latin)"]) }
    init(_ s: Mushaf.Surah) { id = s.number; name = s.name; latin = s.latin }
}
struct SurahQuery: EntityStringQuery {
    private var all: [Mushaf.Surah] { Mushaf.shared()?.surahs ?? [] }
    func entities(for identifiers: [Int]) async throws -> [SurahEntity] { all.filter { identifiers.contains($0.number) }.map(SurahEntity.init) }
    func entities(matching string: String) async throws -> [SurahEntity] { all.filter { $0.matches(string) }.map(SurahEntity.init) }
    func suggestedEntities() async throws -> [SurahEntity] { all.map(SurahEntity.init) }
}
struct OpenSurahIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_surah_title_ios"
    static let description = IntentDescription("intent_surah_help_ios")
    static let openAppWhenRun = true
    @Parameter(title: "surah_ios") var surah: SurahEntity
    init() {}
    @MainActor func perform() async throws -> some IntentResult {
        SettingsStore.defaults.set("surah/\(surah.id)", forKey: "najwa.open.page")
        NotificationCenter.default.post(name: .najwaOpenPage, object: nil)
        return .result()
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
    /// The day's own bedtime reminder, still to come tonight, would say the same again.
    private func dropLater() async {
        let center = UNUserNotificationCenter.current(), end = Date().timeIntervalSince1970 + 12 * 3600
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("sleepAdhkar:") && ($0.split(separator: ":").last.flatMap { Double($0) } ?? .infinity) < end }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
    func perform() async throws -> some IntentResult {
        // Run with its defaults when the Focus ends, so nothing is offered then.
        guard sleepAdhkar else { return .result() }
        let prefs = SettingsStore.load(), day = WorshipDay.today(Date(), prefs), state = WorshipFile.load()
        guard state.left(.sleep, day) > 0 else { return .result() }
        let c = UNMutableNotificationContent()
        c.title = prefs.hideDetails ? T("system_brand") : T("sleep_adhkar_title"); c.body = prefs.hideDetails ? T("system_private_alert") : T("reminder_adhkar_text")
        c.userInfo = ["page": "adhkar/sleep"]; c.sound = nil; c.filterCriteria = "prayer"
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "focus:sleep:\(day)", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)))
        // Kept, so the next plan does not add tonight's own reminder again.
        SettingsStore.defaults.set(day.description, forKey: "najwa.sleep.offered")
        await dropLater()
        return .result()
    }
}
