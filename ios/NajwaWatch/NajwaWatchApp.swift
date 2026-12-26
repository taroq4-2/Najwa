import SwiftUI
import WatchConnectivity
import NajwaCore

/// Najwa on the wrist: the next prayer with its countdown, and the day's times.
/// The settings come from the iPhone (its city, method and digits); the times are worked out here, without the network.
@main
struct NajwaWatchApp: App {
    @StateObject private var link = PhoneLink.shared
    var body: some Scene { WindowGroup { WatchHome().environmentObject(link) } }
}

/// A localized string by key, in the chosen digits.
func T(_ key: String, _ args: CVarArg...) -> String {
    let format = NSLocalizedString(key, comment: "")
    let digits = PhoneLink.shared.prefs?.digits ?? Preferences().digits
    return NajwaFormat.render(args.isEmpty ? format : String(format: format, locale: nil, arguments: args), digits)
}

/// The iPhone's settings, as it last sent them, kept on the watch.
final class PhoneLink: NSObject, ObservableObject, WCSessionDelegate {
    static let shared = PhoneLink()
    private static let key = "najwa.watch.prefs"
    @Published private(set) var prefs: Preferences?
    override init() {
        super.init()
        if let d = UserDefaults.standard.data(forKey: Self.key) { prefs = Preferences.decode(d)?.sanitized() }
        if WCSession.isSupported() { WCSession.default.delegate = self; WCSession.default.activate() }
    }
    private func take(_ context: [String: Any]) {
        guard let d = context["prefs"] as? Data, let p = Preferences.decode(d)?.sanitized() else { return }
        UserDefaults.standard.set(d, forKey: Self.key)
        DispatchQueue.main.async { self.prefs = p }
    }
    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) { take(s.receivedApplicationContext) }
    func session(_ s: WCSession, didReceiveApplicationContext c: [String: Any]) { take(c) }
}

extension Preferences {
    /// Friday's noon prayer is Jumu'ah, as on the iPhone.
    func watchName(_ e: PrayerEvent) -> String { NSLocalizedString(isJumuah(e) ? "prayer_jumuah" : "prayer." + e.prayer.rawValue, comment: "") }
}

private extension Accent {
    /// The chosen colour's bright shade, as on the iPhone at night.
    var watch: Color {
        let hex = switch self { case .jade: 0xA5E8C4; case .sky: 0x9CCBF5; case .gold: 0xF2CF8E; case .violet: 0xC6BBFA; case .rose: 0xF5B5CD }
        return Color(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

struct WatchHome: View {
    @Environment(\.layoutDirection) private var direction
    @EnvironmentObject private var link: PhoneLink
    var body: some View {
        if let p = link.prefs {
            TimelineView(.everyMinute) { t in day(p, t.date) }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "iphone").font(.title2).foregroundStyle(Accent.jade.watch)
                Text(T("watch_open_phone")).font(.footnote).multilineTextAlignment(.center)
            }.padding()
        }
    }
    private func clock(_ d: Date, _ p: Preferences) -> String {
        NajwaFormat.time(d, p)
    }
    private func day(_ p: Preferences, _ now: Date) -> some View {
        let days = PrayerCalculator().around(now, p)
        let events = days.flatMap(\.events)
        let next = events.first { $0.prayer.isPrayer && $0.time > now }
        let today = CivilDate(now, in: p.city.timeZone)
        let list = days.first { $0.date == today }?.events ?? []
        return List {
            if let n = next {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(T("watch_next")).font(.caption2).foregroundStyle(.secondary)
                        Text(p.watchName(n)).font(.title3.weight(.bold)).foregroundStyle(p.accent.watch)
                        Text(timerInterval: now...n.time, countsDown: true).font(.system(.title2, design: .rounded).monospacedDigit()).multilineTextAlignment(direction == .rightToLeft ? .trailing : .leading)
                            .environment(\.locale, Locale(identifier: NajwaFormat.arabicDigits(p.digits) ? "ar_SA@numbers=arab" : "en_US")).environment(\.layoutDirection, .leftToRight)
                        Text(clock(n.time, p)).font(.footnote).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Section(p.city.name) {
                ForEach(list.indices, id: \.self) { i in
                    let e = list[i]
                    HStack {
                        Text(p.watchName(e))
                        Spacer()
                        Text(clock(e.time, p)).monospacedDigit()
                    }
                    .font(.footnote)
                    .foregroundStyle(e.time < now ? .secondary : .primary)
                    .fontWeight(e == next ? .bold : .regular)
                }
            }
        }
    }
}
