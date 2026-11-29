import SwiftUI
import NajwaCore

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
    var seed: UInt64 = 1
    var body: some View {
        Canvas { ctx, size in
            var s: UInt64 = 0x9E3779B97F4A7C15 &* seed
            func rnd() -> CGFloat { s = s &* 6364136223846793005 &+ 1442695040888963407; return CGFloat((s >> 33) % 10_000) / 10_000 }
            for _ in 0..<count {
                let x = rnd() * size.width, y = rnd() * size.height * 0.8, r = 0.4 + rnd() * 1.1
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(Double(0.25 + rnd() * 0.6) * Double(1 - y / size.height))))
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
