#if DEBUG
import ActivityKit
import AlarmKit
import SwiftUI
import UserNotifications
import NajwaCore

// For the interface tests only: not compiled into the app people install.

enum TestHooks {
    static func prepare(_ args: [String]) {
        if args.contains("-NajwaReset") {
            SettingsStore.defaults.removePersistentDomain(forName: SettingsStore.appGroup)
            WorshipFile.erase()
            UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        }
        guard args.contains("-NajwaReady") else { return }
        if args.contains("-NajwaReset") {
            var p = Preferences()
            p.adhanNotifications = true; p.iqamaNotifications = true
            if args.contains("-NajwaReminders") {
                p.adhkarReminders = true; p.wirdReminder = true; p.logCheckIn = true; p.weeklySummary = true; p.afterPrayerCard = true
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
    }
}

/// Says what the app holds, for the tests to read.
struct TestProbe: View {
    @EnvironmentObject private var model: AppModel
    @State private var planned = ""
    var body: some View {
        let s = model.summary, w = model.worship, p = model.prefs
        let route = model.homePath.last.map { "\($0)" } ?? ""
        let facts: [(String, String)] = [
            ("setup", model.setupDone ? "1" : "0"), ("prayed", "\(s.prayed)"), ("jamaah", "\(Prayer.daily.filter { w.log.status(s.day, $0) == .jamaah }.count)"), ("hasanat", "\(s.hasanat)"),
            ("adhkar", "\(s.adhkarItems)"), ("tasbeeh", "\(w.tasbeeh.count)"), ("page", "\(w.quran.page)"), ("pages", "\(s.pages)"), ("bookmarks", "\(w.quran.bookmarks.count)"),
            ("large", p.largeDisplay ? "1" : "0"), ("opacity", "\(p.widgetOpacity)"), ("mosque", p.mosque?.name ?? ""), ("iqamaFajr", "\(p.iqama(.fajr))"), ("friday", "\(p.fridaySilenceMinutes)"),
            ("second", p.secondCity?.name ?? ""), ("goal", p.goalKind.rawValue), ("tab", model.tab.rawValue), ("route", route),
        ]
        Text(verbatim: ".").font(.system(size: 2)).opacity(0.02)
            .accessibilityElement().accessibilityIdentifier("najwa.probe").accessibilityLabel("probe")
            .accessibilityValue(facts.map { $0.0 + "=" + $0.1 }.joined(separator: ";") + ";" + planned)
            .allowsHitTesting(false)
            .task {
                while !Task.isCancelled {
                    let ids = await UNUserNotificationCenter.current().pendingNotificationRequests().map(\.identifier)
                    func n(_ k: String) -> Int { ids.filter { $0.hasPrefix(k + ":") }.count }
                    let delivered = await UNUserNotificationCenter.current().deliveredNotifications().count
                    let alarms = (try? AlarmManager.shared.alarms.count) ?? 0
                    planned = "pendAll=\(ids.count);pendAdhan=\(n("adhan"));pendIqama=\(n("iqama"));pendRenew=\(n("renew"));pendMorning=\(n("morningAdhkar"));pendWird=\(n("wird"));pendCheck=\(n("logCheck"));pendWeekly=\(n("weekly"));delivered=\(delivered);alarms=\(alarms);timers=\(PrayerTimers.scheduled)"
                    try? await Task.sleep(for: .seconds(1))
                }
            }
    }
}
#endif
