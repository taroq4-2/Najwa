import ActivityKit
import BackgroundTasks
import Combine
import SwiftUI
import WidgetKit
import NajwaCore

enum AppTab: String, Hashable { case home, mushaf, adhkar, settings }
enum HomeRoute: Hashable { case log, tasbeeh, qibla, timetable, hasanat, silence, timer, manasik, rite(String), ihramRules, rawatib, zakat }

@MainActor
final class AppModel: ObservableObject {
    @Published var prefs: Preferences { didSet { DigitStyle.refresh(prefs); if prefs != oldValue { persist() } } }
    @Published var setupDone: Bool { didSet { SettingsStore.setupDone = setupDone; if setupDone && !oldValue { persist() } } }
    @Published private(set) var worship: WorshipState { didSet { worshipVersion += 1 } }
    @Published var tab: AppTab = .home
    @Published var homePath: [HomeRoute] = []
    @Published var settingsPath: [SettingsPage] = []
    @Published var adhkarCategory: AdhkarCategory?
    /// A mushaf page to open in the reader.
    @Published var openPage: Int?
    @Published var notificationsAllowed = false
    @Published var khatmaMoment = false
    /// A mosque code waiting for the person's yes.
    @Published var pendingMosque: MosqueProfile?
    @Published var pendingFamily: FamilyKhatma?
    /// An outside request for silence waiting for the person's yes.
    @Published var pendingSilence: Int?
    /// The khatma plan sheet, asked for from outside the Quran page.
    @Published var planRequested = false
    @Published var notice: String?
    /// The mushaf reader is open above everything.
    @Published var reading = false
    /// Asks the reader to step aside for another page.
    /// The mushaf, open over every tab.
    @Published var reader: ReaderTarget?
    @Published var now = Date()

    let calculator = PrayerCalculator()
    let catalog = CityCatalog()
    private(set) var mushaf: Mushaf?
    let demo: Bool

    init() {
        let args = LaunchArguments.all
        demo = args.contains("-NajwaDemo")
        #if DEBUG
        TestHooks.prepare(args)
        #endif
        let saved = SettingsStore.load()
        prefs = saved
        hidden = saved.hideDetails
        setupDone = SettingsStore.setupDone
        worship = WorshipFile.load()
        if demo { DemoData.apply(self, args: args) }
    }

    func loadMushaf() async {
        guard mushaf == nil else { return }
        let m = await Task.detached(priority: .userInitiated) { Mushaf.shared() }.value
        objectWillChange.send()
        mushaf = m
        if let m { storeVerses(m) }
    }
    /// A short verse for each of the coming days, for the verse widget (which cannot hold the whole mushaf in memory).
    private func storeVerses(_ m: Mushaf) {
        let short = m.verses.indices.filter { let n = m.verses[$0].text.count; return n >= 25 && n <= 110 }
        guard !short.isEmpty else { return }
        let first = WorshipDay.today(Date(), prefs)
        let list = (0..<8).map { k -> VerseOfDay in
            let d = first.adding(days: k), i = short[(d.epochDay * 7919 % short.count + short.count) % short.count], v = m.verses[i]
            return VerseOfDay(date: d.description, text: v.text, place: citation(m.surahs[v.sura - 1], v.aya), page: m.page(ofVerse: i))
        }
        if let data = try? JSONEncoder().encode(list) { SettingsStore.defaults.set(data, forKey: VerseStore.key) }
        WidgetCenter.shared.reloadTimelines(ofKind: "NajwaVerseWidget")
    }

    /// The time now, or the fixed moment of the screenshots.
    func clock(_ real: Date) -> Date { demo ? DemoData.now(real) : real }
    private var turn = Date.distantPast
    func tick(_ real: Date) {
        let t = clock(real)
        guard t >= turn || Int(real.timeIntervalSince1970) % 15 == 0 || abs(t.timeIntervalSince(now)) > 20 else { return }
        now = t
        turn = countdown?.target ?? .distantFuture
    }

    private func persist() {
        SettingsStore.save(prefs)
        WatchLink.shared.send(prefs)
        if hidden != prefs.hideDetails { hidden = prefs.hideDetails; NotificationScheduler.drop { $0.hasPrefix("snooze:") } ; UNUserNotificationCenter.current().removeAllDeliveredNotifications() }
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            WidgetCenter.shared.reloadAllTimelines()
            await reschedule()
        }
    }
    private var saveTask: Task<Void, Never>?
    private var hidden = false

    /// Re-plans notifications, timers and alarms; also on every launch and return to the app.
    func reschedule() async {
        guard setupDone, !demo else { await refreshPermission(); return }
        let prefs = prefs
        await Planner.shared.plan(prefs)
        await AutoBackup.runIfDue(prefs)
        await refreshPermission()
        AppDelegate.scheduleRefresh()
    }
    /// A new city; during setup it also brings its country's usual method.
    func chooseCity(_ city: City) {
        var p = prefs
        // Travelling: the city left behind is home.
        if setupDone, p.homeCity == nil, travel == .away, p.city != city { p.homeCity = p.city }
        p.city = city
        if city.name.isEmpty { p.city.name = T("locate_my_location") }
        if !setupDone, let m = NajwaCore.Method.suggested(city.countryCode) { p.method = m }
        p.travelSeen = nil
        prefs = p
    }
    /// The phone is in another zone than the city, or back home.
    var travel: Preferences.Travel? { demo ? nil : prefs.travel(phone: .current, now: now) }
    func refreshPermission() async { notificationsAllowed = await NotificationScheduler.allowed() }
    func requestNotifications() async -> Bool {
        let granted = await NotificationScheduler.request()
        await reschedule()
        return granted
    }

    // MARK: Worship

    var day: CivilDate { WorshipDay.today(now, prefs, calculator: calculator) }
    /// Built once a minute, and whenever something is recorded or a setting changes.
    var summary: DaySummary {
        let minute = Int(now.timeIntervalSince1970 / 60)
        if let c = summaryCache, c.minute == minute, c.version == worshipVersion, c.prefs == prefs, c.mushaf == (mushaf != nil) { return c.value }
        let s = DaySummary.build(worship, prefs, now: now, mushaf: mushaf, calculator: calculator)
        summaryCache = (minute, worshipVersion, prefs, mushaf != nil, s)
        return s
    }
    private var summaryCache: (minute: Int, version: Int, prefs: Preferences, mushaf: Bool, value: DaySummary)?
    private var worshipVersion = 0
    /// Yesterday to the day after tomorrow, worked out once per day and setting.
    var days: [PrayerDay] {
        let civil = CivilDate(now, in: prefs.city.timeZone)
        if let c = dayCache, c.civil == civil, c.prefs == prefs { return c.days }
        let d = calculator.around(now, prefs)
        dayCache = (civil, prefs, d)
        return d
    }
    private var dayCache: (civil: CivilDate, prefs: Preferences, days: [PrayerDay])?
    func number(_ n: Int) -> String { NajwaFormat.number(n, prefs) }
    func time(_ d: Date) -> String { NajwaFormat.time(d, prefs) }

    @discardableResult func record<V>(_ change: (inout WorshipState) -> V) -> V {
        let (state, result) = WorshipFile.mutate(change)
        worship = state
        if !WorshipFile.lastSaved { notice = T("worship_not_saved_ios") }
        // A hundred tasbeeh taps are one reload; leaving the app reloads everything anyway.
        widgetTask?.cancel()
        widgetTask = Task { try? await Task.sleep(for: .seconds(1)); if !Task.isCancelled { reloadNajwaWidgets() } }
        replan()
        return result
    }
    /// Reminders follow what was recorded, a little after the last tap.
    private func replan() {
        guard !demo, setupDone else { return }
        planTask?.cancel()
        planTask = Task { try? await Task.sleep(for: .seconds(4)); if !Task.isCancelled { await reschedule() } }
    }
    private var planTask: Task<Void, Never>?
    private var widgetTask: Task<Void, Never>?
    /// Leaving the app: what is waiting is planned now, with the time iOS gives.
    func planNow() {
        guard !demo, setupDone else { return }
        planTask?.cancel(); saveTask?.cancel()
        var id = UIBackgroundTaskIdentifier.invalid
        var work: Task<Void, Never>?
        // When iOS takes the time back, the plan stops rather than being frozen halfway.
        id = UIApplication.shared.beginBackgroundTask { work?.cancel(); UIApplication.shared.endBackgroundTask(id); id = .invalid }
        work = Task {
            await Planner.shared.plan(prefs, foreground: false)
            WidgetCenter.shared.reloadAllTimelines()
            if id != .invalid { UIApplication.shared.endBackgroundTask(id) }
        }
    }
    func reloadWorship() { worship = WorshipFile.load() }
    @discardableResult func replaceWorship(_ state: WorshipState) -> Bool {
        let saved = WorshipFile.replace(state)
        reloadWorship()
        reloadNajwaWidgets()
        replan()
        return saved
    }
    func eraseWorship() { ["najwa.mushaf.recent", "najwa.mushaf.at"].forEach(SettingsStore.defaults.removeObject); WorshipFile.erase(); NotificationScheduler.drop { $0.hasPrefix("weekly") || $0.hasPrefix("wird") || $0.hasPrefix("snooze:") }; reloadWorship(); reloadNajwaWidgets(); replan() }
    func setPrayer(_ prayer: Prayer, _ status: PrayerStatus?, on date: CivilDate? = nil) {
        let d = date ?? day
        record { $0.setPrayer(d, prayer, status) }
        guard status != nil else { return }
        NotificationScheduler.prayed(prayer, d, prefs)
        if status?.prayed == true, let at = calculator.calculate(d, prefs).time(prayer) { Task { await PrayerTimers.mark(prayer, at) } }
    }
    /// The countdown shown in the app: once the running prayer is recorded, straight to the next adhan.
    var countdown: Countdown? {
        let p = prefs, log = worship.log
        return prayerCountdown(days.flatMap(\.events), now: now, prefs: p, includePrayer: true) { e in p.prayerLog && log.prayed(WorshipDay.of(e.prayer, at: e.time, p), e.prayer) }
    }
    var currentPrayer: Prayer? {
        DayEngine.currentPrayer(now, calculator.calculate(day, prefs), nextFajr: calculator.calculate(day.adding(days: 1), prefs).time(.fajr))
    }
    /// Pages read in the reader in the last half hour, so pages added by hand are not counted twice.
    var recentMushaf: Int {
        let d = SettingsStore.defaults
        return Date().timeIntervalSince1970 - d.double(forKey: "najwa.mushaf.at") < 1800 ? d.integer(forKey: "najwa.mushaf.recent") : 0
    }
    func readPage(_ page: Int, family: String? = nil) {
        let n = recentMushaf + 1, saved = SettingsStore.defaults
        saved.set(n, forKey: "najwa.mushaf.recent"); saved.set(Date().timeIntervalSince1970, forKey: "najwa.mushaf.at")
        let d = day
        if let family { record { $0.readShared(page, d, family: family) } }
        else if record({ $0.readPage(page, d) }) { khatmaMoment = true }
    }

    /// Ramadan mode with its reminders and a khatma in thirty days.
    func startRamadan() {
        var p = prefs
        p.ramadanMode = true; p.suhoorReminder = true; p.taraweehReminder = true
        p.ramadanAsked = Hijri.components(day.adding(days: 1), offset: p.hijriOffset).year ?? 0
        prefs = p
        let d = day
        record { $0.setPlan(days: 30, from: d) }
    }

    // MARK: Routes

    func open(_ page: NajwaPage) {
        if page == .reading {
            tab = .mushaf; openPage = worship.quran.resume
            return
        }
        reader = nil
        switch page {
        case .home: tab = .home; homePath = []
        case .mushaf: tab = .mushaf
        case .adhkar:
            // The adhkar of this moment, not the ones last open.
            // While the iqama is awaited, the adhkar of the mosque; otherwise those of the moment.
            if countdown?.phase == .iqama { adhkarCategory = .mosque }
            else { adhkarCategory = switch summary.next.kind { case .afterPrayer: .after; case .sleep: .sleep; default: summary.adhkarNow } }
            tab = .adhkar
        case .tasbeeh: tab = .home; homePath = [.tasbeeh]
        case .log: tab = .home; homePath = [.log]
        case .qibla: tab = .home; homePath = [.qibla]
        case .timetable: tab = .home; homePath = [.timetable]
        case .hasanat: tab = .home; homePath = [.hasanat]
        case .silence: if !offerSilence() { tab = .home; homePath = [.silence] }
        case .settings: settingsPath = []; tab = .settings
        case .reading: break
        }
    }
    /// Inside a prayer's quiet time: asks, as its timer does.
    func offerSilence() -> Bool {
        // The same prayer as Siri and Control Center: the one running, or one starting within a quarter of an hour.
        guard prefs.silenceButton, let end = silenceEnd(prefs, now: Date()), end.timeIntervalSinceNow > 60 else { return false }
        pendingSilence = silenceMinutes(until: end)
        return true
    }
    func open(_ url: URL) {
        let parts = url.pathComponents.filter { $0 != "/" }
        switch url.host {
        case "mosque":
            reader = nil
            // Never applied without asking: a link may come from anywhere.
            if let m = Mosque.decode(url.absoluteString) { pendingMosque = profile(m) } else { notice = T("mosque_import_invalid") }
        case "khatma":
            reader = nil
            if let k = FamilyKhatma.decode(url.absoluteString) { pendingFamily = k } else { notice = T("family_invalid_ios") }
        case "silence":
            guard prefs.silenceButton else { return }
            reader = nil
            let event = calculator.around(Date(), prefs).flatMap(\.events).last { $0.prayer.rawValue == (parts.last ?? "") && $0.time <= Date() }
            // That prayer's own end while it lasts; else the prayer at hand. Never half an hour nobody asked for.
            let own = event.map { $0.time.addingTimeInterval(TimeInterval(prefs.window($0) * 60)) }.flatMap { $0.timeIntervalSinceNow > 60 ? $0 : nil }
            guard let end = own ?? silenceEnd(prefs), end.timeIntervalSinceNow > 60 else { notice = T("silence_nothing_now_ios"); return }
            pendingSilence = silenceMinutes(until: end)
        case "silenced":
            // Only the answer to Najwa's own request counts, never a link from elsewhere.
            guard PrayerSilence.answered(url) else { return }
            // The first time it works, the button appears in the alerts and the timer.
            if !PrayerSilence.ready { prefs.silenceButton = true }
            PrayerSilence.ready = true
            if let m = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "m" })?.value.flatMap({ Int($0) }), (1...360).contains(m) { SilenceNote.keep(Date().addingTimeInterval(Double(m) * 60)) }
            notice = T(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "m" }?.value == "1" ? "silence_test_ios" : "silence_done_ios")
        case "silence-missing":
            guard PrayerSilence.answered(url) else { return }
            PrayerSilence.forget(); PrayerSilence.ready = false; reader = nil; tab = .settings; settingsPath = [.silence]; notice = T("silence_missing_ios", prefs.silenceShortcutName)
        default: openPath(url.host ?? "", parts.first)
        }
    }
    /// The same mosque arriving again updates the saved one.
    func profile(_ m: Mosque) -> MosqueProfile {
        MosqueProfile(id: prefs.mosques.first { $0.name == m.name }?.id ?? UUID().uuidString, name: m.name, iqama: m.iqama, jumuah: m.jumuah)
    }
    /// "adhkar/evening", "page/293", "log"…
    func openPath(_ host: String, _ detail: String?) {
        if host == "adhkar", let c = detail.flatMap(AdhkarCategory.init(rawValue:)) { reader = nil; tab = .adhkar; adhkarCategory = c; return }
        if host == "page", let p = detail.flatMap(Int.init), (1...604).contains(p) { reader = nil; tab = .mushaf; openPage = p; return }
        if host == "rawatib" { reader = nil; tab = .home; homePath = [.rawatib]; return }
        if host == "zakat" { reader = nil; tab = .home; homePath = [.zakat]; return }
        if host == "manasik", Manasik.visible(prefs) { reader = nil; tab = .home; homePath = [.manasik]; return }
        if let page = NajwaPage(rawValue: host) { open(page) }
    }
    func takePendingPage() {
        let d = SettingsStore.defaults
        if let minutes = d.object(forKey: "najwa.silence.minutes") as? Int { d.removeObject(forKey: "najwa.silence.minutes"); PrayerSilence.run(prefs, minutes: minutes) }
        if d.bool(forKey: "najwa.ramadan.on") { d.removeObject(forKey: "najwa.ramadan.on"); startRamadan() }
        guard let raw = SettingsStore.defaults.string(forKey: "najwa.open.page") else { return }
        SettingsStore.defaults.removeObject(forKey: "najwa.open.page")
        let parts = raw.split(separator: "/").map(String.init)
        openPath(parts.first ?? "", parts.count > 1 ? parts[1] : nil)
    }
}

/// Registers background work and handles notification taps.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let refreshTask = "org.najwa.app.refresh"

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationScheduler.registerCategories()
        WatchLink.shared.start()
        PrayerTimers.prepareAll = { p in await Planner.shared.plan(p) }
        PrayerTimers.recorded = { p, day, status in
            if status != nil { NotificationScheduler.prayed(p, day, SettingsStore.load()) }
            // From a widget, Siri or the timer nothing plans the alarms again: this prayer's iqama alarm is cancelled at once.
            if status?.prayed == true { PrayerAlarms.prayed(p, day, SettingsStore.load()) }
            Task { @MainActor in NotificationCenter.default.post(name: .najwaOpenPage, object: nil) }
        }
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTask, using: nil) { task in
            Self.scheduleRefresh()
            let work = Task { @MainActor in
                await Planner.shared.plan(SettingsStore.load(), foreground: false)
                TravelNotice.check(SettingsStore.load())
                WidgetCenter.shared.reloadAllTimelines()
                task.setTaskCompleted(success: !Task.isCancelled)
            }
            task.expirationHandler = { work.cancel() }
        }
        return true
    }
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if let item = options.shortcutItem { SettingsStore.defaults.set(item.type, forKey: "najwa.open.page") }
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = SceneDelegate.self
        return c
    }

    static func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTask)
        // Soon after the running prayer ends, so its timer does not linger; otherwise within a few hours.
        let prefs = SettingsStore.load(), now = Date()
        let end = PrayerCalculator().around(now, prefs).flatMap(\.events).filter { $0.prayer.isPrayer }.map { $0.time.addingTimeInterval(Double(prefs.timerPrayer ? prefs.window($0) : prefs.iqama($0)) * 60 + 60) }.first { $0 > now }
        // A timer that ends on its own time (an adhan alone) is ended then, not at the end of the prayer.
        let due = Activity<PrayerTimerAttributes>.activities.filter { $0.activityState == .active || $0.activityState == .stale }
            .map { $0.attributes.kind == .adhan && !$0.attributes.continuous ? $0.content.state.adhan.addingTimeInterval(60) : $0.content.state.end }.min()
        request.earliestBeginDate = [end, due, now.addingTimeInterval(3 * 3600)].compactMap { $0 }.filter { $0 > now }.min() ?? now.addingTimeInterval(3 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let content = response.notification.request.content, info = content.userInfo
        let action = response.actionIdentifier
        let prayer = (info["prayer"] as? String).flatMap(Prayer.init(rawValue:)), at = (info["at"] as? Double).map { Date(timeIntervalSince1970: $0) }
        let until = (info["until"] as? Double).map { Date(timeIntervalSince1970: $0) }
        // A sample alert records nothing. The trial's Silence button silences for two minutes, to be seen working.
        let id = response.notification.request.identifier
        if id.hasPrefix("test:"), action != UNNotificationDefaultActionIdentifier {
            guard id.hasPrefix("test:trial"), action == NotificationScheduler.silenceAction else { return }
            SettingsStore.defaults.set(2, forKey: "najwa.silence.minutes")
            await MainActor.run { NotificationCenter.default.post(name: .najwaOpenPage, object: nil) }
            return
        }
        switch action {
        case NotificationScheduler.prayedAction, NotificationScheduler.jamaahAction:
            guard let prayer, prayer.isPrayer, let at, at <= Date() else { break }
            let prefs = SettingsStore.load()
            // The day of the adhan itself, whenever the card is answered.
            let day = WorshipDay.of(prayer, at: at, prefs)
            WorshipFile.mutate { $0.markPrayed(day, prayer, jamaah: action == NotificationScheduler.jamaahAction) }
            NotificationScheduler.prayed(prayer, day, prefs)
            PrayerAlarms.prayed(prayer, day, prefs)
            await PrayerTimers.mark(prayer, at)
            reloadNajwaWidgets(prayerWidgets)
            // Its iqama alarm, if one is set, no longer rings.
            if prefs.alarmIqama { await Planner.shared.plan(prefs, foreground: false) }
        case NotificationScheduler.ratibaAction:
            guard let r = (info["ratiba"] as? String).flatMap(Ratiba.init(rawValue:)), let raw = info["day"] as? String, let day = CivilDate(iso: raw) else { break }
            WorshipFile.mutate { $0.log.setRatiba(day, r, true) }
            reloadNajwaWidgets(prayerWidgets)
        case NotificationScheduler.snoozeAction:
            NotificationScheduler.snooze(content)
        case NotificationScheduler.silenceAction:
            // Answered after the prayer's time: there is nothing left to silence.
            guard let until, until.timeIntervalSinceNow > 60 else { break }
            SettingsStore.defaults.set(silenceMinutes(until: until), forKey: "najwa.silence.minutes")
        case NotificationScheduler.ramadanAction:
            SettingsStore.defaults.set(true, forKey: "najwa.ramadan.on")
        case NotificationScheduler.afterAction:
            SettingsStore.defaults.set("adhkar/after", forKey: "najwa.open.page")
        case UNNotificationDefaultActionIdentifier, NotificationScheduler.openAction:
            if let page = info["page"] as? String { SettingsStore.defaults.set(page, forKey: "najwa.open.page") }
        default: break
        }
        await MainActor.run { NotificationCenter.default.post(name: .najwaOpenPage, object: nil) }
    }
}

/// The app icon's quick actions.
final class SceneDelegate: NSObject, UIWindowSceneDelegate {
    func windowScene(_ windowScene: UIWindowScene, performActionFor item: UIApplicationShortcutItem) async -> Bool {
        SettingsStore.defaults.set(item.type, forKey: "najwa.open.page")
        NotificationCenter.default.post(name: .najwaOpenPage, object: nil)
        return true
    }
}

@main
struct NajwaApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var phase
    private let clock = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                // Scrolling puts the keyboard away, on every page.
                .scrollDismissesKeyboard(.interactively)
                .preferredColorScheme(model.prefs.theme == .dark ? .dark : model.prefs.theme == .light ? .light : nil)
                .tint(Ui.action(model.prefs.accent))
                // The seconds are drawn by the countdown alone; the pages follow four times a minute, and at each turn.
                .onReceive(clock) { if phase == .active { model.tick($0) } }
                .onOpenURL { model.open($0) }
                .onReceive(NotificationCenter.default.publisher(for: .najwaOpenPage)) { _ in
                    model.reloadWorship()
                    model.takePendingPage()
                }
                .task { await model.loadMushaf() }
                .task {
                    // Screenshots only: a timer can start only once the app is in the foreground.
                    guard model.demo, LaunchArguments.all.contains("-NajwaTimer") else { return }
                    try? await Task.sleep(for: .seconds(2))
                    let ok = await PrayerTimers.demo(model.prefs, minutes: 5, stage: LaunchArguments.all.firstIndex(of: "-NajwaStage").flatMap { LaunchArguments.all.indices.contains($0 + 1) ? LaunchArguments.all[$0 + 1] : nil })
                    let note = "timer started: \(ok) enabled: \(ActivityAuthorizationInfo().areActivitiesEnabled) error: \(PrayerTimers.lastError)"
                    try? note.write(to: URL.documentsDirectory.appending(path: "timer.txt"), atomically: true, encoding: .utf8)
                }
        }
        // The menu bar of iPad, and its keys.
        .commands {
            CommandMenu(T("tab_mushaf")) {
                Button(T("mushaf_continue")) { model.openPage = model.worship.quran.resume; model.tab = .mushaf }.keyboardShortcut("r")
            }
            CommandGroup(after: .sidebar) {
                Button(T("tab.home")) { show(.home) }.keyboardShortcut("1")
                Button(T("tab_mushaf")) { show(.mushaf) }.keyboardShortcut("2")
                Button(T("tab_adhkar")) { show(.adhkar) }.keyboardShortcut("3")
                Button(T("tab.settings")) { show(.settings) }.keyboardShortcut("4")
            }
        }
        .onChange(of: phase) { _, p in
            if p == .background { model.planNow() }
            if p == .active {
                if !model.demo { model.now = Date() }
                model.reloadWorship()
                model.takePendingPage()
                if !model.demo { Task { await model.reschedule() } }
                WidgetCenter.shared.reloadAllTimelines()
                UIApplication.shared.shortcutItems = QuickActions.items
            }
        }
    }
}

private extension NajwaApp {
    func show(_ tab: AppTab) { model.reader = nil; model.tab = tab }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let args = LaunchArguments.all
        Group {
            if args.contains("-NajwaWidgets") { WidgetGallery() }
            else if args.contains("-NajwaIsland") { IslandGallery() }
            else if let i = args.firstIndex(of: "-NajwaScreen"), args.indices.contains(i + 1) { NavigationStack { DemoScreen(name: args[i + 1]) } }
            else if model.setupDone { MainTabs() }
            else { SetupView() }
        }
        .overlay(alignment: .topLeading) {
            #if DEBUG
            if args.contains("-NajwaProbe") { TestProbe() }
            #endif
        }
        .sheet(isPresented: Binding(get: { model.khatmaMoment && !model.reading }, set: { model.khatmaMoment = $0 })) { KhatmaMomentView() }
        .sheet(item: $model.pendingMosque) { m in MosqueIncomingView(mosque: m) }
        .sheet(item: $model.pendingFamily) { k in FamilyIncomingView(incoming: k) }
        .confirmationDialog(T("silence_confirm_title"), isPresented: Binding(get: { model.pendingSilence != nil }, set: { if !$0 { model.pendingSilence = nil } }), titleVisibility: .visible) {
            Button(T("silence_confirm_yes")) { if let m = model.pendingSilence { PrayerSilence.run(model.prefs, minutes: m) }; model.pendingSilence = nil }
            Button(T("action_cancel"), role: .cancel) { model.pendingSilence = nil }
        } message: { Text(T("minutes_ios", model.number(model.pendingSilence ?? 0))) }
        .alert(model.notice ?? "", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) { Button(T("close")) {} }
    }
}

struct MainTabs: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        TabView(selection: $model.tab) {
            Tab(T("tab.home"), systemImage: "house", value: AppTab.home) { HomeView() }
            Tab(T("tab_mushaf"), systemImage: "book", value: AppTab.mushaf) { MushafHub() }
            Tab(T("tab_adhkar"), systemImage: "circle.dotted.circle", value: AppTab.adhkar) { AdhkarView() }
            Tab(T("tab.settings"), systemImage: "gearshape", value: AppTab.settings) { SettingsView() }
        }
        .tabViewStyle(.sidebarAdaptable)
        .fullScreenCover(item: $model.reader) { MushafReader(start: $0.page, verse: $0.verse, memorise: $0.memorise, family: $0.family) }
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory(isEnabled: model.tab != .home) { NextPrayerBar() }
    }
}

/// The next prayer above the tab bar, on every page but home.
struct NextPrayerBar: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    var body: some View {
        if let c = model.countdown {
            let stage = c.stage(at: model.now)
            Button { model.open(.home) } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Ring(value: c.progress(at: model.now), color: Madar.deepAccent(stage), width: 3)
                        NajwaMark().fill(Madar.deepAccent(stage)).frame(width: 9, height: 11)
                    }.frame(width: 24, height: 24)
                    Text(model.prefs.prayerName(c)).font(.subheadline.weight(.semibold)).lineLimit(1)
                    if placement != .inline { Text(T(c.phase == .iqama ? "system_to_iqama" : c.phase == .prayer ? "widget_prayer_ends" : "system_to_adhan")).font(.caption).foregroundStyle(Ui.secondary).lineLimit(1) }
                    Spacer()
                    Text(timerInterval: model.now...max(c.target, model.now), countsDown: true)
                        .font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Madar.deepAccent(stage))
                        .timerDigits()
                        .frame(maxWidth: 76, alignment: .trailing).multilineTextAlignment(.trailing)
                }
                .padding(.horizontal, 16).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// The app icon's quick actions.
enum QuickActions {
    @MainActor static var items: [UIApplicationShortcutItem] {
        [("reading", "mushaf_continue", "book"), ("adhkar", "tab_adhkar", "circle.dotted.circle"), ("log", "log_title", "checklist"), ("qibla", "qibla_title", "location.north.line.fill")].map { type, key, symbol in
            UIApplicationShortcutItem(type: type, localizedTitle: T(key), localizedSubtitle: nil, icon: UIApplicationShortcutIcon(systemImageName: symbol))
        }
    }
}

/// Screenshots and interface tests pass arguments; the app people install ignores them.
enum LaunchArguments {
    static var all: [String] {
        #if DEBUG
        ProcessInfo.processInfo.arguments
        #else
        []
        #endif
    }
}
