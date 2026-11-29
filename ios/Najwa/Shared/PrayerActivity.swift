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

struct TimerText: View {
    let model: TimerModel
    var size: CGFloat
    var body: some View {
        Text(timerInterval: model.range, countsDown: true)
            .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
            .foregroundStyle(model.accent)
            .multilineTextAlignment(.trailing)
            .contentTransition(.numericText(countsDown: true))
            .environment(\.layoutDirection, .leftToRight)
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

/// Lock screen, banner and StandBy.
struct TimerLockScreenView: View {
    let model: TimerModel
    var body: some View {
        HStack(spacing: 16) {
            if model.attributes.look == .ring { TimerRing(model: model, symbolSize: 18).frame(width: 58, height: 58) }
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    NajwaMark().fill(Madar.mint).frame(width: 12, height: 14)
                    Text(model.label).font(.caption.weight(.semibold)).foregroundStyle(model.accent)
                    Spacer(minLength: 0)
                    Text(model.attributes.city).font(.caption2).foregroundStyle(Madar.sage).lineLimit(1)
                }
                HStack(alignment: .firstTextBaseline) {
                    Text(model.attributes.prayerName).font(.title2.weight(.bold)).foregroundStyle(Madar.ivory)
                    Spacer()
                    TimerText(model: model, size: 34)
                }
                if model.attributes.look != .minimal { TimerBar(model: model) }
            }
        }
        .padding(16)
    }
}

/// The small Smart Stack card on Apple Watch and CarPlay.
struct TimerSmallView: View {
    let model: TimerModel
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(model.label).font(.caption2).foregroundStyle(model.accent)
            Text(model.attributes.prayerName).font(.headline).foregroundStyle(Madar.ivory)
            TimerText(model: model, size: 24)
            TimerBar(model: model)
        }
        .padding(10)
    }
}

struct TimerExpandedView: View {
    let model: TimerModel
    var body: some View {
        HStack(spacing: 14) {
            TimerRing(model: model, symbolSize: 15).frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 1) {
                Text(model.label).font(.caption.weight(.semibold)).foregroundStyle(model.accent)
                Text(model.attributes.prayerName).font(.title3.weight(.bold)).foregroundStyle(.white)
            }
            Spacer()
            TimerText(model: model, size: 32)
        }
    }
}
