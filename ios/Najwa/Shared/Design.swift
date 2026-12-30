import SwiftUI
import UIKit
import NajwaCore

/// Madar identity, shared by the app and the widget.
enum Madar {
    static let ink = Color(hex: 0x193C30)
    static let paper = Color(hex: 0xF7F6EF)
    static let deep = Color(hex: 0x0F2E24)
    static let night = Color(hex: 0x081C19)
    static let emerald = Color(hex: 0x184B3C)
    static let mint = Color(hex: 0xA5E8C4)
    static var green: Color { Color(hex: AccentStyle.current.fill) }
    static let ivory = Color(hex: 0xF6F4EC)
    static let sage = Color(hex: 0xB8CBC0)
    static let gold = Color(hex: 0xF0C787)
    static let coral = Color(hex: 0xFF9E6D)
    static let sky = Color(hex: 0x8FD0E6)

    static var heroGradient: LinearGradient {
        LinearGradient(colors: [emerald, deep, night], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// The stage colour on the app's own light or dark pages.
    static func deepAccent(_ stage: Stage) -> Color {
        let (light, dark): (UInt32, UInt32) = switch stage {
        case .adhan: (AccentStyle.current.light, AccentStyle.current.dark)
        case .soon: (0xB4471B, 0xFF9E6D)
        case .iqama: (0x81551E, 0xF0C787)
        case .prayer: (0x1F6E8C, 0x8FD0E6)
        }
        return Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(Color(hex: dark)) : UIColor(Color(hex: light)) })
    }

    static func accent(_ stage: Stage) -> Color {
        switch stage { case .adhan: Color(hex: AccentStyle.current.dark); case .soon: coral; case .iqama: gold; case .prayer: sky }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

extension LocalizedStringKey {
    /// A key computed at runtime, looked up verbatim.
    static func key(_ value: String) -> LocalizedStringKey { LocalizedStringKey(stringLiteral: value) }
}

extension Prayer {
    /// Built keys must not go through interpolation (that would look up "prayer.%@").
    var title: LocalizedStringKey { .key("prayer." + rawValue) }
    var name: String { NSLocalizedString("prayer." + rawValue, comment: "") }
}

extension Stage {
    var heading: LocalizedStringKey {
        switch self { case .adhan, .soon: "stage.next"; case .iqama: "stage.iqama"; case .prayer: "stage.prayer" }
    }
    var countdownLabel: LocalizedStringKey {
        switch self { case .adhan, .soon: "stage.to_adhan"; case .iqama: "stage.to_iqama"; case .prayer: "stage.ends_in" }
    }
}

extension Countdown {
    /// What is said while the prayer lasts. On Friday the adhan opens the khutbah: the iqama has not been called.
    func nowKey(_ prefs: Preferences) -> String { start.map { prefs.isJumuah(PrayerEvent(prayer: prayer, time: $0)) } == true ? "stage.jumuah" : "widget_prayer_now" }
    /// Time shown next to the prayer name for this stage.
    func detail(_ prefs: Preferences) -> String {
        // Each time keeps its own direction, whatever the language around it.
        func own(_ d: Date) -> String { "\u{2068}" + NajwaFormat.time(d, prefs) + "\u{2069}" }
        switch phase {
        case .iqama: return T("label.iqama") + " " + own(target)
        case .prayer: return T("label.until %@", own(target))
        case .adhan:
            if let iqama = upcomingIqama { return own(target) + " · " + T("label.iqama") + " " + own(iqama) }
            return own(target)
        }
    }
}

/// Widget colours for the chosen widget theme (auto follows the phone's light/dark mode).
struct WidgetPalette {
    let light: Bool
    var text: Color { light ? Madar.ink : Madar.ivory }
    var secondary: Color { light ? Color(hex: 0x536B60) : Madar.sage }
    var mark: Color { Color(hex: light ? AccentStyle.current.light : AccentStyle.current.dark) }
    var chip: Color { light ? Madar.ink.opacity(0.06) : Color.white.opacity(0.08) }
    func accent(_ stage: Stage) -> Color {
        guard light else { return Madar.accent(stage) }
        switch stage {
        case .adhan: return Color(hex: AccentStyle.current.light)
        case .soon: return Color(hex: 0xB4471B)
        case .iqama: return Color(hex: 0x81551E)
        case .prayer: return Color(hex: 0x1F6E8C)
        }
    }
    var background: LinearGradient {
        light ? LinearGradient(colors: [Color(hex: 0xFBFAF4), Color(hex: 0xE5ECDF)], startPoint: .topLeading, endPoint: .bottomTrailing)
              : LinearGradient(colors: [AccentStyle.current.nightStart, AccentStyle.current.nightMid, AccentStyle.current.nightEnd].map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
    }
    static func resolve(_ theme: WidgetTheme, _ scheme: ColorScheme) -> WidgetPalette {
        switch theme {
        case .light: return WidgetPalette(light: true)
        case .dark: return WidgetPalette(light: false)
        case .auto: return WidgetPalette(light: scheme == .light)
        }
    }
}

private struct WidgetPaletteKey: EnvironmentKey { static let defaultValue = WidgetPalette(light: false) }
extension EnvironmentValues {
    var najwaPalette: WidgetPalette {
        get { self[WidgetPaletteKey.self] }
        set { self[WidgetPaletteKey.self] = newValue }
    }
}
