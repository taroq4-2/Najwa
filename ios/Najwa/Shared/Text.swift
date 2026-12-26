import SwiftUI
import NajwaCore

/// A localized string by key, with printf arguments (`%1$@`, `%1$ld`). Keys shared with Android keep its names.
func T(_ key: String, _ args: CVarArg...) -> String {
    let format = NSLocalizedString(key, comment: "")
    if args.isEmpty { return rightToLeftStart(NajwaFormat.render(format, DigitStyle.current)) }
    return rightToLeftStart(NajwaFormat.render(NajwaFormat.agree(String(format: format, locale: nil, arguments: args)), DigitStyle.current))
}

/// The app's language is written from right to left (Arabic, Urdu).
private let appIsRightToLeft: Bool = {
    let code = Bundle.main.preferredLocalizations.first ?? "ar"
    return Locale.Language(identifier: code).characterDirection == .rightToLeft
}()

/// An Arabic or Urdu sentence that opens with a Latin word ("iPhone لا يسمح…") would otherwise be laid out
/// from left to right, its words out of order and its lines hugging the left edge. A right-to-left mark keeps it in order.
func rightToLeftStart(_ s: String) -> String {
    guard appIsRightToLeft, let first = s.unicodeScalars.first(where: { $0.properties.isAlphabetic }),
          first.value < 0x0590 || (0x1E00...0x2FFF).contains(first.value) else { return s }
    // Only a sentence that also holds right-to-left letters: a name like "Siri" alone stays as it is.
    guard s.unicodeScalars.contains(where: { (0x0590...0x08FF).contains($0.value) || (0xFB1D...0xFEFF).contains($0.value) }) else { return s }
    return "\u{200F}" + s
}

/// The chosen digits, kept at hand for every text (the app refreshes it when the setting changes).
enum DigitStyle {
    nonisolated(unsafe) static var current: Digits = SettingsStore.load().digits
    static func refresh(_ p: Preferences) { current = p.digits; AccentStyle.current = p.accent }
    static var locale: Locale { NajwaFormat.digitLocale(current) }
}

extension View {
    /// Running timers in the chosen digits, always written from left to right.
    func timerDigits() -> some View { environment(\.locale, DigitStyle.locale).environment(\.layoutDirection, .leftToRight) }
}

extension Text {
    /// A text by key.
    init(t key: String) { self.init(verbatim: T(key)) }
}

/// Najwa's mark: the leaf-drop of the logo.
struct NajwaMark: Shape {
    /// The logo is never mirrored in right-to-left languages.
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func path(in r: CGRect) -> Path {
        // The 48×48 logo path: M32 4c8 0 13 7 11 15C39 34 28 43 13 46c-1 0-1-1 0-2 6-10 9-20 7-26C18 10 24 4 32 4Z
        let s = min(r.width, r.height) / 48
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.midX + (x - 28) * s, y: r.midY + (y - 25) * s) }
        var path = Path()
        path.move(to: p(32, 4))
        path.addCurve(to: p(43, 19), control1: p(40, 4), control2: p(45, 11))
        path.addCurve(to: p(13, 46), control1: p(39, 34), control2: p(28, 43))
        path.addCurve(to: p(13, 44), control1: p(12, 46), control2: p(12, 45))
        path.addCurve(to: p(20, 18), control1: p(19, 34), control2: p(22, 24))
        path.addCurve(to: p(32, 4), control1: p(18, 10), control2: p(24, 4))
        path.closeSubpath()
        return path
    }
}

/// A ring that fills from the top.
struct Ring: View {
    let value: Double
    var color: Color = Madar.gold
    var width: CGFloat = 10
    var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: width)
            Circle().trim(from: 0, to: min(max(value, 0), 1))
                .stroke(color.gradient, style: StrokeStyle(lineWidth: width, lineCap: .round)).rotationEffect(.degrees(-90))
        }
        // It starts at the top and runs clockwise in every language.
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The chosen accent, kept at hand like the digits.
enum AccentStyle {
    nonisolated(unsafe) static var current: Accent = SettingsStore.load().accent
}
extension Accent {
    /// Ink on light pages, light on dark ones.
    var light: UInt32 { switch self { case .jade: 0x126D53; case .sky: 0x1F5FA0; case .gold: 0x8A5A14; case .violet: 0x5A48B0; case .rose: 0x9A3560 } }
    var dark: UInt32 { switch self { case .jade: 0xA5E8C4; case .sky: 0x9CCBF5; case .gold: 0xF2CF8E; case .violet: 0xC6BBFA; case .rose: 0xF5B5CD } }
    var fill: UInt32 { switch self { case .jade: 0x3EB28C; case .sky: 0x3A8FD6; case .gold: 0xC8923A; case .violet: 0x7C6BD6; case .rose: 0xCB5F8B } }
    /// Where a card's gradient begins, in light and dark.
    var dayStart: UInt32 { switch self { case .jade: 0xDDF2E6; case .sky: 0xDDEAF7; case .gold: 0xF8EBD3; case .violet: 0xE9E5FB; case .rose: 0xFAE4EC } }
    var nightStart: UInt32 { switch self { case .jade: 0x1E4B3C; case .sky: 0x17405F; case .gold: 0x463616; case .violet: 0x332B62; case .rose: 0x512339 } }
    var nightMid: UInt32 { switch self { case .jade: 0x102E27; case .sky: 0x0F2638; case .gold: 0x2A2110; case .violet: 0x1E1A3B; case .rose: 0x301523 } }
    var nightEnd: UInt32 { switch self { case .jade: 0x081C19; case .sky: 0x071520; case .gold: 0x171208; case .violet: 0x100E22; case .rose: 0x1B0B14 } }
}

/// The script of adhkar and duas.
enum DhikrFont {
    static func name(_ f: ArabicFont) -> String? {
        switch f { case .geeza: "GeezaPro"; case .naskh: "KFGQPCHAFSUthmanicScript-Regula"; case .damascus: "Damascus"; case .nile: "AlNile"; case .system: nil }
    }
    static func font(_ f: ArabicFont, _ size: CGFloat) -> Font { name(f).map { Font.custom($0, size: size) } ?? .system(size: UIFontMetrics.default.scaledValue(for: size)) }
}

/// The adhan and its iqama in one line; on Friday, which has no iqama to announce, the adhan alone.
func momentsLine(_ adhan: Date, _ iqama: Date, _ p: Preferences) -> String {
    iqama > adhan ? T("alert_subtitle_ios", NajwaFormat.time(adhan, p), NajwaFormat.time(iqama, p)) : T("system_adhan") + " " + NajwaFormat.time(adhan, p)
}
