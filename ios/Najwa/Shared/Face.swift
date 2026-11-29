import SwiftUI
import NajwaCore

// Najwa's faces. The dunes: a desert lit by the real hour of your city, with the sun and moon where they are.
// The astrolabe: the instrument Muslim astronomers told prayer times with. Both are drawn, never pictures, so every
// size (home, widgets, lock screen, Dynamic Island) shows the same living scene.

// MARK: Light of the hour

/// A colour that can be mixed.
struct Tone {
    var r, g, b: Double
    init(_ hex: UInt32) { r = Double((hex >> 16) & 255) / 255; g = Double((hex >> 8) & 255) / 255; b = Double(hex & 255) / 255 }
    private init(r: Double, g: Double, b: Double) { self.r = r; self.g = g; self.b = b }
    func mix(_ o: Tone, _ t: Double) -> Tone { Tone(r: r + (o.r - r) * t, g: g + (o.g - g) * t, b: b + (o.b - b) * t) }
    func dark(_ t: Double) -> Tone { mix(Tone(0x000000), t) }
    func color(_ a: Double = 1) -> Color { Color(.sRGB, red: r, green: g, blue: b, opacity: a) }
}

/// The colours of one moment. A day runs from 0 (Fajr) over sunrise 1, Dhuhr 2, Asr 3, Maghrib 4, Isha 5, back to Fajr at 6.
struct DayLight {
    var sky: [Tone], glow: Tone, rim: Tone, far: [Tone], mid: [Tone], near: [Tone], stars: Double

    private init(_ sky: [UInt32], _ glow: UInt32, _ rim: UInt32, _ far: [UInt32], _ mid: [UInt32], _ near: [UInt32], _ stars: Double) {
        self.sky = sky.map { Tone($0) }; self.glow = Tone(glow); self.rim = Tone(rim)
        self.far = far.map { Tone($0) }; self.mid = mid.map { Tone($0) }; self.near = near.map { Tone($0) }; self.stars = stars
    }
    private static let keys: [(Double, DayLight)] = {
        let fajr = DayLight([0x0A1636, 0x1D3468, 0x6D6A98, 0xC9909A], 0xFFCDAA, 0xFFD6BE, [0x5F5A86, 0x47436F], [0x3C3B64, 0x24264A], [0x1B1D3C, 0x0B0D22], 0.75)
        return [
            (0, fajr),
            (0.55, DayLight([0x16315F, 0x3F68A0, 0xBD9BB0, 0xF6C2A0], 0xFFD0B0, 0xFFDCC8, [0x8F7F9C, 0x6A5F86], [0x5D5580, 0x37345C], [0x2C2B50, 0x12132C], 0.15)),
            (1, DayLight([0x2C5F9A, 0x7FA6C4, 0xF3C9A0, 0xFFB36B], 0xFFD59A, 0xFFE0B0, [0xC98F70, 0xA06A55], [0xA2694F, 0x6D4238], [0x6B3D30, 0x2F1A1C], 0)),
            (1.5, DayLight([0x226FA8, 0x5FA5CB, 0xC9E0DC, 0xF6E3BE], 0xFFEBC0, 0xFFF0CC, [0xE0B98C, 0xC08F64], [0xC28D60, 0x8F5F3E], [0x8B5938, 0x43271C], 0)),
            (2, DayLight([0x155F9E, 0x3E8DC4, 0x93C5DC, 0xE2E8D6], 0xFFF3D4, 0xFFF6DC, [0xE6C698, 0xC99F6E], [0xCB9965, 0x9C6B40], [0x956139, 0x482A1A], 0)),
            (3, DayLight([0x235E90, 0x5E98B6, 0xEACB98, 0xF4B266], 0xFFD68C, 0xFFE8B4, [0xD9A06A, 0xB97A4E], [0xC98650, 0x8A4F30], [0x8F5130, 0x43231A], 0)),
            (3.6, DayLight([0x27477E, 0x7B7CA4, 0xEDA272, 0xF98B4B], 0xFFB877, 0xFFD09A, [0xC57A55, 0x9D5742], [0xA65A42, 0x6E3631], [0x6B332C, 0x2E1418], 0)),
            (4, DayLight([0x241F5A, 0x71407F, 0xE5645F, 0xFF9A4E], 0xFFA368, 0xFFB890, [0x8E4A5F, 0x6B3450], [0x6D3350, 0x451F3C], [0x3F1C36, 0x1A0B1C], 0.12)),
            (4.5, DayLight([0x12153F, 0x3B2D72, 0x8D4A86, 0xD0768A], 0xE0A0D0, 0xE0B8FF, [0x55356A, 0x3B2550], [0x3C2550, 0x231536], [0x22132F, 0x0D0716], 0.65)),
            (5, DayLight([0x060A22, 0x1B1F52, 0x4A3470, 0x8A5080], 0xC4B6FF, 0xCBB8FF, [0x4A3568, 0x33244F], [0x32234F, 0x1C1433], [0x1D1536, 0x0A0718], 1)),
            (5.5, DayLight([0x040818, 0x0D1A40, 0x1F3A6A, 0x3F5A8A], 0xBCCFFF, 0xBCD2FF, [0x2F4468, 0x22324F], [0x213250, 0x131E36], [0x121C34, 0x060A18], 1)),
            (6, fajr),
        ]
    }()
    static func at(_ phase: Double) -> DayLight {
        let p = wrap(phase)
        let i = keys.lastIndex { $0.0 <= p } ?? 0
        guard i + 1 < keys.count else { return keys[i].1 }
        let (a, b) = (keys[i], keys[i + 1]), t = (p - a.0) / (b.0 - a.0)
        func m(_ x: [Tone], _ y: [Tone]) -> [Tone] { zip(x, y).map { $0.mix($1, t) } }
        var l = a.1
        l.sky = m(a.1.sky, b.1.sky); l.far = m(a.1.far, b.1.far); l.mid = m(a.1.mid, b.1.mid); l.near = m(a.1.near, b.1.near)
        l.glow = a.1.glow.mix(b.1.glow, t); l.rim = a.1.rim.mix(b.1.rim, t); l.stars = a.1.stars + (b.1.stars - a.1.stars) * t
        return l
    }
    static func wrap(_ phase: Double) -> Double { let p = phase.truncatingRemainder(dividingBy: 6); return p < 0 ? p + 6 : p }

    /// Where [date] falls, counted on from one day to the next so a change animates the short way.
    static func phase(_ date: Date, _ days: [PrayerDay]) -> Double {
        let anchors = days.enumerated().flatMap { i, d in d.events.map { ($0.time, Double(i) * 6 + Double(Prayer.allCases.firstIndex(of: $0.prayer) ?? 0)) } }.sorted { $0.0 < $1.0 }
        guard let k = anchors.lastIndex(where: { $0.0 <= date }), k + 1 < anchors.count else {
            // No complete times (far north): read the clock.
            return Calendar.current.dateComponents([.hour, .minute], from: date).hour.map { Double($0) / 4 + 4.6 } ?? 2
        }
        let (a, b) = (anchors[k], anchors[k + 1]), span = b.0.timeIntervalSince(a.0)
        return span > 0 ? a.1 + (b.1 - a.1) * date.timeIntervalSince(a.0) / span : a.1
    }
    /// The phase that belongs to a prayer's own time.
    static func phase(of prayer: Prayer) -> Double {
        switch prayer { case .fajr: 0.3; case .sunrise: 1.05; case .dhuhr: 2.1; case .asr: 3.25; case .maghrib: 4.02; case .isha: 5.1 }
    }
}

/// Where the sun or moon stands in the scene.
struct Orb {
    var x: Double, height: Double, moon: Bool, strength: Double
    init(phase: Double, mirrored: Bool) {
        let p = DayLight.wrap(phase)
        let q = p < 1 ? p + 6 : p
        moon = q > 4.45 && q < 6.62
        let s: Double
        if moon { s = (q - 4.45) / 2.17; strength = min(min((q - 4.45) / 0.3, (6.62 - q) / 0.3), 1) }
        else { s = p < 0.62 || q >= 6.62 ? (p - 1) / 3 : min((p - 1) / 3, 1.12); strength = q > 4 && q <= 4.45 ? 1 - (q - 4) / 0.6 : p < 1 ? max((p - 0.5) / 0.5, 0.2) : 1 }
        let u = 0.16 + 0.68 * min(max(s, -0.1), 1.1)
        x = mirrored ? 1 - u : u
        height = moon ? 0.35 + 0.65 * sin(.pi * min(max(s, 0), 1)) : sin(.pi * s)
    }
}

// MARK: Dunes

/// The crest of a dune as a share of its height.
struct DuneLine {
    var y: CGFloat, amp: CGFloat, seed: Double
    func at(_ x: CGFloat, _ w: CGFloat, _ stretch: CGFloat) -> CGFloat {
        let u = Double(x / max(w, 1) * 2.4 * stretch)
        return y + amp * CGFloat(sin(u * 2.2 + seed) * 0.6 + sin(u * 4.7 + seed * 2.1) * 0.22 + sin(u * 1.1 + seed * 0.7) * 0.5)
    }
    func path(_ s: CGSize, _ stretch: CGFloat) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: s.height + 2))
        var x: CGFloat = 0
        while x <= s.width + 2 { p.addLine(to: CGPoint(x: x, y: at(x, s.width, stretch))); x += 2 }
        p.addLine(to: CGPoint(x: s.width + 2, y: s.height + 2))
        p.closeSubpath()
        return p
    }
    static func three(_ h: CGFloat, horizon: CGFloat, amp: CGFloat) -> [DuneLine] {
        let a = h * amp, y = h * horizon
        return [DuneLine(y: y, amp: a * 0.55, seed: 1.2), DuneLine(y: y + a * 2.1, amp: a * 1.1, seed: 3.4), DuneLine(y: y + a * 5, amp: a * 1.7, seed: 5.3)]
    }
}

/// The nearest dune as a shape, for the light that sweeps over it as the time runs.
struct NearDune: Shape {
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    var horizon: CGFloat, amp: CGFloat, stretch: CGFloat, index = 2
    func path(in r: CGRect) -> Path { DuneLine.three(r.height, horizon: horizon, amp: amp)[index].path(r.size, stretch) }
}

struct DuneLayer: View, Equatable {
    let index: Int
    let light: DayLightKey
    let horizon: CGFloat, amp: CGFloat, stretch: CGFloat, sunX: Double, shade: Double
    var body: some View {
        Canvas { ctx, s in
            let l = DayLight.at(light.phase), line = DuneLine.three(s.height, horizon: horizon, amp: amp)[index]
            let tones = [l.far, l.mid, l.near][index], body = line.path(s, stretch), a = line.amp
            ctx.fill(body, with: .linearGradient(Gradient(colors: [tones[0].color(), tones[1].color()]), startPoint: CGPoint(x: 0, y: line.y - a), endPoint: CGPoint(x: 0, y: min(s.height, line.y + a * 5.5))))
            ctx.drawLayer { c in
                c.clip(to: body)
                // The face the low light falls on.
                c.blendMode = .softLight
                let sun = CGPoint(x: s.width * sunX, y: line.y - a * 0.5)
                c.fill(body, with: .radialGradient(Gradient(colors: [l.rim.color(0.95), l.rim.color(0)]), center: sun, startRadius: 0, endRadius: s.width * 0.75))
                // The shadow behind each crest, long when the light is low and gone at noon.
                if shade > 0.03 {
                    c.blendMode = .multiply
                    let left = sunX < 0.5
                    var x: CGFloat = 0, start: CGFloat?
                    func slope(_ x: CGFloat) -> CGFloat { line.at(x + 2, s.width, stretch) - line.at(x - 2, s.width, stretch) }
                    while x <= s.width + 4 {
                        let lee = left ? slope(x) > 0.05 : slope(x) < -0.05
                        if lee && start == nil { start = x }
                        if let b = start, !lee || x >= s.width + 2 { shadow(&c, s, line, from: b, to: x, left: left, deep: l.near[1]); start = nil }
                        x += 2
                    }
                }
                // Wind ripples.
                c.blendMode = .overlay
                for k in 1..<11 {
                    var p = Path(), x: CGFloat = 0
                    while x <= s.width + 4 {
                        let y = line.at(x, s.width, stretch) + CGFloat(k) * a * 0.17 + CGFloat(sin(Double(x / s.width) * 38 * Double(stretch) + Double(k))) * a * 0.022
                        if x == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                        x += 4
                    }
                    c.stroke(p, with: .color(.white.opacity(0.10 * (1 - Double(k) / 11))), lineWidth: 0.6)
                }
            }
            // The lit edge.
            var edge = Path(), x: CGFloat = 0
            while x <= s.width + 2 {
                let q = CGPoint(x: x, y: line.at(x, s.width, stretch))
                if x == 0 { edge.move(to: q) } else { edge.addLine(to: q) }
                x += 2
            }
            let m = min(max(sunX, 0.05), 0.95)
            ctx.stroke(edge, with: .linearGradient(Gradient(stops: [.init(color: l.rim.color(0), location: 0), .init(color: l.rim.color(0.95), location: m), .init(color: l.rim.color(0), location: 1)]), startPoint: .zero, endPoint: CGPoint(x: s.width, y: 0)), lineWidth: 1)
        }
    }
    private func shadow(_ c: inout GraphicsContext, _ s: CGSize, _ line: DuneLine, from b: CGFloat, to e: CGFloat, left: Bool, deep: Tone) {
        guard e - b > 6 else { return }
        var p = Path(), x = b
        p.move(to: CGPoint(x: b, y: line.at(b, s.width, stretch)))
        while x <= e { p.addLine(to: CGPoint(x: x, y: line.at(x, s.width, stretch))); x += 2 }
        let reach = line.amp * 2.6
        x = e
        while x >= b {
            let t = Double((x - b) / (e - b)), k = left ? pow(1 - t, 0.6) * min(t * 6, 1) : pow(t, 0.6) * min((1 - t) * 6, 1)
            p.addLine(to: CGPoint(x: x, y: line.at(x, s.width, stretch) + reach * CGFloat(k)))
            x -= 2
        }
        p.closeSubpath()
        c.fill(p, with: .linearGradient(Gradient(colors: [deep.color(0.62 * shade), deep.color(0)]), startPoint: CGPoint(x: 0, y: line.y - line.amp * 0.4), endPoint: CGPoint(x: 0, y: line.y + line.amp * 2.9)))
    }
}
/// The phase, rounded so a still scene is not drawn again every second.
struct DayLightKey: Equatable { let phase: Double }

/// Fine film grain, so the long gradients never band.
enum Grain {
    static let image: Image = {
        let n = 96
        var px = [UInt8](repeating: 0, count: n * n)
        var s: UInt64 = 88172645463325252
        for i in px.indices { s ^= s << 13; s ^= s >> 7; s ^= s << 17; px[i] = UInt8(truncatingIfNeeded: s >> 24) }
        let data = CFDataCreate(nil, px, px.count)!
        let cg = CGImage(width: n, height: n, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: n, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                         provider: CGDataProvider(data: data)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
        return Image(decorative: cg, scale: 2)
    }()
}

struct DuneScene: View, Animatable {
    var phase: Double
    /// Day of the Hijri month, for the moon's true shape.
    var moonDay: Int = 10
    var horizon: CGFloat = 0.56
    var amp: CGFloat = 0.05
    var stretch: CGFloat = 1
    var orb: CGFloat = 20
    /// How high the sun climbs, as a share of the height.
    var lift: CGFloat = 0.16
    var tilt: CGSize = .zero
    var alive = false
    var mirrored = false
    var animatableData: Double { get { phase } set { phase = newValue } }

    var body: some View {
        let phase = (self.phase * 400).rounded() / 400
        let l = DayLight.at(phase), o = Orb(phase: phase, mirrored: mirrored)
        let shade = o.moon ? 0.5 : min(abs(o.x - 0.5) * 2.4, 1) * (0.35 + 0.65 * (1 - max(o.height, 0)))
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let at = CGPoint(x: w * o.x, y: h * (horizon + 0.012 - lift * CGFloat(o.height)))
            ZStack {
                LinearGradient(stops: [.init(color: l.sky[0].color(), location: 0), .init(color: l.sky[1].color(), location: horizon * 0.42),
                                       .init(color: l.sky[2].color(), location: horizon * 0.78), .init(color: l.sky[3].color(), location: horizon + 0.04)], startPoint: .top, endPoint: .bottom)
                if l.stars > 0.02 { NightStars(alive: alive, height: horizon).opacity(l.stars) }
                glow(l, o, at, max(w, h)).offset(x: tilt.width * 3, y: tilt.height * 2)
                disc(l, o).position(at).offset(x: tilt.width * 4, y: tilt.height * 3)
                if alive && l.stars < 0.5 { Haze(tone: l.rim).frame(height: h * 0.30).position(x: w / 2, y: h * horizon * 0.80).opacity(0.5 * (1 - l.stars)) }
                ForEach(0..<3, id: \.self) { i in
                    DuneLayer(index: i, light: DayLightKey(phase: phase), horizon: horizon, amp: amp, stretch: stretch, sunX: o.x, shade: shade)
                        .equatable()
                        .padding(.horizontal, alive ? -16 : 0)
                        .offset(x: -tilt.width * CGFloat(i * 4 + 2))
                }
                Grain.image.resizable(resizingMode: .tile).opacity(0.07).blendMode(.overlay)
            }
            .frame(width: w, height: h).clipped()
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
    private func glow(_ l: DayLight, _ o: Orb, _ at: CGPoint, _ size: CGFloat) -> some View {
        let k = o.moon ? 0.5 * o.strength : 0.45 + 0.55 * o.strength
        return Rectangle().fill(RadialGradient(stops: [.init(color: l.glow.color(0.95 * k), location: 0), .init(color: l.glow.color(0.50 * k), location: 0.12), .init(color: l.glow.color(0.17 * k), location: 0.4), .init(color: l.glow.color(0), location: 1)],
                                               center: UnitPoint(x: 0.5, y: 0.5), startRadius: 0, endRadius: size * 0.52))
            .frame(width: size * 1.1, height: size * 1.1).position(at).blendMode(.screen)
    }
    @ViewBuilder private func disc(_ l: DayLight, _ o: Orb) -> some View {
        if o.moon {
            TrueMoon(day: moonDay).frame(width: orb * 1.5, height: orb * 1.5).shadow(color: l.glow.color(0.9), radius: orb * 0.6).opacity(o.strength)
        } else {
            Circle().fill(RadialGradient(colors: [.white, l.glow.mix(Tone(0xFFFFFF), 0.72).color()], center: .center, startRadius: 0, endRadius: orb))
                .frame(width: orb * 2, height: orb * 2).shadow(color: l.glow.color(0.95), radius: orb * 0.7).opacity(o.strength)
        }
    }
}

/// The moon as it is tonight: lit from the right while it waxes, from the left once it wanes.
struct TrueMoon: View {
    let day: Int
    var body: some View {
        let age = (Double(min(max(day, 1), 30)) - 0.5) / 29.5
        let lit = max((1 - cos(2 * .pi * age)) / 2, 0.06)
        ZStack {
            Circle().fill(Color.white.opacity(0.08))
            MoonPhase(phase: lit).fill(LinearGradient(colors: [.white, Color(hex: 0xE4E6F6)], startPoint: .top, endPoint: .bottom))
                .rotationEffect(.degrees(age > 0.5 ? 180 : 0)).rotationEffect(.degrees(-18))
        }
    }
}

/// Two fields of stars that breathe in turn, and now and then a meteor.
struct NightStars: View {
    @Environment(\.accessibilityReduceMotion) private var still
    var alive = false
    var height: CGFloat = 1
    @State private var a = false
    @State private var fall = false
    var body: some View {
        GeometryReader { g in
            ZStack {
                Stars(count: 60).opacity(a ? 1 : 0.55)
                Stars(count: 34, seed: 7).opacity(a ? 0.35 : 1)
                if alive {
                    Capsule().fill(LinearGradient(colors: [.white.opacity(0), .white], startPoint: .leading, endPoint: .trailing)).frame(width: 70, height: 1.3)
                        .rotationEffect(.degrees(28)).position(x: fall ? g.size.width * 0.95 : g.size.width * 0.2, y: fall ? g.size.height * 0.30 : g.size.height * 0.05).opacity(fall ? 0 : 0.9)
                }
            }
            .frame(height: g.size.height * height, alignment: .top).clipped()
        }
        .onAppear {
            guard alive, !still else { a = true; return }
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { a = true }
            withAnimation(.easeIn(duration: 1.1).delay(5).repeatForever(autoreverses: false)) { fall = true }
        }
    }
}

/// Thin warm cloud drifting over the horizon.
struct Haze: View {
    @Environment(\.accessibilityReduceMotion) private var still
    let tone: Tone
    @State private var go = false
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                ForEach(0..<3, id: \.self) { i in
                    Capsule().fill(tone.color(0.5 - Double(i) * 0.1)).frame(width: w * (0.5 - CGFloat(i) * 0.09), height: 5 + CGFloat(i) * 4)
                        .blur(radius: 7 + CGFloat(i) * 2)
                        .position(x: w * (0.2 + CGFloat(i) * 0.34) + (go ? 26 : -26) * CGFloat(i % 2 == 0 ? 1 : -1), y: h * (0.25 + CGFloat(i) * 0.26))
                }
            }
        }
        .onAppear { if !still { withAnimation(.easeInOut(duration: 16).repeatForever(autoreverses: true)) { go = true } } }
    }
}

// MARK: Astrolabe

/// What the astrolabe shows: the hours of a city's day, its prayers on the rim, and the light between now and the next.
struct AstrolabeDay: Equatable {
    var hours: [Double]          // of the five prayers
    var sky: [Double]            // the phase at each hour 0…24
    static func hour(_ d: Date, _ zone: TimeZone) -> Double {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return d.timeIntervalSince(c.startOfDay(for: d)) / 3600
    }
    static func make(_ now: Date, _ days: [PrayerDay], _ zone: TimeZone) -> AstrolabeDay {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        let start = c.startOfDay(for: now), civil = CivilDate(now, in: zone)
        return AstrolabeDay(hours: (days.first { $0.date == civil }?.prayers ?? []).map { hour($0.time, zone) },
                            sky: (0...24).map { DayLight.phase(start.addingTimeInterval(Double($0) * 3600), days) })
    }
}

struct Astrolabe: View, Animatable {
    var hour: Double
    var target: Double
    let day: AstrolabeDay
    var names: [String] = []
    var ticks = true
    var accent = Color(hex: 0xFFC46E)
    /// Turns the engraved web with the seconds.
    var turn: Double = 0
    var animatableData: AnimatablePair<Double, Double> { get { .init(hour, turn) } set { hour = newValue.first; turn = newValue.second } }
    private let gold = Color(hex: 0xE9C98A)

    var body: some View {
        Canvas { ctx, s in
            let R = min(s.width, s.height) / 2 * (ticks ? 0.90 : 0.99), c = CGPoint(x: s.width / 2, y: s.height / 2)
            let T = R * 0.125, r1 = R - T / 2
            func angle(_ h: Double) -> Double { (h - 12) / 24 * 2 * .pi - .pi / 2 }
            func pt(_ h: Double, _ r: CGFloat) -> CGPoint { CGPoint(x: c.x + CGFloat(cos(angle(h))) * r, y: c.y + CGFloat(sin(angle(h))) * r) }
            func ring(_ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
            // The enamel ring: this city's own sky through the day.
            let stops = day.sky.enumerated().map { i, p -> Gradient.Stop in
                let l = DayLight.at(p)
                return .init(color: l.sky[1].mix(l.sky[3], DayLight.wrap(p) > 3.3 && DayLight.wrap(p) < 4.6 || DayLight.wrap(p) < 1.2 ? 0.75 : 0.18).color(), location: Double(i) / 24)
            }
            ctx.drawLayer { x in
                x.addFilter(.shadow(color: .black.opacity(0.5), radius: R * 0.07, y: R * 0.04))
                x.stroke(ring(r1), with: .conicGradient(Gradient(stops: stops), center: c, angle: .degrees(90)), lineWidth: T)
            }
            ctx.stroke(ring(r1), with: .radialGradient(Gradient(stops: [.init(color: .black.opacity(0.38), location: 0), .init(color: .clear, location: 0.25), .init(color: .white.opacity(0.14), location: 0.7), .init(color: .black.opacity(0.25), location: 1)]), center: c, startRadius: R - T, endRadius: R), lineWidth: T)
            let metal = Gradient(colors: [0xFFF3D0, 0xB98B45, 0xF5DCA6, 0x8D6630, 0xFFF3D0, 0xB98B45, 0xFFF3D0].map { Color(hex: $0) })
            for (r, w) in [(R + 0.6, 1.4), (R - T - 0.6, 1.1)] { ctx.stroke(ring(r), with: .conicGradient(metal, center: c, angle: .radians(-0.8 + turn * 0.1)), lineWidth: max(w * R / 150, 0.6)) }
            if ticks {
                for i in 0..<96 {
                    let h = Double(i) / 4, big = i % 12 == 0, mid = i % 4 == 0
                    var p = Path()
                    p.move(to: pt(h, R * 1.035)); p.addLine(to: pt(h, R * (big ? 1.095 : mid ? 1.075 : 1.057)))
                    ctx.stroke(p, with: .color(gold.opacity(big ? 1 : mid ? 0.6 : 0.28)), lineWidth: big ? 1.5 : 0.8)
                }
            }
            // The plate, the engraved web, and the light that narrows until the prayer.
            let plate = ring(R - T - 1.5)
            ctx.drawLayer { x in
                x.clip(to: plate)
                x.fill(plate, with: .radialGradient(Gradient(colors: [.white.opacity(0.13), Color(hex: 0x040A1A).opacity(0.62)]), center: CGPoint(x: c.x, y: c.y - R * 0.3), startRadius: 0, endRadius: R))
                for (k, m) in [(7, 1.0), (5, 0.82), (3, 0.6)] {
                    var web = Path()
                    let q = (R - T - 3) * m
                    for i in 0..<32 {
                        let a = Double(i) / 32 * 2 * .pi + turn * (k == 5 ? -1 : 1), b = a + Double(k) / 32 * 2 * .pi
                        web.move(to: CGPoint(x: c.x + CGFloat(cos(a)) * q, y: c.y + CGFloat(sin(a)) * q)); web.addLine(to: CGPoint(x: c.x + CGFloat(cos(b)) * q, y: c.y + CGFloat(sin(b)) * q))
                    }
                    x.stroke(web, with: .color(gold.opacity(0.20)), lineWidth: max(R / 260, 0.4))
                }
                var wedge = Path()
                wedge.move(to: c)
                let to = target < hour - 0.001 ? target + 24 : target
                wedge.addArc(center: c, radius: R, startAngle: .radians(angle(hour)), endAngle: .radians(angle(to)), clockwise: false)
                wedge.closeSubpath()
                x.fill(wedge, with: .radialGradient(Gradient(stops: [.init(color: accent.opacity(0), location: 0.1), .init(color: accent.opacity(0.16), location: 0.55), .init(color: accent.opacity(0.75), location: 1)]), center: c, startRadius: 0, endRadius: R - T))
                x.fill(ring(R * 0.62), with: .radialGradient(Gradient(stops: [.init(color: Color(hex: 0x060E22).opacity(0.85), location: 0), .init(color: Color(hex: 0x060E22).opacity(0.5), location: 0.72), .init(color: .clear, location: 1)]), center: c, startRadius: 0, endRadius: R * 0.62))
            }
            for (i, h) in day.hours.enumerated() {
                let on = abs(h - (target >= 24 ? target - 24 : target)) < 0.02, q = pt(h, r1), d = T * (on ? 0.44 : 0.31)
                let star = EightStar().path(in: CGRect(x: q.x - d, y: q.y - d, width: d * 2, height: d * 2))
                ctx.drawLayer { x in
                    x.addFilter(.shadow(color: on ? Color(hex: 0xFFE9B8) : .black.opacity(0.6), radius: on ? R * 0.06 : 2))
                    x.fill(star, with: .color(Color(hex: on ? 0xFFF6DD : 0xFFF4D7).opacity(on ? 1 : 0.85)))
                }
                if names.indices.contains(i) {
                    ctx.draw(Text(names[i]).font(.system(size: max(R * 0.078, 8), weight: on ? .semibold : .regular)).foregroundStyle(on ? Color(hex: 0xFFF3CF) : .white.opacity(0.74)), at: pt(h, R - T - R * 0.125))
                }
            }
            // The sun, a bead on the rim.
            let sun = pt(hour, r1)
            ctx.drawLayer { x in
                x.blendMode = .screen
                x.fill(Path(ellipseIn: CGRect(x: sun.x - R * 0.36, y: sun.y - R * 0.36, width: R * 0.72, height: R * 0.72)), with: .radialGradient(Gradient(stops: [.init(color: Color(hex: 0xFFDC96).opacity(0.85), location: 0), .init(color: Color(hex: 0xFFC86E).opacity(0.3), location: 0.3), .init(color: .clear, location: 1)]), center: sun, startRadius: 0, endRadius: R * 0.36))
            }
            ctx.fill(Path(ellipseIn: CGRect(x: sun.x - T * 0.5, y: sun.y - T * 0.5, width: T, height: T)), with: .radialGradient(Gradient(colors: [Color(hex: 0xFFFDF4), Color(hex: 0xFFE6A8), Color(hex: 0xF0A848)]), center: CGPoint(x: sun.x - T * 0.16, y: sun.y - T * 0.2), startRadius: 0, endRadius: T * 0.62))
        }
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}

/// The quiet sky behind the astrolabe.
struct AstrolabeSky: View, Animatable {
    var phase: Double
    var animatableData: Double { get { phase } set { phase = newValue } }
    var body: some View {
        let l = DayLight.at(phase)
        ZStack {
            LinearGradient(stops: [.init(color: l.sky[0].dark(0.45).color(), location: 0), .init(color: l.sky[0].mix(l.sky[1], 0.5).dark(0.25).color(), location: 0.32), .init(color: l.sky[2].dark(0.35).color(), location: 0.62),
                                   .init(color: l.mid[0].dark(0.25).color(), location: 0.80), .init(color: l.near[1].color(), location: 1)], startPoint: .top, endPoint: .bottom)
            Grain.image.resizable(resizingMode: .tile).opacity(0.07).blendMode(.overlay)
        }
        .accessibilityHidden(true)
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
    /// Nothing to record yet: the coming Fajr after midnight.
    var coming = false
    var id: Prayer { prayer }
}

/// One prayer in the row: quiet, with the next one in warm light.
struct PrayerCell: View {
    let cell: PrayerCellModel
    var size: CGFloat = 14
    var marks = true
    var selected = false
    var body: some View {
        let lit = cell.active
        VStack(spacing: size * 0.32) {
            Text(cell.name).font(.system(size: size, weight: lit ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.6)
            Text(cell.time).font(.system(size: size * 1.08, weight: lit ? .bold : .regular, design: .rounded).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
            if marks { mark.frame(height: size * 0.75) }
        }
        .foregroundStyle(lit ? Color(hex: 0x33200F) : .white.opacity(cell.passed ? 0.66 : 1))
        .shadow(color: lit ? .clear : .black.opacity(0.35), radius: 2, y: 1)
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if lit {
                RoundedRectangle(cornerRadius: size * 1.55, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex: 0xFFFDF6), Color(hex: 0xFBE3B8)], startPoint: .top, endPoint: .bottom))
                    .shadow(color: Color(hex: 0xFFD28A).opacity(0.55), radius: size * 0.7)
            } else if selected { RoundedRectangle(cornerRadius: size * 1.55, style: .continuous).fill(.white.opacity(0.18)) }
        }
        .contentShape(Rectangle())
    }
    @ViewBuilder private var mark: some View {
        let gold = cell.active ? Color(hex: 0xA96F1E) : Madar.gold
        switch cell.status {
        case .jamaah: HStack(spacing: size * 0.10) { EightStar().fill(gold); EightStar().fill(gold) }.frame(width: size * 1.4)
        case .onTime: EightStar().fill(gold).frame(width: size * 0.72)
        case .late: EightStar().stroke(gold, lineWidth: 1.2).frame(width: size * 0.68)
        case .missed: Capsule().fill(Color(hex: 0xE8825C)).frame(width: size * 0.7, height: 2.5)
        case nil: Circle().fill((cell.active ? Color.black : .white).opacity(0.28)).frame(width: size * 0.26)
        }
    }
}

extension PrayerStatus {
    var tone: Color { switch self { case .jamaah: Madar.gold; case .onTime: Madar.mint; case .late: Madar.sky; case .missed: Madar.coral } }
}

/// The row of prayers for a day; after midnight or after Isha the leading one is the coming Fajr.
func prayerCells(_ prefs: Preferences, log: PrayerLog?, day: PrayerDay, countdown: Countdown?, now: Date) -> [PrayerCellModel] {
    day.prayers.map { e in
        let active = e.prayer == countdown?.prayer
        let coming = active && countdown?.phase == .adhan && (countdown?.target ?? e.time) > e.time.addingTimeInterval(60)
        return PrayerCellModel(prayer: e.prayer, name: prefs.isJumuah(e) && !coming ? T("prayer_jumuah") : e.prayer.name,
                               time: NajwaFormat.time(coming ? countdown?.target ?? e.time : e.time, prefs), active: active, passed: !active && e.time <= now,
                               status: coming ? nil : log?.status(day.date, e.prayer), coming: coming)
    }
}

/// A coin-sized scene for the compact island.
struct BeadScene: View {
    let phase: Double
    var body: some View {
        let l = DayLight.at(phase), o = Orb(phase: phase, mirrored: false)
        Canvas { ctx, s in
            let all = Path(CGRect(origin: .zero, size: s))
            ctx.fill(all, with: .linearGradient(Gradient(colors: [l.sky[0].mix(l.sky[1], 0.6).color(), l.sky[2].color(), l.sky[3].color()]), startPoint: .zero, endPoint: CGPoint(x: 0, y: s.height * 0.72)))
            let r = s.width * 0.19, c = CGPoint(x: s.width * 0.5, y: s.height * 0.44)
            ctx.fill(all, with: .radialGradient(Gradient(colors: [l.glow.color(0.8), l.glow.color(0)]), center: c, startRadius: 0, endRadius: s.width * 0.5))
            ctx.fill(o.moon ? MoonPhase(phase: 0.28).path(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) : Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(.white))
            ctx.fill(DuneLine(y: s.height * 0.62, amp: s.height * 0.07, seed: 3.4).path(s, 1), with: .color(l.mid[0].color()))
            ctx.fill(DuneLine(y: s.height * 0.78, amp: s.height * 0.09, seed: 5.3).path(s, 1), with: .color(l.near[0].color()))
        }
        .clipShape(Circle())
        .environment(\.layoutDirection, .leftToRight)
        .accessibilityHidden(true)
    }
}
