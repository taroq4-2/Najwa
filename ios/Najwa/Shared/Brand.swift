import SwiftUI
import UIKit
import NajwaCore

// Madar Al-Sakeenah, Najwa's identity on every platform: ink, jade and dawn gold, with quiet orbits behind the next prayer.
// On iOS the same surfaces are Liquid Glass.

/// The identity's page colours, in both appearances.
enum Ui {
    /// `strong` is for whoever asked iPhone for more contrast.
    private static func pair(_ light: UInt32, _ dark: UInt32, strong: (light: UInt32, dark: UInt32)? = nil) -> Color {
        Color(UIColor {
            let night = $0.userInterfaceStyle == .dark
            if let strong, $0.accessibilityContrast == .high { return UIColor(Color(hex: night ? strong.dark : strong.light)) }
            return UIColor(Color(hex: night ? dark : light))
        })
    }
    static let bg = pair(0xF5F3EB, 0x071715)
    static let surface = pair(0xFEFDF7, 0x112521)
    static let text = pair(0x19352E, 0xF6F4EC)
    static let secondary = pair(0x536B60, 0xA9C0B6, strong: (0x19352E, 0xF6F4EC))
    static let border = pair(0xD8E0D4, 0x2D4840, strong: (0x536B60, 0xA9C0B6))
    static var mint: Color { pair(AccentStyle.current.light, AccentStyle.current.dark) }
    static var fill: Color { Color(hex: AccentStyle.current.fill) }
    /// Text, symbols and switches that can be tapped: the deep shade by day, the bright one by night.
    static func action(_ a: Accent) -> Color { pair(a.light, a == .violet ? 0x8E7EE0 : a == .rose ? 0xD26C97 : a.fill) }
    /// The fill under white words, in both appearances.
    static var solid: Color { Color(hex: AccentStyle.current.light) }
    static let amber = pair(0x81551E, 0xF0C787)
    /// Madar's coral as ink: dark enough to read by day.
    static let coral = pair(0xB4471B, 0xFF9E6D)
    /// The chosen row or the box to notice, in the colour chosen.
    static var selected: Color { AccentStyle.current == .jade ? pair(0xE6F1E8, 0x1B3B32) : pair(AccentStyle.current.dayStart, AccentStyle.current.nightStart) }
    static let track = pair(0xDCE7DE, 0x29483D, strong: (0x8FA79B, 0x5F8274))
    static let goldTint = pair(0xFAEEDA, 0x3A2F14)
    static let goldInk = pair(0x854F0B, 0xF0B85A)
}

/// The page behind everything: the identity's paper or ink with a breath of jade.
struct BrandBackground: View {
    /// Given, so the page is drawn again when the colour changes.
    var accent = AccentStyle.current
    var body: some View {
        ZStack {
            Ui.bg
            RadialGradient(colors: [Color(hex: accent.fill).opacity(0.16), .clear], center: .init(x: 0.1, y: -0.05), startRadius: 0, endRadius: 460)
            RadialGradient(colors: [Madar.gold.opacity(0.09), .clear], center: .init(x: 1.05, y: 0.75), startRadius: 0, endRadius: 420)
        }
        .ignoresSafeArea()
    }
}

/// The orbits: wide quiet circles entering from the upper corner.
struct Orbits: View {
    @Environment(\.layoutDirection) private var direction
    let accent: Color
    let fill: Color
    var body: some View {
        Canvas { ctx, s in
            let x = direction == .rightToLeft ? s.width * 0.35 : s.width * 0.65
            let r = max(s.width * 0.65, s.height * 0.72)
            func ring(_ q: CGFloat) -> Path { Path(ellipseIn: CGRect(x: x - q, y: -q, width: q * 2, height: q * 2)) }
            ctx.fill(ring(r + 84), with: .color(accent.opacity(0.035)))
            ctx.fill(ring(r + 42), with: .color(accent.opacity(0.035)))
            ctx.fill(ring(r), with: .color(fill.opacity(0.24)))
            ctx.stroke(ring(r), with: .color(accent.opacity(0.14)), lineWidth: 1)
            let g = CGPoint(x: direction == .rightToLeft ? 24 : s.width - 24, y: 0)
            ctx.fill(Path(ellipseIn: CGRect(x: g.x - 90, y: g.y - 90, width: 180, height: 180)), with: .radialGradient(Gradient(colors: [accent.opacity(0.20), accent.opacity(0)]), center: g, startRadius: 0, endRadius: 90))
        }
        .accessibilityHidden(true)
    }
}

/// The card of the next prayer: deep jade at night, a soft daylight card in light, warm while waiting for iqama.
struct HeroSurface: View {
    let stage: Stage
    let light: Bool
    var accent = AccentStyle.current
    var body: some View {
        let start: UInt32 = switch stage {
        case .adhan: light ? accent.dayStart : accent.nightStart
        case .soon: light ? 0xFBE7DC : 0x43291E
        case .iqama: light ? 0xF8EBD3 : 0x3A2E22
        case .prayer: light ? 0xDDEEF5 : 0x163A48
        }
        LinearGradient(colors: light ? [Color(hex: start), Color(hex: 0xEFF8F3), Color(hex: 0xFBFDFC)] : [Color(hex: start), Color(hex: accent.nightMid), Color(hex: accent.nightEnd)], startPoint: .topLeading, endPoint: .bottomTrailing)
            .overlay { Orbits(accent: WidgetPalette(light: light).accent(stage), fill: Color(hex: start)) }
    }
}

extension View {
    /// A filled glass button whose white words stay readable in every colour of Najwa.
    func prominent(_ color: Color = Ui.solid) -> some View { modifier(Prominent(color: color)) }
}

private struct Prominent: ViewModifier {
    @Environment(\.isEnabled) private var enabled
    let color: Color
    func body(content: Content) -> some View { content.buttonStyle(.glassProminent).tint(color).foregroundStyle(enabled ? Color.white : Ui.secondary) }
}

/// How much of the wait has passed, brightest at its moving end.
struct StageBar: View {
    @Environment(\.layoutDirection) private var direction
    let value: Double
    let color: Color
    var track: Color = .primary.opacity(0.12)
    var height: CGFloat = 4
    var dot = true
    var body: some View {
        GeometryReader { g in
            let w = g.size.width * CGFloat(min(max(value, 0), 1))
            ZStack(alignment: .leading) {
                Capsule().fill(track).frame(height: height)
                Capsule().fill(LinearGradient(colors: [color.opacity(0.55), color], startPoint: .leading, endPoint: .trailing)).frame(width: max(w, height), height: height)
                if dot { Circle().fill(color).frame(width: height * 3, height: height * 3).shadow(color: color.opacity(0.6), radius: 4).offset(x: max(w - height * 1.5, 0)) }
            }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// The same bar where views cannot animate: it fills by itself with the running time.
struct RunningBar: View {
    let range: ClosedRange<Date>
    let color: Color
    var height: CGFloat = 5
    /// Shows what is left instead of what has passed.
    var drains = false
    /// The self-running bar exists only in widgets and activities.
    static var live: Bool { Bundle.main.bundlePath.hasSuffix(".appex") }
    var body: some View {
        if Self.live {
            ProgressView(timerInterval: range, countsDown: drains) { EmptyView() } currentValueLabel: { EmptyView() }
                .progressViewStyle(.linear).tint(color)
        } else {
            let total = range.upperBound.timeIntervalSince(range.lowerBound)
            let passed = total > 0 ? min(max(Date().timeIntervalSince(range.lowerBound) / total, 0), 1) : 0
            StageBar(value: drains ? 1 - passed : passed, color: color, track: .white.opacity(0.16), height: height, dot: false)
        }
    }
}

// MARK: The five prayers

struct PrayerCellModel: Identifiable {
    let prayer: Prayer
    var name: String
    var time: String
    var active: Bool
    var passed: Bool
    var status: PrayerStatus?
    /// Its time has not come, so there is nothing to record yet.
    var future: Bool
    var id: Prayer { prayer }
    /// The time alone, for the narrow places of the Lock Screen: the five stand in the order of the day, so «م» and "PM" add nothing.
    var hour: String {
        guard let a = time.firstIndex(where: \.isNumber), let b = time.lastIndex(where: \.isNumber) else { return time }
        return String(time[a...b])
    }
}

/// The row of prayers for a day; after midnight or after Isha the leading one is the coming Fajr.
func prayerCells(_ prefs: Preferences, log: PrayerLog?, day: PrayerDay, countdown: Countdown?, now: Date) -> [PrayerCellModel] {
    day.prayers.map { e in
        let next = e.prayer == countdown?.prayer && countdown?.phase == .adhan && (countdown?.target ?? e.time) > e.time.addingTimeInterval(60)
        // Where marks are shown the day's own Fajr keeps its place, to be seen and recorded; elsewhere the coming one takes it.
        let coming = next && log == nil, active = e.prayer == countdown?.prayer && !(next && log != nil)
        return PrayerCellModel(prayer: e.prayer, name: prefs.prayerName(e), time: NajwaFormat.time(coming ? countdown?.target ?? e.time : e.time, prefs), active: active,
                               passed: !active && e.time <= now, status: coming ? nil : log?.status(day.date, e.prayer), future: coming || e.time > now)
    }
}

extension Preferences {
    /// Friday's noon prayer is Jumu'ah.
    func prayerName(_ e: PrayerEvent) -> String { isJumuah(e) ? T("prayer_jumuah") : e.prayer.name }
    func prayerName(_ c: Countdown) -> String {
        let at = c.phase == .adhan ? c.target : (c.phase == .iqama ? c.start : nil) ?? c.target
        return prayerName(PrayerEvent(prayer: c.prayer, time: at))
    }
}

/// One prayer in a widget's row: its name, time and mark; the next one framed in the stage's colour.
struct PrayerCell: View {
    @Environment(\.najwaPalette) private var palette
    let cell: PrayerCellModel
    let stage: Stage
    var size: CGFloat = 11
    var marks = false
    var body: some View {
        let accent = palette.accent(stage)
        VStack(spacing: size * 0.28) {
            Text(cell.name).font(.system(size: size * 0.95)).foregroundStyle(cell.active ? accent : palette.secondary).lineLimit(1).minimumScaleFactor(0.6)
            Text(cell.time).font(.system(size: size * 1.05, weight: .semibold).monospacedDigit()).foregroundStyle(cell.active ? accent : cell.passed ? palette.secondary : palette.text).lineLimit(1).minimumScaleFactor(0.5)
            if marks { mark.frame(height: size * 1.1) }
        }
        .padding(.vertical, size * 0.5).padding(.horizontal, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if cell.active {
                RoundedRectangle(cornerRadius: size * 1.1, style: .continuous).fill(LinearGradient(colors: [accent.opacity(0.30), accent.opacity(0.12)], startPoint: .top, endPoint: .bottom))
                    .overlay { RoundedRectangle(cornerRadius: size * 1.1, style: .continuous).strokeBorder(LinearGradient(colors: [accent.opacity(0.85), accent.opacity(0.35)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([cell.name, cell.time, cell.status.map { T("log_status_" + $0.rawValue.lowercased()) }].compactMap { $0 }.joined(separator: " · "))
    }
    @ViewBuilder private var mark: some View {
        switch cell.status {
        case .jamaah: Image(systemName: "person.2.circle.fill").font(.system(size: size)).foregroundStyle(palette.accent(.iqama))
        case .onTime: Image(systemName: "checkmark.circle.fill").font(.system(size: size)).foregroundStyle(palette.accent(.adhan))
        case .late: Image(systemName: "clock.badge.checkmark.fill").font(.system(size: size)).foregroundStyle(palette.accent(.prayer))
        case .missed: Image(systemName: "minus.circle").font(.system(size: size)).foregroundStyle(palette.accent(.soon))
        case nil: Image(systemName: "circle").font(.system(size: size)).foregroundStyle(palette.secondary.opacity(cell.future ? 0 : 0.8))
        }
    }
}
