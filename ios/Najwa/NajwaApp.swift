import ActivityKit
import BackgroundTasks
import Combine
import SwiftUI
import WidgetKit
import NajwaCore

enum AppTab: String, Hashable { case home, mushaf, adhkar, settings }
enum HomeRoute: Hashable { case log, tasbeeh, qibla, timetable, hasanat }

@MainActor
final class AppModel: ObservableObject {
    @Published var prefs: Preferences { didSet { DigitStyle.refresh(prefs); if prefs != oldValue { persist() } } }
    @Published var setupDone: Bool { didSet { SettingsStore.setupDone = setupDone } }
    @Published private(set) var worship: WorshipState
    @Published var tab: AppTab = .home
    @Published var homePath: [HomeRoute] = []
    @Published var adhkarCategory: AdhkarCategory?
    /// A mushaf page to open in the reader.
    @Published var openPage: Int?
    @Published var notificationsAllowed = false
    @Published var khatmaMoment = false
    @Published var now = Date()

    let calculator = PrayerCalculator()
    let catalog = CityCatalog()
    private(set) var mushaf: Mushaf?
    let demo: Bool

    init() {
        let args = ProcessInfo.processInfo.arguments
        demo = args.contains("-NajwaDemo")
        prefs = SettingsStore.load()
        setupDone = SettingsStore.setupDone
        worship = WorshipFile.load()
        if demo { DemoData.apply(self, args: args) }
    }

    func loadMushaf() async {
        guard mushaf == nil else { return }
        let m = await Task.detached(priority: .userInitiated) { Mushaf.shared() }.value
        objectWillChange.send()
        mushaf = m
    }

    private func persist() {
        SettingsStore.save(prefs)
        WidgetCenter.shared.reloadAllTimelines()
        saveTask?.cancel()
        saveTask = Task { try? await Task.sleep(for: .milliseconds(600)); if !Task.isCancelled { await reschedule() } }
    }
    private var saveTask: Task<Void, Never>?

    /// Re-plans notifications, timers and alarms; also on every launch and return to the app.
    func reschedule() async {
        await NotificationScheduler.reschedule(prefs)
        await PrayerTimers.sync(prefs)
        await PrayerAlarms.sync(prefs)
        await refreshPermission()
        AppDelegate.scheduleRefresh()
    }
    func refreshPermission() async { notificationsAllowed = await NotificationScheduler.allowed() }
    func requestNotifications() async -> Bool {
        let granted = await NotificationScheduler.request()
        await reschedule()
        return granted
    }

    // MARK: Worship

    var day: CivilDate { WorshipDay.today(now, prefs, calculator: calculator) }
    var summary: DaySummary { DaySummary.build(worship, prefs, now: now, mushaf: mushaf, calculator: calculator) }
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
        WidgetCenter.shared.reloadAllTimelines()
        return result
    }
    func reloadWorship() { worship = WorshipFile.load() }
    func replaceWorship(_ state: WorshipState) { record { $0 = state } }
    func setPrayer(_ prayer: Prayer, _ status: PrayerStatus?) { let d = day; record { $0.setPrayer(d, prayer, status) } }
    var currentPrayer: Prayer? {
        DayEngine.currentPrayer(now, calculator.calculate(day, prefs), nextFajr: calculator.calculate(day.adding(days: 1), prefs).time(.fajr))
    }
    func readPage(_ page: Int) {
        let d = day
        if record({ $0.readPage(page, d) }) { khatmaMoment = true }
    }

    // MARK: Routes

    func open(_ page: NajwaPage) {
        switch page {
        case .home: tab = .home; homePath = []
        case .mushaf: tab = .mushaf
        case .adhkar: tab = .adhkar
        case .tasbeeh: tab = .home; homePath = [.tasbeeh]
        case .log: tab = .home; homePath = [.log]
        case .qibla: tab = .home; homePath = [.qibla]
        }
    }
    func open(_ url: URL) {
        if url.host == "mosque", let m = Mosque.decode(url.absoluteString) {
            for (p, v) in m.iqama { prefs.iqamaMinutes[p] = v }
            return
        }
        if url.host == "silence" {
            let event = calculator.around(Date(), prefs).flatMap(\.events).last { $0.prayer.rawValue == url.lastPathComponent && $0.time <= Date() }
            PrayerSilence.run(prefs, minutes: event.map { max(Int(($0.time.addingTimeInterval(TimeInterval(prefs.window($0) * 60))).timeIntervalSinceNow / 60), 1) } ?? 30)
            return
        }
        if let page = NajwaPage(rawValue: url.host ?? "") { open(page) }
    }
    func takePendingPage() {
        guard let raw = SettingsStore.defaults.string(forKey: "najwa.open.page") else { return }
        SettingsStore.defaults.removeObject(forKey: "najwa.open.page")
        if let page = NajwaPage(rawValue: raw) { open(page) }
    }
}

/// Registers background work and handles notification taps.
final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static let refreshTask = "org.najwa.app.refresh"

    func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationScheduler.registerCategories()
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTask, using: nil) { task in
            Task { @MainActor in
                let prefs = SettingsStore.load()
                await PrayerTimers.sync(prefs)
                await NotificationScheduler.reschedule(prefs)
                WidgetCenter.shared.reloadAllTimelines()
                Self.scheduleRefresh()
                task.setTaskCompleted(success: true)
            }
        }
        return true
    }

    static func scheduleRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: refreshTask)
        request.earliestBeginDate = Date().addingTimeInterval(3 * 3600)
        try? BGTaskScheduler.shared.submit(request)
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let info = response.notification.request.content.userInfo
        let action = response.actionIdentifier
        await MainActor.run {
            let prefs = SettingsStore.load()
            if let raw = info["prayer"] as? String, let prayer = Prayer(rawValue: raw), prayer.isPrayer,
               action == NotificationScheduler.prayedAction || action == NotificationScheduler.jamaahAction {
                let day = WorshipDay.today(Date(), prefs)
                WorshipFile.mutate { $0.setPrayer(day, prayer, action == NotificationScheduler.jamaahAction ? .jamaah : .onTime) }
                reloadNajwaWidgets()
            }
            if action == NotificationScheduler.silenceAction { PrayerSilence.run(prefs, minutes: info["minutes"] as? Int ?? 30) }
            if action == UNNotificationDefaultActionIdentifier, let page = info["page"] as? String {
                SettingsStore.defaults.set(page, forKey: "najwa.open.page")
            }
            NotificationCenter.default.post(name: .najwaOpenPage, object: nil)
        }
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
                .preferredColorScheme(model.prefs.theme == .dark ? .dark : model.prefs.theme == .light ? .light : nil)
                .tint(Madar.green)
                .onReceive(clock) { if phase == .active { model.now = model.demo ? DemoData.now($0) : $0 } }
                .onOpenURL { model.open($0) }
                .onReceive(NotificationCenter.default.publisher(for: .najwaOpenPage)) { _ in
                    model.reloadWorship()
                    model.takePendingPage()
                }
                .task { await model.loadMushaf() }
                .task {
                    // Screenshots only: a timer can start only once the app is in the foreground.
                    guard ProcessInfo.processInfo.arguments.contains("-NajwaTimer") else { return }
                    try? await Task.sleep(for: .seconds(2))
                    let ok = await PrayerTimers.demo(model.prefs, minutes: 5)
                    let note = "timer started: \(ok) enabled: \(ActivityAuthorizationInfo().areActivitiesEnabled) error: \(PrayerTimers.lastError)"
                    try? note.write(to: URL.documentsDirectory.appending(path: "timer.txt"), atomically: true, encoding: .utf8)
                }
        }
        .onChange(of: phase) { _, p in
            if p == .active {
                model.reloadWorship()
                model.takePendingPage()
                if !model.demo { Task { await model.reschedule() } }
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let args = ProcessInfo.processInfo.arguments
        Group {
            if args.contains("-NajwaWidgets") { WidgetGallery() }
            else if args.contains("-NajwaIsland") { IslandGallery() }
            else if let i = args.firstIndex(of: "-NajwaScreen"), args.indices.contains(i + 1) { NavigationStack { DemoScreen(name: args[i + 1]) } }
            else if model.setupDone { MainTabs() }
            else { SetupView() }
        }
        .alert(T("khatma_done_title"), isPresented: $model.khatmaMoment) { Button(T("close")) {} } message: { Text(T("khatma_done_text", model.number(model.worship.quran.khatmas))) }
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
        .tabBarMinimizeBehavior(.onScrollDown)
        .tabViewBottomAccessory(isEnabled: model.tab != .home) { NextPrayerBar() }
    }
}

/// The next prayer above the tab bar, on every page but home.
struct NextPrayerBar: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement
    var body: some View {
        if let c = prayerCountdown(model.calculator.around(model.now, model.prefs).flatMap(\.events), now: model.now, prefs: model.prefs, includePrayer: true) {
            let stage = c.stage(at: model.now)
            Button { model.open(.home) } label: {
                HStack(spacing: 10) {
                    ZStack {
                        Ring(value: c.progress(at: model.now), color: Madar.deepAccent(stage), width: 3)
                        NajwaMark().fill(Madar.deepAccent(stage)).frame(width: 9, height: 11)
                    }.frame(width: 24, height: 24)
                    Text(c.prayer.title).font(.subheadline.weight(.semibold))
                    if placement != .inline { Text(model.time(c.target)).font(.caption).foregroundStyle(.secondary) }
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
