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
    var face: Face = .dunes

    var prayerName: String { NSLocalizedString("prayer." + prayer, comment: "") }
}

/// What the activity shows now. The system re-renders it once, at the content's stale date (the adhan, or the iqama).
struct TimerModel {
    let attributes: PrayerTimerAttributes
    let state: PrayerTimerAttributes.ContentState
    let stale: Bool

    enum Phase { case toAdhan, adhan, toIqama, praying }
    var phase: Phase {
        if attributes.kind == .adhan {
            if !stale && state.adhan > Date() { return .toAdhan }
            return attributes.continuous && state.iqama > Date() ? .toIqama : .adhan
        }
        return stale || state.iqama <= Date() ? .praying : .toIqama
    }
    var accent: Color {
        switch phase { case .toAdhan: Madar.mint; case .adhan: Madar.coral; case .toIqama: Madar.gold; case .praying: Madar.sky }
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
    let model: TimerModel
    var size: CGFloat
    var body: some View {
        Text(timerInterval: model.range, countsDown: true)
            .font(.system(size: size, weight: size > 24 ? .thin : .semibold).monospacedDigit())
            .foregroundStyle(size > 24 ? .white : model.accent)
            .multilineTextAlignment(.trailing)
            .contentTransition(.numericText(countsDown: true))
            .timerDigits(model.attributes)
    }
}

struct TimerBar: View {
    let model: TimerModel
    var body: some View {
        ProgressView(timerInterval: model.range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
            .progressViewStyle(.linear).tint(model.accent)
    }
}

struct TimerRing: View {
    let model: TimerModel
    var symbolSize: CGFloat = 12
    /// The self-updating ring exists only in widgets and activities; the app's own previews draw a still one.
    private var live: Bool { Bundle.main.bundlePath.hasSuffix(".appex") }
    var body: some View {
        if live {
            ProgressView(timerInterval: model.range, countsDown: false) { EmptyView() } currentValueLabel: { icon }
                .progressViewStyle(.circular).tint(model.accent)
        } else {
            let total = model.range.upperBound.timeIntervalSince(model.range.lowerBound)
            ZStack {
                Ring(value: total > 0 ? Date().timeIntervalSince(model.range.lowerBound) / total : 0, color: model.accent, width: max(symbolSize / 4.5, 2.5))
                icon
            }
        }
    }
    private var icon: some View { Image(systemName: model.symbol).font(.system(size: symbolSize, weight: .bold)).foregroundStyle(model.accent) }
}

extension TimerModel {
    var sky: Sky { Prayer(rawValue: attributes.prayer).map(Sky.of) ?? .isha }
    /// The self-updating fills exist only in widgets and activities; the app's own previews draw a still share.
    static var live: Bool { Bundle.main.bundlePath.hasSuffix(".appex") }
    var share: Double {
        let total = range.upperBound.timeIntervalSince(range.lowerBound)
        return total > 0 ? min(max(Date().timeIntervalSince(range.lowerBound) / total, 0), 1) : 0
    }
}

extension TimerModel {
    /// The hour of this prayer, a little before it or after.
    var dayPhase: Double { (Prayer(rawValue: attributes.prayer).map(DayLight.phase(of:)) ?? 5.1) + (phase == .toAdhan ? -0.1 : 0.06) }
}

/// The prayer's own desert; the light crosses the nearest dune as the moment comes closer.
struct TimerScene: View {
    @Environment(\.layoutDirection) private var direction
    let model: TimerModel
    var horizon: CGFloat = 0.6
    var amp: CGFloat = 0.05
    var fade = false
    var body: some View {
        let l = DayLight.at(model.dayPhase)
        GeometryReader { g in
            let stretch = max(g.size.width / max(g.size.height, 1) * 0.42, 1), dune = NearDune(horizon: horizon, amp: amp, stretch: stretch)
            ZStack {
                DuneScene(phase: model.dayPhase, horizon: horizon, amp: amp, stretch: stretch, orb: min(g.size.height * 0.13, 20), lift: 0.22, mirrored: direction == .rightToLeft)
                if model.attributes.look != .minimal {
                    Group {
                        if TimerModel.live { TimeFill(range: model.range, shape: dune, color: l.glow.mix(l.mid[0], 0.35).color(), base: .clear) }
                        else { dune.fill(l.glow.mix(l.mid[0], 0.35).color()).mask(alignment: .leading) { Rectangle().frame(width: g.size.width * model.share) } }
                    }
                    .opacity(0.85)
                    .overlay { dune.fill(LinearGradient(colors: [.clear, .black.opacity(0.42)], startPoint: UnitPoint(x: 0.5, y: horizon), endPoint: .bottom)) }
                }
            }
        }
        .mask { LinearGradient(stops: fade ? [.init(color: .clear, location: 0), .init(color: .black, location: 0.5)] : [.init(color: .black, location: 0)], startPoint: .top, endPoint: .bottom) }
        .clipped()
        .accessibilityHidden(true)
    }
}

/// The compact island: a coin of the hour inside the running ring.
struct TimerBead: View {
    let model: TimerModel
    var body: some View {
        if TimerModel.live {
            ProgressView(timerInterval: model.range, countsDown: false) { EmptyView() } currentValueLabel: { BeadScene(phase: model.dayPhase).padding(1) }
                .progressViewStyle(.circular).tint(model.accent)
        } else {
            ZStack {
                Ring(value: model.share, color: model.accent, width: 2.6)
                BeadScene(phase: model.dayPhase).padding(3.5)
            }
        }
    }
}

/// Lock screen, banner and StandBy.
struct TimerLockScreenView: View {
    let model: TimerModel
    var body: some View {
        ZStack {
            if model.attributes.face == .astrolabe { AstrolabeSky(phase: model.dayPhase) } else {
                TimerScene(model: model, horizon: 0.58, amp: 0.055)
                LinearGradient(colors: [.black.opacity(0.28), .clear], startPoint: .top, endPoint: .center)
            }
            HStack(alignment: .top, spacing: 14) {
                if model.attributes.face == .astrolabe { dial.frame(width: 108, height: 108) }
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        NajwaMark().fill(.white).frame(width: 12, height: 14)
                        Text(model.label).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.95)).lineLimit(1)
                    }
                    Text(model.attributes.prayerName).font(.system(size: 29, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                    Text(model.attributes.city).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.92)).lineLimit(1)
                }
                Spacer(minLength: 0)
                Text(timerInterval: model.range, countsDown: true)
                    .font(.system(size: 54, weight: .thin).monospacedDigit()).foregroundStyle(.white)
                    .multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: 170, alignment: .trailing)
                    .contentTransition(.numericText(countsDown: true))
                    .timerDigits(model.attributes)
                    .padding(.top, -6)
            }
            .shadow(color: .black.opacity(0.4), radius: 5, y: 1)
            .padding(.horizontal, 20).padding(.vertical, 16)
        }
        .frame(height: 142)
        .clipped()
    }
    private var dial: some View {
        let prefs = SettingsStore.load(), zone = prefs.city.timeZone, now = min(Date(), model.range.upperBound), days = PrayerCalculator().around(now, prefs)
        return Astrolabe(hour: AstrolabeDay.hour(now, zone), target: AstrolabeDay.hour(model.range.upperBound, zone), day: AstrolabeDay.make(now, days, zone), ticks: false)
    }
}

/// The small Smart Stack card on Apple Watch and CarPlay.
struct TimerSmallView: View {
    let model: TimerModel
    var body: some View {
        ZStack {
            TimerScene(model: model, horizon: 0.62, amp: 0.05)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.label).font(.caption2).foregroundStyle(.white.opacity(0.95))
                HStack(alignment: .firstTextBaseline) {
                    Text(model.attributes.prayerName).font(.headline).foregroundStyle(.white)
                    Spacer()
                    TimerText(model: model, size: 22)
                }
                Spacer(minLength: 12)
            }
            .shadow(color: .black.opacity(0.4), radius: 3).padding(10)
        }
    }
}

/// The expanded island, for the previews inside the app.
struct TimerExpandedView: View {
    let model: TimerModel
    var body: some View {
        ZStack(alignment: .bottom) {
            TimerScene(model: model, horizon: 0.46, amp: 0.08, fade: true).frame(height: 84)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.label).font(.caption.weight(.medium)).foregroundStyle(model.accent)
                    Text(model.attributes.prayerName).font(.title2.weight(.bold)).foregroundStyle(.white)
                }
                Spacer()
                TimerText(model: model, size: 42)
            }
            .padding(.horizontal, 26).frame(maxHeight: .infinity, alignment: .top).padding(.top, 18)
        }
        .frame(height: 160)
        .background(.black)
    }
}
