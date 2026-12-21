#if DEBUG
import ActivityKit
import AlarmKit
import SwiftUI
import UserNotifications
import NajwaCore

// For the interface tests only: not compiled into the app people install.

enum TestHooks {
    private static func place(_ p: inout Preferences, localHour: Int) {
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "GMT")!
        var o = localHour - utc.component(.hour, from: Date())
        if o > 12 { o -= 24 }; if o < -11 { o += 24 }
        p.city = City(name: "Test City", latitude: 10, longitude: Double(o) * 15, zone: o == 0 ? "GMT" : "Etc/GMT" + (o > 0 ? "-\(o)" : "+\(-o)"))
        p.method = .mwl; p.jumuah = false
    }
    static func prepare(_ args: [String]) {
        // The one-minute trial of the silence, started from a Mac (devicectl), with no test driving the screen.
        // The day's harvest as it would arrive tonight, in five seconds, to see it.
        if args.contains("-NajwaHarvestNow") {
            Task {
                let p = SettingsStore.load(), now = Date()
                guard let isha = PrayerCalculator().around(now, p).flatMap(\.events).last(where: { $0.prayer == .isha && WorshipDay.of(.isha, at: $0.time, p) == WorshipDay.today(now, p) }),
                      let c = NotificationScheduler.content(ScheduledAlert(kind: .dayHarvest, event: isha, at: now), p, WorshipFile.load(), WorshipDay.today(now, p)) else { return }
                try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "harvest-now", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)))
            }
        }
        if args.contains("-NajwaSilenceTrial") {
            Task { @MainActor in try? await Task.sleep(for: .seconds(3)); PrayerSilence.run(SettingsStore.load(), minutes: 1) }
        }
        if args.contains("-NajwaReset") {
            SettingsStore.defaults.removePersistentDomain(forName: SettingsStore.appGroup)
            // Switches kept by the app alone (the Hifz circle, for one), so a test never starts where the last one ended.
            if let id = Bundle.main.bundleIdentifier { UserDefaults.standard.removePersistentDomain(forName: id) }
            WorshipFile.erase()
            UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
            UNUserNotificationCenter.current().removeAllDeliveredNotifications()
            // Timers left by the test before this one.
            Task { for a in Activity<PrayerTimerAttributes>.activities where !a.attributes.isDemo || !args.contains("-NajwaDemo") { await a.end(nil, dismissalPolicy: .immediate) } }
        }
        guard args.contains("-NajwaReady") else { return }
        if args.contains("-NajwaReset") {
            var p = Preferences()
            p.adhanNotifications = true; p.iqamaNotifications = true
            if args.contains("-NajwaReminders") {
                p.adhkarReminders = true; p.wirdReminder = true; p.logCheckIn = true; p.weeklySummary = true; p.afterPrayerCard = true
            }
            // A place where it is the afternoon whenever the test runs: the first prayers of the day have come in.
            if args.contains("-NajwaAfternoon") { place(&p, localHour: 16) }
            if args.contains("-NajwaSoon") {
                // A place whose noon prayer comes in a little over three minutes, its iqama two minutes later.
                place(&p, localHour: 12)
                let now = Date()
                if let zone = TimeZone(identifier: p.city.zone), let noon = PrayerCalculator().calculate(CivilDate(now, in: zone), p).time(.dhuhr) {
                    p.city.longitude += noon.timeIntervalSince(now.addingTimeInterval(200)) / 240
                }
                p.timerAdhanLead = 2; p.iqamaMinutes[.dhuhr] = 2; p.prayerMinutes[.dhuhr] = 8; p.jumuah = false
                if args.contains("-NajwaAlarm") { p.alarmAdhan = true; p.alarmPrayers = [.dhuhr]; p.timerAdhan = false; p.timerIqama = false }
            }
            SettingsStore.save(p)
            if args.contains("-NajwaSample") {
                let day = WorshipDay.today(Date(), p)
                WorshipFile.mutate { s in
                    s.setPrayer(day, .fajr, .jamaah); s.setPrayer(day, .dhuhr, .onTime)
                    s.quran.page = 247; s.quran.goal = 5; s.addPages(3, day)
                    s.setRemaining(.morning, Adhkar.morning.map { _ in 0 }, day)
                }
            }
        }
        SettingsStore.setupDone = true
        if args.contains("-NajwaAsk") {
            Task {
                try? await Task.sleep(for: .seconds(4))
                _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
                // Sent once the app has left the screen, so the alert is seen as people see it.
                for await _ in NotificationCenter.default.notifications(named: UIApplication.didEnterBackgroundNotification) {
                    let time = UIApplication.shared.beginBackgroundTask()
                    if args.contains("-NajwaPlain") {
                        // Nothing but a title and a picture: shows whether this system draws pictures in alerts at all.
                        let c = UNMutableNotificationContent()
                        c.title = "Plain"
                        if let u = AlertArt.file(.fajr, iqama: false, accent: .jade), let a = try? UNNotificationAttachment(identifier: "plain", url: u) { c.attachments = [a] }
                        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "test:plain", content: c, trigger: UNTimeIntervalNotificationTrigger(timeInterval: 3, repeats: false)))
                    } else { _ = await NotificationScheduler.test(.adhan, SettingsStore.load()) }
                    UIApplication.shared.endBackgroundTask(time)
                    break
                }
            }
        }
    }
}

/// Says what the app holds, for the tests to read.
struct TestProbe: View {
    @EnvironmentObject private var model: AppModel
    @State private var planned = ""
    @State private var step = "start"
    var body: some View {
        let s = model.summary, w = model.worship, p = model.prefs
        let route = model.homePath.last.map { "\($0)" } ?? ""
        let facts: [(String, String)] = [
            ("setup", model.setupDone ? "1" : "0"), ("prayed", "\(s.prayed)"), ("jamaah", "\(Prayer.daily.filter { w.log.status(s.day, $0) == .jamaah }.count)"), ("hasanat", "\(s.hasanat)"),
            ("adhkar", "\(s.adhkarItems)"), ("tasbeeh", "\(w.tasbeeh.count)"), ("rites", "\(w.manasik.counts["umrah.tawaf"] ?? 0)/\(w.manasik.done.count)"), ("families", "\(w.families.count)/\(w.families.first?.done.count ?? 0)"), ("excused", w.log.excusedNow(s.day) ? "1" : "0"), ("viewed", "\(w.quran.viewed)"), ("notes", "\(w.quran.notes.count)"), ("pinned", "\(w.quran.pinned.count)"), ("page", "\(w.quran.page)"), ("pages", "\(s.pages)"), ("bookmarks", "\(w.quran.bookmarks.count)"),
            ("large", p.largeDisplay ? "1" : "0"), ("opacity", "\(p.widgetOpacity)"), ("mosque", p.mosque?.name ?? ""), ("iqamaFajr", "\(p.iqama(.fajr))"), ("friday", "\(p.fridaySilenceMinutes)"),
            ("second", p.secondCity?.name ?? ""), ("accent", p.accent.rawValue), ("spread", p.mushafSpread ? "1" : "0"), ("flow", p.mushafFlow ? "1" : "0"), ("scale", String(format: "%.2f", p.mushafScale)), ("font", p.arabicFont.rawValue), ("fontScale", String(format: "%.2f", p.adhkarScale)), ("iqamaSound", p.iqamaSound.rawValue), ("hidden", "\(p.homeHidden.count)"), ("reading", p.readingMode.rawValue), ("tajweed", p.tajweed ? "1" : "0"), ("next", "\(Int((model.days.flatMap(\.events).first { $0.time > model.now && $0.prayer.isPrayer }?.time ?? model.now).timeIntervalSince(model.now)))"), ("digits", p.digits.rawValue), ("goal", p.goalKind.rawValue), ("tab", model.tab.rawValue), ("route", route),
        ]
        Text(verbatim: ".").font(.system(size: 2)).opacity(0.02)
            .accessibilityElement().accessibilityIdentifier("najwa.probe").accessibilityLabel("probe")
            .accessibilityValue(facts.map { $0.0 + "=" + $0.1 }.joined(separator: ";") + ";step=" + step + ";alarmState=\(AlarmManager.shared.authorizationState);problem=" + NotificationScheduler.problem.replacingOccurrences(of: ";", with: ",") + ";refusal=" + PrayerAlarms.refusal.replacingOccurrences(of: ";", with: ",") + ";timers=\(PrayerTimers.scheduled);demo=\(Activity<PrayerTimerAttributes>.activities.filter { $0.attributes.isDemo && $0.activityState != .ended && $0.activityState != .dismissed }.count);timerList=" + Activity<PrayerTimerAttributes>.activities.map { "\($0.attributes.prayer)/\($0.activityState)/\(Int($0.content.state.from.timeIntervalSinceNow))" }.joined(separator: ",") + ";timerError=" + PrayerTimers.lastError.replacingOccurrences(of: ";", with: ",") + ";silenceReady=\(PrayerSilence.ready);silenceLeft=\(Int(SilenceNote.until(Date())?.timeIntervalSinceNow ?? -1));" + planned)
            .allowsHitTesting(false)
            .task {
                while !Task.isCancelled {
                    step = "pending"
                    let requests = await UNUserNotificationCenter.current().pendingNotificationRequests(), ids = requests.map(\.identifier)
                    let art = requests.filter { !$0.content.attachments.isEmpty }.count
                    func n(_ k: String) -> Int { ids.filter { $0.hasPrefix(k + ":") }.count }
                    step = "delivered"
                    let shown = await UNUserNotificationCenter.current().deliveredNotifications(), delivered = shown.count
                    let shownArt = shown.filter { !$0.request.content.attachments.isEmpty }.count
                    step = "alarms"
                    let alarms = (try? AlarmManager.shared.alarms.count) ?? 0
                    planned = "pendAll=\(ids.count);pendAdhan=\(n("adhan"));pendIqama=\(n("iqama"));pendRenew=\(n("renew"));pendMorning=\(n("morningAdhkar"));pendWird=\(n("wird"));pendCheck=\(n("logCheck"));pendWeekly=\(n("weekly"));delivered=\(delivered);pendArt=\(art);shownArt=\(shownArt);artProblem=\(NotificationScheduler.artProblem.replacingOccurrences(of: ";", with: ","));alarms=\(alarms)"
                    step = "done"
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }
}
#endif
