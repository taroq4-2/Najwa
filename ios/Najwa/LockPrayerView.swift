import SwiftUI
import WidgetKit
import NajwaCore

/// How the design will stand after the adhan, and in the prayer itself.
struct LockPrayerFaces: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var type
    let design: LockDesign
    @State private var faces: [LockData] = []
    var body: some View {
        let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(alignment: .top, spacing: 10))
        Group { if faces.count == 2 { line { face(faces[0], "studio_prayer_wait"); face(faces[1], "studio_prayer_calm") }.transition(.opacity) } }
            .task(id: model.prefs) { faces = Self.moments(design, model.prefs, model.now) }
    }
    private func face(_ data: LockData, _ title: String) -> some View {
        let shown = data.facing(design)
        return VStack(spacing: 6) {
            StudioScaled(width: 184, height: 104) {
                LockRectView(design: shown, data: data).frame(width: 160, height: 72).foregroundStyle(.white).environment(\.colorScheme, .dark)
            }
            .background(StudioGround()).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).accessibilityHidden(true)
            Text(t: title).font(.caption).foregroundStyle(Ui.secondary)
        }
        .frame(maxWidth: .infinity).accessibilityElement(children: .combine)
    }
    /// The next prayer that has an iqama, a little after its adhan and a little after its iqama. The phone is shown silent
    /// only to who has the automatic silence.
    static func moments(_ design: LockDesign, _ prefs: Preferences, _ now: Date) -> [LockData] {
        let p = LockData.prefs(prefs, for: design)
        guard let e = PrayerCalculator().around(now, p).flatMap(\.events).first(where: { $0.prayer.isPrayer && $0.time > now && !p.isJumuah($0) }) else { return [] }
        let t = PrayerNow(e, p)
        return [e.time.addingTimeInterval(t.iqama.timeIntervalSince(e.time) * 0.3), t.iqama.addingTimeInterval(t.end.timeIntervalSince(t.iqama) * 0.3)].map { at in
            var d = LockData.make(design, DayEntry.make(at: at, prefs: p, state: WorshipState(), mushaf: nil))
            if SilenceState.automatic(now), p.silencePrayers.contains(e.prayer) { d.silence.until = e.time.addingTimeInterval(Double(p.silence(e)) * 60) }
            return d
        }
    }
}

/// The phone was given silence for a prayer, or its silence was ended: the Lock Screen says so without the app being opened.
/// It watches what the silence writes down and takes no part in it.
enum SilenceWatch {
    private static let key = "najwa.silence.active"
    nonisolated(unsafe) private static var last = 0.0
    nonisolated(unsafe) private static var token: NSObjectProtocol?
    private static let lock = NSLock()
    /// `changed` is another for the tests alone.
    static func start(changed: @escaping @Sendable () -> Void = { WidgetCenter.shared.reloadTimelines(ofKind: "NajwaLockWidget") }) {
        stop()
        last = SettingsStore.defaults.double(forKey: key)
        // At once and not later: iOS may put the app to sleep as soon as the shortcut has its answer.
        token = NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: nil) { _ in
            let v = SettingsStore.defaults.double(forKey: key)
            lock.lock(); let new = v != last; last = v; lock.unlock()
            if new { changed() }
        }
    }
    static func stop() { if let t = token { NotificationCenter.default.removeObserver(t); token = nil } }
}
