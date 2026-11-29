import CoreMotion
import SwiftUI
import UIKit
import NajwaCore

/// The way the phone is held, for the depth of the scene. Device motion needs no permission and nothing is kept.
@MainActor
final class Tilt: ObservableObject {
    @Published var value: CGSize = .zero
    private let manager = CMMotionManager()
    private var rest: (Double, Double)?
    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive, !UIAccessibility.isReduceMotionEnabled else { return }
        manager.deviceMotionUpdateInterval = 1 / 20
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let g = motion?.gravity else { return }
            MainActor.assumeIsolated {
                guard let self else { return }
                let base = self.rest ?? (g.x, g.y)
                // The resting hold follows the hand slowly, so the scene always settles.
                self.rest = (base.0 + (g.x - base.0) * 0.02, base.1 + (g.y - base.1) * 0.02)
                let x = min(max((g.x - base.0) * 2.2, -1), 1), y = min(max((base.1 - g.y) * 2.2, -1), 1)
                if abs(x - Double(self.value.width)) > 0.01 || abs(y - Double(self.value.height)) > 0.01 { self.value = CGSize(width: x, height: y) }
            }
        }
    }
    func stop() { manager.stopDeviceMotionUpdates(); rest = nil; value = .zero }
}

/// A drag that only begins sideways, so the page still scrolls.
struct SidewaysPan: UIGestureRecognizerRepresentable {
    var changed: (CGFloat) -> Void
    var ended: () -> Void
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard let pan = g as? UIPanGestureRecognizer else { return true }
            let v = pan.velocity(in: pan.view)
            return abs(v.x) > abs(v.y) * 1.3
        }
    }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let g = UIPanGestureRecognizer()
        g.delegate = context.coordinator
        return g
    }
    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) {
        switch g.state {
        case .began, .changed: changed(g.translation(in: g.view).x)
        case .ended, .cancelled, .failed: ended()
        default: break
        }
    }
}

/// The top of home: the chosen face, the countdown, and the day under your finger. Drag to travel through the day;
/// tap a prayer to go to its hour.
struct HomeHero: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.horizontalSizeClass) private var width
    @Environment(\.layoutDirection) private var direction
    @Environment(\.accessibilityReduceMotion) private var still
    @ObservedObject var tilt: Tilt
    let countdown: Countdown
    let days: [PrayerDay]
    /// The moment shown while travelling, or nil for now.
    @Binding var travel: Date?
    @State private var selected: Prayer?
    @State private var start: Date?
    @State private var size: CGSize = CGSize(width: 400, height: 700)

    private var zone: TimeZone { model.prefs.city.timeZone }
    private var shown: Date { travel ?? model.now }
    private var phase: Double { DayLight.phase(shown, days) }
    private var height: CGFloat { 700 + (width == .regular ? 46 : 0) + (Locale.current.language.languageCode?.identifier == "ur" ? 28 : 0) }

    var body: some View {
        ZStack(alignment: .bottom) {
            face
            VStack(spacing: 0) {
                texts
                Spacer(minLength: 0)
                PrayerRow(countdown: countdown, selected: $selected) { pick($0) }
                    .padding(.horizontal, 14).frame(maxWidth: 760)
            }
            .padding(.top, top).padding(.bottom, 14)
        }
        .frame(height: height)
        .contentShape(Rectangle())
        .gesture(SidewaysPan(changed: drag, ended: release))
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .onChange(of: travelPrayer) { _, _ in if start != nil { Haptic.tap(model.prefs.haptics) } }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let p = selected, let e = event(p) {
                PrayerDetail(event: e, countdown: countdown) { pick(p) }
                    .padding(.horizontal, 14).padding(.bottom, 4).frame(maxWidth: 760)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private var top: CGFloat { (width == .regular ? 150 : 118) + (model.prefs.face == .astrolabe ? 6 : 14) + (Locale.current.language.languageCode?.identifier == "ur" ? 14 : 0) }

    // MARK: Faces

    @ViewBuilder private var face: some View {
        let rtl = direction == .rightToLeft
        if model.prefs.face == .astrolabe {
            AstrolabeSky(phase: phase)
        } else {
            DuneScene(phase: phase, moonDay: moonDay, horizon: 0.625, amp: 0.044, stretch: size.width > 700 ? 1.9 : 1, orb: 34, lift: 0.13, tilt: tilt.value, alive: !still, mirrored: rtl)
                .overlay(alignment: .top) { LinearGradient(colors: [.black.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom).frame(height: 330) }
                .overlay(alignment: .bottom) { LinearGradient(colors: [.clear, DayLight.at(phase).near[1].color()], startPoint: .top, endPoint: .bottom).frame(height: 150) }
        }
    }
    private var moonDay: Int { Hijri.day(CivilDate(shown, in: zone), offset: model.prefs.hijriOffset) ?? 10 }

    // MARK: Texts

    @ViewBuilder private var texts: some View {
        if model.prefs.face == .astrolabe { dial } else {
            VStack(spacing: 2) {
                heading(34)
                clock(96).padding(.top, -4)
                details.padding(.top, 4)
            }
        }
    }
    private var dial: some View {
        let side = min(size.width - 34, width == .regular ? 440 : 372)
        let d = AstrolabeDay.make(shown, days, zone)
        let target = travel == nil ? AstrolabeDay.hour(countdown.target, zone) : AstrolabeDay.hour(travelCountdown?.target ?? shown, zone)
        return ZStack {
            Astrolabe(hour: AstrolabeDay.hour(shown, zone), target: target, day: d, names: Prayer.daily.map(\.name), accent: Madar.accent(countdown.stage(at: model.now)) == Madar.mint ? Color(hex: 0xFFC46E) : Madar.accent(countdown.stage(at: model.now)),
                      turn: still ? 0 : (model.now.timeIntervalSinceReferenceDate / 60).truncatingRemainder(dividingBy: 2 * .pi))
                .animation(.linear(duration: 1), value: model.now)
            VStack(spacing: 0) {
                heading(21)
                clock(58)
                details.scaleEffect(0.86).padding(.top, 2)
            }
            .frame(width: side * 0.62)
        }
        .frame(width: side, height: side)
    }

    private func heading(_ size: CGFloat) -> some View {
        let c = travel == nil ? countdown : travelCountdown ?? countdown
        let stage = c.stage(at: shown)
        return VStack(spacing: 0) {
            Text(travel == nil ? stageText(stage) : T("travel_next")).font(.system(size: max(size * 0.42, 13), weight: .medium)).foregroundStyle(.white.opacity(0.88))
            Text(name(c)).font(.system(size: size, weight: .bold)).foregroundStyle(.white).contentTransition(.opacity)
        }
        .shadow(color: .black.opacity(0.30), radius: 8, y: 1)
    }
    private func stageText(_ s: Stage) -> String { switch s { case .adhan, .soon: NSLocalizedString("stage.next", comment: ""); case .iqama: NSLocalizedString("stage.iqama", comment: ""); case .prayer: NSLocalizedString("stage.prayer", comment: "") } }
    private func name(_ c: Countdown) -> String {
        c.prayer == .dhuhr && model.prefs.isJumuah(PrayerEvent(prayer: .dhuhr, time: c.phase == .adhan ? c.target : model.now)) ? T("prayer_jumuah") : c.prayer.name
    }

    @ViewBuilder private func clock(_ size: CGFloat) -> some View {
        let s = max(Int(countdown.target.timeIntervalSince(model.now).rounded(.up)), 0)
        let soon = travel == nil && countdown.stage(at: model.now) == .soon
        let text = travel.map { model.time($0) } ?? NajwaFormat.render(s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, s / 60 % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60), model.prefs.digits)
        Text(text)
            .font(.system(size: travel != nil ? size * 0.72 : s >= 3600 ? size * 0.82 : size, weight: .thin).monospacedDigit())
            .foregroundStyle(.white)
            .lineLimit(1).minimumScaleFactor(0.5)
            .contentTransition(.numericText(countsDown: true))
            .shadow(color: soon ? Madar.coral.opacity(s % 2 == 0 ? 0.9 : 0.35) : .black.opacity(0.28), radius: soon ? 22 : 14)
            .environment(\.layoutDirection, travel == nil ? .leftToRight : direction)
            .animation(.smooth(duration: 0.4), value: s)
            .frame(height: size * 1.16)
            .padding(.horizontal, 10)
            .accessibilityLabel(Text(timerInterval: model.now...max(countdown.target, model.now), countsDown: true))
    }
    @ViewBuilder private var details: some View {
        if travel != nil {
            pill("arrow.left.and.right", T("travel_hint"), "")
        } else {
            HStack(spacing: 8) {
                if countdown.phase == .adhan {
                    pill("bell.fill", T("label_adhan_ios"), model.time(countdown.target))
                    if let i = countdown.upcomingIqama { pill("person.3.fill", T("label.iqama"), model.time(i)) }
                } else { pill(countdown.phase == .iqama ? "person.3.fill" : "moon.stars.fill", "", countdown.detail(model.prefs)) }
            }
        }
    }
    private func pill(_ symbol: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.caption2)
            if !label.isEmpty { Text(label).font(.footnote) }
            if !value.isEmpty { Text(value).font(.footnote.weight(.semibold)) }
        }
        .foregroundStyle(.white).lineLimit(1).fixedSize()
        .padding(.horizontal, 12).padding(.vertical, 7)
        .background(.black.opacity(0.16), in: Capsule())
        .glassEffect(.clear, in: .capsule)
    }

    // MARK: Travelling

    private var travelCountdown: Countdown? { travel.flatMap { prayerCountdown(days.flatMap(\.events), now: $0, prefs: model.prefs) } }
    private var travelPrayer: Prayer? { travelCountdown?.prayer }
    private func event(_ p: Prayer) -> PrayerEvent? {
        if countdown.prayer == p, countdown.phase == .adhan { return PrayerEvent(prayer: p, time: countdown.target) }
        return days.first { $0.date == model.day }?.prayers.first { $0.prayer == p }
    }
    private func drag(_ x: CGFloat) {
        if start == nil { start = shown; selected = nil }
        let hours = Double(x / max(size.width, 1)) * 14 * (direction == .rightToLeft ? -1 : 1)
        let day = model.now
        travel = min(max((start ?? day).addingTimeInterval(hours * 3600), day.addingTimeInterval(-18 * 3600)), day.addingTimeInterval(18 * 3600))
    }
    private func release() {
        start = nil
        withAnimation(still ? nil : .smooth(duration: 1.4)) { travel = nil }
    }
    private func pick(_ p: Prayer) {
        Haptic.tap(model.prefs.haptics)
        withAnimation(still ? nil : .smooth(duration: 1.2)) {
            if selected == p { selected = nil; travel = nil } else { selected = p; travel = p == countdown.prayer ? nil : event(p)?.time }
        }
    }
}

/// The five prayers: the next one in warm light, the marks of what was prayed, each opening its own card.
struct PrayerRow: View {
    @EnvironmentObject private var model: AppModel
    let countdown: Countdown
    @Binding var selected: Prayer?
    let pick: (Prayer) -> Void
    var body: some View {
        let cells = prayerCells(model.prefs, log: model.worship.log, day: model.calculator.calculate(model.day, model.prefs), countdown: countdown, now: model.now)
        HStack(spacing: 4) {
            ForEach(cells) { cell in
                Button { pick(cell.prayer) } label: { PrayerCell(cell: cell, size: 14, marks: model.prefs.prayerLog, selected: selected == cell.prayer) }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(cell.active ? .isSelected : [])
                    .accessibilityValue(cell.status.map { T("log_status_" + $0.rawValue.lowercased()) } ?? "")
            }
        }
        .padding(6)
        .frame(height: 100)
        .background(.black.opacity(0.20), in: RoundedRectangle(cornerRadius: 32, style: .continuous))
        .glassEffect(.clear, in: .rect(cornerRadius: 32, style: .continuous))
        .animation(.snappy, value: countdown.prayer)
    }
}

/// The card of one prayer: its adhan, iqama and end, and its record.
struct PrayerDetail: View {
    @EnvironmentObject private var model: AppModel
    let event: PrayerEvent
    let countdown: Countdown
    let close: () -> Void
    var body: some View {
        let p = event.prayer
        let iqama = event.time.addingTimeInterval(Double(model.prefs.iqama(p)) * 60)
        let recordDay = model.day
        let own = model.calculator.calculate(recordDay, model.prefs).time(p) == event.time
        let status = own ? model.worship.log.status(recordDay, p) : nil
        VStack(spacing: 14) {
            HStack {
                Text(model.prefs.isJumuah(event) ? T("prayer_jumuah") : p.name).font(.title3.weight(.bold))
                Spacer()
                Button(action: close) { Image(systemName: "xmark").font(.footnote.weight(.bold)).padding(8) }.buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).accessibilityLabel(T("common_close"))
            }
            HStack {
                fact("bell.fill", T("label_adhan_ios"), model.time(event.time))
                fact("person.3.fill", T("label.iqama"), model.time(iqama))
                fact("clock", T("detail_window"), model.time(event.time.addingTimeInterval(Double(model.prefs.window(event)) * 60)))
            }
            if model.prefs.prayerLog, own, event.time <= model.now {
                HStack(spacing: 8) {
                    ForEach(PrayerStatus.allCases, id: \.self) { s in
                        let on = status == s
                        Button { model.setPrayer(p, on ? nil : s); Haptic.done(model.prefs.haptics && !on && s.prayed) } label: {
                            VStack(spacing: 4) {
                                Image(systemName: s.symbol).font(.body.weight(.semibold))
                                Text(T("log_status_" + s.rawValue.lowercased())).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 9)
                            .foregroundStyle(on ? Color(hex: 0x33200F) : .white)
                            .background(on ? AnyShapeStyle(s.tone) : AnyShapeStyle(.white.opacity(0.10)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous))
        .sensoryFeedback(.selection, trigger: status)
    }
    private func fact(_ symbol: String, _ label: String, _ value: String) -> some View {
        VStack(spacing: 3) {
            Image(systemName: symbol).font(.footnote).foregroundStyle(Madar.gold)
            Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            Text(value).font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}
