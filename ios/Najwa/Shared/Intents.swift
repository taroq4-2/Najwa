import AppIntents
import ActivityKit
import WidgetKit
import NajwaCore

// App Intents shared by the app, the interactive widgets, Control Center, Siri and Shortcuts.

/// Only the widgets that show what changed, so the system's budget is kept for the prayer times.
func reloadNajwaWidgets(_ kinds: [String] = ["NajwaDayWidget", "NajwaHasanatWidget", "NajwaLogWidget", "NajwaQuranWidget", "NajwaTasbeehWidget"]) {
    for k in kinds { WidgetCenter.shared.reloadTimelines(ofKind: k) }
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

/// Marks a prayer as prayed (or clears it), from a widget or Siri.
struct MarkPrayerIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_mark_title"
    static let description = IntentDescription("intent_mark_help")
    @Parameter(title: "intent_prayer") var prayer: PrayerChoice
    @Parameter(title: "intent_jamaah", default: false) var jamaah: Bool
    /// Widgets: prayed, then in congregation, then cleared.
    @Parameter(title: "intent_toggle", default: false) var toggle: Bool
    /// The worship day the widget showed (yyyy-mm-dd); today when empty.
    @Parameter(title: "timetable_day", default: "") var day: String
    init() {}
    init(_ p: Prayer, jamaah: Bool = false, toggle: Bool = false, day: CivilDate? = nil) {
        prayer = PrayerChoice(rawValue: p.rawValue) ?? .fajr
        self.jamaah = jamaah
        self.toggle = toggle
        self.day = day?.description ?? ""
    }
    func perform() async throws -> some IntentResult {
        let prefs = SettingsStore.load(), now = Date(), p = prayer.prayer
        let date = CivilDate(iso: day) ?? WorshipDay.today(now, prefs)
        guard prefs.prayerLog, let at = PrayerCalculator().calculate(date, prefs).time(p), at <= now else { return .result() }
        WorshipFile.mutate { s in
            let old = s.log.status(date, p)
            let new: PrayerStatus? = toggle ? (old == nil || old == .missed ? .onTime : old == .jamaah ? nil : .jamaah) : (jamaah ? .jamaah : .onTime)
            s.setPrayer(date, p, new)
        }
        await PrayerTimers.mark(p, at)
        reloadNajwaWidgets()
        return .result()
    }
}

/// "Prayed" on the timer itself: records it and the timer says so.
struct PrayedFromTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "intent_mark_title"
    static let isDiscoverable = false
    @Parameter(title: "intent_prayer") var prayer: PrayerChoice
    @Parameter(title: "timetable_day") var at: Date
    init() {}
    init(_ p: Prayer, at: Date) { prayer = PrayerChoice(rawValue: p.rawValue) ?? .fajr; self.at = at }
    func perform() async throws -> some IntentResult {
        let prefs = SettingsStore.load(), p = prayer.prayer
        if prefs.prayerLog {
            let day = CivilDate(at, in: prefs.city.timeZone)
            WorshipFile.mutate { $0.setPrayer(day, p, .onTime) }
            reloadNajwaWidgets()
        }
        await PrayerTimers.mark(p, at)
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
        reloadNajwaWidgets(["NajwaTasbeehWidget", "NajwaDayWidget", "NajwaHasanatWidget"])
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
        let text = T(c.phase == .iqama ? "intent_next_iqama" : "intent_next_dialog", prefs.prayerName(c), NajwaFormat.time(c.target, prefs))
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
    case home, mushaf, adhkar, tasbeeh, log, qibla, timetable, hasanat, silence, settings
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "intent_page")
    static let caseDisplayRepresentations: [NajwaPage: DisplayRepresentation] = [
        .home: "tab.home", .mushaf: "tab_mushaf", .adhkar: "tab_adhkar", .tasbeeh: "tasbeeh_title", .log: "log_title", .qibla: "qibla_title",
        .timetable: "timetable_title", .hasanat: "day_hasanat_title", .silence: "settings.silence", .settings: "tab.settings",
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
        let prefs = SettingsStore.load()
        await PrayerTimers.sync(prefs)
        await PrayerTimers.prepareAll?(prefs)
        return .result()
    }
}

// MARK: Timers

/// Starts, schedules and ends the prayer timers.
enum PrayerTimers {
    /// iOS allows only a few scheduled activities per app; one per prayer covers a whole day.
    static let ahead = 5
    @MainActor static var lastError = ""
    /// Set by the app: the daily automation also renews alerts and alarms.
    nonisolated(unsafe) static var prepareAll: (@Sendable (Preferences) async -> Void)?
    private static let dismissedKey = "najwa.timers.dismissed"

    @MainActor static func sync(_ prefs: Preferences, now: Date = Date()) async {
        let wanted = Array(liveTimers(from: now, prefs: prefs).prefix(ahead))
        let keys = Dictionary(wanted.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let digits = NajwaFormat.arabicDigits(prefs.digits)
        var dismissed = SettingsStore.defaults.stringArray(forKey: dismissedKey) ?? []
        for activity in Activity<PrayerTimerAttributes>.activities {
            let state = activity.content.state, a: PrayerTimerAttributes = activity.attributes
            // A timer the person swiped away does not come back for the same prayer.
            if activity.activityState == .dismissed, !dismissed.contains(a.key) { dismissed.append(a.key) }
            if a.isDemo { if state.end <= now { await activity.end(nil, dismissalPolicy: .immediate) }; continue }
            let last = a.kind == .adhan && !a.continuous ? state.adhan.addingTimeInterval(60) : state.end
            let running = activity.activityState == .active || activity.activityState == .stale
            let sameLook = a.look == prefs.timerLook && a.arabicDigits == digits && a.city == prefs.city.name && a.silence == prefs.silenceButton
            let keep: Bool
            if let w = keys[a.key] {
                let end = prefs.timerPrayer ? w.end : w.iqama
                keep = sameLook && w.adhan == state.adhan && w.iqama == state.iqama && end == state.end && a.continuous == continuous(w, prefs) && (running || w.showFrom == state.from)
            } else {
                // The running prayer stays through its iqama and its window.
                keep = running && sameLook && a.continuous && prefs.timerAdhan && prefs.timerPrayers.contains(Prayer(rawValue: a.prayer) ?? .fajr) && state.adhan <= now
            }
            if last <= now || !keep { await activity.end(nil, dismissalPolicy: .immediate); continue }
            // After the adhan the next redraw is due at the iqama.
            if running && a.kind == .adhan && a.continuous && state.adhan <= now && state.iqama > now && activity.content.staleDate != state.iqama {
                await activity.update(ActivityContent(state: state, staleDate: state.iqama, relevanceScore: 100))
            }
        }
        SettingsStore.defaults.set(Array(dismissed.suffix(20)), forKey: dismissedKey)
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let live = Activity<PrayerTimerAttributes>.activities.filter { $0.activityState != .ended && $0.activityState != .dismissed }
        let have = Set(live.map(\.attributes.key)), adhans = Set(live.filter(\.attributes.continuous).map(\.content.state.adhan))
        for w in wanted where !have.contains(w.id) && !dismissed.contains(w.id) {
            if w.kind == .iqama && adhans.contains(w.adhan) { continue }
            let attributes = PrayerTimerAttributes(prayer: w.prayer.rawValue, city: prefs.city.name, key: w.id, kind: w.kind, continuous: continuous(w, prefs), look: prefs.timerLook, silence: prefs.silenceButton, arabicDigits: digits,
                                                   jumuah: prefs.isJumuah(PrayerEvent(prayer: w.prayer, time: w.adhan)))
            let state = PrayerTimerAttributes.ContentState(adhan: w.adhan, iqama: w.iqama, end: prefs.timerPrayer ? w.end : w.iqama, from: w.showFrom)
            let content = ActivityContent(state: state, staleDate: w.target, relevanceScore: 100)
            do {
                if w.showFrom <= now {
                    _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
                } else {
                    let title = T(w.kind == .adhan ? "timer_alert_adhan" : "timer_alert_iqama", attributes.name(state))
                    let alert = AlertConfiguration(title: LocalizedStringResource(stringLiteral: title), body: LocalizedStringResource(stringLiteral: prefs.city.name), sound: prefs.timerAlert ? .default : .named("silence.caf"))
                    _ = try Activity.request(attributes: attributes, content: content, pushType: nil, style: .standard, alertConfiguration: alert, start: w.showFrom)
                }
            } catch {
                lastError = String(describing: error)
                // The system's limit: the rest are scheduled next time. Any other refusal concerns this timer only.
                if let e = error as? ActivityAuthorizationError, e == .targetMaximumExceeded || e == .globalMaximumExceeded { break }
            }
        }
    }
    private static func continuous(_ w: TimerWindow, _ p: Preferences) -> Bool { p.timerContinuous && p.timerIqama && w.kind == .adhan }

    /// The timer of a prayer just recorded.
    static func mark(_ p: Prayer, _ adhan: Date) async {
        for a in Activity<PrayerTimerAttributes>.activities where a.attributes.prayer == p.rawValue && abs(a.content.state.adhan.timeIntervalSince(adhan)) < 60 && !a.attributes.isDemo {
            var s = a.content.state
            s.prayed = true
            await a.end(ActivityContent(state: s, staleDate: nil), dismissalPolicy: .after(Date().addingTimeInterval(8)))
        }
    }
    /// How many timers are waiting or running, for the settings page.
    static var scheduled: Int {
        Activity<PrayerTimerAttributes>.activities.filter { $0.activityState != .ended && $0.activityState != .dismissed }.count
    }

    /// A one-minute sample timer, so the Dynamic Island can be tried from the settings.
    @MainActor static func demo(_ prefs: Preferences, minutes: Double = 1) async -> Bool {
        let now = Date(), target = now.addingTimeInterval(minutes * 60)
        let a = PrayerTimerAttributes(prayer: Prayer.asr.rawValue, city: prefs.city.name, key: "demo:\(now.timeIntervalSince1970)", kind: .adhan, continuous: true, look: prefs.timerLook, arabicDigits: NajwaFormat.arabicDigits(prefs.digits))
        let s = PrayerTimerAttributes.ContentState(adhan: target, iqama: target.addingTimeInterval(60), end: target.addingTimeInterval(120), from: now)
        do {
            for old in Activity<PrayerTimerAttributes>.activities where old.attributes.isDemo { await old.end(nil, dismissalPolicy: .immediate) }
            _ = try Activity.request(attributes: a, content: ActivityContent(state: s, staleDate: target, relevanceScore: 100), pushType: nil)
            return true
        } catch {
            lastError = String(describing: error)
            return false
        }
    }
}
