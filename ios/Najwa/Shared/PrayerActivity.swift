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
            .font(.system(size: size, weight: size > 24 ? .light : .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(model.accent)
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

/// The skyline filling with light as the moment nears.
struct TimerSkyline: View {
    let model: TimerModel
    var base: Color = .white.opacity(0.16)
    var light: Color?
    var body: some View {
        let color = light ?? model.accent
        Group {
            if TimerModel.live { TimeFill(range: model.range, shape: Skyline(), color: color, base: base) }
            else {
                GeometryReader { g in
                    Skyline().fill(base)
                    Skyline().fill(color).mask(alignment: .leading) { Rectangle().frame(width: g.size.width * model.share) }
                }
            }
        }
        .clipped()
    }
}

/// A little mihrab that fills from the ground up.
struct TimerMihrab: View {
    let model: TimerModel
    var symbol: CGFloat = 0
    var body: some View {
        ZStack {
            if TimerModel.live { TimeFill(range: model.range, shape: Mihrab(corner: 4), color: model.accent, base: model.accent.opacity(0.25), vertical: true) }
            else {
                GeometryReader { g in
                    Mihrab(corner: 4).fill(model.accent.opacity(0.25))
                    Mihrab(corner: 4).fill(model.accent).mask(alignment: .bottom) { Rectangle().frame(height: g.size.height * max(model.share, 0.12)) }
                }
            }
            Mihrab(corner: 4).stroke(model.accent, lineWidth: 1)
            if symbol > 0 { Image(systemName: model.symbol).font(.system(size: symbol, weight: .bold)).foregroundStyle(.white).shadow(color: .black.opacity(0.6), radius: 2).offset(y: symbol * 0.35) }
        }
    }
}

/// Lock screen, banner and StandBy: the prayer's own sky over the skyline.
struct TimerLockScreenView: View {
    let model: TimerModel
    var body: some View {
        ZStack(alignment: .bottom) {
            SkyCanvas(sky: model.sky, lattice: model.attributes.look != .minimal)
            if model.attributes.look != .minimal {
                TimerSkyline(model: model, base: model.sky.ground.opacity(0.72), light: model.sky.glow).frame(height: model.attributes.look == .ring ? 72 : 50)
            }
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 6) {
                    NajwaMark().fill(.white).frame(width: 12, height: 14)
                    Text(model.label).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.92))
                    Spacer(minLength: 0)
                    Text(model.attributes.city).font(.caption2).foregroundStyle(.white.opacity(0.8)).lineLimit(1)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(model.attributes.prayerName).font(.system(size: 30, weight: .heavy)).foregroundStyle(.white)
                    Spacer()
                    Text(timerInterval: model.range, countsDown: true)
                        .font(.system(size: 42, weight: .light, design: .rounded).monospacedDigit()).foregroundStyle(.white)
                        .multilineTextAlignment(.trailing).frame(maxWidth: 170, alignment: .trailing)
                        .contentTransition(.numericText(countsDown: true))
                        .timerDigits(model.attributes)
                }
                .padding(.top, 2)
                Spacer(minLength: 34)
            }
            .shadow(color: .black.opacity(0.35), radius: 4, y: 1)
            .padding(.horizontal, 18).padding(.top, 14)
        }
        .frame(height: 138)
        .clipped()
    }
}

/// The small Smart Stack card on Apple Watch and CarPlay.
struct TimerSmallView: View {
    let model: TimerModel
    var body: some View {
        ZStack(alignment: .bottom) {
            SkyCanvas(sky: model.sky, lattice: false)
            TimerSkyline(model: model, base: model.sky.ground.opacity(0.7), light: model.sky.glow).frame(height: 28)
            VStack(alignment: .leading, spacing: 0) {
                Text(model.label).font(.caption2).foregroundStyle(.white.opacity(0.9))
                HStack(alignment: .firstTextBaseline) {
                    Text(model.attributes.prayerName).font(.headline).foregroundStyle(.white)
                    Spacer()
                    TimerText(model: model, size: 22)
                }
                Spacer(minLength: 12)
            }.padding(10)
        }
    }
}

/// The expanded island: a mihrab, the countdown, and the skyline filling with light.
struct TimerExpandedView: View {
    let model: TimerModel
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                TimerMihrab(model: model, symbol: 15).frame(width: 38, height: 48)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.label).font(.caption.weight(.semibold)).foregroundStyle(model.accent)
                    Text(model.attributes.prayerName).font(.title2.weight(.heavy)).foregroundStyle(.white)
                }
                Spacer()
                TimerText(model: model, size: 36)
            }
            TimerSkyline(model: model).frame(height: 40)
        }
    }
}
