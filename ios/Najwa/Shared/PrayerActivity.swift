import ActivityKit
import SwiftUI
import NajwaCore

/// The prayer timer in the Dynamic Island, on the lock screen, in StandBy and on the Apple Watch Smart Stack.
struct PrayerTimerAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var adhan: Date
        var iqama: Date
        var end: Date
        /// The moment the timer first appeared, for its progress.
        var from: Date
        /// Marked as prayed: the timer says so.
        var prayed = false
    }
    var prayer: String
    var city: String
    /// TimerWindow.id, so the app never starts two timers for the same prayer.
    var key: String
    var kind: TimerKind
    /// After the adhan the timer goes on counting to the iqama.
    var continuous: Bool
    var look: TimerLook
    /// Shows the silence button (it runs the person's own Focus shortcut).
    var silence = false
    /// Arabic-Indic digits in the countdown.
    var arabicDigits = false

    var prayerName: String { NSLocalizedString("prayer." + prayer, comment: "") }
    /// Friday's noon prayer is Jumu'ah.
    var jumuah = false
    var accent: Accent = .jade
    /// Says only that a timer runs: the person hides details on the lock screen.
    var hidden = false
    /// Appears with a sound.
    var alert = true
    func name(_ state: ContentState) -> String { hidden ? T("system_brand") : jumuah ? T("prayer_jumuah") : prayerName }
    var isDemo: Bool { key.hasPrefix("demo:") }
}

/// What the activity shows now. The system re-renders it once, at the content's stale date (the adhan, or the iqama).
struct TimerModel {
    let attributes: PrayerTimerAttributes
    let state: PrayerTimerAttributes.ContentState
    let stale: Bool

    enum Phase { case toAdhan, adhan, toIqama, praying }
    var phase: Phase {
        let now = Date()
        if attributes.kind == .adhan {
            if !stale && state.adhan > now { return .toAdhan }
            guard attributes.continuous else { return .adhan }
            if state.iqama > now { return .toIqama }
            return state.end > state.iqama ? .praying : .adhan
        }
        return stale || state.iqama <= now ? .praying : .toIqama
    }
    var accent: Color {
        switch phase { case .toAdhan: Color(hex: attributes.accent.dark); case .adhan: Madar.coral; case .toIqama: Madar.gold; case .praying: Madar.sky }
    }
    var label: String {
        switch phase {
        case .toAdhan: T("timer_to_adhan")
        case .adhan: T("timer_adhan_now")
        case .toIqama: T("timer_to_iqama")
        case .praying: T("timer_praying")
        }
    }
    var symbol: String {
        switch phase { case .toAdhan: "bell.fill"; case .adhan: "bell.and.waves.left.and.right.fill"; case .toIqama: "person.3.fill"; case .praying: "moon.stars.fill" }
    }
    var range: ClosedRange<Date> {
        switch phase {
        case .toAdhan: min(state.from, state.adhan)...state.adhan
        case .adhan: state.adhan...max(state.iqama, state.adhan)
        case .toIqama: max(min(state.from, state.iqama), attributes.kind == .adhan ? state.adhan : state.from)...state.iqama
        case .praying: state.iqama...max(state.end, state.iqama)
        }
    }
}

extension View {
    func timerDigits(_ a: PrayerTimerAttributes) -> some View {
        environment(\.locale, Locale(identifier: a.arabicDigits ? "ar_SA@numbers=arab" : "en_US")).environment(\.layoutDirection, .leftToRight)
    }
}

struct TimerText: View {
    @Environment(\.layoutDirection) private var direction
    let model: TimerModel
    var size: CGFloat
    var body: some View {
        Text(timerInterval: model.range, countsDown: true)
            .font(.system(size: size, weight: size > 20 ? .bold : .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(model.accent)
            .multilineTextAlignment(direction == .rightToLeft ? .leading : .trailing)
            .contentTransition(.numericText(countsDown: true))
            .timerDigits(model.attributes)
    }
}

/// What follows this countdown, already running: at the adhan the person reads the time to the iqama, and at the iqama
/// the time to the end, even before iOS redraws the timer.
struct TimerNext: View {
    @Environment(\.layoutDirection) private var direction
    let model: TimerModel
    var body: some View {
        if let n = model.next {
            HStack(spacing: 4) {
                Text(t: n.key)
                Text(timerInterval: n.range, countsDown: true)
                    .monospacedDigit()
                    .multilineTextAlignment(direction == .rightToLeft ? .leading : .trailing)
                    .timerDigits(model.attributes)
                    .frame(width: n.range.upperBound.timeIntervalSince(n.range.lowerBound) >= 3600 ? 50 : 38, alignment: .trailing)
            }
            .font(.caption2.weight(.semibold)).foregroundStyle(n.color).lineLimit(1)
        }
    }
}

/// The compact island: Najwa's mark inside the running ring.
struct TimerRing: View {
    let model: TimerModel
    var body: some View {
        if RunningBar.live {
            ProgressView(timerInterval: model.range, countsDown: false) { EmptyView() } currentValueLabel: { mark }
                .progressViewStyle(.circular).tint(model.accent)
        } else {
            ZStack { Ring(value: model.share, color: model.accent, width: 2.6); mark }
        }
    }
    private var mark: some View { NajwaMark().fill(model.accent).frame(width: 9, height: 11) }
}

extension TimerModel {
    /// Counted from the timer's start, so it is right before, at and after the turn.
    var next: (key: String, range: ClosedRange<Date>, color: Color)? {
        switch phase {
        case .toAdhan: attributes.continuous && state.iqama > state.adhan ? ("timer_to_iqama", min(state.from, state.adhan)...state.iqama, Madar.gold) : nil
        case .toIqama: state.end > state.iqama ? ("widget_prayer_ends", min(state.from, state.iqama)...state.end, Madar.sky) : nil
        default: nil
        }
    }
    var share: Double {
        let total = range.upperBound.timeIntervalSince(range.lowerBound)
        return total > 0 ? min(max(Date().timeIntervalSince(range.lowerBound) / total, 0), 1) : 0
    }
    var stage: Stage { switch phase { case .toAdhan: .adhan; case .adhan: .soon; case .toIqama: .iqama; case .praying: .prayer } }
    /// The clock time of what comes, so a finished countdown never leaves the person guessing.
    var times: String {
        let p = SettingsStore.load()
        let adhan = T("system_adhan") + " " + NajwaFormat.time(state.adhan, p), iqama = T("system_iqama") + " " + NajwaFormat.time(state.iqama, p)
        return phase == .toAdhan ? adhan + " · " + iqama : iqama
    }
}

/// Where and when, and what can be done from here.
struct TimerFooter: View {
    let model: TimerModel
    var body: some View {
        HStack(spacing: 8) {
            Text(model.attributes.hidden ? T("system_private_alert") : model.times + " · " + model.attributes.city).font(.caption2).foregroundStyle(.white.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if !model.attributes.isDemo {
                if model.attributes.silence, model.phase != .toAdhan, let url = URL(string: "najwa://silence/" + model.attributes.prayer) {
                    Link(destination: url) { Label { Text(t: "timer_silence") } icon: { Image(systemName: "moon.fill") } }.font(.caption2.weight(.semibold)).foregroundStyle(Madar.sky)
                }
                if model.state.prayed { Label { Text(t: "timer_prayed") } icon: { Image(systemName: "checkmark.circle.fill") }.font(.caption2.weight(.semibold)).foregroundStyle(Madar.mint) }
                else if model.phase != .toAdhan, let p = Prayer(rawValue: model.attributes.prayer) {
                    Button(intent: PrayedFromTimerIntent(p, at: model.state.adhan)) { Label { Text(t: "timer_prayed") } icon: { Image(systemName: "checkmark") } }
                        .font(.caption2.weight(.semibold)).tint(model.accent).buttonStyle(.bordered).controlSize(.mini)
                }
            }
        }
    }
}

/// Lock screen, banner and StandBy: the same card as the widget.
struct TimerLockScreenView: View {
    let model: TimerModel
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        NajwaMark().fill(model.accent).frame(width: 12, height: 14)
                        Text(model.label).font(.caption.weight(.medium)).foregroundStyle(model.accent).lineLimit(1)
                    }
                    Text(model.attributes.name(model.state)).font(.system(size: 30, weight: .bold)).foregroundStyle(Madar.ivory).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 0) {
                    TimerText(model: model, size: 40).frame(maxWidth: 180, alignment: .trailing)
                    TimerNext(model: model)
                }
            }
            RunningBar(range: model.range, color: model.accent)
            TimerFooter(model: model)
        }
        .padding(.horizontal, 18).padding(.vertical, 15)
        .background { if model.attributes.look == .minimal { Madar.night } else { HeroSurface(stage: model.stage, light: false, accent: model.attributes.accent) } }
    }
}

/// The small Smart Stack card on Apple Watch and CarPlay.
struct TimerSmallView: View {
    let model: TimerModel
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(model.label).font(.caption2).foregroundStyle(model.accent).lineLimit(1)
            HStack(alignment: .firstTextBaseline) {
                Text(model.attributes.name(model.state)).font(.headline).foregroundStyle(.white).lineLimit(1)
                Spacer()
                TimerText(model: model, size: 22)
            }
            RunningBar(range: model.range, color: model.accent)
        }
        .padding(10)
    }
}

/// The expanded island, for the previews inside the app.
struct TimerExpandedView: View {
    let model: TimerModel
    var body: some View {
        VStack(spacing: 12) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        NajwaMark().fill(model.accent).frame(width: 10, height: 12)
                        Text(model.label).font(.caption.weight(.medium)).foregroundStyle(model.accent)
                    }
                    Text(model.attributes.name(model.state)).font(.title2.weight(.bold)).foregroundStyle(.white)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 0) { TimerText(model: model, size: 33); TimerNext(model: model) }
            }
            RunningBar(range: model.range, color: model.accent)
            TimerFooter(model: model)
        }
        .padding(.horizontal, 22).padding(.vertical, 18)
        .background(.black)
    }
}
