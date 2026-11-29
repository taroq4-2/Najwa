import AppIntents
import ActivityKit
import WidgetKit
import NajwaCore

// App Intents shared by the app, the interactive widgets, Control Center, Siri and Shortcuts.

func reloadNajwaWidgets() {
    WidgetCenter.shared.reloadAllTimelines()
    ControlCenter.shared.reloadAllControls()
}

/// The obligatory prayers, for Siri and Shortcuts.
enum PrayerChoice: String, AppEnum {
    case fajr = "FAJR", dhuhr = "DHUHR", asr = "ASR", maghrib = "MAGHRIB", isha = "ISHA"
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "intent_prayer")
    static let caseDisplayRepresentations: [PrayerChoice: DisplayRepresentation] = [
        .fajr: "prayer.FAJR", .dhuhr: "prayer.DHUHR", .asr: "prayer.ASR", .maghrib: "prayer.MAGHRIB", .isha: "prayer.ISHA",
    ]
    var prayer: Prayer { Prayer(rawValue: rawValue) ?? .fajr }
}

/// Marks a prayer of today as prayed (or clears it), from a widget or Siri.
struct MarkPrayerIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_mark_title"
    static let description = IntentDescription("intent_mark_help")
    @Parameter(title: "intent_prayer") var prayer: PrayerChoice
    @Parameter(title: "intent_jamaah", default: false) var jamaah: Bool
    @Parameter(title: "intent_toggle", default: false) var toggle: Bool
    init() {}
    init(_ p: Prayer, jamaah: Bool = false, toggle: Bool = false) {
        prayer = PrayerChoice(rawValue: p.rawValue) ?? .fajr
        self.jamaah = jamaah
        self.toggle = toggle
    }
    func perform() async throws -> some IntentResult {
        let prefs = SettingsStore.load()
        let day = WorshipDay.today(Date(), prefs)
        WorshipFile.mutate { s in
            let old = s.log.status(day, prayer.prayer)
            let new: PrayerStatus? = toggle && old?.prayed == true ? nil : (jamaah ? .jamaah : .onTime)
            s.setPrayer(day, prayer.prayer, new)
        }
        reloadNajwaWidgets()
        return .result()
    }
}

/// One tasbeeh, from a widget, Control Center or the Action button.
struct TasbeehIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_tasbeeh_title"
    static let description = IntentDescription("intent_tasbeeh_help")
    func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        let day = WorshipDay.today(Date(), SettingsStore.load())
        let (state, _) = WorshipFile.mutate { s in _ = s.tapTasbeeh(day) }
        reloadNajwaWidgets()
        return .result(value: state.tasbeeh.count)
    }
}

/// The next prayer and how long is left: "When is the next prayer in Najwa?"
struct NextPrayerIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_next_title"
    static let description = IntentDescription("intent_next_help")
    func perform() async throws -> some IntentResult & ReturnsValue<Date?> & ProvidesDialog {
        let prefs = SettingsStore.load()
        guard let c = prayerCountdown(PrayerCalculator().around(Date(), prefs).flatMap(\.events), now: Date(), prefs: prefs) else {
            return .result(value: nil, dialog: IntentDialog(stringLiteral: T("intent_next_none")))
        }
        let text = T(c.phase == .iqama ? "intent_next_iqama" : "intent_next_dialog", c.prayer.name, NajwaFormat.time(c.target, prefs))
        return .result(value: c.target, dialog: IntentDialog(stringLiteral: text))
    }
}

/// When the silence of the current (or next) prayer ends: the value for "Set Focus … until" in Shortcuts.
struct SilenceMinutesIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_silence_title"
    static let description = IntentDescription("intent_silence_help")
    func perform() async throws -> some IntentResult & ReturnsValue<Date> {
        let prefs = SettingsStore.load(), now = Date()
        let events = PrayerCalculator().around(now, prefs).flatMap(\.events).filter { $0.prayer.isPrayer }
        func end(_ e: PrayerEvent) -> Date { e.time.addingTimeInterval(TimeInterval(prefs.window(e) * 60)) }
        // The prayer running now, or the next one when it is at most fifteen minutes away.
        let running = events.last { $0.time <= now && end($0) > now }
        let soon = events.first { $0.time > now && $0.time.timeIntervalSince(now) <= 900 }
        return .result(value: (running ?? soon).map(end) ?? now.addingTimeInterval(1800))
    }
}

/// Opens a page of the app.
enum NajwaPage: String, AppEnum {
    case home, mushaf, adhkar, tasbeeh, log, qibla
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "intent_page")
    static let caseDisplayRepresentations: [NajwaPage: DisplayRepresentation] = [
        .home: "tab.home", .mushaf: "tab_mushaf", .adhkar: "tab_adhkar", .tasbeeh: "tasbeeh_title", .log: "log_title", .qibla: "qibla_title",
    ]
}

struct OpenPageIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_open_title"
    static let openAppWhenRun = true
    @Parameter(title: "intent_page") var page: NajwaPage
    init() {}
    init(_ page: NajwaPage) { self.page = page }
    @MainActor func perform() async throws -> some IntentResult {
        SettingsStore.defaults.set(page.rawValue, forKey: "najwa.open.page")
        NotificationCenter.default.post(name: .najwaOpenPage, object: nil)
        return .result()
    }
}

extension Notification.Name { static let najwaOpenPage = Notification.Name("najwa.open.page") }

/// Prepares the next prayers' Dynamic Island timers. Run it from a daily Shortcuts automation and the timers appear
/// even on days the app is not opened.
struct PrepareTimersIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "intent_timers_title"
    static let description = IntentDescription("intent_timers_help")
    func perform() async throws -> some IntentResult {
        await PrayerTimers.sync(SettingsStore.load())
        return .result()
    }
}

// MARK: Timers

/// Starts, schedules and ends the prayer timers.
enum PrayerTimers {
    /// iOS allows only a few scheduled activities per app; one per prayer covers a whole day.
    static let ahead = 5
    @MainActor static var lastError = ""

    @MainActor static func sync(_ prefs: Preferences, now: Date = Date()) async {
        let wanted = Array(liveTimers(from: now, prefs: prefs).prefix(ahead))
        let keys = Dictionary(uniqueKeysWithValues: wanted.map { ($0.id, $0) })
        for activity in Activity<PrayerTimerAttributes>.activities {
            let state = activity.content.state
            let a: PrayerTimerAttributes = activity.attributes
            let last = a.kind == .adhan && !a.continuous ? state.adhan.addingTimeInterval(60) : state.end
            let running = activity.activityState == .active || activity.activityState == .stale
            // A running continuous timer stays through its iqama; anything changed or finished goes.
            let keep = keys[a.key].map { a.look == prefs.timerLook && a.face == prefs.face && a.arabicDigits == NajwaFormat.arabicDigits(prefs.digits) && a.city == prefs.city.name && $0.adhan == state.adhan && $0.iqama == state.iqama } ?? (running && a.continuous && state.iqama > now && prefs.timerAdhan)
            if last <= now || !keep { await activity.end(nil, dismissalPolicy: .immediate) }
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let live = Activity<PrayerTimerAttributes>.activities.filter { $0.activityState != .ended && $0.activityState != .dismissed }
        let have = Set(live.map(\.attributes.key)), adhans = Set(live.filter(\.attributes.continuous).map(\.content.state.adhan))
        for w in wanted where !have.contains(w.id) {
            if w.kind == .iqama && adhans.contains(w.adhan) { continue }
            let continuous = prefs.timerContinuous && prefs.timerIqama && w.kind == .adhan
            let attributes = PrayerTimerAttributes(prayer: w.prayer.rawValue, city: prefs.city.name, key: w.id, kind: w.kind, continuous: continuous, look: prefs.timerLook, silence: prefs.silenceButton, arabicDigits: NajwaFormat.arabicDigits(prefs.digits), face: prefs.face)
            let content = ActivityContent(state: PrayerTimerAttributes.ContentState(adhan: w.adhan, iqama: w.iqama, end: prefs.timerPrayer ? w.end : w.iqama, from: w.showFrom),
                                          staleDate: w.target, relevanceScore: 100)
            do {
                if w.showFrom <= now {
                    _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
                } else {
                    let title = T(w.kind == .adhan ? "timer_alert_adhan" : "timer_alert_iqama", attributes.prayerName)
                    let alert = AlertConfiguration(title: LocalizedStringResource(stringLiteral: title), body: LocalizedStringResource(stringLiteral: prefs.city.name), sound: .default)
                    _ = try Activity.request(attributes: attributes, content: content, pushType: nil, style: .standard, alertConfiguration: alert, start: w.showFrom)
                }
            } catch { break } // The system's limit: the rest are scheduled next time.
        }
    }

    /// How many timers are waiting or running, for the settings page.
    static var scheduled: Int {
        Activity<PrayerTimerAttributes>.activities.filter { $0.activityState != .ended && $0.activityState != .dismissed }.count
    }

    /// A one-minute sample timer, so the Dynamic Island can be tried from the settings.
    @MainActor static func demo(_ prefs: Preferences, minutes: Double = 1) async -> Bool {
        let now = Date(), target = now.addingTimeInterval(minutes * 60)
        let a = PrayerTimerAttributes(prayer: Prayer.asr.rawValue, city: prefs.city.name, key: "demo:\(now.timeIntervalSince1970)", kind: .adhan, continuous: true, look: prefs.timerLook, arabicDigits: NajwaFormat.arabicDigits(prefs.digits), face: prefs.face)
        let s = PrayerTimerAttributes.ContentState(adhan: target, iqama: target.addingTimeInterval(60), end: target.addingTimeInterval(120), from: now)
        do {
            _ = try Activity.request(attributes: a, content: ActivityContent(state: s, staleDate: target, relevanceScore: 100), pushType: nil)
            return true
        } catch {
            lastError = String(describing: error)
            return false
        }
    }
}
