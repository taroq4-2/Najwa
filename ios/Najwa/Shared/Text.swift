import SwiftUI
import NajwaCore

/// A localized string by key, with printf arguments (`%1$@`, `%1$ld`). Keys shared with Android keep its names.
func T(_ key: String, _ args: CVarArg...) -> String {
    let format = NSLocalizedString(key, comment: "")
    return NajwaFormat.render(args.isEmpty ? format : String(format: format, locale: nil, arguments: args), DigitStyle.current)
}

/// The chosen digits, kept at hand for every text (the app refreshes it when the setting changes).
enum DigitStyle {
    nonisolated(unsafe) static var current: Digits = SettingsStore.load().digits
    static func refresh(_ p: Preferences) { current = p.digits }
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
    }
}
