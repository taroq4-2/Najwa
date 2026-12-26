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
    /// The clock and the language its alert was written in (none in timers of older versions).
    var hour24: Bool?
    var language: String?
    /// An excuse is open: the timer does not ask whether it was prayed.
    var excused: Bool?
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
            // After the iqama the adhan is past, whether or not the prayer itself is shown.
            return .praying
        }
        return stale || state.iqama <= now ? .praying : .toIqama
    }
    var accent: Color {
        switch phase { case .toAdhan: waitColour; case .adhan: Madar.coral; case .toIqama: Madar.gold; case .praying: Madar.sky }
    }
    private var ramadanLabel: String? {
        let p = SettingsStore.load()
        guard p.ramadanMode, Hijri.isRamadan(CivilDate(state.adhan, in: p.city.timeZone), p) else { return nil }
        let at = NajwaFormat.time(state.adhan, p)
        return attributes.prayer == "MAGHRIB" ? T("ramadan_iftar", at) : attributes.prayer == "FAJR" ? T("ramadan_suhoor", at) : nil
    }
    /// When nothing is left to count: an adhan alone a minute after it, otherwise the end of the prayer.
    var finish: Date { attributes.kind == .adhan && !attributes.continuous ? state.adhan.addingTimeInterval(60) : max(state.end, state.iqama) }
    /// The wait for the adhan: the chosen accent, unless it is the very colour of a later stage.
    var waitColour: Color { [.gold, .sky].contains(attributes.accent) ? Madar.mint : attributes.accent.bright }
    var label: String {
        if state.prayed { return T("timer_prayed") }
        // In Ramadan the wait for Maghrib is the wait for iftar, and for Fajr the end of suhoor.
        if phase == .toAdhan, !attributes.hidden, let r = ramadanLabel { return r }
        return switch phase {
        case .toAdhan: T("timer_to_adhan")
        case .adhan: T("timer_adhan_now")
        case .toIqama: T("timer_to_iqama")
        // Friday's adhan opens the khutbah; and with the prayer itself left out, only the iqama is said.
        case .praying: attributes.jumuah && !attributes.hidden ? T("stage.jumuah") : state.end <= state.iqama ? T("system_iqama") : T("timer_praying")
        }
    }
    var symbol: String {
        switch phase { case .toAdhan: "bell.fill"; case .adhan: "bell.and.waves.left.and.right.fill"; case .toIqama: "person.3.fill"; case .praying: "moon.stars.fill" }
    }
    var range: ClosedRange<Date> {
        switch phase {
        case .toAdhan: min(state.from, state.adhan)...state.adhan
        case .adhan: state.adhan...max(finish, state.adhan)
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
        // Past its end the counter says so, rather than zeros that read as dots in Arabic digits.
        if Date() >= model.finish {
            Text(t: "timer_done_ios").font(.system(size: size * 0.7, weight: .bold, design: .rounded)).foregroundStyle(model.accent).lineLimit(1).minimumScaleFactor(0.6)
        } else {
        Text(timerInterval: model.range, countsDown: true)
            .font(.system(size: size, weight: size > 20 ? .bold : .semibold, design: .rounded).monospacedDigit())
            // A gradient stops the countdown inside an activity: there it is one colour. On the scene's sky it is ivory.
            .foregroundStyle(model.living ? Madar.ivory : model.accent)
            .multilineTextAlignment(direction == .rightToLeft ? .leading : .trailing)
            .contentTransition(.numericText(countsDown: true))
            .timerDigits(model.attributes)
        }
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
                Text(t: n.key).fixedSize()
                Text(timerInterval: n.range, countsDown: true)
                    .monospacedDigit()
                    .multilineTextAlignment(direction == .rightToLeft ? .leading : .trailing)
                    .timerDigits(model.attributes)
                    .frame(width: n.range.upperBound.timeIntervalSince(n.range.lowerBound) >= 3600 ? 50 : 38, alignment: .trailing)
            }
            .font(.caption2.weight(.semibold)).foregroundStyle(n.color).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 1.5)
            .background(model.living ? Color.black.opacity(0.36) : n.color.opacity(0.16), in: Capsule())
        }
    }
}

/// The compact island's leading side: Najwa's seal, and the prayer's name when the person wants it.
struct TimerCompact: View {
    let model: TimerModel
    var body: some View {
        HStack(spacing: 5) {
            Seal(accent: model.attributes.accent, size: 25, color: model.accent, range: model.range)
            if model.attributes.look == .bar { Text(model.attributes.name(model.state)).font(.system(size: 13, weight: .bold)).foregroundStyle(Madar.ivory).lineLimit(1).minimumScaleFactor(0.7) }
        }
    }
}

/// Who is called for, beside the seal.
struct TimerTitle: View {
    let model: TimerModel
    var seal: CGFloat = 40
    var name: CGFloat = 24
    /// In the Dynamic Island the name comes first: long titles then sit below the camera.
    var nameFirst = false
    private var title: some View { Text(model.label).font(.system(size: 12, weight: .semibold)).foregroundStyle(model.accent).lineLimit(1).minimumScaleFactor(0.7) }
    var body: some View {
        HStack(spacing: 9) {
            Seal(accent: model.attributes.accent, size: seal, color: model.accent, range: model.range)
            VStack(alignment: .leading, spacing: 0) {
                if !nameFirst { title }
                Text(model.attributes.name(model.state)).font(.system(size: name, weight: .bold)).foregroundStyle(Madar.ivory).lineLimit(1).minimumScaleFactor(0.6)
                if nameFirst { title }
            }
        }
    }
}

/// The counter, and what follows it.
struct TimerCounter: View {
    let model: TimerModel
    var size: CGFloat = 36
    var body: some View {
        VStack(alignment: .trailing, spacing: 1) {
            if model.state.prayed {
                // Recorded: nothing left to count down.
                Image(systemName: "checkmark.circle.fill").font(.system(size: size * 0.85, weight: .semibold)).foregroundStyle(model.attributes.accent.bright)
            } else {
                if RunningBar.live { TimerText(model: model, size: size).lineLimit(1) } else { TimerText(model: model, size: size).lineLimit(1).minimumScaleFactor(0.6) }
                TimerNext(model: model)
            }
        }
    }
}

/// The card inside the opened island: the prayer's track, the place and date, and what can be done.
struct TimerPanel: View {
    let model: TimerModel
    var body: some View {
        VStack(spacing: 4) {
            PrayerBar(steps: model.steps, current: model.step, color: model.accent, labels: !model.attributes.hidden, size: 11.5, ahead: RunningBar.live)
            TimerFooter(model: model)
        }
        .padding(.horizontal, 5)
    }
}

extension TimerModel {
    /// Counted from the timer's start, so it is right before, at and after the turn.
    var next: (key: String, range: ClosedRange<Date>, color: Color)? {
        switch phase {
        case .toAdhan:
            guard attributes.continuous else { return nil }
            if state.iqama > state.adhan { return ("timer_to_iqama", min(state.from, state.adhan)...state.iqama, Madar.gold) }
            return state.end > state.adhan ? ("widget_prayer_ends", min(state.from, state.adhan)...state.end, Madar.sky) : nil
        case .toIqama: return state.end > state.iqama ? ("widget_prayer_ends", min(state.from, state.iqama)...state.end, Madar.sky) : nil
        default: return nil
        }
    }
    var share: Double {
        let total = range.upperBound.timeIntervalSince(range.lowerBound)
        return total > 0 ? min(max(Date().timeIntervalSince(range.lowerBound) / total, 0), 1) : 0
    }
    var step: Int { switch phase { case .toAdhan: 0; case .adhan, .toIqama: 1; case .praying: 2 } }
    var steps: [TrackStep] {
        let p = SettingsStore.load(), t = { NajwaFormat.time($0, p) }, a = attributes.accent
        var s: [TrackStep] = []
        if attributes.kind == .adhan {
            s.append(TrackStep(id: 0, label: T("system_adhan"), time: t(state.adhan), range: min(state.from, state.adhan)...state.adhan, color: a.bright))
            if state.iqama > state.adhan { s.append(TrackStep(id: 1, label: T("system_iqama"), time: t(state.iqama), range: state.adhan...state.iqama, color: Madar.gold)) }
        } else {
            s.append(TrackStep(id: 1, label: T("system_iqama"), time: t(state.iqama), range: min(state.from, state.iqama)...state.iqama, color: Madar.gold))
        }
        if state.end > state.iqama { s.append(TrackStep(id: 2, label: T("timer_end_ios"), time: t(state.end), range: state.iqama...state.end, color: Madar.sky)) }
        return s
    }
    /// Where, and the Hijri date.
    var place: String {
        let p = SettingsStore.load()
        // The chosen mosque, when the iqama times are its own.
        return (p.mosque.map { T("home_mosque", $0.name) } ?? attributes.city) + " · " + NajwaFormat.hijri(state.adhan, zone: p.city.timeZone, offset: p.hijriOffset, digits: p.digits)
    }
}

/// Where and when, and what can be done from here.
struct TimerFooter: View {
    let model: TimerModel
    var large = false
    var body: some View {
        HStack(spacing: 8) {
            Text(model.attributes.hidden ? T("system_private_alert") : model.place).font(.caption2).foregroundStyle(.white.opacity(0.75)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if !model.attributes.isDemo {
                if model.attributes.silence, !model.state.prayed, model.phase != .toAdhan, let url = URL(string: "najwa://silence/" + model.attributes.prayer) {
                    Link(destination: url) { Label { Text(t: "timer_silence") } icon: { Image(systemName: "moon.fill") } }.font(.caption2.weight(.semibold)).foregroundStyle(model.attributes.accent.bright)
                }
                if model.state.prayed {
                    Label { Text(t: "timer_prayed") } icon: { Image(systemName: "checkmark.circle.fill") }.font(.caption2.weight(.semibold)).foregroundStyle(model.attributes.accent.bright)
                    if let url = URL(string: "najwa://adhkar/after") {
                        Link(destination: url) { Label { Text(t: "action_after_adhkar") } icon: { Image(systemName: "circle.dotted.circle") } }.font(.caption2.weight(.semibold)).foregroundStyle(model.attributes.accent.bright)
                    }
                }
                // With details hidden, nobody holding the locked phone can write to the log.
                else if model.phase != .toAdhan, !model.attributes.hidden, model.attributes.excused != true, let p = Prayer(rawValue: model.attributes.prayer) {
                    if large {
                        Button(intent: PrayedFromTimerIntent(p, at: model.state.adhan, jamaah: true)) { Image(systemName: "person.2.fill") }
                            .font(.footnote.weight(.semibold)).tint(model.accent).buttonStyle(.bordered).controlSize(.small).accessibilityLabel(T("intent_jamaah"))
                    }
                    Button(intent: PrayedFromTimerIntent(p, at: model.state.adhan)) { Label { Text(t: "timer_prayed") } icon: { Image(systemName: "checkmark") } }
                        .font((large ? Font.footnote : .caption2).weight(.semibold)).tint(model.accent).buttonStyle(.bordered).controlSize(large ? .small : .mini)
                }
            }
        }
    }
}

/// Lock screen, banner and StandBy: the identity's card.
struct TimerLockScreenView: View {
    let model: TimerModel
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                TimerTitle(model: model, seal: 44, name: 24)
                Spacer(minLength: 8)
                TimerCounter(model: model, size: 40).frame(maxWidth: 170, alignment: .trailing)
            }
            PrayerBar(steps: model.steps, current: model.step, color: model.accent, labels: !model.attributes.hidden, size: 11.5, ahead: RunningBar.live)
            TimerFooter(model: model, large: true)
        }
        .padding(.horizontal, 17).padding(.vertical, 11)
        .background { if model.attributes.look == .minimal { Color(hex: model.attributes.accent.nightEnd) } else { StageScene(model: model, base: model.sceneBase - 2) } }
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
            RunningBar(range: model.range, color: model.accent, drains: model.phase == .toAdhan)
        }
        .padding(10)
    }
}

/// The expanded island, for the previews inside the app.
struct TimerExpandedView: View {
    let model: TimerModel
    var body: some View {
        VStack(spacing: 9) {
            // As in the island itself (see `IslandStage`): what follows the counter may be long, and must not leave the name without room.
            HStack(spacing: 0) {
                TimerTitle(model: model, seal: 36, name: 21, nameFirst: true)
                Spacer(minLength: 6)
                TimerCounter(model: model, size: 32).lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: 136, alignment: .trailing)
            }
            .frame(height: 70, alignment: .center)
            TimerPanel(model: model)
        }
        .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 16)
        .background { if model.living { StageScene(model: model, base: model.sceneBase + 1) } else { Color.black } }
        .overlay(alignment: .top) { Capsule().fill(.black).frame(width: 122, height: 36).padding(.top, 11) }
    }
}
