import SwiftUI
import NajwaCore

// The living scene of the prayer timer: the sky of the stage behind a mosque, with the sun or the moon of the prayer.
// The skyline lights up by itself with the running time, in the same colour as the bar.

/// A stage's sky, from its top to its horizon.
struct StageTones {
    let top: Color, mid: Color, horizon: Color, glow: Color
}

extension TimerModel {
    var tones: StageTones {
        func t(_ a: UInt32, _ b: UInt32, _ c: UInt32, _ d: UInt32) -> StageTones { StageTones(top: Color(hex: a), mid: Color(hex: b), horizon: Color(hex: c), glow: Color(hex: d)) }
        let a = attributes.accent
        return switch phase {
        case .toAdhan: [.gold, .sky].contains(a) ? t(0x081C19, 0x1E4B3C, 0x3EB28C, 0xA5E8C4) : t(a.nightEnd, a.nightStart, a.fill, a.dark)
        case .adhan: t(0x26090D, 0x8C3426, 0xFF9E6D, 0xFFD2B0)
        case .toIqama: t(0x1F1304, 0x7C4F14, 0xE2AE62, 0xFFE6B5)
        case .praying: t(0x04121F, 0x1A5679, 0x7FC6E2, 0xD4F1FB)
        }
    }
    /// After sunset and before sunrise the scene has a crescent and stars.
    var night: Bool { attributes.prayer == "ISHA" || attributes.prayer == "FAJR" }
    /// "Prayed" under the bar takes a taller line.
    var tall: Bool { !attributes.isDemo && (phase != .toAdhan || state.prayed) }
    var sceneBase: CGFloat { attributes.hidden ? (tall ? 54 : 46) : tall ? 71 : 62 }
    /// The quiet look keeps the plain black island.
    var living: Bool { attributes.look != .minimal }
}

/// A mosque between two minarets, and the roofs around it. Symmetric, so it needs no mirroring.
struct Skyline: Shape {
    /// The horizon's height above the bottom edge.
    let base: CGFloat
    /// Only the line of the roofs.
    var open = false
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    private static let roofs: [(x: CGFloat, h: CGFloat)] = [(0, 5), (16, 9), (30, 6), (46, 12), (58, 8), (74, 14), (86, 9), (100, 12), (112, 10)]
    func path(in r: CGRect) -> Path {
        let y = r.maxY - base, c = r.midX
        // The half of the line right of the middle: how far from the middle, how high above the horizon.
        var half: [(CGFloat, CGFloat)] = []
        half.append((46, 10)); half.append((46, 30)); half.append((44.5, 30)); half.append((44.5, 33)); half.append((47.4, 33)); half.append((47.4, 40))
        half.append((50, 50))
        half.append((52.6, 40)); half.append((52.6, 33)); half.append((55.5, 33)); half.append((55.5, 30)); half.append((54, 30)); half.append((54, 10))
        let edge = r.width / 2
        half.append((66, 10))
        for i in Self.roofs.indices.reversed() {
            let from = edge - (i + 1 < Self.roofs.count ? Self.roofs[i + 1].x : edge - 66), to = edge - Self.roofs[i].x
            guard to > 66 else { continue }
            half.append((max(from, 66), Self.roofs[i].h)); half.append((to, Self.roofs[i].h))
        }
        var p = Path()
        // The mosque a little smaller than drawn, so the names beside it have their room.
        let k: CGFloat = 0.86
        func at(_ d: (CGFloat, CGFloat), _ side: CGFloat) -> CGPoint { d.0 < 60 ? CGPoint(x: c + side * d.0 * k, y: y - (d.1 - 10) * k - 10) : CGPoint(x: c + side * d.0, y: y - d.1) }
        p.move(to: at(half[half.count - 1], -1))
        for d in half.dropLast().reversed() { p.addLine(to: at(d, -1)) }
        func q(_ x: CGFloat, _ h: CGFloat) -> CGPoint { CGPoint(x: c + x * k, y: y - (h - 10) * k - 10) }
        p.addLine(to: q(-30, 10)); p.addLine(to: q(-30, 17))
        p.addQuadCurve(to: q(-22, 26), control: q(-30, 25))
        p.addQuadCurve(to: q(-15, 18), control: q(-16, 25))
        p.addCurve(to: q(0, 40), control1: q(-20, 27), control2: q(-10, 33))
        p.addCurve(to: q(15, 18), control1: q(10, 33), control2: q(20, 27))
        p.addQuadCurve(to: q(22, 26), control: q(16, 25))
        p.addQuadCurve(to: q(30, 17), control: q(30, 25))
        p.addLine(to: q(30, 10))
        for d in half { p.addLine(to: at(d, 1)) }
        if !open {
            p.addLine(to: CGPoint(x: r.maxX, y: r.maxY)); p.addLine(to: CGPoint(x: r.minX, y: r.maxY)); p.closeSubpath()
        }
        return p
    }
}

/// The sky, its light and the skyline. `base` is the horizon's height above the bottom edge.
struct StageScene: View {
    @Environment(\.isLuminanceReduced) private var dim
    let model: TimerModel
    var base: CGFloat = 62
    var body: some View {
        let tones = model.tones, night = model.night, base = base
        ZStack {
            Canvas { ctx, s in
                let c = s.width / 2, y = s.height - base
                let full = Path(CGRect(origin: .zero, size: s))
                ctx.fill(full, with: .linearGradient(Gradient(stops: [.init(color: tones.top, location: 0), .init(color: tones.top, location: 0.12), .init(color: tones.mid, location: 0.62), .init(color: tones.horizon, location: 1)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: y)))
                if night {
                    var seed: UInt32 = 11
                    func next() -> CGFloat { seed = seed &* 1664525 &+ 1013904223; return CGFloat(seed >> 16) / 65535 }
                    for _ in 0..<40 {
                        let x = next() * s.width, v = next() * (y - 22), r = 0.4 + next() * 0.8
                        ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: v - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.25 + Double(next()) * 0.6)))
                    }
                }
                let sun = CGPoint(x: c, y: y - 22)
                if !night {
                    for i in 0..<11 {
                        let a = Double.pi * (1 + Double(i) / 11), b = a + 0.09, l = s.width * 0.6
                        var ray = Path()
                        ray.move(to: sun)
                        ray.addLine(to: CGPoint(x: sun.x + l * cos(a), y: sun.y + l * sin(a)))
                        ray.addLine(to: CGPoint(x: sun.x + l * cos(b), y: sun.y + l * sin(b)))
                        ray.closeSubpath()
                        ctx.fill(ray, with: .radialGradient(Gradient(colors: [tones.glow.opacity(0.22), tones.glow.opacity(0)]), center: sun, startRadius: 0, endRadius: l))
                    }
                }
                let glow: CGFloat = 78
                ctx.fill(Path(ellipseIn: CGRect(x: c - glow, y: sun.y - glow, width: glow * 2, height: glow * 2)), with: .radialGradient(Gradient(colors: [tones.glow.opacity(0.75), tones.glow.opacity(0)]), center: sun, startRadius: 0, endRadius: glow))
                // Behind the words the sky is darker.
                for side in [0.0, 1.0] {
                    ctx.fill(full, with: .linearGradient(Gradient(colors: [tones.top.opacity(0.8), tones.top.opacity(0)]), startPoint: CGPoint(x: side * s.width, y: 0), endPoint: CGPoint(x: side * s.width + (side == 0 ? 1 : -1) * s.width * 0.38, y: 0)))
                }
                if night {
                    var moon = Path()
                    moon.addEllipse(in: CGRect(x: c - 10, y: y - 56, width: 21, height: 21))
                    var bite = Path()
                    bite.addEllipse(in: CGRect(x: c - 4, y: y - 59, width: 19, height: 19))
                    ctx.fill(moon.subtracting(bite), with: .color(tones.glow))
                } else {
                    ctx.fill(Path(ellipseIn: CGRect(x: c - 22, y: sun.y - 22, width: 44, height: 44)), with: .radialGradient(Gradient(colors: [.white, tones.glow, tones.horizon]), center: sun, startRadius: 0, endRadius: 22))
                }
            }
            Skyline(base: base).fill(LinearGradient(stops: [.init(color: tones.mid, location: 0), .init(color: tones.mid.mix(with: tones.top, by: 0.7), location: 0.55), .init(color: tones.mid.mix(with: tones.top, by: 0.55), location: 1)], startPoint: UnitPoint(x: 0.5, y: 0.4), endPoint: .bottom))
            Skyline(base: base, open: true).stroke(tones.glow.opacity(0.35), lineWidth: 1)
            // The light takes the whole scene's room: its mask is drawn at the skyline's own place.
            Color.clear.overlay { lit }.mask { Skyline(base: base, open: true).stroke(.white, style: StrokeStyle(lineWidth: 1.8, lineJoin: .round)) }
        }
        .opacity(dim ? 0.55 : 1)
        .accessibilityHidden(true)
    }
    /// The running light behind the line of the roofs.
    @ViewBuilder private var lit: some View {
        if RunningBar.live {
            ProgressView(timerInterval: model.range, countsDown: model.phase == .toAdhan) { EmptyView() } currentValueLabel: { EmptyView() }
                .progressViewStyle(.linear).tint(model.accent).scaleEffect(x: 1, y: 70)
        } else {
            GeometryReader { g in
                let v = model.phase == .toAdhan ? 1 - model.share : model.share
                Rectangle().fill(model.accent).frame(width: g.size.width * v).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

extension View {
    /// The closed island's two sides, lit in the stage's colour and fading to black at the camera.
    func islandGlow(_ model: TimerModel, leading: Bool) -> some View {
        padding(leading ? .leading : .trailing, 7).padding(leading ? .trailing : .leading, 4)
            .frame(maxHeight: .infinity)
            .background {
                if model.living {
                    LinearGradient(stops: [.init(color: model.tones.horizon.opacity(0.5), location: 0), .init(color: model.tones.mid.opacity(0.85), location: 0.45), .init(color: .black, location: 1)], startPoint: leading ? .leading : .trailing, endPoint: leading ? .trailing : .leading)
                        .padding(.vertical, -12)
                }
            }
    }
}

/// The opened island in one piece: the scene to its edges, and the words over it. The parts beside the camera only hold the room.
struct IslandStage: View {
    static let top: CGFloat = 76
    let model: TimerModel
    var body: some View {
        TimerPanel(model: model)
            .padding(.horizontal, 24).padding(.bottom, 17)
            .overlay(alignment: .top) {
                HStack(alignment: .center, spacing: 0) {
                    TimerTitle(model: model, seal: 36, name: 21, nameFirst: true)
                    Spacer(minLength: 6)
                    TimerCounter(model: model, size: 32).frame(maxWidth: 136, alignment: .trailing)
                }
                .padding(.horizontal, 24).padding(.top, 12)
                .frame(height: Self.top)
                .offset(y: -Self.top)
            }
            .background(alignment: .bottom) {
                if model.living { StageScene(model: model, base: model.sceneBase).frame(width: 440, height: 220) }
            }
    }
}
