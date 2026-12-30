import SwiftUI
import WidgetKit
import NajwaCore

// Three more looks of the round place: the day on its orbit, tonight's moon, and the night in thirds.

/// A circle seen as a clock of the whole day: noon above, midnight below.
private struct DayCircle {
    let side: CGFloat, inset: CGFloat, zone: TimeZone
    var radius: CGFloat { side / 2 - inset }
    func angle(_ d: Date) -> Double {
        var c = Calendar(identifier: .gregorian); c.timeZone = zone
        let t = c.dateComponents([.hour, .minute], from: d)
        return Double((t.hour ?? 0) * 60 + (t.minute ?? 0)) / 1440 * 360 + 90
    }
    func point(_ degrees: Double) -> CGPoint { let a = degrees * .pi / 180; return CGPoint(x: side / 2 + radius * cos(a), y: side / 2 + radius * sin(a)) }
}
private func disc(_ c: CGPoint, _ q: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - q, y: c.y - q, width: q * 2, height: q * 2)) }

/// The five prayers on the day's orbit, the present among them, and the way left to the next one.
struct RoundOrbit: View {
    let words: RoundWords, design: LockDesign, data: LockData
    let side: CGFloat
    var body: some View {
        let u = side / 76, day = DayCircle(side: side, inset: 5.6 * u, zone: data.prefs.city.timeZone), now = day.angle(data.date), c = data.prayer.countdown
        let dots = data.prayer.today.prayers.map { (at: day.angle($0.time), next: c?.phase == .adhan && c?.prayer == $0.prayer, passed: $0.time <= data.date) }
        ZStack {
            Canvas { ctx, _ in
                func arc(_ from: Double, _ to: Double) -> Path { Path { $0.addArc(center: CGPoint(x: side / 2, y: side / 2), radius: day.radius, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false) } }
                ctx.drawLayer { l in
                    l.stroke(arc(0, 360), with: .color(.white.opacity(0.32)), lineWidth: 1.8 * u)
                    if design.bar, let end = c?.target { var to = day.angle(end); while to < now { to += 360 }; l.stroke(arc(now, to), with: .color(.white.opacity(0.95)), lineWidth: 3 * u) }
                    l.blendMode = .destinationOut
                    for d in dots { l.fill(disc(day.point(d.at), 4.9 * u), with: .color(.white)) }
                    l.fill(disc(day.point(now), 7 * u), with: .color(.white))
                }
                for d in dots where abs((d.at - now).remainder(dividingBy: 360)) > 7 || d.next {
                    let at = day.point(d.at)
                    if d.next { ctx.stroke(disc(at, 3 * u), with: .color(.white), lineWidth: 1.9 * u) } else { ctx.fill(disc(at, 2.7 * u), with: .color(.white.opacity(d.passed ? 1 : 0.62))) }
                }
                ctx.fill(disc(day.point(now), 5 * u), with: .color(.white))
            }
            .widgetAccentable()
            RoundTiers(words: words, design: design, side: side, room: 29 * u)
        }
        // The day goes round clockwise in every language.
        .environment(\.layoutDirection, .leftToRight)
    }
}

/// The moon as it stands tonight; a word under it, or the moon alone.
struct RoundMoon: View {
    let words: RoundWords, design: LockDesign, data: LockData
    let side: CGFloat
    var body: some View {
        let u = side / 76, alone = words.whole == nil && words.long == nil
        ZStack {
            Circle().strokeBorder(lineWidth: 1 * u).opacity(0.3)
            if let long = words.long {
                MoonFace(phase: Moon.phase(data.date), south: data.prefs.city.latitude < 0).frame(width: 66 * u, height: 66 * u).opacity(0.22)
                LongWords(text: long, sacred: words.sacred, design: design, side: side, room: 32 * u)
            } else {
                MoonFace(phase: Moon.phase(data.date), south: data.prefs.city.latitude < 0).frame(width: (alone ? 60 : 38) * u, height: (alone ? 60 : 38) * u).widgetAccentable().offset(y: alone ? 0 : -9.5 * u)
                RoundTier(bit: words.whole, design: design, size: 13 * u * min(max(design.scale, 0.8), 1.15), y: 20.5 * u, room: 34.5 * u)
            }
        }
    }
}
/// The lit part of the moon, as seen from the north or the south of the earth.
struct MoonFace: View {
    let phase: Double, south: Bool
    var body: some View {
        Canvas { ctx, s in
            let r = min(s.width, s.height) / 2, c = CGPoint(x: s.width / 2, y: s.height / 2), grows = phase < 0.5, side: CGFloat = grows != south ? 1 : -1
            ctx.fill(disc(c, r), with: .color(.white.opacity(0.2)))
            let edge = CGFloat(cos(2 * .pi * phase)) * r
            let lit = Path { p in
                for k in 0...40 { let a = Double.pi * (Double(k) / 40 - 0.5), at = CGPoint(x: c.x + side * r * cos(a), y: c.y + r * sin(a)); k == 0 ? p.move(to: at) : p.addLine(to: at) }
                for k in (0...40).reversed() { let a = Double.pi * (Double(k) / 40 - 0.5); p.addLine(to: CGPoint(x: c.x + side * edge * cos(a), y: c.y + r * sin(a))) }
                p.closeSubpath()
            }
            ctx.fill(lit, with: .color(.white.opacity(0.96)))
            // Its quiet seas, the same for ever.
            ctx.drawLayer { l in
                l.clip(to: lit); l.blendMode = .destinationOut
                for (x, y, q) in [(-0.30, -0.28, 0.24), (0.06, -0.40, 0.15), (0.30, -0.06, 0.19), (-0.22, 0.22, 0.17), (0.20, 0.42, 0.10)] { l.fill(disc(CGPoint(x: c.x + x * r, y: c.y + y * r), q * r), with: .color(.white.opacity(0.2))) }
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// The night round the edge in three parts, from Maghrib above to Fajr, the last the strongest.
struct RoundNight: View {
    let words: RoundWords, design: LockDesign, data: LockData
    let side: CGFloat
    var body: some View {
        let u = side / 76, share = data.night?.share(at: data.date)
        ZStack {
            Canvas { ctx, _ in
                func arc(_ from: Double, _ to: Double) -> Path { Path { $0.addArc(center: CGPoint(x: side / 2, y: side / 2), radius: side / 2 - 3.6 * u, startAngle: .degrees(from * 360 - 90), endAngle: .degrees(to * 360 - 90), clockwise: false) } }
                for i in 0..<3 {
                    let last = i == 2, gap = 0.019, a = Double(i) / 3 + gap, b = Double(i + 1) / 3 - gap, style = StrokeStyle(lineWidth: (last ? 7 : 3.6) * u, lineCap: .round)
                    ctx.stroke(arc(a, b), with: .color(.white.opacity(last ? share == nil ? 1 : 0.42 : 0.3)), style: style)
                    if design.bar, let share, share > a { ctx.stroke(arc(a, min(share, b)), with: .color(.white), style: style) }
                }
            }
            .widgetAccentable()
            RoundTiers(words: words, design: design, side: side, room: 30.5 * u)
        }
        .environment(\.layoutDirection, .leftToRight)
    }
}
