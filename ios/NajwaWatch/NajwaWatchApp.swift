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

extension Prayer {
    var watchName: String { NSLocalizedString("prayer." + rawValue, comment: "") }
}

struct WatchHome: View {
    @EnvironmentObject private var link: PhoneLink
    var body: some View {
        if let p = link.prefs {
            TimelineView(.everyMinute) { t in day(p, t.date) }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "iphone").font(.title2).foregroundStyle(.green)
                Text(T("watch_open_phone")).font(.footnote).multilineTextAlignment(.center)
            }.padding()
        }
    }
    private func clock(_ d: Date, _ p: Preferences) -> String {
        NajwaFormat.render(d.formatted(Date.FormatStyle(date: .omitted, time: .shortened, timeZone: p.city.timeZone)), p.digits)
    }
    private func day(_ p: Preferences, _ now: Date) -> some View {
        let days = PrayerCalculator().around(now, p)
        let events = days.flatMap(\.events)
        let next = events.first { $0.time > now }
        let today = CivilDate(now, in: p.city.timeZone)
        let list = days.first { $0.date == today }?.events ?? []
        return List {
            if let n = next {
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(T("watch_next")).font(.caption2).foregroundStyle(.secondary)
                        Text(n.prayer.watchName).font(.title3.weight(.bold)).foregroundStyle(.green)
                        Text(timerInterval: now...n.time, countsDown: true).font(.system(.title2, design: .rounded).monospacedDigit())
                            .environment(\.layoutDirection, .leftToRight)
                        Text(clock(n.time, p)).font(.footnote).foregroundStyle(.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Section(p.city.name) {
                ForEach(list.indices, id: \.self) { i in
                    let e = list[i]
                    HStack {
                        Text(e.prayer.watchName)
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
