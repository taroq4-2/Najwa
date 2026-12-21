import AppIntents
import SwiftUI
import ActivityKit
import WidgetKit
import NajwaCore

// App Intents shared by the app, the interactive widgets, Control Center, Siri and Shortcuts.

/// Only the widgets that show what changed, so the system's budget is kept for the prayer times.
private let worshipWidgets = ["NajwaDayWidget", "NajwaHasanatWidget", "NajwaLogWidget", "NajwaQuranWidget", "NajwaTasbeehWidget", "NajwaNowWidget"]
/// A prayer recorded outside the app: the prayer widgets move on to the next adhan as well.
let prayerWidgets = worshipWidgets + ["NajwaPrayerWidget", "NajwaListWidget", "NajwaClearWidget"]
func reloadNajwaWidgets(_ kinds: [String]? = nil) {
    let kinds = kinds ?? worshipWidgets
    for k in kinds { WidgetCenter.shared.reloadTimelines(ofKind: k) }
    ControlCenter.shared.reloadControls(ofKind: "NajwaTasbeehControl")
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
struct MarkPrayerIntent: LiveActivityIntent { // runs in the app, so its reminders and timer follow
    static let title: LocalizedStringResource = "intent_mark_title"
    static let description = IntentDescription("intent_mark_help")
    /// None: the prayer whose time it is now.
    @Parameter(title: "intent_prayer") var prayer: PrayerChoice?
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
    func perform() async throws -> some IntentResult & ProvidesDialog {
        func say(_ s: String) -> IntentDialog { IntentDialog(stringLiteral: s) }
        let prefs = SettingsStore.load(), now = Date()
        let calc = PrayerCalculator(), today = WorshipDay.today(now, prefs)
        guard let p = prayer?.prayer ?? DayEngine.currentPrayer(now, calc.calculate(today, prefs), nextFajr: calc.calculate(today.adding(days: 1), prefs).time(.fajr)) else {
            throw $prayer.needsValueError()
        }
        // Before Fajr, "Fajr" means the one coming, not yesterday's.
        let date = CivilDate(iso: day) ?? (p == .fajr ? CivilDate(now, in: prefs.city.timeZone) : WorshipDay.today(now, prefs))
        guard prefs.prayerLog else { return .result(dialog: say(T("widget_log_disabled"))) }
        guard let at = PrayerCalculator().calculate(date, prefs).time(p), at <= now else { return .result(dialog: say(T("intent_mark_early", p.name))) }
        var new: PrayerStatus?
        let (_, _, saved) = WorshipFile.change { s in
            let old = s.log.status(date, p)
            if toggle {
                new = old == nil || old == .missed ? .onTime : old == .jamaah ? nil : .jamaah
                s.setPrayer(date, p, new)
            } else {
                s.markPrayed(date, p, jamaah: jamaah)
                new = s.log.status(date, p)
            }
        }
        guard saved else { return .result(dialog: say(T("worship_not_saved_ios"))) }
        if new?.prayed == true { await PrayerTimers.mark(p, at) }
        PrayerTimers.recorded?(p, date, new)
        reloadNajwaWidgets(prayerWidgets)
        // Cleared again: its timer comes back now, its reminders a moment later.
        if new == nil { await PrayerTimers.sync(prefs); Task { await PrayerTimers.prepareAll?(prefs) } }
        let name = prefs.prayerName(PrayerEvent(prayer: p, time: at))
        return .result(dialog: say(T(new == nil ? "intent_mark_cleared" : "intent_mark_done", name)))
    }
}

/// "Prayed" on the timer itself: records it and the timer says so.
struct PrayedFromTimerIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "intent_mark_title"
    static let isDiscoverable = false
    @Parameter(title: "intent_prayer") var prayer: PrayerChoice
    @Parameter(title: "timetable_day") var at: Date
    @Parameter(title: "intent_jamaah", default: false) var jamaah: Bool
    init() {}
    init(_ p: Prayer, at: Date, jamaah: Bool = false) { prayer = PrayerChoice(rawValue: p.rawValue) ?? .fajr; self.at = at; self.jamaah = jamaah }
    func perform() async throws -> some IntentResult {
        let prefs = SettingsStore.load(), p = prayer.prayer
        if prefs.prayerLog {
            // The worship day of that adhan: an Isha after midnight belongs to the day before.
            let day = WorshipDay.of(p, at: at, prefs)
            guard WorshipFile.change({ $0.markPrayed(day, p, jamaah: jamaah) }).saved else { return .result() }
            PrayerTimers.recorded?(p, day, jamaah ? .jamaah : .onTime)
            reloadNajwaWidgets(prayerWidgets)
        }
        // The card stays a little, with the way to the adhkar after the prayer.
        await PrayerTimers.mark(p, at, linger: 180)
        return .result()
    }
}

/// One count of the adhkar of the moment, from the widget: the first dhikr not yet finished goes down by one.
struct AdhkarTapIntent: AppIntent {
    static let title: LocalizedStringResource = "tab_adhkar"
    static let isDiscoverable = false
    @Parameter(title: "tab_adhkar") var category: AdhkarChoice
    init() {}
    init(_ c: AdhkarCategory) { category = AdhkarChoice(rawValue: c.rawValue) ?? .morning }
    func perform() async throws -> some IntentResult {
        let prefs = SettingsStore.load(), day = WorshipDay.today(Date(), prefs), c = AdhkarCategory(rawValue: category.rawValue) ?? .morning
        WorshipFile.mutate { s in
            var r = s.remaining(c, day)
            if let i = r.firstIndex(where: { $0 > 0 }) { r[i] -= 1; s.setRemaining(c, r, day) }
        }
        reloadNajwaWidgets(["NajwaAdhkarWidget", "NajwaDayWidget", "NajwaHasanatWidget", "NajwaNowWidget"])
        await MainActor.run { NotificationCenter.default.post(name: .najwaOpenPage, object: nil) }
        return .result()
    }
}

/// One tasbeeh, from a widget, Control Center or the Action button.
struct TasbeehIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_tasbeeh_title"
    static let description = IntentDescription("intent_tasbeeh_help")
    func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        let prefs = SettingsStore.load(), now = Date(), day = WorshipDay.today(now, prefs)
        let (state, _) = WorshipFile.mutate { s in
            // Only the tap that ends the three needs to know which prayer they follow.
            let next = s.tasbeeh.sequence && s.tasbeeh.step == 2 ? DaySummary.build(s, prefs, now: now, mushaf: nil).next : nil
            _ = s.tapTasbeeh(day, after: next?.kind == .afterPrayer ? next?.prayer : nil)
        }
        reloadNajwaWidgets(["NajwaTasbeehWidget", "NajwaDayWidget", "NajwaHasanatWidget"])
        // The app, if it is open, shows the new count at once.
        await MainActor.run { NotificationCenter.default.post(name: .najwaOpenPage, object: nil) }
        return .result(value: state.tasbeeh.count)
    }
}

/// The next prayer and how long is left: "When is the next prayer in Najwa?"
struct NextPrayerIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_next_title"
    static let description = IntentDescription("intent_next_help")
    func perform() async throws -> some IntentResult & ReturnsValue<Date?> & ProvidesDialog & ShowsSnippetView {
        let prefs = SettingsStore.load()
        let log = WorshipFile.load().log
        // Already prayed: the answer is the next adhan, as at home.
        guard let c = prayerCountdown(PrayerCalculator().around(Date(), prefs).flatMap(\.events), now: Date(), prefs: prefs, skip: { e in
            prefs.prayerLog && log.prayed(WorshipDay.of(e.prayer, at: e.time, prefs), e.prayer)
        }) else {
            return .result(value: nil, dialog: IntentDialog(stringLiteral: T("intent_next_none")), view: EmptyView().eraseToAnyView())
        }
        let text = T(c.phase == .iqama ? "intent_next_iqama" : "intent_next_dialog", prefs.prayerName(c), NajwaFormat.time(c.target, prefs))
        // Najwa's own card with the countdown running, under Siri's answer.
        let card = NajwaWidgetView(entry: PrayerEntry.make(at: Date(), prefs: prefs, log: log), family: .systemMedium).padding(14).background(WidgetPalette(light: false).background)
        return .result(value: c.target, dialog: IntentDialog(stringLiteral: text), view: card.eraseToAnyView())
    }
}

/// When the quiet time of the running prayer (or one at most fifteen minutes away) ends; nil when none is near.
func silenceEnd(_ prefs: Preferences, now: Date = Date()) -> Date? {
    let all = PrayerCalculator().around(now, prefs).flatMap(\.events).filter(\.prayer.isPrayer)
    func end(_ e: PrayerEvent) -> Date { e.time.addingTimeInterval(TimeInterval(prefs.window(e) * 60)) }
    let events = all.filter { prefs.silencePrayers.contains($0.prayer) }
    let running = events.last { $0.time <= now && end($0) > now }
    let soon = events.first { $0.time > now && $0.time.timeIntervalSince(now) <= 900 }
    return (running ?? soon).map(end)
}

/// Whole minutes from now until [until], rounded up: the silence never ends before the prayer's time does.
func silenceMinutes(until: Date, now: Date = Date()) -> Int { max(Int((until.timeIntervalSince(now) / 60).rounded(.up)), 1) }

/// What the shortcut is told when Najwa did not ask for it itself. A prayer kept out of silence, or no prayer near,
/// gives one minute: never half an hour nobody asked for, and never a past time, which a Focus might take as "no end".
func silenceUntil(_ prefs: Preferences, now: Date = Date()) -> Date {
    let moment = now.addingTimeInterval(60)
    let left = PrayerCalculator().around(now, prefs).flatMap(\.events).filter { $0.prayer.isPrayer && !prefs.silencePrayers.contains($0.prayer) }
    if left.contains(where: { abs($0.time.timeIntervalSince(now)) <= 900 }) { return moment }
    return max(silenceEnd(prefs, now: now) ?? moment, moment)
}

/// The end of the silence the shortcut was last given, so the app can say it.
enum SilenceNote {
    private static let key = "najwa.silence.active"
    static func keep(_ until: Date, now: Date = Date()) {
        guard until.timeIntervalSince(now) > 90, until.timeIntervalSince(now) <= 6 * 3600 else { return }
        SettingsStore.defaults.set(until.timeIntervalSince1970, forKey: key)
    }
    static func until(_ now: Date) -> Date? {
        let d = Date(timeIntervalSince1970: SettingsStore.defaults.double(forKey: key))
        return d > now && d.timeIntervalSince(now) <= 6 * 3600 ? d : nil
    }
}

/// When the silence of the current (or next) prayer ends: the value for "Set Focus … until" in Shortcuts.
struct SilenceMinutesIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_silence_title"
    static let description = IntentDescription("intent_silence_help")
    func perform() async throws -> some IntentResult & ReturnsValue<Date> {
        let prefs = SettingsStore.load(), now = Date()
        // Asked for from Najwa a moment ago, for so many minutes.
        // Kept, not removed, for its ten minutes: on the first run Shortcuts may reach this step twice (around iPhone's
        // question), and the second pass must not be taken for an automation.
        if let asked = SettingsStore.defaults.array(forKey: "najwa.silence.until") as? [Double], asked.count == 2 {
            let until = Date(timeIntervalSince1970: asked[1])
            // Ten minutes, as for the shortcut's answer: the first run waits for iPhone's questions (run a shortcut, change the Focus).
            if abs(now.timeIntervalSince1970 - asked[0]) < 600, until > now, until < now.addingTimeInterval(6 * 3600) { SilenceNote.keep(until); return .result(value: until) }
            SettingsStore.defaults.removeObject(forKey: "najwa.silence.until")
        }
        // Not asked for by Najwa: an automation ran it. The silence page shows the step as done.
        SettingsStore.defaults.set(now.timeIntervalSince1970, forKey: "najwa.silence.automation")
        SettingsStore.defaults.set(true, forKey: "najwa.silence.ready")
        // The trial of the adhan alert, answered by an automation: two minutes.
        if let trial = SettingsStore.defaults.array(forKey: "najwa.silence.trial") as? [Double], trial.count == 2,
           now.timeIntervalSince1970 >= trial[0], now.timeIntervalSince1970 < trial[1] { return .result(value: now.addingTimeInterval(120)) }
        let until = silenceUntil(prefs, now: now)
        SilenceNote.keep(until)
        return .result(value: until)
    }
}

/// Silences the phone for the prayer from Siri, Control Center or the Action button, through the person's own shortcut.
struct SilenceNowIntent: AppIntent {
    static let title: LocalizedStringResource = "notify.silence_action"
    static let description = IntentDescription("silence_ready_help_ios")
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult {
        let prefs = SettingsStore.load(), d = SettingsStore.defaults
        if let until = silenceEnd(prefs), until.timeIntervalSinceNow > 60 { d.set(silenceMinutes(until: until), forKey: "najwa.silence.minutes") }
        else { d.set("silence", forKey: "najwa.open.page") }
        NotificationCenter.default.post(name: .najwaOpenPage, object: nil)
        return .result()
    }
}

/// The adhkar by their name, for Siri, Spotlight and automations ("Morning adhkar in Najwa").
enum AdhkarChoice: String, AppEnum {
    case morning, evening, after, sleep, waking, mosque
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "tab_adhkar")
    static let caseDisplayRepresentations: [AdhkarChoice: DisplayRepresentation] = [
        .morning: "adhkar_morning", .evening: "adhkar_evening", .after: "adhkar_after_prayer", .sleep: "adhkar_sleep", .waking: "adhkar_waking", .mosque: "adhkar_mosque",
    ]
}

struct OpenAdhkarIntent: AppIntent {
    static let title: LocalizedStringResource = "tab_adhkar"
    static let openAppWhenRun = true
    @Parameter(title: "tab_adhkar") var category: AdhkarChoice
    init() {}
    @MainActor func perform() async throws -> some IntentResult {
        SettingsStore.defaults.set("adhkar/" + category.rawValue, forKey: "najwa.open.page")
        NotificationCenter.default.post(name: .najwaOpenPage, object: nil)
        return .result()
    }
}

/// Opens a page of the app.
enum NajwaPage: String, AppEnum {
    case home, mushaf, reading, adhkar, tasbeeh, log, qibla, timetable, hasanat, silence, settings
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "intent_page")
    static let caseDisplayRepresentations: [NajwaPage: DisplayRepresentation] = [
        .home: "tab.home", .mushaf: "tab_mushaf", .reading: "mushaf_continue", .adhkar: "tab_adhkar", .tasbeeh: "tasbeeh_title", .log: "log_title", .qibla: "qibla_title",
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

extension View { func eraseToAnyView() -> AnyView { AnyView(self) } }

extension Notification.Name { static let najwaOpenPage = Notification.Name("najwa.open.page") }

/// Prepares the next prayers' Dynamic Island timers. Run it from a daily Shortcuts automation and the timers appear
/// even on days the app is not opened.
struct PrepareTimersIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "intent_timers_title"
    static let description = IntentDescription("intent_timers_help")
    func perform() async throws -> some IntentResult {
        guard SettingsStore.setupDone else { return .result() }
        await PrayerTimers.prepareAll?(SettingsStore.load())
        return .result()
    }
}

// MARK: Timers

/// Starts, schedules and ends the prayer timers.
enum PrayerTimers {
    /// iOS allows only a few scheduled activities per app; one per prayer covers a whole day.
    static let ahead = 5
    @MainActor static var lastError = ""
    static var allowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }
    /// Set by the app: the daily automation also renews alerts and alarms.
    nonisolated(unsafe) static var prepareAll: (@Sendable (Preferences) async -> Void)?
    /// Set by the app: a prayer was recorded outside it, so its reminders follow.
    nonisolated(unsafe) static var recorded: (@Sendable (Prayer, CivilDate, PrayerStatus?) -> Void)?
    private static let dismissedKey = "najwa.timers.dismissed"
    private static let closedKey = "najwa.timers.closed"
    /// Ends a timer on Najwa's own account: remembered, so that it is not taken for one the person swiped away.
    @MainActor private static func close(_ a: Activity<PrayerTimerAttributes>) async {
        let d = SettingsStore.defaults, l = d.stringArray(forKey: closedKey) ?? []
        if !l.contains(a.id) { d.set(Array((l + [a.id]).suffix(40)), forKey: closedKey) }
        await a.end(nil, dismissalPolicy: .immediate)
    }
    private static func key(_ prayer: String, _ adhan: Date) -> String { "\(prayer):\(Int(adhan.timeIntervalSince1970))" }

    /// In the background iOS may refuse new timers, so there only finished ones end and running ones are refreshed.
    @MainActor static func sync(_ prefs: Preferences, now: Date = Date(), foreground: Bool = true) async {
        let wanted = Array(liveTimers(from: now, prefs: prefs).prefix(ahead))
        let keys = Dictionary(wanted.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let digits = NajwaFormat.arabicDigits(prefs.digits)
        let events = PrayerCalculator().around(now, prefs).flatMap(\.events), recorded = WorshipFile.load().log
        var dismissed = SettingsStore.defaults.stringArray(forKey: dismissedKey) ?? []
        let closed = Set(SettingsStore.defaults.stringArray(forKey: closedKey) ?? [])
        // Timers whose look or times changed: each ends just before its own replacement, so a plan cut short loses one at most.
        var outdated: [String: Activity<PrayerTimerAttributes>] = [:]
        for activity in Activity<PrayerTimerAttributes>.activities {
            let state = activity.content.state, a: PrayerTimerAttributes = activity.attributes
            let own = key(a.prayer, state.adhan), name = Prayer(rawValue: a.prayer) ?? .fajr
            // A timer the person swiped away does not come back for the same prayer.
            if activity.activityState == .dismissed, !closed.contains(activity.id), !state.prayed, !a.isDemo, !dismissed.contains(own) { dismissed.append(own) }
            if a.isDemo { if state.end <= now { await activity.end(nil, dismissalPolicy: .immediate) }; continue }
            guard activity.activityState != .dismissed, activity.activityState != .ended else { continue }
            let last = a.kind == .adhan ? (a.continuous ? max(state.end, state.adhan.addingTimeInterval(60)) : state.adhan.addingTimeInterval(60)) : state.end
            if last <= now { await close(activity); continue }
            let running = activity.activityState == .active || activity.activityState == .stale
            // What this prayer's timer should be today, with the settings of now.
            let event = events.first { $0.prayer == name && abs($0.time.timeIntervalSince(state.adhan)) < 1 }
            let iqama = event.map { $0.time.addingTimeInterval(Double(prefs.iqama($0)) * 60) } ?? state.iqama
            let end = event.map { prefs.timerPrayer ? max(iqama, $0.time.addingTimeInterval(Double(prefs.window($0)) * 60)) : iqama } ?? state.end
            let sameLook = a.look == prefs.timerLook && a.arabicDigits == digits && a.city == prefs.city.name && a.silence == (prefs.silenceButton && prefs.silencePrayers.contains(name)) && a.hidden == prefs.hideDetails && a.alert == prefs.timerAlert && a.accent == prefs.accent && a.jumuah == (event.map { prefs.isJumuah($0) } ?? a.jumuah)
            let wish = prefs.timerPrayers.contains(name) && (a.kind == .adhan ? prefs.timerAdhan : prefs.timerIqama)
            let keep: Bool
            if let w = keys[a.key] { keep = wish && sameLook && a.continuous == continuous(w, prefs) && (running || (w.showFrom == state.from && iqama == state.iqama && end == state.end)) }
            else { keep = wish && sameLook && event != nil && running && now >= (a.kind == .adhan ? state.adhan : iqama) }
            if !keep {
                if foreground, wish, event != nil, keys[a.key] != nil, a.hidden == prefs.hideDetails { outdated[a.key] = activity }
                else if foreground || !wish || a.hidden != prefs.hideDetails { await close(activity) }
                continue
            }
            guard running else { continue }
            // A changed iqama shows at once; after the adhan the next redraw is due at the iqama.
            var next = state
            next.iqama = iqama; next.end = end
            // The redraw is due at the iqama as it is now, for an iqama timer always, for an adhan timer once the adhan has come.
            let stale = a.kind == .iqama ? iqama : state.adhan <= now && iqama > now ? iqama : activity.content.staleDate
            if next != state || stale != activity.content.staleDate { await activity.update(ActivityContent(state: next, staleDate: stale, relevanceScore: 100)) }
        }
        for k in SettingsStore.defaults.stringArray(forKey: dismissedKey) ?? [] where !dismissed.contains(k) { dismissed.append(k) }
        SettingsStore.defaults.set(Array(dismissed.suffix(20)), forKey: dismissedKey)
        guard foreground, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let live = Activity<PrayerTimerAttributes>.activities.filter { $0.activityState != .ended && $0.activityState != .dismissed && outdated[$0.attributes.key] == nil }
        let have = Set(live.map(\.attributes.key)), adhans = Set(live.filter(\.attributes.continuous).map(\.content.state.adhan))
        for w in wanted where !have.contains(w.id) && !dismissed.contains(key(w.prayer.rawValue, w.adhan)) {
            // Already recorded: nothing to count down to.
            if w.adhan <= now && prefs.prayerLog && recorded.prayed(WorshipDay.of(w.prayer, at: w.adhan, prefs), w.prayer) { continue }
            if w.kind == .iqama && adhans.contains(w.adhan) { continue }
            let attributes = PrayerTimerAttributes(prayer: w.prayer.rawValue, city: prefs.city.name, key: w.id, kind: w.kind, continuous: continuous(w, prefs), look: prefs.timerLook, silence: prefs.silenceButton && prefs.silencePrayers.contains(w.prayer), arabicDigits: digits,
                                                   jumuah: prefs.isJumuah(PrayerEvent(prayer: w.prayer, time: w.adhan)), accent: prefs.accent, hidden: prefs.hideDetails, alert: prefs.timerAlert)
            let state = PrayerTimerAttributes.ContentState(adhan: w.adhan, iqama: w.iqama, end: prefs.timerPrayer ? w.end : w.iqama, from: w.showFrom)
            let content = ActivityContent(state: state, staleDate: w.target, relevanceScore: 100)
            if let old = outdated.removeValue(forKey: w.id) { await close(old) }
            func ask() throws {
                if w.showFrom <= Date() {
                    _ = try Activity.request(attributes: attributes, content: content, pushType: nil)
                } else {
                    let title = T(w.kind == .adhan ? "timer_alert_adhan" : "timer_alert_iqama", attributes.jumuah ? T("prayer_jumuah") : attributes.prayerName)
                    let alert = AlertConfiguration(title: LocalizedStringResource(stringLiteral: prefs.hideDetails ? T("system_brand") : title), body: LocalizedStringResource(stringLiteral: prefs.hideDetails ? T("system_private_alert") : momentsLine(w.adhan, w.iqama, prefs) + " · " + prefs.city.name), sound: prefs.timerAlert ? .default : .named("silence.caf"))
                    _ = try Activity.request(attributes: attributes, content: content, pushType: nil, style: .standard, alertConfiguration: alert, start: w.showFrom)
                }
            }
            var full = false
            // Timers just ended still count for a moment, so a full house is tried again before giving up.
            for pause in [0, 1, 3] {
                // A plan cut short still waits: ended timers need the moment to stop counting.
                if pause > 0 { await Task.detached { try? await Task.sleep(for: .seconds(pause)) }.value }
                do { try ask(); full = false; break } catch {
                    lastError = String(describing: error)
                    let e = error as? ActivityAuthorizationError
                    full = e == .targetMaximumExceeded || e == .globalMaximumExceeded
                    // Any other refusal concerns this timer only.
                    if !full { break }
                }
            }
            // The system's limit: the rest are scheduled next time.
            if full { return }
        }
        for old in outdated.values { await close(old) }
    }
    private static func continuous(_ w: TimerWindow, _ p: Preferences) -> Bool { p.timerContinuous && p.timerIqama && w.kind == .adhan }

    /// The timer of a prayer just recorded.
    @MainActor static func mark(_ p: Prayer, _ adhan: Date, linger: TimeInterval = 8) async {
        for a in Activity<PrayerTimerAttributes>.activities where a.attributes.prayer == p.rawValue && abs(a.content.state.adhan.timeIntervalSince(adhan)) < 60 && !a.attributes.isDemo {
            // With the log off nothing else remembers it, and the timer must not come back.
            if !SettingsStore.load().prayerLog {
                let d = SettingsStore.defaults, k = key(p.rawValue, a.content.state.adhan)
                var l = d.stringArray(forKey: dismissedKey) ?? []
                if !l.contains(k) { l.append(k); d.set(Array(l.suffix(20)), forKey: dismissedKey) }
            }
            var s = a.content.state
            s.prayed = true
            await a.end(ActivityContent(state: s, staleDate: nil), dismissalPolicy: .after(Date().addingTimeInterval(linger)))
        }
    }
    /// How many timers are waiting or running, for the settings page.
    static var scheduled: Int {
        Activity<PrayerTimerAttributes>.activities.filter { $0.activityState != .ended && $0.activityState != .dismissed }.count
    }

    /// A one-minute sample timer, so the Dynamic Island can be tried from the settings.
    @MainActor static func demo(_ prefs: Preferences, minutes: Double = 1, stage: String? = nil, prayer chosen: Prayer? = nil) async -> Bool {
        let now = Date(), target = now.addingTimeInterval(minutes * 60)
        // `stage` is for the pictures of the four stages only.
        let staged: Prayer = switch stage { case "pray": .isha; case "now": .maghrib; case "iqama": .dhuhr; default: .asr }
        let prayer = chosen ?? staged
        let a = PrayerTimerAttributes(prayer: prayer.rawValue, city: prefs.city.name, key: "demo:\(now.timeIntervalSince1970)", kind: stage == "iqama" || stage == "pray" ? .iqama : .adhan, continuous: stage != "now", look: prefs.timerLook, arabicDigits: NajwaFormat.arabicDigits(prefs.digits), accent: prefs.accent, hidden: prefs.hideDetails)
        let s = switch stage {
        case "adhan": PrayerTimerAttributes.ContentState(adhan: target, iqama: target.addingTimeInterval(900), end: target.addingTimeInterval(1800), from: now.addingTimeInterval(-400))
        case "now": PrayerTimerAttributes.ContentState(adhan: now.addingTimeInterval(-20), iqama: now.addingTimeInterval(580), end: now.addingTimeInterval(1400), from: now.addingTimeInterval(-600))
        case "iqama": PrayerTimerAttributes.ContentState(adhan: now.addingTimeInterval(-600), iqama: target, end: target.addingTimeInterval(900), from: now.addingTimeInterval(-600))
        case "pray": PrayerTimerAttributes.ContentState(adhan: now.addingTimeInterval(-1200), iqama: now.addingTimeInterval(-300), end: now.addingTimeInterval(600), from: now.addingTimeInterval(-1200))
        default: PrayerTimerAttributes.ContentState(adhan: target, iqama: target.addingTimeInterval(60), end: target.addingTimeInterval(120), from: now)
        }
        do {
            for old in Activity<PrayerTimerAttributes>.activities where old.attributes.isDemo { await old.end(nil, dismissalPolicy: .immediate) }
            let content = ActivityContent(state: s, staleDate: stage == "now" || stage == "pray" ? nil : target, relevanceScore: 100)
            do { _ = try Activity.request(attributes: a, content: content, pushType: nil) }
            catch let e as ActivityAuthorizationError where e == .targetMaximumExceeded || e == .globalMaximumExceeded {
                // iOS holds only a few: the furthest prayer steps aside, and is scheduled again at the next planning.
                let mine = Activity<PrayerTimerAttributes>.activities.filter { !$0.attributes.isDemo && $0.activityState != .ended && $0.activityState != .dismissed }
                guard let last = mine.max(by: { $0.content.state.adhan < $1.content.state.adhan }), last.content.state.from > now else { throw e }
                await close(last)
                _ = try Activity.request(attributes: a, content: content, pushType: nil)
            }
            return true
        } catch {
            lastError = String(describing: error)
            return false
        }
    }
}
