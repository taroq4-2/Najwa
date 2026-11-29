import ActivityKit
import AlarmKit
import AppIntents
import AVFoundation
import CoreLocation
import SwiftUI
import UserNotifications
import NajwaCore

// MARK: Notifications

enum NotificationScheduler {
    static let adhanCategory = "NAJWA_ADHAN", prayerCategory = "NAJWA_PRAYER"
    static let silenceAction = "NAJWA_SILENCE", prayedAction = "NAJWA_PRAYED", jamaahAction = "NAJWA_JAMAAH"

    static func registerCategories() {
        let prayed = UNNotificationAction(identifier: prayedAction, title: T("action_prayed"), options: [], icon: UNNotificationActionIcon(systemImageName: "checkmark"))
        let jamaah = UNNotificationAction(identifier: jamaahAction, title: T("action_prayed_jamaah"), options: [], icon: UNNotificationActionIcon(systemImageName: "person.2"))
        let silence = UNNotificationAction(identifier: silenceAction, title: T("notify.silence_action"), options: [.foreground], icon: UNNotificationActionIcon(systemImageName: "moon.fill"))
        UNUserNotificationCenter.current().setNotificationCategories([
            UNNotificationCategory(identifier: adhanCategory, actions: [silence], intentIdentifiers: []),
            UNNotificationCategory(identifier: prayerCategory, actions: [prayed, jamaah], intentIdentifiers: []),
        ])
    }
    static func allowed() async -> Bool {
        let s = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return s == .authorized || s == .provisional
    }
    static func request() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    static func reschedule(_ p: Preferences, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard await allowed() else { return }
        let quiet = SettingsStore.defaults.bool(forKey: "najwa.focus.quiet")
        let state = WorshipFile.load()
        let today = WorshipDay.today(now, p)
        for alert in upcomingAlerts(from: now, prefs: p) {
            guard alert.kind.essential || !quiet, let content = content(alert, p, state, today) else { continue }
            let delay = alert.at.timeIntervalSince(now)
            guard delay > 1 else { continue }
            // An absolute delay stays right when the phone's time zone differs from the city's.
            try? await center.add(UNNotificationRequest(identifier: alert.id, content: content,
                                                        trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false)))
        }
    }

    private static func content(_ a: ScheduledAlert, _ p: Preferences, _ state: WorshipState, _ today: CivilDate) -> UNMutableNotificationContent? {
        let c = UNMutableNotificationContent()
        let prayer = p.isJumuah(a.event) ? T("prayer_jumuah") : a.event.prayer.name
        let time = NajwaFormat.time(a.event.time, p)
        c.threadIdentifier = "najwa.\(a.kind.rawValue)"
        c.userInfo = ["prayer": a.event.prayer.rawValue, "minutes": p.window(a.event)]
        c.sound = .default
        switch a.kind {
        case .adhan:
            c.title = T("notify.adhan_title %@", prayer)
            c.body = T("notify.adhan_body %@ %@ %@", time, NajwaFormat.time(a.event.time.addingTimeInterval(TimeInterval(p.iqama(a.event.prayer) * 60)), p), p.city.name)
            c.interruptionLevel = .timeSensitive
            switch p.sound(a.event.prayer) {
            case .adhan1: c.sound = UNNotificationSound(named: UNNotificationSoundName("adhan1.caf"))
            case .adhan2: c.sound = UNNotificationSound(named: UNNotificationSoundName("adhan2.caf"))
            case .system: c.sound = .default
            }
            if p.silenceButton { c.categoryIdentifier = adhanCategory }
        case .iqama:
            c.title = T("notify.iqama_title %@", prayer)
            c.body = T("notify.iqama_body %@", p.city.name)
            c.sound = nil
            c.interruptionLevel = .active
        case .friday:
            c.title = T("notify.friday_title")
            c.body = T("notify.friday_body %@ %@", time, p.city.name)
        case .preAdhan:
            c.title = T("notify_pre_title", prayer)
            c.body = T("notify_pre_body", p.preAdhanMinutes, time)
        case .afterPrayer:
            if a.event.prayer.isPrayer, state.log.status(today, a.event.prayer) != nil, a.at.timeIntervalSinceNow < 6 * 3600 { return nil }
            c.title = T("after_prayer_title", prayer)
            c.body = T("after_prayer_text")
            c.sound = nil
            c.categoryIdentifier = prayerCategory
        case .suhoor: c.title = T("reminder_suhoor_title"); c.body = T("notify_fajr_at", NajwaFormat.time(a.event.time, p))
        case .taraweeh: c.title = T("reminder_taraweeh_title"); c.body = p.city.name
        case .sunrise: c.title = T("reminder_sunrise_title", p.sunriseLeadMinutes); c.body = T("notify_sunrise_at", time)
        case .duha: c.title = T("reminder_duha_title"); c.body = T("reminder_duha_text")
        case .qiyam: c.title = T("reminder_qiyam_title"); c.body = T("reminder_qiyam_text")
        case .morningAdhkar: c.title = T("reminder_morning_title"); c.body = T("reminder_adhkar_text"); c.userInfo["page"] = "adhkar"
        case .eveningAdhkar: c.title = T("reminder_evening_title"); c.body = T("reminder_adhkar_text"); c.userInfo["page"] = "adhkar"
        case .kahf: c.title = T("reminder_kahf_title"); c.body = T("reminder_kahf_text"); c.userInfo["page"] = "mushaf"
        case .fasting: c.title = T("reminder_fasting_title"); c.body = T("notify_fasting_body")
        case .sleepAdhkar: c.title = T("sleep_adhkar_title"); c.body = T("reminder_adhkar_text"); c.userInfo["page"] = "adhkar"
        case .wird: c.title = T("reminder_wird_title"); c.body = T("notify_wird_body"); c.userInfo["page"] = "mushaf"
        }
        return c
    }
}

// MARK: System alarms

struct NajwaAlarmData: AlarmMetadata {
    var prayer: String
    var kind: TimerKind
}

/// The system alarm at the adhan or iqama: rings even in silent mode or a Focus, with its own Dynamic Island alert.
enum PrayerAlarms {
    private static let key = "najwa.alarms.v1"
    static var authorized: Bool { AlarmManager.shared.authorizationState == .authorized }

    static func request() async -> Bool { (try? await AlarmManager.shared.requestAuthorization()) == .authorized }

    static func sync(_ p: Preferences, now: Date = Date()) async {
        let stored = SettingsStore.defaults.dictionary(forKey: key) as? [String: String] ?? [:]
        let wanted = authorized ? Dictionary(uniqueKeysWithValues: alarmMoments(from: now, prefs: p).map { ($0.id, $0) }) : [:]
        var kept: [String: String] = [:]
        for (id, raw) in stored {
            if wanted[id] != nil { kept[id] = raw } else if let uuid = UUID(uuidString: raw) { try? AlarmManager.shared.cancel(id: uuid) }
        }
        for (id, w) in wanted where kept[id] == nil {
            let title = LocalizedStringResource(stringLiteral: T(w.kind == .adhan ? "alarm_adhan" : "alarm_iqama", w.prayer.name))
            let alert = AlarmPresentation.Alert(title: title, secondaryButton: nil, secondaryButtonBehavior: nil)
            let attributes = AlarmAttributes(presentation: AlarmPresentation(alert: alert), metadata: NajwaAlarmData(prayer: w.prayer.rawValue, kind: w.kind), tintColor: Madar.green)
            let sound: AlertConfiguration.AlertSound = w.kind == .adhan && p.sound(w.prayer) != .system
                ? .named(p.sound(w.prayer) == .adhan1 ? "adhan1.caf" : "adhan2.caf") : .default
            let configuration = AlarmManager.AlarmConfiguration<NajwaAlarmData>(countdownDuration: nil, schedule: .fixed(w.target), attributes: attributes, sound: sound)
            let uuid = UUID()
            if (try? await AlarmManager.shared.schedule(id: uuid, configuration: configuration)) != nil { kept[id] = uuid.uuidString }
        }
        SettingsStore.defaults.set(kept, forKey: key)
    }
}

// MARK: Silence

/// iOS does not let apps change the ringer, so Najwa runs the person's own Shortcut (Set Focus for N minutes).
enum PrayerSilence {
    @MainActor static func run(_ prefs: Preferences, minutes: Int) {
        var c = URLComponents(string: "shortcuts://run-shortcut")
        c?.queryItems = [URLQueryItem(name: "name", value: prefs.silenceShortcutName), URLQueryItem(name: "input", value: "text"),
                         URLQueryItem(name: "text", value: String(minutes))]
        if let url = c?.url { UIApplication.shared.open(url) }
    }
}

// MARK: Location and compass

/// One location on request, and the compass while the qibla page is open. Nothing is stored but the chosen city.
@MainActor
final class LocationModel: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var location: CLLocation?
    @Published var heading: Double?
    @Published var accuracy: Double = -1
    @Published var denied = false
    @Published var busy = false
    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }
    var hasCompass: Bool { CLLocationManager.headingAvailable() }
    func locate() {
        busy = true
        denied = false
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .denied, .restricted: denied = true; busy = false
        default: manager.requestLocation()
        }
    }
    func startCompass() { if hasCompass { manager.headingFilter = 1; manager.startUpdatingHeading() } }
    func stopCompass() { manager.stopUpdatingHeading() }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            guard self.busy else { return }
            if status == .authorizedWhenInUse || status == .authorizedAlways { self.manager.requestLocation() }
            else if status == .denied || status == .restricted { self.denied = true; self.busy = false }
        }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let last = locations.last
        Task { @MainActor in self.location = last; self.busy = false }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in self.busy = false }
    }
    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading h: CLHeading) {
        let value = h.trueHeading >= 0 ? h.trueHeading : h.magneticHeading, acc = h.headingAccuracy
        Task { @MainActor in self.heading = value; self.accuracy = acc }
    }
}

// MARK: Sound preview

@MainActor
final class AdhanPreview: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var playing: AdhanSound?
    private var player: AVAudioPlayer?
    func toggle(_ sound: AdhanSound) {
        if playing == sound { stop(); return }
        guard sound != .system, let url = Bundle.main.url(forResource: sound == .adhan1 ? "adhan_1" : "adhan_2", withExtension: "m4a") else { return }
        try? AVAudioSession.sharedInstance().setCategory(.playback)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.delegate = self
        player?.play()
        playing = sound
    }
    func stop() { player?.stop(); player = nil; playing = nil }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in self.playing = nil } }
}

enum Haptic {
    @MainActor static func tap(_ on: Bool) { if on { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
    @MainActor static func done(_ on: Bool) { if on { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
}
