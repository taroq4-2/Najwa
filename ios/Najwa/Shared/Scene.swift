import SwiftUI
import NajwaCore

// The prayer scene: a living sky over a mosque skyline. The moon waxes (or the sun's rays light up) as the prayer
// approaches, and the skyline itself fills with light. Used by the home screen, the widgets and the Dynamic Island.

// MARK: Shapes

/// A mihrab: a pointed arch.
struct Mihrab: Shape {
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    /// Where the arch springs from, as a share of the height.
    var spring: CGFloat = 0.42
    var corner: CGFloat = 10
    func path(in r: CGRect) -> Path {
        var p = Path()
        let y = r.minY + r.height * spring
        let c = min(corner, r.width / 4)
        p.move(to: CGPoint(x: r.minX, y: r.maxY - c))
        p.addLine(to: CGPoint(x: r.minX, y: y))
        p.addCurve(to: CGPoint(x: r.midX, y: r.minY), control1: CGPoint(x: r.minX, y: r.minY + (y - r.minY) * 0.30), control2: CGPoint(x: r.midX - r.width * 0.20, y: r.minY + (y - r.minY) * 0.28))
        p.addCurve(to: CGPoint(x: r.maxX, y: y), control1: CGPoint(x: r.midX + r.width * 0.20, y: r.minY + (y - r.minY) * 0.28), control2: CGPoint(x: r.maxX, y: r.minY + (y - r.minY) * 0.30))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - c))
        p.addQuadCurve(to: CGPoint(x: r.maxX - c, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addQuadCurve(to: CGPoint(x: r.minX, y: r.maxY - c), control: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

/// A mosque skyline: a great dome between two minarets, smaller domes and arcades to the sides.
struct Skyline: Shape {
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    /// 0 the near skyline, 1 the far one (shifted and lower).
    var layer = 0
    func path(in r: CGRect) -> Path {
        var p = Path()
        // The mosque keeps its proportions; on wide cards its neighbours continue the city to both sides.
        let unit = min(r.width, r.height * 2.15)
        let copies = r.width > unit * 1.02 ? 2 : 0
        for k in -copies...copies {
            let left = r.midX - unit / 2 + CGFloat(k) * unit * 0.93
            guard left < r.maxX, left + unit > r.minX else { continue }
            draw(&p, CGRect(x: left, y: r.minY, width: unit, height: r.height), small: k != 0)
        }
        p.addRect(CGRect(x: r.minX, y: r.maxY - r.height * 0.12, width: r.width, height: r.height * 0.12))
        return p
    }
    private func draw(_ p: inout Path, _ r: CGRect, small: Bool) {
        func x(_ v: CGFloat) -> CGFloat { r.minX + r.width * v }
        func y(_ v: CGFloat) -> CGFloat { r.maxY - r.height * v }
        func block(_ a: CGFloat, _ b: CGFloat, _ h: CGFloat) { p.addRect(CGRect(x: x(a), y: y(h), width: x(b) - x(a), height: r.maxY - y(h))) }
        func dome(_ c: CGFloat, _ w: CGFloat, _ base: CGFloat, _ h: CGFloat) {
            let l = x(c - w / 2), rr = x(c + w / 2), top = y(base + h), b = y(base)
            p.move(to: CGPoint(x: l, y: b))
            p.addCurve(to: CGPoint(x: x(c), y: top), control1: CGPoint(x: l - (rr - l) * 0.10, y: b - (b - top) * 0.62), control2: CGPoint(x: x(c) - (rr - l) * 0.14, y: top + (b - top) * 0.22))
            p.addCurve(to: CGPoint(x: rr, y: b), control1: CGPoint(x: x(c) + (rr - l) * 0.14, y: top + (b - top) * 0.22), control2: CGPoint(x: rr + (rr - l) * 0.10, y: b - (b - top) * 0.62))
            p.closeSubpath()
            let f = r.height * 0.05, d = max(min(r.height * 0.022, 4), 1.6)
            p.addRect(CGRect(x: x(c) - d * 0.2, y: top - f, width: d * 0.4, height: f + 2))
            p.addEllipse(in: CGRect(x: x(c) - d / 2, y: top - f - d / 2, width: d, height: d))
        }
        func minaret(_ c: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            block(c - w / 2, c + w / 2, h * 0.62)
            p.addRect(CGRect(x: x(c - w * 0.8), y: y(h * 0.66), width: r.width * w * 1.6, height: r.height * 0.035))
            block(c - w * 0.36, c + w * 0.36, h * 0.86)
            p.addRect(CGRect(x: x(c - w * 0.6), y: y(h * 0.88), width: r.width * w * 1.2, height: r.height * 0.022))
            dome(c, w * 0.8, h * 0.87, h * 0.13)
        }
        if layer == 1 {
            block(0, 1, 0.16)
            dome(0.12, 0.16, 0.16, 0.20); dome(0.88, 0.16, 0.16, 0.20)
            minaret(0.30, 0.014, 0.62); minaret(0.70, 0.014, 0.62)
            dome(0.5, 0.26, 0.20, 0.30)
        } else if small {
            // The neighbouring quarter: lower domes and one slender minaret.
            block(0.06, 0.94, 0.18)
            dome(0.30, 0.20, 0.18, 0.26); dome(0.62, 0.15, 0.18, 0.19); dome(0.84, 0.11, 0.18, 0.13)
            minaret(0.46, 0.018, 0.74)
            dome(0.12, 0.10, 0.18, 0.11)
        } else {
            block(0, 1, 0.12)
            block(0.18, 0.82, 0.24)
            dome(0.5, 0.30, 0.30, 0.46); block(0.35, 0.65, 0.31)
            dome(0.28, 0.12, 0.24, 0.18); dome(0.72, 0.12, 0.24, 0.18)
            minaret(0.15, 0.022, 0.98); minaret(0.85, 0.022, 0.98)
            dome(0.04, 0.09, 0.12, 0.13); dome(0.96, 0.09, 0.12, 0.13)
        }
    }
}

/// The lit part of the moon for a phase between new (0) and full (1).
struct MoonPhase: Shape {
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    var phase: Double
    var animatableData: Double { get { phase } set { phase = newValue } }
    func path(in r: CGRect) -> Path {
        let f = min(max(phase, 0.04), 1), c = CGPoint(x: r.midX, y: r.midY), R = min(r.width, r.height) / 2
        var p = Path()
        p.addArc(center: c, radius: R, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
        // The terminator: a half ellipse bulging left once past half moon.
        let steps = 40, w = R * CGFloat(1 - 2 * f)
        for i in 0...steps {
            let a = Double.pi / 2 - Double.pi * Double(i) / Double(steps)
            p.addLine(to: CGPoint(x: c.x + w * CGFloat(cos(a)), y: c.y + R * CGFloat(sin(a))))
        }
        p.closeSubpath()
        return p
    }
}

/// One eight-pointed star.
struct EightStar: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let R = min(r.width, r.height) / 2
        for i in 0..<16 {
            let a = Double(i) * .pi / 8 - .pi / 2, d = i % 2 == 0 ? R : R * 0.62
            let q = CGPoint(x: r.midX + CGFloat(cos(a)) * d, y: r.midY + CGFloat(sin(a)) * d)
            if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
        }
        p.closeSubpath()
        return p
    }
}

/// The countdown of the home scene: light numerals parted by glowing stars that pulse with every second.
struct SceneClock: View {
    let remaining: TimeInterval
    let light: Color
    let digits: Digits
    var body: some View {
        let s = max(Int(remaining.rounded(.up)), 0)
        let parts: [(Int, String)] = s >= 3600 ? [(s / 3600, "unit_hour"), (s / 60 % 60, "unit_minute"), (s % 60, "unit_second")] : [(s / 60, "unit_minute"), (s % 60, "unit_second")]
        HStack(alignment: .top, spacing: s >= 3600 ? 10 : 16) {
            ForEach(Array(parts.enumerated()), id: \.element.1) { i, part in
                if i > 0 {
                    EightStar().fill(light).frame(width: 15, height: 15).shadow(color: light, radius: s % 2 == 0 ? 9 : 2)
                        .opacity(s % 2 == 0 ? 1 : 0.55).rotationEffect(.degrees(s % 2 == 0 ? 22.5 : 0)).padding(.top, s >= 3600 ? 25 : 34)
                }
                VStack(spacing: -2) {
                    Text(NajwaFormat.render(String(format: i == 0 ? "%d" : "%02d", part.0), digits))
                        .font(.system(size: s >= 3600 ? 60 : 78, weight: .light, design: .rounded).monospacedDigit())
                        .foregroundStyle(LinearGradient(colors: [.white, .white, light], startPoint: .top, endPoint: .bottom))
                        .contentTransition(.numericText(countsDown: true))
                        .frame(minWidth: s >= 3600 ? 78 : 104)
                    Text(t: part.1).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.8))
                }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .shadow(color: light.opacity(0.45), radius: 16)
        .animation(.smooth(duration: 0.45), value: s)
    }
}

/// A faint lattice of eight-pointed stars.
struct Khatam: View {
    var cell: CGFloat = 44
    var color: Color = .white
    var body: some View {
        Canvas { ctx, size in
            var y: CGFloat = -cell / 2
            var row = 0
            while y < size.height + cell {
                var x: CGFloat = (row % 2 == 0 ? 0 : cell / 2) - cell / 2
                while x < size.width + cell {
                    var p = Path()
                    for i in 0..<16 {
                        let a = Double(i) * .pi / 8, r = i % 2 == 0 ? cell * 0.36 : cell * 0.25
                        let q = CGPoint(x: x + CGFloat(cos(a)) * r, y: y + CGFloat(sin(a)) * r)
                        if i == 0 { p.move(to: q) } else { p.addLine(to: q) }
                    }
                    p.closeSubpath()
                    ctx.stroke(p, with: .color(color), lineWidth: 0.7)
                    x += cell
                }
                y += cell / 2
                row += 1
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: Sky

extension Sky {
    /// Top, middle and horizon.
    var scene: [Color] {
        let v: [UInt32] = switch self {
        case .night: [0x040A1C, 0x0B1938, 0x1D3560]
        case .fajr: [0x081634, 0x274A82, 0xD99C86]
        case .sunrise: [0x27568F, 0xD58E6C, 0xFFD08F]
        case .dhuhr: [0x0B4F86, 0x1F86B4, 0x8FD3D2]
        case .asr: [0x1D4C78, 0xA97F3E, 0xF3C36F]
        case .maghrib: [0x1E1440, 0x9A3A63, 0xFF9455]
        case .isha: [0x050B20, 0x12224A, 0x33498A]
        }
        return v.map { Color(hex: $0) }
    }
    var ground: Color { Color(hex: { switch self { case .dhuhr: 0x08334A; case .asr: 0x2A2416; case .maghrib: 0x1A0F26; case .sunrise: 0x1A2436; case .fajr: 0x0A1530; default: 0x050B18 } }()) }
    var glow: Color { Color(hex: { switch self { case .dhuhr: 0xFFF3C4; case .asr: 0xFFDE93; case .maghrib: 0xFFB07A; case .sunrise: 0xFFE2AE; default: 0xE9F1FF } }()) }
    var starry: Bool { [.night, .fajr, .isha, .maghrib].contains(self) }
    var sunny: Bool { [.sunrise, .dhuhr, .asr].contains(self) }
    /// The sky that belongs to a prayer.
    static func of(_ prayer: Prayer) -> Sky {
        switch prayer { case .fajr: .fajr; case .sunrise: .sunrise; case .dhuhr: .dhuhr; case .asr: .asr; case .maghrib: .maghrib; case .isha: .isha }
    }
}

/// A still field of stars, the same every time.
struct Stars: View {
    var count = 70
    var body: some View {
        Canvas { ctx, size in
            var s: UInt64 = 0x9E3779B97F4A7C15
            func rnd() -> CGFloat { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((s >> 33) % 10_000) / 10_000 }
            for _ in 0..<count {
                let x = rnd() * size.width, y = rnd() * size.height * 0.8, r = 0.4 + rnd() * 1.1
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(Double(0.25 + rnd() * 0.6) * Double(1 - y / size.height))))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The moon waxing, or the sun with its rays lighting up one by one.
struct CelestialBody: View {
    let sky: Sky
    let progress: Double
    var size: CGFloat = 84
    var body: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [sky.glow.opacity(0.5), sky.glow.opacity(0)], center: .center, startRadius: 0, endRadius: size * 1.15)).frame(width: size * 2.3, height: size * 2.3)
            if sky.sunny {
                ForEach(0..<24, id: \.self) { i in
                    Capsule().fill(sky.glow.opacity(Double(i) / 24 < progress ? 0.95 : 0.22)).frame(width: size * 0.035, height: size * (i % 2 == 0 ? 0.17 : 0.10))
                        .offset(y: -size * 0.67).rotationEffect(.degrees(Double(i) * 15))
                }
                Circle().fill(RadialGradient(colors: [.white, sky.glow, sky.glow.opacity(0.9)], center: .init(x: 0.4, y: 0.35), startRadius: 0, endRadius: size * 0.55)).frame(width: size, height: size)
            } else {
                Circle().fill(.white.opacity(0.10)).frame(width: size, height: size)
                MoonPhase(phase: progress).fill(LinearGradient(colors: [.white, sky.glow], startPoint: .topTrailing, endPoint: .bottomLeading)).frame(width: size, height: size)
                    .shadow(color: sky.glow.opacity(0.7), radius: size * 0.16)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Sky, lattice and stars, without the skyline.
struct SkyCanvas: View {
    let sky: Sky
    var lattice = true
    var body: some View {
        ZStack {
            LinearGradient(colors: sky.scene, startPoint: .top, endPoint: .bottom)
            if lattice { Khatam().opacity(0.05) }
            if sky.starry { Stars() }
        }
    }
}

/// The skyline in two layers; `fraction` of it (from the leading side) is lit.
struct SkylineView: View {
    let sky: Sky
    var fraction: Double = 0
    var light: Color = Madar.gold
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .bottom) {
                Skyline(layer: 1).fill(sky.ground.opacity(0.38)).frame(height: g.size.height * 0.92)
                Skyline().fill(sky.ground)
                if fraction > 0 {
                    Skyline().fill(LinearGradient(colors: [light.opacity(0.95), light.opacity(0.35), light.opacity(0.0)], startPoint: .top, endPoint: .bottom))
                        .mask(alignment: .leading) {
                            LinearGradient(stops: [.init(color: .white, location: 0), .init(color: .white, location: 0.9), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
                                .frame(width: g.size.width * CGFloat(min(max(fraction, 0), 1)))
                        }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A shape that fills by itself with the running time (works in widgets and Live Activities, which cannot animate).
struct TimeFill<S: Shape>: View {
    @Environment(\.layoutDirection) private var direction
    let range: ClosedRange<Date>
    let shape: S
    var color: Color
    var base: Color
    /// From the bottom up instead of from the leading side.
    var vertical = false
    var body: some View {
        GeometryReader { g in
            ZStack {
                shape.fill(base)
                bar(g.size).mask(shape)
            }
        }
        .accessibilityHidden(true)
    }
    private func bar(_ s: CGSize) -> some View {
        let length = vertical ? s.height : s.width, breadth = vertical ? s.width : s.height
        return ProgressView(timerInterval: range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
            .progressViewStyle(.linear).tint(color)
            .frame(width: length)
            .scaleEffect(x: 1, y: max(breadth / 3, 1), anchor: .center)
            .rotationEffect(.degrees(vertical ? -90 : 0))
            .environment(\.layoutDirection, vertical ? .leftToRight : direction)
            .frame(width: s.width, height: s.height)
    }
}

// MARK: The five prayers as an arcade

struct ArchTile: View {
    let prayer: Prayer
    let name: String
    let time: String
    let active: Bool
    let passed: Bool
    let status: PrayerStatus?
    var compact = false
    var body: some View {
        let sky = Sky.of(prayer)
        ZStack {
            Mihrab(corner: compact ? 8 : 12).fill(LinearGradient(colors: sky.scene, startPoint: .top, endPoint: .bottom)).opacity(active ? 1 : passed ? 0.62 : 0.82)
            if sky.starry { Stars(count: 14).clipShape(Mihrab(corner: compact ? 8 : 12)) }
            VStack(spacing: compact ? 1 : 3) {
                Spacer(minLength: compact ? 10 : 20)
                Image(systemName: symbol).font(.system(size: compact ? 10 : 15, weight: .semibold)).foregroundStyle(sky.glow)
                Text(name).font(.system(size: compact ? 9.5 : 12, weight: active ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.65)
                Text(time).font(.system(size: compact ? 10 : 13, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.55)
                Image(systemName: status?.prayed == true ? (status == .jamaah ? "person.2.circle.fill" : "checkmark.circle.fill") : status == .missed ? "minus.circle" : "circle")
                    .font(.system(size: compact ? 10 : 14)).foregroundStyle(status == .jamaah ? Madar.gold : status?.prayed == true ? Madar.mint : .white.opacity(0.55))
                    .contentTransition(.symbolEffect(.replace))
            }
            .foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 2, y: 1)
            .padding(.horizontal, 3).padding(.bottom, compact ? 5 : 9)
        }
        .overlay { Mihrab(corner: compact ? 8 : 12).stroke(active ? AnyShapeStyle(LinearGradient(colors: [.white, Madar.gold], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(.white.opacity(0.22)), lineWidth: active ? 2 : 0.8) }
        .shadow(color: active ? Sky.of(prayer).glow.opacity(0.55) : .clear, radius: active ? 10 : 0)
    }
    private var symbol: String {
        switch prayer { case .fajr: "sun.haze.fill"; case .sunrise: "sunrise.fill"; case .dhuhr: "sun.max.fill"; case .asr: "sun.min.fill"; case .maghrib: "sunset.fill"; case .isha: "moon.stars.fill" }
    }
}
