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

/// The sky above each prayer: the colours behind the home screen follow the prayer of the moment.
enum Sky: String, CaseIterable {
    case night, fajr, sunrise, dhuhr, asr, maghrib, isha

    static func at(_ now: Date, day: PrayerDay?) -> Sky {
        guard let day, let fajr = day.time(.fajr), let sunrise = day.time(.sunrise), let dhuhr = day.time(.dhuhr),
              let asr = day.time(.asr), let maghrib = day.time(.maghrib), let isha = day.time(.isha) else { return .dhuhr }
        if now < fajr { return .night }
        if now < sunrise { return .fajr }
        if now < sunrise.addingTimeInterval(3600) { return .sunrise }
        if now < dhuhr { return .dhuhr }
        if now < asr { return .dhuhr }
        if now < maghrib { return .asr }
        if now < isha { return .maghrib }
        return .isha
    }

    /// Nine colours for a 3×3 mesh, top to bottom.
    var dark: [UInt32] {
        switch self {
        case .night: [0x06110F, 0x081A1A, 0x0A1A2A, 0x07201B, 0x0D2B2A, 0x0B2233, 0x061613, 0x0A231D, 0x081A18]
        case .fajr: [0x0A1730, 0x122A4C, 0x1B3A5C, 0x0F2B3A, 0x2A5560, 0x3F5A72, 0x0D2A24, 0x16443A, 0x1D4A46]
        case .sunrise: [0x142336, 0x2E3650, 0x634244, 0x163834, 0x3A4E44, 0x835A40, 0x0B221B, 0x163C32, 0x2A4636]
        case .dhuhr: [0x082A2A, 0x0E3E39, 0x144E49, 0x0A2E27, 0x144A3D, 0x1C5A4E, 0x07201A, 0x0E362B, 0x124235]
        case .asr: [0x2A2A18, 0x41381C, 0x57431F, 0x1E3623, 0x384226, 0x4F4426, 0x0B221B, 0x163628, 0x213926]
        case .maghrib: [0x1E142A, 0x412034, 0x632E33, 0x2A1F2C, 0x57312F, 0x784330, 0x0F1B18, 0x222B24, 0x363027]
        case .isha: [0x0A1424, 0x10203A, 0x182A48, 0x0A2226, 0x14363E, 0x1C3A50, 0x081C19, 0x0F2E28, 0x12342F]
        }
    }
    var light: [UInt32] {
        switch self {
        case .night: [0xDDE6EA, 0xD5E2E8, 0xCFDCEA, 0xE6EEEA, 0xDDEAE8, 0xD6E4EE, 0xF1F4EC, 0xEBF1EA, 0xE6EEEA]
        case .fajr: [0xC9D9F0, 0xD3E0F2, 0xDCE4F4, 0xDDEAE8, 0xE5EEEC, 0xE8ECF2, 0xF2F5EC, 0xEDF3EA, 0xEBF1EC]
        case .sunrise: [0xF3DCC8, 0xF6E2D0, 0xF3D3C4, 0xE9EDE0, 0xF4E9DC, 0xF6DFD0, 0xF4F5EC, 0xF1F2E6, 0xF5EDE2]
        case .dhuhr: [0xC8EBDD, 0xD2F0E2, 0xC6E8E4, 0xDDF2E6, 0xE4F4EA, 0xD6EEE8, 0xF2F6EC, 0xEBF4EA, 0xE6F2EA]
        case .asr: [0xF3E6BE, 0xF6EBCB, 0xF2E0B4, 0xEAEFD6, 0xF2F0DC, 0xF4E9CC, 0xF4F5E8, 0xF1F3E4, 0xF3F0DE]
        case .maghrib: [0xF2CFC4, 0xF4D3CF, 0xE9C9DA, 0xF3E2D6, 0xF5DFDA, 0xEFD8E0, 0xF6F2E8, 0xF4ECE4, 0xF2E8E6]
        case .isha: [0xCCD8EA, 0xD3DDEC, 0xC9D6E6, 0xDCE7EA, 0xE0EAEC, 0xD8E4EC, 0xF0F3EC, 0xEBF0EC, 0xE6EDEC]
        }
    }
    func colors(_ scheme: ColorScheme) -> [Color] { (scheme == .dark ? dark : light).map { Color(hex: $0) } }
}

/// The prayer sky as a soft mesh that drifts slowly (still when Reduce Motion is on).
struct SkyBackground: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let sky: Sky
    @State private var drift = false
    var body: some View {
        let d: Float = drift ? 0.08 : -0.06
        MeshGradient(width: 3, height: 3,
                     points: [[0, 0], [0.5 + d, 0], [1, 0], [0, 0.45 - d], [0.5 - d, 0.5 + d], [1, 0.55 + d], [0, 1], [0.5 + d, 1], [1, 1]],
                     colors: sky.colors(scheme))
            .ignoresSafeArea()
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 14).repeatForever(autoreverses: true)) { drift = true }
            }
    }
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
