import ActivityKit
import BackgroundTasks
import Combine
import SwiftUI
import WidgetKit
import NajwaCore

enum AppTab: String, Hashable { case home, mushaf, adhkar, learn, quiz, settings }
enum HomeRoute: Hashable { case log, tasbeeh, qibla, timetable, hasanat, silence, timer, manasik, rite(String), ihramRules, rawatib, zakat }

@MainActor
final class AppModel: ObservableObject {
    @Published var prefs: Preferences { didSet { DigitStyle.refresh(prefs); if prefs != oldValue { persist() } } }
    @Published var setupDone: Bool { didSet { SettingsStore.setupDone = setupDone; if setupDone && !oldValue { Discover.shared.later(); persist() } } }
    @Published private(set) var worship: WorshipState { didSet { worshipVersion += 1 } }
    /// The challenge is a page of «بصيرة»: the bar shows five places, and `.quiz` lies inside `.learn`.
    @Published var tab: AppTab = .home { didSet { if tab == .quiz { inChallenge = true } else if tab == .learn { inChallenge = false } } }
    /// «بصيرة» was left at the challenge: coming back to it returns there.
    private var inChallenge = false
    /// What the bar shows, and what a touch on it asks for: a second touch on «بصيرة» returns from the challenge to the lessons.
    var bar: AppTab {
        get { tab == .quiz ? .learn : tab }
        set { if newValue != .learn { tab = newValue } else if tab != .learn { tab = inChallenge && tab != .quiz ? .quiz : .learn } }
    }
    @Published var homePath: [HomeRoute] = []
    @Published var settingsPath: [SettingsPage] = []
    @Published var adhkarCategory: AdhkarCategory?
    /// The place in that page of the dhikr asked for.
    @Published var adhkarAt: Int?
    /// One dhikr open on its own page, the design just made of one, and what was just done with one.
    @Published var openDhikr: Dhikr?
    @Published var madeDesign: LockDesign?
    @Published var dhikrNote: DhikrNote?
    /// A mushaf page to open in the reader.
    @Published var openPage: Int?
    @Published var notificationsAllowed = false
    @Published var khatmaMoment = false
    /// A mosque code waiting for the person's yes.
    @Published var pendingMosque: MosqueProfile?
    @Published var pendingFamily: FamilyKhatma?
    /// A Lock Screen design from a link, waiting for the person's yes.
    @Published var pendingDesign: LockDesign?
    /// An outside request for silence waiting for the person's yes.
    @Published var pendingSilence: Date?
    /// The khatma plan sheet, asked for from outside the Quran page.
    @Published var planRequested = false
    @Published var notice: String?
    /// Counts the pages asked for from outside or from another tab: an open sheet steps aside, and the log returns to today.
    @Published var arrivals = 0 { didSet { openDhikr = nil; madeDesign = nil } }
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
        if let m { storeVerses(m); versesDay = WorshipDay.today(Date(), prefs) }
        // Read ahead of its first card, so the Quran tab does not wait for it.
        Task.detached(priority: .utility) { _ = TafsirStore.text(1, 1) }
    }
    private var versesDay: CivilDate?
    /// Kept open for days, the app still gives the widget its next verses.
    func freshVerses() { let d = WorshipDay.today(Date(), prefs); if let m = mushaf, versesDay != d { storeVerses(m); versesDay = d } }
    /// A short verse for each of the coming days, for the verse widget (which cannot hold the whole mushaf in memory).
    /// Every verse is measured to choose them: that is done away from the page, which is being drawn for the first time.
    private func storeVerses(_ m: Mushaf) {
        let first = WorshipDay.today(Date(), prefs)
        Task.detached(priority: .utility) {
            let short = m.verses.indices.filter { let n = m.verses[$0].text.count; return n >= 25 && n <= 110 }
            guard !short.isEmpty else { return }
            let list = (0..<8).map { k -> VerseOfDay in
                let d = first.adding(days: k), i = short[(d.epochDay * 7919 % short.count + short.count) % short.count], v = m.verses[i]
                return VerseOfDay(date: d.description, text: v.text, place: citation(m.surahs[v.sura - 1], v.aya), page: m.page(ofVerse: i))
            }
            if let data = try? JSONEncoder().encode(list) { SettingsStore.defaults.set(data, forKey: VerseStore.key) }
            WidgetCenter.shared.reloadTimelines(ofKind: "NajwaVerseWidget")
        }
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
            ControlCenter.shared.reloadAllControls()
            await reschedule()
        }
    }
    private var saveTask: Task<Void, Never>?
    private var hidden = false

    /// Re-plans notifications, timers and alarms; also on every launch and return to the app.
    func reschedule() async {
        guard setupDone, !demo else { await refreshPermission(); return }
        // Known before the planning, which takes a while: home must not ask for a permission already given.
        await refreshPermission()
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
        var city = city
        if city.name.isEmpty { city.name = T("locate_my_location") }
        // The mosque, the fixed iqama hours and the corrections belong to a place: they wait there for the return.
        if setupDone { p.move(to: city) } else { p.city = city }
        // The country's usual method, unless another was already picked by hand.
        if !setupDone, !SettingsStore.defaults.bool(forKey: "najwa.setup.method"), let m = NajwaCore.Method.suggested(city.countryCode) { p.method = m }
        p.phoneZone = TimeZone.current.identifier
        p.travelSeen = nil
        if setupDone { p.remember(prefs.city); p.remember(p.city) }
        prefs = p
    }
    /// The phone is in another zone than the city, or back home.
    var travel: Preferences.Travel? { demo ? nil : prefs.travel(phone: .current, now: now) }
    /// Phone and city on the same clock again: the next journey is noticed anew.
    func settleTravel() { guard !demo else { return }; var p = prefs; p.settled(phone: .current, now: Date()); if p != prefs { prefs = p } }
    /// A time of day kept as minutes, written as the person reads the clock.
    func clock(minutes: Int) -> String {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = prefs.city.timeZone
        return c.date(bySettingHour: minutes / 60 % 24, minute: minutes % 60, second: 0, of: now).map(time) ?? ""
    }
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
    /// The next adhan and its iqama without a sound, then everything as before.
    func muteNext() {
        guard let e = days.flatMap(\.events).first(where: { $0.prayer.isPrayer && $0.time > now }) else { return }
        prefs.adhanMutedUntil = e.time.timeIntervalSince1970 + Double(prefs.isJumuah(e) ? 0 : prefs.iqama(e)) * 60 + 60
    }
    /// "Silence paused until 3 January", while it is.
    /// No automatic silence while an excuse is open, if so chosen.
    var silenceRests: Bool { prefs.silenceRestsExcused && prefs.prayerLog && worship.log.excusedNow(day) }
    var pausedText: String? {
        guard prefs.silencePaused(now) else { return nil }
        var style = Date.FormatStyle.dateTime.day().month(.wide)
        style.timeZone = prefs.city.timeZone
        return T("silence_paused_until_ios", NajwaFormat.render(Date(timeIntervalSince1970: prefs.silencePausedUntil).formatted(style), prefs.digits))
    }
    func time(_ d: Date) -> String { NajwaFormat.time(d, prefs) }

    @discardableResult func record<V>(quiet: Bool = false, replans: Bool = true, _ change: (inout WorshipState) -> V) -> V {
        let (state, result) = WorshipFile.mutate(change)
        worship = state
        if !WorshipFile.lastSaved { notice = T("worship_not_saved_ios") }
        // Quiet: only the place in the mushaf, which no widget or reminder waits for.
        if quiet { return result }
        // A hundred tasbeeh taps are one reload; leaving the app reloads everything anyway.
        widgetTask?.cancel()
        widgetTask = Task { try? await Task.sleep(for: .seconds(1)); if !Task.isCancelled { reloadNajwaWidgets() } }
        // Counting tasbeeh or adhkar changes no alert while the app is open; leaving it plans everything anyway.
        if replans { replan() }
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
    func eraseWorship() { ["najwa.mushaf.recent", "najwa.mushaf.at"].forEach(SettingsStore.defaults.removeObject); WorshipFile.erase(); QuizModel.shared.restore(QuizState()); LearnModel.shared.restore(LearnState()); NotificationScheduler.drop { $0.hasPrefix("weekly") || $0.hasPrefix("wird") || $0.hasPrefix("snooze:") }; reloadWorship(); reloadNajwaWidgets(); replan() }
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
        // Page after page plans nothing: leaving the app does.
        if let family { record(replans: false) { $0.readShared(page, d, family: family) } }
        else if record(replans: false, { $0.readPage(page, d) }) { khatmaMoment = true }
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
        // Woken by a link or an alert, the clock may still be that of the last visit.
        if !demo { now = Date() }
        arrivals += 1
        if page == .reading {
            // Already reading: the page under the eye stays.
            if reader != nil { return }
            tab = .mushaf; openPage = worship.quran.resume
            return
        }
        reader = nil
        switch page {
        case .home: tab = .home; homePath = []
        case .mushaf: tab = .mushaf
        case .quiz: tab = .quiz
        case .learn: tab = .learn
        case .daily: openQuestion()
        case .studio: tab = .settings; settingsPath = [.lockScreen]
        case .dhikr: tab = .settings; settingsPath = [.dhikr]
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
        // Silent already: its page has the ways to end or lengthen it.
        guard SilenceNote.until(Date()) == nil, prefs.silenceButton, let end = silenceEnd(prefs, now: Date()), end.timeIntervalSinceNow > 60 else { return false }
        pendingSilence = end
        return true
    }
    func open(_ url: URL) {
        if !demo { now = Date() }
        openDhikr = nil; madeDesign = nil
        let parts = url.pathComponents.filter { $0 != "/" }
        switch url.host {
        case "mosque":
            reader = nil
            // Never applied without asking: a link may come from anywhere.
            if let m = Mosque.decode(url.absoluteString) { pendingMosque = profile(m) } else { notice = T("mosque_import_invalid") }
        case "khatma":
            reader = nil
            if let k = FamilyKhatma.decode(url.absoluteString) { pendingFamily = k } else { notice = T("family_invalid_ios") }
        case "design":
            reader = nil
            if let d = LockDesign.decode(url.absoluteString) { pendingDesign = d } else { notice = T("studio_link_bad") }
        case "silence":
            guard prefs.silenceButton else { return }
            reader = nil
            let event = calculator.around(Date(), prefs).flatMap(\.events).last { $0.prayer.rawValue == (parts.last ?? "") && $0.time <= Date() }
            // That prayer's own end while it lasts; else the prayer at hand. Never half an hour nobody asked for.
            let own = event.map { $0.time.addingTimeInterval(TimeInterval(prefs.silence($0) * 60)) }.flatMap { $0.timeIntervalSinceNow > 60 ? $0 : nil }
            guard let end = own ?? silenceEnd(prefs), end.timeIntervalSinceNow > 60 else { notice = T("silence_nothing_now_ios"); return }
            pendingSilence = max(end, SilenceNote.until(Date()) ?? end)
        case "silenced":
            // Only the answer to Najwa's own request counts, never a link from elsewhere.
            guard let asked = PrayerSilence.answered(url) else { return }
            // Back, but without running Najwa's step: nothing was silenced, and the page must not say it was.
            guard PrayerSilence.served(since: asked) else {
                PrayerSilence.forget(); PrayerSilence.ready = false; showSilence(); notice = T("silence_not_served_ios"); return
            }
            PrayerSilence.found()
            // The first time it works, the button appears in the alerts and the timer.
            if !PrayerSilence.ready, !SettingsStore.defaults.bool(forKey: PrayerSilence.offeredKey) { prefs.silenceButton = true; SettingsStore.defaults.set(true, forKey: PrayerSilence.offeredKey) }
            PrayerSilence.ready = true
            // Answered: an adhan minutes from now is the automation's own, not this request again.
            PrayerSilence.forget()
            if let m = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "m" })?.value.flatMap({ Int($0) }), (1...360).contains(m) { SilenceNote.keep(Date().addingTimeInterval(Double(m) * 60)) }
            if SettingsStore.defaults.bool(forKey: PrayerSilence.endingKey) {
                SettingsStore.defaults.removeObject(forKey: PrayerSilence.endingKey); SilenceNote.clear(); notice = T("silence_ending_ios"); return
            }
            notice = T(URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "m" }?.value == "1" ? "silence_test_ios" : "silence_done_ios")
        case "silence-missing":
            guard PrayerSilence.answered(url) != nil else { return }
            if PrayerSilence.again(prefs, url) { return }
            // The one-tap automation was added since: it is the one to run, once.
            if PrayerSilence.nameWaits, prefs.silenceShortcutName == Preferences().silenceShortcutName, let end = PrayerSilence.askedUntil, end.timeIntervalSinceNow > 60 {
                adoptAutomation(); PrayerSilence.run(prefs, minutes: silenceMinutes(until: end)); return
            }
            // The automation that answers every adhan may still work: only the request by name failed.
            PrayerSilence.forget(); PrayerSilence.lost = true; if !PrayerSilence.automationSeen { PrayerSilence.ready = false }; showSilence()
            let reason = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "errorMessage" }?.value.map { String($0.prefix(160)) }
            notice = T("silence_missing_ios", prefs.silenceShortcutName) + (reason.map { "\n\n" + $0 } ?? "")
        default: openPath(url.host ?? "", parts.first)
        }
    }
    /// "Silence now" runs the one-tap automation by its name, once it has been seen working or its predecessor is gone.
    /// A name the person typed themself stays theirs.
    func adoptAutomation() { if prefs.silenceShortcutName == Preferences().silenceShortcutName { prefs.silenceShortcutName = PrayerSilence.adhanName }; SettingsStore.defaults.removeObject(forKey: PrayerSilence.offeredNameKey) }
    /// The silence page, except during the first setup, which has its own card for it.
    private func showSilence() { guard setupDone else { return }; reader = nil; tab = .settings; settingsPath = [.silence] }
    /// The same mosque arriving again updates the saved one.
    func profile(_ m: Mosque) -> MosqueProfile {
        MosqueProfile(id: prefs.mosques.first { $0.name == m.name }?.id ?? UUID().uuidString, name: m.name, iqama: m.iqama, jumuah: m.jumuah)
    }
    /// "adhkar/evening", "page/293", "log"…
    func openPath(_ host: String, _ detail: String?) {
        arrivals += 1
        if host == "adhkar", let c = detail.flatMap(AdhkarCategory.init(rawValue:)) { reader = nil; tab = .adhkar; adhkarCategory = c; return }
        if host == "page", let p = detail.flatMap(Int.init), (1...604).contains(p) { reader = nil; tab = .mushaf; openPage = p; return }
        if host == "surah", let n = detail.flatMap(Int.init), (1...114).contains(n) {
            tab = .mushaf
            Task { await loadMushaf(); if let m = mushaf { record { $0.quran.opened(n) }; reader = ReaderTarget(page: m.surahs[n - 1].page, verse: m.verses.firstIndex { $0.sura == n }) } }
            return
        }
        if host == "rawatib" { reader = nil; tab = .home; homePath = [.rawatib]; return }
        if host == "memo" {
            reader = nil; tab = .mushaf
            if let p = worship.memoDue(day).first { prefs.mushafFlow = false; reader = ReaderTarget(page: p, memorise: true) }
            return
        }
        if host == "hifz" { reader = nil; UserDefaults.standard.set(QuranPart.hifz.rawValue, forKey: "quran.part"); tab = .mushaf; return }
        if host == "dhikr", let key = detail, showDhikr(key) { reader = nil; return }
        if host == "dhikr" { reader = nil; tab = .settings; settingsPath = [.dhikr]; return }
        if host == "quiet" { open(.silence); return }
        if host == "studio" { reader = nil; tab = .settings; settingsPath = [.lockScreen]; return }
        if host == "quiz", detail == "daily" { openQuestion(); return }
        // A lesson that is no longer there still opens the doors.
        if host == "learn", let id = detail { reader = nil; tab = .learn; Task { await LearnModel.shared.load(); LearnModel.shared.open(id) }; return }
        if host == "zakat" { reader = nil; tab = .home; homePath = [.zakat]; return }
        if host == "manasik", Manasik.visible(prefs) { reader = nil; tab = .home; homePath = [.manasik]; return }
        if let page = NajwaPage(rawValue: host) { open(page) }
    }
    func takePendingPage() {
        if !demo { now = Date() }
        // A heart touched on the widget while Najwa was away.
        if !demo { let kept = SettingsStore.load().dhikr; if kept.loved != prefs.dhikr.loved { prefs.dhikr.loved = kept.loved; prefs.dhikr.hidden = kept.hidden; prefs.dhikr.sources = kept.sources } }
        let d = SettingsStore.defaults
        if let minutes = d.object(forKey: "najwa.silence.minutes") as? Int { d.removeObject(forKey: "najwa.silence.minutes"); PrayerSilence.run(prefs, minutes: minutes) }
        // The automation worked for the first time: the Silence button joins the alerts and the timer, once.
        if d.bool(forKey: "najwa.silence.first") { d.removeObject(forKey: "najwa.silence.first"); if !d.bool(forKey: PrayerSilence.offeredKey) { prefs.silenceButton = true; d.set(true, forKey: PrayerSilence.offeredKey) } }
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
        SilenceWatch.start()
        PrayerTimers.prepareAll = { p in await Planner.shared.plan(p) }
        PrayerTimers.recorded = { p, day, status in
            if status != nil { NotificationScheduler.prayed(p, day, SettingsStore.load()) }
            // From a widget, Siri or the timer nothing plans the alarms again: this prayer's iqama alarm is cancelled at once.
            if status?.prayed == true { PrayerAlarms.prayed(p, day, SettingsStore.load()) }
            Task { @MainActor in
                NotificationCenter.default.post(name: .najwaOpenPage, object: nil)
                // The day's harvest and the reminders are written when they are planned: they follow what was just recorded.
                await Planner.shared.plan(SettingsStore.load(), foreground: false)
            }
        }
        BGTaskScheduler.shared.register(forTaskWithIdentifier: Self.refreshTask, using: nil) { task in
            Self.scheduleRefresh()
            let work = Task { @MainActor in
                await Planner.shared.plan(SettingsStore.load(), foreground: false)
                TravelNotice.check(SettingsStore.load())
                WidgetCenter.shared.reloadAllTimelines()
                ControlCenter.shared.reloadAllControls()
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
            // Not written (a full disk): its reminders stay.
            guard WorshipFile.change({ $0.markPrayed(day, prayer, jamaah: action == NotificationScheduler.jamaahAction) }).saved else { break }
            NotificationScheduler.prayed(prayer, day, prefs)
            PrayerAlarms.prayed(prayer, day, prefs)
            await PrayerTimers.mark(prayer, at)
            reloadNajwaWidgets(prayerWidgets)
            // Its iqama alarm no longer rings, and the day's harvest counts it.
            await Planner.shared.plan(prefs, foreground: false)
        case NotificationScheduler.remindAction:
            guard let prayer, prayer.isPrayer, let at, at <= Date() else { break }
            NotificationScheduler.remind(prayer, at, SettingsStore.load())
        case NotificationScheduler.ratibaAction:
            guard let r = (info["ratiba"] as? String).flatMap(Ratiba.init(rawValue:)), let raw = info["day"] as? String, let day = CivilDate(iso: raw) else { break }
            guard WorshipFile.change({ $0.log.setRatiba(day, r, true) }).saved else { break }
            reloadNajwaWidgets(prayerWidgets)
            await Planner.shared.plan(SettingsStore.load(), foreground: false)
        case NotificationScheduler.snoozeAction:
            NotificationScheduler.snooze(content)
        case NotificationScheduler.silenceAction:
            // Answered after the prayer's time: there is nothing left to silence.
            guard let until, until.timeIntervalSinceNow > 60 else { break }
            SettingsStore.defaults.set(silenceMinutes(until: max(until, SilenceNote.until(Date()) ?? until)), forKey: "najwa.silence.minutes")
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
    /// Really left, not only covered by Control Center or an alert.
    @State private var away = true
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
                .task { QuizReminder.follow(); await model.loadMushaf(); NajwaShortcuts.updateAppShortcutParameters() }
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
                Button(T("tab_learn")) { show(.learn) }.keyboardShortcut("4")
                Button(T("tab.settings")) { show(.settings) }.keyboardShortcut("5")
                Button(T("tab_quiz")) { show(.quiz) }.keyboardShortcut("6")
            }
            CommandGroup(replacing: .appSettings) { Button(T("tab.settings")) { show(.settings) }.keyboardShortcut(",") }
        }
        .onChange(of: phase) { _, p in
            if p == .background { away = true; model.planNow() }
            if p == .active {
                if !model.demo { model.now = Date() }
                model.reloadWorship()
                model.takePendingPage()
                if PrayerSilence.nameWaits, PrayerSilence.lastAutomation > SettingsStore.defaults.double(forKey: PrayerSilence.offeredNameKey) { model.adoptAutomation() }
                model.settleTravel(); model.freshVerses()
                guard away else { return }
                away = false
                if !model.demo { Task { await model.reschedule() } }
                WidgetCenter.shared.reloadAllTimelines()
                ControlCenter.shared.reloadAllControls()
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
        .dhikrLinks()
        .sheet(isPresented: Binding(get: { model.khatmaMoment && !model.reading }, set: { model.khatmaMoment = $0 })) { KhatmaMomentView() }
        .sheet(item: $model.pendingMosque) { m in MosqueIncomingView(mosque: m) }
        .sheet(item: $model.pendingFamily) { k in FamilyIncomingView(incoming: k) }
        .sheet(item: $model.pendingDesign) { d in LockIncomingView(design: d) }
        .confirmationDialog(T("silence_confirm_title"), isPresented: Binding(get: { model.pendingSilence != nil }, set: { if !$0 { model.pendingSilence = nil } }), titleVisibility: .visible) {
            Button(T("silence_confirm_yes")) { 
                // Answered late: the silence still ends with the prayer's time.
                if let end = model.pendingSilence, end.timeIntervalSinceNow > 60 { PrayerSilence.run(model.prefs, minutes: silenceMinutes(until: end)) }
                model.pendingSilence = nil
            }
            Button(T("action_cancel"), role: .cancel) { model.pendingSilence = nil }
        } message: { Text(T("minutes_ios", model.number(model.pendingSilence.map { silenceMinutes(until: $0) } ?? 0))) }
        .alert(model.notice ?? "", isPresented: Binding(get: { model.notice != nil }, set: { if !$0 { model.notice = nil } })) { Button(T("close")) {} }
    }
}

struct MainTabs: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        TabView(selection: $model.bar) {
            Tab(T("tab.home"), systemImage: "house", value: AppTab.home) { HomeView() }
            Tab(T("tab_mushaf"), systemImage: "book", value: AppTab.mushaf) { MushafHub() }
            Tab(T("tab_adhkar"), systemImage: "circle.dotted.circle", value: AppTab.adhkar) { AdhkarView() }
            Tab(T("tab_learn"), systemImage: "graduationcap", value: AppTab.learn) { LearnPlace() }
            Tab(T("tab.settings"), systemImage: "gearshape", value: AppTab.settings) { SettingsView() }
        }
        .tabViewStyle(.sidebarAdaptable)
        .fullScreenCover(item: $model.reader) { MushafReader(start: $0.page, verse: $0.verse, memorise: $0.memorise, family: $0.family, look: $0.look) }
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
                // The strip has one height, set by iOS: larger words than it holds would be cut to a letter.
                .dynamicTypeSize(...DynamicTypeSize.xLarge)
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
