import SwiftUI
import NajwaCore

// The studio's Lock Screen: a phone's upper part with a wallpaper of Madar's, its clock, and Najwa's widgets where iOS puts them.

/// The wallpapers behind the preview, drawn from the identity.
enum LockWallpaper: Int, CaseIterable, Identifiable {
    case night, dawn, jade, paper
    var id: Int { rawValue }
    /// Any stored number stands for one of them.
    init(at i: Int) { self = LockWallpaper(rawValue: i) ?? .night }
    var key: String { "lock_round_paper_\(rawValue)" }
    var title: String { T(key) }
    /// Their names for a picker, in order.
    static var names: [String] { allCases.map(\.key) }
    /// iOS writes in dark ink on a light wallpaper.
    var light: Bool { self == .paper }
    var ink: Color { light ? Madar.ink : .white }
}

/// One wallpaper, at any size: behind the preview, or small in a picker.
struct LockWallpaperView: View {
    @Environment(\.layoutDirection) private var direction
    let paper: LockWallpaper
    init(_ paper: LockWallpaper) { self.paper = paper }
    init(index: Int) { paper = LockWallpaper(at: index) }

    var body: some View {
        GeometryReader { g in
            // Drawn for a phone 360 points wide.
            let k = g.size.width / 360
            ZStack {
                LinearGradient(stops: sky, startPoint: .top, endPoint: .bottom)
                Canvas { ctx, s in draw(&ctx, s, k) }
                if paper != .jade { mosque(g.size, k) }
            }
        }
        .clipped()
        .accessibilityHidden(true)
    }

    private var sky: [Gradient.Stop] {
        switch paper {
        case .night: [.init(color: Madar.night, location: 0), .init(color: Madar.deep, location: 0.55), .init(color: Madar.emerald, location: 1)]
        case .dawn: [.init(color: Madar.deep, location: 0), .init(color: Madar.emerald, location: 0.46), .init(color: Madar.emerald.mix(with: Madar.coral, by: 0.42), location: 0.72), .init(color: Madar.coral.mix(with: Madar.gold, by: 0.45), location: 0.90), .init(color: Madar.gold, location: 1)]
        case .jade: [.init(color: Color(hex: 0x3EB28C).mix(with: Madar.emerald, by: 0.62), location: 0), .init(color: Madar.emerald, location: 0.45), .init(color: Madar.night, location: 1)]
        case .paper: [.init(color: Color(hex: 0xFBFAF4), location: 0), .init(color: Madar.paper, location: 0.5), .init(color: Color(hex: 0xE5ECDF), location: 1)]
        }
    }

    private func draw(_ ctx: inout GraphicsContext, _ s: CGSize, _ k: CGFloat) {
        let rtl = direction == .rightToLeft
        func x(_ v: CGFloat) -> CGFloat { rtl ? s.width - v * k : v * k }
        func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
        func glow(_ c: CGPoint, _ r: CGFloat, _ color: Color, _ a: Double) {
            ctx.fill(circle(c, r), with: .radialGradient(Gradient(colors: [color.opacity(a), color.opacity(a * 0.35), color.opacity(0)]), center: c, startRadius: 0, endRadius: r))
        }
        /// Najwa's quiet orbits, wide bands round one centre.
        func orbits(_ c: CGPoint, _ radii: [CGFloat], _ color: Color, fill: Double, line: Double) {
            for r in radii {
                ctx.fill(circle(c, r * k), with: .color(color.opacity(fill)))
                ctx.stroke(circle(c, r * k), with: .color(color.opacity(line)), lineWidth: 0.8)
            }
        }
        func dot(_ c: CGPoint, _ r: CGFloat, _ degrees: Double, _ size: CGFloat, _ color: Color) {
            let a = degrees * .pi / 180, p = CGPoint(x: c.x + (rtl ? -1 : 1) * r * k * cos(a), y: c.y + r * k * sin(a))
            glow(p, size * 6 * k, color, 0.5)
            ctx.fill(circle(p, size * k), with: .color(color))
        }
        switch paper {
        case .night:
            let c = CGPoint(x: x(318), y: 40 * k)
            glow(c, 260 * k, Color(hex: 0x3EB28C), 0.30)
            orbits(c, [350, 275, 185], Madar.mint, fill: 0.030, line: 0.16)
            stars(&ctx, s, k, 46, 0.8)
            // In the quiet corner beside the island, clear of every word.
            dot(c, 275, 181.5, 2.8, Madar.gold)
        case .dawn:
            stars(&ctx, s, k, 16, 0.4)
            let c = CGPoint(x: s.width / 2, y: s.height - 26 * k)
            glow(c, 210 * k, Madar.gold, 0.5)
            orbits(c, [270, 190, 112], Madar.gold, fill: 0.045, line: 0.16)
            ctx.fill(circle(c, 60 * k), with: .radialGradient(Gradient(colors: [.white.opacity(0.95), Madar.gold.opacity(0.9), Madar.gold.opacity(0)]), center: c, startRadius: 0, endRadius: 60 * k))
        case .jade:
            let c = CGPoint(x: x(290), y: 10 * k)
            glow(c, 320 * k, Madar.mint, 0.34)
            orbits(c, [420, 330, 248, 150], Madar.mint, fill: 0.035, line: 0.18)
            dot(c, 248, 174.5, 2.6, Madar.mint)
            let leaf = NajwaMark().path(in: CGRect(x: x(rtl ? 250 : 0) - 0, y: s.height - 236 * k, width: 250 * k, height: 262 * k))
            ctx.fill(leaf, with: .linearGradient(Gradient(colors: [Madar.mint.opacity(0.16), Madar.mint.opacity(0.02)]), startPoint: CGPoint(x: 0, y: s.height - 236 * k), endPoint: CGPoint(x: 0, y: s.height)))
        case .paper:
            let c = CGPoint(x: x(318), y: 36 * k)
            glow(c, 230 * k, Madar.gold, 0.34)
            orbits(c, [350, 275, 185], Color(hex: 0x3EB28C), fill: 0.035, line: 0.26)
            dot(c, 275, 181.5, 2.8, Madar.gold)
        }
    }
    /// The same sky every time it is drawn.
    private func stars(_ ctx: inout GraphicsContext, _ s: CGSize, _ k: CGFloat, _ count: Int, _ strength: Double) {
        var seed = SeededRandom(7)
        func next() -> CGFloat { CGFloat(seed.next() % 10_000) / 10_000 }
        for _ in 0..<count {
            let x = next() * s.width, y = next() * s.height * 0.72, r = (0.35 + next() * 0.75) * k
            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity((0.2 + Double(next()) * 0.6) * strength)))
        }
    }

    /// The mosque of the living scene, standing on the wallpaper's lower edge.
    private func mosque(_ s: CGSize, _ k: CGFloat) -> some View {
        let up = 1.5 * k, frame = CGSize(width: s.width / up, height: 90)
        let (top, foot, line): (Color, Color, Color) = switch paper {
        case .dawn: (Madar.emerald.mix(with: Madar.night, by: 0.35), Madar.night, Madar.gold.opacity(0.75))
        case .paper: (Madar.sage.opacity(0.75), Madar.sage.opacity(0.35), Madar.ink.opacity(0.28))
        default: (Madar.deep.mix(with: Madar.night, by: 0.4), Madar.night, Madar.mint.opacity(0.42))
        }
        return ZStack {
            Skyline(base: 6).fill(LinearGradient(colors: [top, foot], startPoint: .init(x: 0.5, y: 0.45), endPoint: .bottom))
            Skyline(base: 6, open: true).stroke(line, style: StrokeStyle(lineWidth: 0.7, lineJoin: .round))
        }
        .frame(width: frame.width, height: frame.height)
        .scaleEffect(up, anchor: .bottom)
        .frame(width: s.width, height: s.height, alignment: .bottom)
    }
}

/// No more room than iOS gives, and no more taken than needed: the line is shortened here as it will be on the phone.
private struct Within: Layout {
    let width: CGFloat
    private func room(_ p: ProposedViewSize) -> ProposedViewSize { ProposedViewSize(width: min(p.width ?? width, width), height: p.height) }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { subviews.first?.sizeThatFits(room(proposal)) ?? .zero }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { subviews.first?.place(at: b.origin, proposal: room(ProposedViewSize(b.size))) }
}

/// The upper part of an iPhone's Lock Screen, 300 to 400 points wide: `under` holds the widgets of the row beneath the clock.
struct LockPhonePreview<Under: View>: View {
    var wallpaper = 0
    let design: LockDesign
    let data: LockData
    @ViewBuilder var under: Under

    var body: some View {
        let paper = LockWallpaper(at: wallpaper), rim = shape(48, 26)
        VStack(spacing: 0) {
            status.padding(.top, 12)
            // iOS shortens the date beside the line's widget.
            HStack(spacing: 8) {
                Text(verbatim: phone("ccc") + " " + phone("d")).lineLimit(1).fixedSize().accessibilityHidden(true)
                Within(width: 245) { LockInlineView(design: design, data: data) }
            }
            .font(.system(size: 17, weight: .semibold))
            .padding(.top, 20).padding(.horizontal, 18)
            time(paper).padding(.horizontal, 20)
            under.padding(.top, 6)
            Color.clear.frame(height: 82)
        }
        .frame(maxWidth: .infinity)
        .foregroundStyle(paper.ink)
        .environment(\.colorScheme, paper.light ? .light : .dark)
        .background { LockWallpaperView(paper) }
        .clipShape(shape(43, 21))
        // The phone's dark edge and the light along its rim.
        .padding(5)
        .background { rim.fill(.black) }
        .overlay { rim.strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.12), .white.opacity(0.30)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(T("lock_round_preview"))
    }

    /// Round as the phone above, cut short below.
    private func shape(_ top: CGFloat, _ foot: CGFloat) -> UnevenRoundedRectangle {
        UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: foot, bottomTrailingRadius: foot, topTrailingRadius: top, style: .continuous)
    }

    /// The island, and the phone's own signs beside it.
    private var status: some View {
        HStack(spacing: 0) {
            Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
            Capsule().fill(.black).frame(width: 102, height: 30)
            HStack(spacing: 5) { Image(systemName: "cellularbars"); Image(systemName: "wifi"); Image(systemName: "battery.75percent") }
                .font(.system(size: 12.5, weight: .semibold)).opacity(0.9).frame(maxWidth: .infinity)
        }
        .accessibilityHidden(true)
    }

    /// iOS's tall glass figures.
    private func time(_ paper: LockWallpaper) -> some View {
        let ink = paper.ink, twelve = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") == true
        return Text(verbatim: phone(twelve ? "h:mm" : "HH:mm")).font(.system(size: 104, weight: .semibold, design: .rounded))
            .foregroundStyle(LinearGradient(colors: [ink.opacity(0.98), ink.opacity(0.74)], startPoint: .top, endPoint: .bottom))
            .lineLimit(1).minimumScaleFactor(0.6)
            .shadow(color: .black.opacity(paper.light ? 0.05 : 0.16), radius: 8, y: 3)
            .scaleEffect(x: 1, y: 1.1)
            .accessibilityHidden(true)
    }

    /// The phone's own clock and date: its zone and its figures.
    private func phone(_ format: String) -> String {
        let f = DateFormatter()
        // Where the country's calendar is the Hijri one, the Lock Screen still numbers the day by the civil one.
        f.locale = .current; f.calendar = Calendar(identifier: .gregorian); f.dateFormat = format
        return f.string(from: data.date)
    }
}
