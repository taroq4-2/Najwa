import CoreText
import ImageIO
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import NajwaCore

// What a person keeps and shares after «تحدّي نجوى»: a certificate on one A4 sheet, then the questions with their answers and
// sources; a certificate for all four levels; and the same in a tall picture for messages. Everything is drawn in code, so it
// stays sharp at any size; the colours are those of print, whatever the phone's theme. Each level is set a little richer than
// the one before it (its orbits, its corners, its seal), and one may choose between three templates.

// MARK: Print

/// The inks and faces of the printed pages.
private enum Press {
    static let landscape = CGSize(width: 842, height: 595), portrait = CGSize(width: 595, height: 842), tall = CGSize(width: 432, height: 540)
    static let ivory = Color(hex: 0xFBFAF4), paper = Madar.paper, ink = Madar.ink
    static let quiet = Color(hex: 0x536B60), line = Color(hex: 0xD8E0D4)
    static let jade = Color(hex: Accent.jade.light), leaf = Color(hex: Accent.jade.fill)
    static let gold = Color(hex: Accent.gold.fill), bronze = Color(hex: Accent.gold.light), dawn = Madar.gold
    static let coral = Color(hex: 0xB4471B)
    static let ground = LinearGradient(colors: [Madar.emerald, Madar.deep, Madar.night], startPoint: .topLeading, endPoint: .bottomTrailing)
    /// Gold leaf: light runs over it from corner to corner.
    static let foil = LinearGradient(stops: [.init(color: bronze, location: 0), .init(color: gold, location: 0.14), .init(color: dawn, location: 0.30), .init(color: gold, location: 0.46),
                                             .init(color: bronze, location: 0.58), .init(color: gold, location: 0.72), .init(color: dawn, location: 0.86), .init(color: gold, location: 1)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing)

    /// Layout falls on eighths of a point instead of whole ones, or the finest lines would be lost.
    static let fine: CGFloat = 8
    static let language = Bundle.main.preferredLocalizations.first ?? "ar"
    static var direction: LayoutDirection { Locale.Language(identifier: language).characterDirection == .rightToLeft ? .rightToLeft : .leftToRight }
    static var arabic: Bool { language.hasPrefix("ar") }
    /// Urdu is written in nastaliq: smaller to the eye, and in need of more room between lines.
    static var nastaliq: Bool { language.hasPrefix("ur") }

    static func face(_ name: String, _ size: CGFloat) -> UIFont? { UIFont(name: name, size: size) }
    static func serif(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
        let f = UIFont.systemFont(ofSize: size, weight: weight)
        return f.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? f
    }
    /// The text of the certificate: naskh in Arabic, a book face elsewhere.
    static func text(_ size: CGFloat, bold: Bool = false) -> UIFont {
        if arabic, let f = face(bold ? "AlNile-Bold" : "AlNile", size * 1.08) { return f }
        return direction == .rightToLeft ? .systemFont(ofSize: size, weight: bold ? .bold : .regular) : serif(size, bold ? .semibold : .regular)
    }
    /// Labels and the questions: a plain face that can also be searched and read aloud from the PDF, which iPhone's own Arabic cannot.
    static func plain(_ size: CGFloat, _ weight: UIFont.Weight = .regular, arabic: Bool = Press.arabic) -> UIFont {
        if arabic, let f = face(weight >= .bold ? "DamascusBold" : weight >= .semibold ? "DamascusSemiBold" : weight >= .medium ? "DamascusMedium" : "Damascus", size * 1.06) { return f }
        return .systemFont(ofSize: nastaliq ? size * 1.15 : size, weight: weight)
    }
    static func title(_ size: CGFloat) -> UIFont {
        guard direction == .rightToLeft else { return serif(size, .medium) }
        return face("NotoNastaliqUrdu-Bold", size) ?? face("GeezaPro-Bold", size) ?? .systemFont(ofSize: size, weight: .bold)
    }
    /// The script that holds every letter of the name: naskh, nastaliq, or copperplate for Latin names.
    static func name(_ text: String, _ size: CGFloat) -> UIFont {
        let units = Array(String(String.UnicodeScalarView(text.unicodeScalars.filter { $0.properties.isAlphabetic })).utf16)
        for (name, scale) in [("DiwanMishafi", 1.0), ("NotoNastaliqUrdu", 0.62), ("SnellRoundhand-Bold", 0.66)] {
            guard let f = face(name, size * scale), !units.isEmpty else { continue }
            var glyphs = [CGGlyph](repeating: 0, count: units.count)
            if CTFontGetGlyphsForCharacters(f as CTFont, units, &glyphs, units.count) { return f }
        }
        return serif(size * 0.62, .medium)
    }
    static func mushaf(_ size: CGFloat) -> Font { DhikrFont.name(.naskh).map { .custom($0, fixedSize: size) } ?? .system(size: size) }
}

private extension View {
    /// The same sheet from every phone: light, unscaled, in the direction of the app's language.
    func printed(_ size: CGSize) -> some View {
        frame(width: size.width, height: size.height).background(Press.ivory).clipped()
            .environment(\.colorScheme, .light).environment(\.layoutDirection, Press.direction).environment(\.dynamicTypeSize, .large).environment(\.legibilityWeight, .regular)
    }
    func press(_ f: UIFont) -> some View { font(Font(f as CTFont)) }
}

/// One line of display type set by its ink: calligraphic faces reach far beyond their own line box, so the size and the
/// middle are taken from the letters themselves.
private struct InkLine: View {
    let text: String, font: UIFont, color: AnyShapeStyle
    var width: CGFloat, height: CGFloat
    /// Drawn as shapes, with the words themselves unseen over them: some faces of iPhone cannot be searched or copied from a PDF.
    var traced = false
    init(text: String, font: UIFont, color: some ShapeStyle, width: CGFloat, height: CGFloat, traced: Bool = false) {
        self.text = text; self.font = font; self.color = AnyShapeStyle(color); self.width = width; self.height = height; self.traced = traced
    }
    private static func line(_ text: String, _ font: UIFont) -> CTLine { CTLineCreateWithAttributedString(NSAttributedString(string: text, attributes: [.font: font])) }
    static func ink(_ text: String, _ font: UIFont) -> CGRect {
        let b = CTLineGetBoundsWithOptions(line(text, font), .useGlyphPathBounds)
        return b.isNull || b.isInfinite ? .zero : b
    }
    /// The largest size, up to the font's own, at which the ink keeps inside.
    static func fitted(_ text: String, _ font: UIFont, _ width: CGFloat, _ height: CGFloat) -> UIFont {
        let b = ink(text, font)
        guard b.width > 0, b.height > 0 else { return font }
        return font.withSize(font.pointSize * min(1, width / b.width, height / b.height))
    }
    /// The letters as one path whose ink stands around `middle`.
    static func traced(_ text: String, _ font: UIFont, _ middle: CGPoint) -> Path {
        let all = CGMutablePath(), b = ink(text, font)
        for run in (CTLineGetGlyphRuns(line(text, font)) as? [CTRun]) ?? [] {
            let n = CTRunGetGlyphCount(run), face = (CTRunGetAttributes(run) as NSDictionary)[kCTFontAttributeName] as! CTFont
            var glyphs = [CGGlyph](repeating: 0, count: n), at = [CGPoint](repeating: .zero, count: n)
            CTRunGetGlyphs(run, CFRange(), &glyphs); CTRunGetPositions(run, CFRange(), &at)
            for k in 0..<n { if let g = CTFontCreatePathForGlyph(face, glyphs[k], nil) { all.addPath(g, transform: CGAffineTransform(translationX: at[k].x, y: at[k].y)) } }
        }
        return Path(all).applying(CGAffineTransform(a: 1, b: 0, c: 0, d: -1, tx: middle.x - b.midX, ty: middle.y + b.midY))
    }
    var body: some View {
        let f = Self.fitted(text, font, width, height), b = Self.ink(text, f)
        if traced {
            ZStack {
                Drawn(path: Self.traced(text, f, CGPoint(x: width / 2, y: height / 2))).fill(color)
                Text(verbatim: text).press(Self.fitted(text, Press.plain(f.pointSize), b.width, height)).foregroundStyle(Color.white.opacity(0.004)).lineLimit(1).fixedSize()
            }
            .frame(width: width, height: height)
        } else {
            Text(verbatim: text).press(f).foregroundStyle(color).lineLimit(1).fixedSize()
                .alignmentGuide(VerticalAlignment.center) { $0[.firstTextBaseline] - b.midY }
                .frame(width: width, height: height)
        }
    }
}

// MARK: The three templates

/// What a template is drawn with. The layout is one and the same, so every language and every name is as sure in each of them.
private struct Dress {
    let look: QuizLook
    var night: Bool { look == .night }
    var ink: Color { night ? Madar.ivory : Press.ink }
    var name: AnyShapeStyle { night ? AnyShapeStyle(Press.dawn) : AnyShapeStyle(Press.jade) }
    /// The facts inside a sentence.
    var fact: Color { night ? Press.dawn : Press.jade }
    var quiet: Color { night ? Madar.sage : Press.quiet }
    var gold: Color { night ? Press.dawn : Press.gold }
    var hair: Color { night ? Madar.mint : Press.leaf }
}

// MARK: Ornament

private extension Path {
    /// Two squares, one turned: the eight-pointed star.
    static func khatam(_ c: CGPoint, _ r: CGFloat) -> Path { star(c, r, r * 0.7654, 8) }
    static func star(_ c: CGPoint, _ outer: CGFloat, _ inner: CGFloat, _ points: Int, turn: CGFloat = 0) -> Path {
        var p = Path()
        p.addLines((0..<points * 2).map { i in
            let a = CGFloat(i) * .pi / CGFloat(points) - .pi / 2 + turn, r = i % 2 == 0 ? outer : inner
            return CGPoint(x: c.x + r * cos(a), y: c.y + r * sin(a))
        })
        p.closeSubpath()
        return p
    }
    static func circle(_ c: CGPoint, _ r: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)) }
}

/// A path already in the page's own points.
private struct Drawn: Shape {
    let path: Path
    var layoutDirectionBehavior: LayoutDirectionBehavior { .fixed }
    func path(in rect: CGRect) -> Path { path.offsetBy(dx: rect.minX, dy: rect.minY) }
}

/// Eight-fold girih on a square grid: a star in every octagon, a small cross where four meet, and straps that pass over and
/// under one another in turn, as they do in carved wood. A strap that passes under is cut on both sides of the one above it.
private struct Lattice {
    var straps = Path(), stars = Path(), hearts = Path()

    init(_ centres: [CGPoint], step: CGFloat, strap: CGFloat) {
        let r = step / 2, half = strap / 2, clear = strap * 0.30, reach = step * (sqrt(2) - 1) / 2 * 0.4142
        let m = (0..<8).map { k in CGPoint(x: r * cos(CGFloat(k) * .pi / 4), y: r * sin(CGFloat(k) * .pi / 4)) }
        let ways = (0..<8).map { Self.way(m[$0], m[($0 + 3) % 8]) }
        /// The faces between straps are dark and light by turns; a strap lies above where the face beside it is dark.
        func above(_ at: CGPoint, _ a: CGPoint, _ b: CGPoint) -> Bool {
            let side: CGFloat = Self.cross(a, b) > 0 ? 1 : -1, e = step * 0.004
            let q = CGPoint(x: at.x + (a.x + b.x * side) * e, y: at.y + (a.y + b.y * side) * e)
            return (0..<8).filter { k in Self.cross(ways[k], CGPoint(x: q.x - m[k].x, y: q.y - m[k].y)) * Self.cross(ways[k], CGPoint(x: -m[k].x, y: -m[k].y)) < 0 }.count % 2 == 0
        }
        /// Where the two edges of a strap along `u` meet a line through `at` along `v`, moved `off` to the `side` asked for.
        func cut(_ at: CGPoint, _ u: CGPoint, _ v: CGPoint, _ side: CGFloat, _ off: CGFloat) -> (CGPoint, CGPoint) {
            let n = CGPoint(x: -u.y, y: u.x), d = Self.cross(v, u), far = side * (d < 0 ? -off : off)
            func edge(_ e: CGFloat) -> CGPoint { let s = (far - e * Self.cross(v, n)) / d; return CGPoint(x: at.x + u.x * s + n.x * e, y: at.y + u.y * s + n.y * e) }
            return (edge(half), edge(-half))
        }
        var pieces: [[CGPoint]] = []
        func piece(_ a: (CGPoint, CGPoint), _ b: (CGPoint, CGPoint)) { pieces.append([a.0, b.0, b.1, a.1]) }
        for i in 0..<8 {
            let u = ways[i], n = CGPoint(x: -u.y, y: u.x)
            var meets: [(t: CGFloat, at: CGPoint, v: CGPoint)] = []
            for j in 0..<8 where j != i {
                let d = Self.cross(u, ways[j])
                guard abs(d) > 1e-6 else { continue }
                let t = Self.cross(CGPoint(x: m[j].x - m[i].x, y: m[j].y - m[i].y), ways[j]) / d, x = CGPoint(x: m[i].x + u.x * t, y: m[i].y + u.y * t)
                if hypot(x.x, x.y) <= r * 1.001 { meets.append((t, x, ways[j])) }
            }
            meets.sort { $0.t < $1.t }
            var from: (CGPoint, CGPoint)?
            for (k, x) in meets.enumerated() {
                let over = above(x.at, u, x.v)
                // The strap goes on in the next octagon: a hair of overlap hides the seam.
                if k == 0 { from = over ? cut(x.at, u, n, 1, -0.03) : cut(x.at, u, x.v, 1, half + clear) } else if !over || k == meets.count - 1 {
                    if let from { piece(from, over ? cut(x.at, u, n, -1, -0.03) : cut(x.at, u, x.v, -1, half + clear)) }
                    from = over ? nil : cut(x.at, u, x.v, 1, half + clear)
                }
            }
        }
        for k in stride(from: 1, to: 8, by: 2) {
            // Into the small square between four octagons, to the bend where the neighbour's strap comes to meet it.
            let q = CGPoint(x: m[k].x > 0 ? r : -r, y: m[k].y > 0 ? r : -r)
            let ends = [CGPoint(x: q.x > 0 ? q.x - reach : q.x + reach, y: q.y), CGPoint(x: q.x, y: q.y > 0 ? q.y - reach : q.y + reach)], way = ends.map { Self.way(m[k], $0) }
            for e in 0..<2 {
                let u = way[e], v = way[1 - e], n = CGPoint(x: -u.y, y: u.x)
                piece(above(m[k], u, v) ? cut(m[k], u, n, 1, -0.03) : cut(m[k], u, v, 1, half + clear), cut(ends[e], u, Self.way(q, ends[e]), -1, -0.02))
            }
        }
        for c in centres {
            let place = CGAffineTransform(translationX: c.x, y: c.y)
            for p in pieces { straps.addLines(p.map { $0.applying(place) }); straps.closeSubpath() }
            stars.addLines((0..<8).map { m[$0 * 3 % 8].applying(place) }); stars.closeSubpath()
            hearts.addPath(.khatam(c, step * 0.085))
        }
    }
    private static func cross(_ a: CGPoint, _ b: CGPoint) -> CGFloat { a.x * b.y - a.y * b.x }
    private static func way(_ a: CGPoint, _ b: CGPoint) -> CGPoint { let l = hypot(b.x - a.x, b.y - a.y); return CGPoint(x: (b.x - a.x) / l, y: (b.y - a.y) / l) }
}

/// The lattice as it is seen: gold straps over deep green.
private struct Woven: View {
    let lattice: Lattice
    var body: some View {
        ZStack {
            Drawn(path: lattice.stars).fill(Madar.emerald, style: FillStyle(eoFill: true))
            Drawn(path: lattice.hearts).fill(Press.dawn)
            Drawn(path: lattice.straps).fill(Press.foil)
        }
    }
}

/// The measure of a frame: whole stars along each side, and corners that grow with the level.
private struct FramePlan {
    let size: CGSize, level: QuizLevel, step: CGFloat, outer: CGRect
    let corner: CGFloat, side: CGFloat
    var k: CGFloat { step / 20.6 }
    var inner: CGRect { outer.insetBy(dx: step, dy: step) }
    private init(_ size: CGSize, _ level: QuizLevel, _ step: CGFloat, _ across: CGFloat, _ down: CGFloat) {
        self.size = size; self.level = level; self.step = step
        outer = CGRect(origin: .zero, size: size).insetBy(dx: (size.width - step * across) / 2, dy: (size.height - step * down) / 2)
        // A quarter of a circle in each corner; from the third level on, half of one in the middle of each side.
        corner = [27, 45, 45, 66][level.rawValue - 1] * step / 20.6
        side = [0, 0, 33, 42][level.rawValue - 1] * step / 20.6
    }
    static func a4(_ l: QuizLevel) -> FramePlan { FramePlan(Press.landscape, l, 247 / 12, 39, 27) }
    static func tall(_ l: QuizLevel) -> FramePlan { FramePlan(Press.tall, l, 416.57 / 27, 27, 34) }

    private var corners: [(at: CGPoint, x: CGFloat, y: CGFloat)] { [(CGPoint(x: inner.minX, y: inner.minY), 1, 1), (CGPoint(x: inner.maxX, y: inner.minY), -1, 1), (CGPoint(x: inner.minX, y: inner.maxY), 1, -1), (CGPoint(x: inner.maxX, y: inner.maxY), -1, -1)] }
    private var sides: [(at: CGPoint, x: CGFloat)] { side == 0 ? [] : [(CGPoint(x: inner.minX, y: inner.midY), 1), (CGPoint(x: inner.maxX, y: inner.midY), -1)] }
    /// The edge of the open field, `d` points further in: round where the ornament enters it, with a small step at each end.
    func field(_ d: CGFloat) -> Path {
        var p = Path(inner.insetBy(dx: d, dy: d))
        func box(_ a: CGPoint, _ dx: CGFloat, _ dy: CGFloat) -> Path { Path(CGRect(x: min(a.x, a.x + dx), y: min(a.y, a.y + dy), width: abs(dx), height: abs(dy))) }
        for c in corners {
            let r = corner + d, notch = 7 * k + d, low = sqrt(max(r * r - notch * notch, 0))
            p = p.subtracting(.circle(c.at, r)).subtracting(box(c.at, low * c.x, notch * c.y)).subtracting(box(c.at, notch * c.x, low * c.y))
        }
        for m in sides {
            let r = side + d, notch = 7 * k + d, low = sqrt(max(r * r - notch * notch, 0))
            p = p.subtracting(.circle(m.at, r)).subtracting(box(CGPoint(x: m.at.x, y: m.at.y - low), notch * m.x, low * 2))
        }
        return p
    }
    /// A star for every square of the grid that the ornament reaches.
    var lattice: Lattice {
        let across = Int((outer.width / step).rounded()), down = Int((outer.height / step).rounded())
        let cells = (0..<across).flatMap { i in (0..<down).compactMap { j -> CGPoint? in
            let r = CGRect(x: outer.minX + CGFloat(i) * step, y: outer.minY + CGFloat(j) * step, width: step, height: step)
            func near(_ c: CGPoint, _ radius: CGFloat) -> Bool { hypot(c.x - min(max(c.x, r.minX), r.maxX), c.y - min(max(c.y, r.minY), r.maxY)) < radius }
            let edge = i == 0 || j == 0 || i == across - 1 || j == down - 1
            return edge || corners.contains { near($0.at, corner) } || sides.contains { near($0.at, side) } ? CGPoint(x: r.midX, y: r.midY) : nil
        } }
        return Lattice(cells, step: step, strap: 1.02 * k)
    }
    /// Measured once for each level and sheet: weaving takes far longer than drawing.
    struct Woven { let plan: FramePlan, lattice: Lattice, fields: [Path], band: Path }
    @MainActor private static var made: [String: Woven] = [:]
    @MainActor var woven: Woven {
        let key = "\(level.rawValue)-\(Int(size.height))"
        if let w = Self.made[key] { return w }
        let f = field(0)
        var band = Path(outer)
        band.addPath(f)
        let w = Woven(plan: self, lattice: lattice, fields: [f, field(4 * k), field(6.4 * k)], band: band)
        Self.made[key] = w
        return w
    }
}

/// The frame of the certificate: a girih band with its corners, then fine gold and jade lines; on «صفاء» the lines alone.
private struct CertificateFrame: View {
    let plan: FramePlan, dress: Dress
    var body: some View {
        if dress.look == .serene { lines } else { band }
    }
    private var band: some View {
        let w = plan.woven, k = plan.k
        return ZStack {
            ZStack {
                if dress.night { Madar.night } else { Press.ground }
                Woven(lattice: w.lattice)
            }
            .clipShape(Drawn(path: w.band), style: FillStyle(eoFill: true))
            Drawn(path: Path(plan.outer.insetBy(dx: -4 * k, dy: -4 * k))).stroke(dress.gold, lineWidth: 0.45)
            Drawn(path: Path(plan.outer)).stroke(Press.foil, lineWidth: 1.6 * k)
            Drawn(path: w.fields[0]).stroke(Press.foil, lineWidth: 1.6 * k)
            Drawn(path: w.fields[1]).stroke(dress.hair.opacity(dress.night ? 0.55 : 1), lineWidth: 0.5)
            Drawn(path: w.fields[2]).stroke(dress.gold, lineWidth: 0.8 * k)
        }
        .accessibilityHidden(true)
    }
    /// Little ink: two lines that bend around a star in each corner, and as many of Najwa's orbits as the level has.
    private var lines: some View {
        let r = plan.outer.insetBy(dx: 3 * plan.k, dy: 3 * plan.k), k = plan.k
        func edge(_ d: CGFloat) -> Path {
            [CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY)].reduce(Path(r.insetBy(dx: d, dy: d))) { $0.subtracting(.circle($1, 22 * k + d)) }
        }
        var stars = Path(), rings = Path(), planets = Path()
        for x in [r.minX, r.maxX] { for y in [r.minY, r.maxY] { stars.addPath(.khatam(CGPoint(x: x + (x == r.minX ? 6 : -6) * k, y: y + (y == r.minY ? 6 : -6) * k), 8 * k)) } }
        for i in 0..<plan.level.rawValue {
            let q = (74 + 28 * CGFloat(i)) * k, a = [0.92, 0.42, 1.12, 0.62][i] as CGFloat
            for (x, way) in [(r.minX, CGFloat(1)), (r.maxX, -1)] {
                rings.addPath(.circle(CGPoint(x: x, y: r.minY), q))
                planets.addPath(.circle(CGPoint(x: x + way * q * cos(a), y: r.minY + q * sin(a)), 2.7 * k))
            }
        }
        let inside = Drawn(path: edge(4 * k))
        return ZStack {
            ZStack {
                Drawn(path: rings).fill(Press.leaf.opacity(0.035))
                Drawn(path: rings).stroke(Press.leaf.opacity(0.42), lineWidth: 0.6)
                Drawn(path: planets).fill(Press.gold)
            }
            .clipShape(inside)
            Drawn(path: edge(0)).stroke(Press.gold, lineWidth: 1.1 * k)
            inside.stroke(Press.leaf, lineWidth: 0.5)
            Drawn(path: stars).fill(Press.gold)
        }
        .accessibilityHidden(true)
    }
}

/// The ground of the open field, and the level's orbits on it: each a braid of hairlines with its planet, one more for every level.
private struct CertificateField: View {
    let plan: FramePlan, dress: Dress, centre: CGPoint
    /// The sheet of all four levels: its sentence stands higher.
    var whole = false
    var body: some View {
        ZStack {
            if dress.night { RadialGradient(colors: [Madar.emerald, Madar.deep, Madar.night], center: UnitPoint(x: 0.5, y: centre.y / plan.size.height), startRadius: 10, endRadius: plan.size.width * 0.62) }
            else if dress.look == .serene { Color.white }
            else { RadialGradient(colors: [Color(hex: 0xFEFDF7), Press.paper], center: .center, startRadius: 40, endRadius: plan.size.width * 0.62) }
            if dress.look != .serene {
                ZStack {
                    ForEach(0..<plan.level.rawValue, id: \.self) { i in
                        let r = radius(i), jade = i % 2 == 0, a = (wide ? Self.angles : whole ? Self.wholeAngles : Self.tallAngles)[i] * .pi / 180, at = CGPoint(x: centre.x + (r - 4.5) * sin(a), y: centre.y - (r - 4.5) * cos(a))
                        Drawn(path: Self.turned(centre, r, r - 9, 13 + 2 * i)).stroke((jade ? dress.hair : dress.gold).opacity(dress.night ? 0.30 : 0.40), lineWidth: 0.3)
                        Drawn(path: .circle(at, 5)).fill(dress.night ? Madar.deep : Press.ivory)
                        Drawn(path: .circle(at, 2.9)).fill(jade ? dress.hair : dress.gold)
                    }
                }
                .clipShape(Drawn(path: plan.woven.fields[2]))
            }
        }
        .accessibilityHidden(true)
    }
    private var wide: Bool { plan.size.width > plan.size.height }
    private func radius(_ i: Int) -> CGFloat { wide ? 158 + 50 * CGFloat(i) : 104 + 34 * CGFloat(i) }
    /// Where no words stand.
    private static let angles: [CGFloat] = [140, 297, 101, 263], tallAngles: [CGFloat] = [114, 297, 60, 331], wholeAngles: [CGFloat] = [90, 297, 60, 331]
    /// One ellipse turned many times, as banknotes are drawn.
    static func turned(_ c: CGPoint, _ a: CGFloat, _ b: CGFloat, _ n: Int) -> Path {
        var p = Path()
        let e = Path(ellipseIn: CGRect(x: -a, y: -b, width: a * 2, height: b * 2))
        for i in 0..<n { p.addPath(e, transform: CGAffineTransform(translationX: c.x, y: c.y).rotated(by: .pi * CGFloat(i) / CGFloat(n))) }
        return p
    }
}

/// A small star between two gold strokes that thin out like the end of a pen's line.
private struct Flourish: View {
    var width: CGFloat = 300
    var gold = Press.gold, bud = Press.leaf
    var body: some View {
        let c = CGPoint(x: width / 2, y: 5)
        var strokes = Path()
        for side in [-1, 1] as [CGFloat] {
            strokes.addLines([CGPoint(x: c.x + side * 24, y: c.y - 0.55), CGPoint(x: c.x + side * width / 2, y: c.y), CGPoint(x: c.x + side * 24, y: c.y + 0.55)])
            strokes.closeSubpath()
        }
        var buds = Path.khatam(CGPoint(x: c.x - 14, y: c.y), 2)
        buds.addPath(.khatam(CGPoint(x: c.x + 14, y: c.y), 2))
        return ZStack {
            Drawn(path: strokes).fill(gold)
            Drawn(path: buds).fill(bud)
            Drawn(path: .khatam(c, 5)).fill(gold)
        }
        .frame(width: width, height: 10).accessibilityHidden(true)
    }
}

// MARK: Pieces

/// Najwa's logo and name, as on every platform.
private struct Lockup: View {
    var light = false
    var size: CGFloat = 40
    var body: some View {
        HStack(spacing: size * 0.26) {
            RoundedRectangle(cornerRadius: size * 0.25, style: .continuous).fill(light ? AnyShapeStyle(Color.white.opacity(0.08)) : AnyShapeStyle(Madar.ink))
                .overlay { NajwaMark().fill(Madar.mint).frame(width: size * 0.75, height: size * 0.75) }
                .overlay { if light { RoundedRectangle(cornerRadius: size * 0.25, style: .continuous).strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6) } }
                .frame(width: size, height: size)
            VStack(alignment: .leading, spacing: size * 0.02) {
                brand
                Text(t: "cert_madar").press(Press.plain(size * 0.25, .medium)).foregroundStyle(light ? Madar.sage : Press.quiet)
            }
            .fixedSize()
        }
    }
    /// iPhone's own Arabic cannot be searched in a PDF, so there the name is drawn.
    @ViewBuilder private var brand: some View {
        let color = light ? Madar.ivory : Press.ink, font = UIFont.systemFont(ofSize: size * 0.52, weight: .bold)
        if Press.arabic {
            let b = InkLine.ink(T("system_brand"), font)
            InkLine(text: T("system_brand"), font: font, color: color, width: b.width + 1, height: size * 0.56, traced: true)
        } else { Text(t: "system_brand").font(.system(size: size * 0.52, weight: .bold)).foregroundStyle(color) }
    }
}

/// The level's place among the four, as stars filled up to it.
private struct LevelStars: View {
    let level: QuizLevel
    var size: CGFloat = 13
    var on = Press.gold, off = Press.gold.opacity(0.55)
    var body: some View {
        HStack(spacing: size * 0.42) {
            ForEach(QuizLevel.allCases) { l in
                let star = Drawn(path: .khatam(CGPoint(x: size / 2, y: size / 2), size / 2))
                ZStack { if l <= level { star.fill(on) } else { star.stroke(off, style: StrokeStyle(lineWidth: size * 0.055, lineJoin: .round)) } }.frame(width: size, height: size)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The percentage on Madar's orbit: a hundred fine marks, an arc for what was earned, and the planet where it ends.
private struct PercentRing: View {
    let result: QuizResult, prefs: Preferences
    var size: CGFloat = 112
    var light = false
    var body: some View {
        let share = CGFloat(min(max(result.percent, 0), 100)) / 100, c = CGPoint(x: size / 2, y: size / 2), r = size * 0.395
        let end = CGPoint(x: c.x + r * sin(share * 2 * .pi), y: c.y - r * cos(share * 2 * .pi))
        ZStack {
            Drawn(path: marks(c, 0..<100)).stroke(light ? Color.white.opacity(0.28) : Press.jade.opacity(0.30), lineWidth: size * 0.0045)
            Drawn(path: marks(c, 0..<result.percent)).stroke(light ? Press.dawn : Press.bronze, lineWidth: size * 0.0085)
            Drawn(path: .circle(c, r)).stroke(light ? Color.white.opacity(0.14) : Press.jade.opacity(0.13), lineWidth: size * 0.042)
            Drawn(path: arc(c, r, share)).stroke(light ? Madar.mint : Press.jade, style: StrokeStyle(lineWidth: size * 0.042, lineCap: .round))
            Drawn(path: .circle(end, size * 0.044)).fill(light ? Madar.deep : Press.ivory)
            Drawn(path: .circle(end, size * 0.030)).fill(light ? Press.dawn : Press.gold)
            VStack(spacing: 0) {
                Text(verbatim: ResultWords(result: result, prefs: prefs).percent).press(Press.plain(size * 0.235, .bold)).foregroundStyle(light ? Madar.ivory : Press.ink).lineLimit(1).minimumScaleFactor(0.6)
                Text(t: "cert_score").press(Press.plain(size * 0.085, .medium)).foregroundStyle(light ? Madar.sage : Press.quiet).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(width: size * 0.62)
        }
        .frame(width: size, height: size)
    }
    private func arc(_ c: CGPoint, _ r: CGFloat, _ share: CGFloat) -> Path {
        var p = Path()
        if share > 0 { p.addArc(center: c, radius: r, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * Double(share)), clockwise: false) }
        return p
    }
    private func marks(_ c: CGPoint, _ range: Range<Int>) -> Path {
        var p = Path()
        for i in range {
            let a = CGFloat(i) / 100 * 2 * .pi, far = size * (i % 25 == 0 ? 0.498 : i % 5 == 0 ? 0.485 : 0.474)
            p.move(to: CGPoint(x: c.x + size * 0.45 * sin(a), y: c.y - size * 0.45 * cos(a))); p.addLine(to: CGPoint(x: c.x + far * sin(a), y: c.y - far * cos(a)))
        }
        return p
    }
}

/// The seal: a pleated rosette around Najwa's mark, with the grade. Gold for a pass, green for having taken part. A hundred
/// beads run around it, lit as far as the result; from the third level on, the rays of a shamsa stand behind it.
private struct CertSeal: View {
    let paper: CertPaper
    var size: CGFloat = 124
    var body: some View {
        let c = CGPoint(x: size / 2, y: size / 2), r = size / 2, gold = paper.passed, level = paper.level.rawValue
        ZStack {
            tail(-1, c, r, gold); tail(1, c, r, gold)
            if gold, level > 2 {
                Drawn(path: .star(c, r * (level > 3 ? 1.17 : 1.14), r * 0.90, level > 3 ? 24 : 16)).fill(Press.foil)
                Drawn(path: .star(c, r * (level > 3 ? 1.17 : 1.14), r * 0.90, level > 3 ? 24 : 16)).stroke(Press.bronze.opacity(0.6), lineWidth: 0.35)
                if level > 3 { Drawn(path: jewels(c, r * 1.205, 24)).fill(paper.dress.gold) }
            }
            Drawn(path: .star(c, r, r * 0.925, 40)).fill(gold ? AnyShapeStyle(Press.foil) : AnyShapeStyle(Press.jade))
            Drawn(path: pleats(c, r * 0.94, r * 0.81)).stroke((gold ? Press.bronze : Madar.deep).opacity(0.55), lineWidth: 0.5)
            Drawn(path: .circle(c, r * 0.835)).fill(level > 1 ? AnyShapeStyle(Press.ground) : AnyShapeStyle(Press.ivory))
            Drawn(path: .circle(c, r * 0.80)).fill(Press.ivory)
            Drawn(path: .circle(c, r * 0.775)).stroke(gold ? Press.gold : Press.leaf, lineWidth: 0.5)
            Drawn(path: .circle(c, r * 0.745)).fill(Press.ground)
            Drawn(path: CertificateField.turned(c, r * 0.62, r * 0.44, 24)).stroke(Madar.mint.opacity(0.20), lineWidth: 0.3)
            Drawn(path: beads(c, r * 0.68, 0..<100)).fill(Color.white.opacity(0.22))
            Drawn(path: beads(c, r * 0.68, 0..<min(max(paper.percent, 0), 100))).fill(gold ? Press.dawn : Madar.mint)
            VStack(spacing: size * 0.012) {
                NajwaMark().fill(gold ? Press.dawn : Madar.mint).frame(width: size * 0.25, height: size * 0.25)
                InkLine(text: paper.seal, font: Press.name(T("cert_grade_good"), size * 0.27), color: Madar.ivory, width: size * 0.47, height: size * 0.155)
            }
            .offset(y: -size * 0.01)
        }
        .frame(width: size, height: size)
    }
    /// A ribbon's end, cut to a fork.
    private func tail(_ side: CGFloat, _ c: CGPoint, _ r: CGFloat, _ gold: Bool) -> some View {
        var p = Path()
        let w = r * 0.25, long = r * 1.36
        p.addLines([CGPoint(x: -w, y: 0), CGPoint(x: w, y: 0), CGPoint(x: w, y: long), CGPoint(x: 0, y: long - w * 0.8), CGPoint(x: -w, y: long)])
        p.closeSubpath()
        var edge = Path()
        for x in [-w * 0.68, w * 0.68] { edge.move(to: CGPoint(x: x, y: 0)); edge.addLine(to: CGPoint(x: x, y: long - w * 0.36)) }
        let turn = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: -side * 0.46)
        return ZStack {
            Drawn(path: p.applying(turn)).fill(gold ? Madar.emerald : Press.jade)
            Drawn(path: edge.applying(turn)).stroke(gold ? Press.gold : Madar.mint, lineWidth: 0.9)
        }
    }
    private func pleats(_ c: CGPoint, _ a: CGFloat, _ b: CGFloat) -> Path {
        var p = Path()
        for i in 0..<80 { let t = CGFloat(i) * .pi / 40; p.move(to: CGPoint(x: c.x + a * cos(t), y: c.y + a * sin(t))); p.addLine(to: CGPoint(x: c.x + b * cos(t), y: c.y + b * sin(t))) }
        return p
    }
    private func jewels(_ c: CGPoint, _ r: CGFloat, _ n: Int) -> Path {
        var p = Path()
        for i in 0..<n { let t = CGFloat(i) * 2 * .pi / CGFloat(n) - .pi / 2; p.addPath(.circle(CGPoint(x: c.x + r * cos(t), y: c.y + r * sin(t)), size * 0.008)) }
        return p
    }
    /// From the top, clockwise in every language.
    private func beads(_ c: CGPoint, _ r: CGFloat, _ range: Range<Int>) -> Path {
        var p = Path()
        for i in range { let t = CGFloat(i) * .pi / 50 - .pi / 2; p.addPath(.circle(CGPoint(x: c.x + r * cos(t), y: c.y + r * sin(t)), i % 25 == 0 ? size * 0.0105 : size * 0.0062)) }
        return p
    }
}

/// A plate with pointed ends that says the level, its stars on both sides.
private struct LevelPlate: View {
    let paper: CertPaper
    var width: CGFloat = 250, height: CGFloat = 24
    var body: some View {
        let filled = paper.passed && paper.look != .serene, star = height * 0.42
        ZStack {
            Drawn(path: plate(0)).fill(filled ? AnyShapeStyle(Press.ground) : AnyShapeStyle(Color.clear))
            Drawn(path: plate(0)).stroke(filled ? AnyShapeStyle(Press.foil) : AnyShapeStyle(paper.dress.gold), lineWidth: 0.9)
            Drawn(path: plate(2.6)).stroke((filled ? Press.dawn : paper.dress.gold).opacity(0.45), lineWidth: 0.4)
            HStack(spacing: height * 0.5) {
                stars(1...2, star, filled)
                Text(verbatim: paper.plate).press(Press.plain(height * 0.47, .semibold)).foregroundStyle(filled ? Madar.ivory : paper.dress.ink).lineLimit(1).minimumScaleFactor(0.6)
                stars(3...4, star, filled)
            }
            .padding(.horizontal, height)
        }
        .frame(width: width, height: height)
    }
    private func stars(_ range: ClosedRange<Int>, _ size: CGFloat, _ filled: Bool) -> some View {
        HStack(spacing: size * 0.45) {
            ForEach(Array(range), id: \.self) { i in
                let star = Drawn(path: .khatam(CGPoint(x: size / 2, y: size / 2), size / 2)), color = filled ? Press.dawn : paper.dress.gold
                ZStack { if i <= paper.stars { star.fill(color) } else { star.stroke(color.opacity(0.7), style: StrokeStyle(lineWidth: size * 0.06, lineJoin: .round)) } }.frame(width: size, height: size)
            }
        }
    }
    private func plate(_ d: CGFloat) -> Path {
        var p = Path()
        let h = height / 2 - d, x = d * 1.42
        p.addLines([CGPoint(x: x, y: height / 2), CGPoint(x: x + h, y: d), CGPoint(x: width - x - h, y: d), CGPoint(x: width - x, y: height / 2), CGPoint(x: width - x - h, y: height - d), CGPoint(x: x + h, y: height - d)])
        p.closeSubpath()
        return p
    }
}

/// How the words of every document are written.
private struct PaperWords {
    let prefs: Preferences
    /// On one line, and without the unseen marks that would turn its letters around.
    static func name(_ given: String) -> String {
        let seen = given.unicodeScalars.map { u -> UnicodeScalar in
            u.properties.generalCategory == .control || u.properties.isBidiControl ? " " : u
        }
        return String(String.UnicodeScalarView(seen)).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
    func number(_ n: Int) -> String { NajwaFormat.number(n, prefs) }
    /// With its sign where the language puts it: after the number, so on its left in Arabic; before it in Turkish.
    func percent(_ value: Int) -> String {
        let n = number(value)
        // Isolated, or the words around it would move its sign to the other side.
        let whole = Press.language.hasPrefix("tr") ? "%" + n : n + (NajwaFormat.arabicDigits(prefs.digits) ? "٪" : "%")
        return Press.direction == .leftToRight ? whole : (NajwaFormat.arabicDigits(prefs.digits) ? "\u{2067}" : "\u{2066}") + whole + "\u{2069}"
    }
    static func grade(_ g: QuizGrade) -> String { T("cert_grade_" + g.rawValue.lowercased()) }
    /// The words of the phone's language, then the digits chosen in Najwa. Arabic is written as documents write it, without commas.
    func date(_ day: Date, _ template: String, _ calendar: Calendar.Identifier = .gregorian) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: calendar); f.timeZone = prefs.city.timeZone
        var parts = Locale.Components(locale: .current)
        parts.numberingSystem = "latn"
        f.locale = Locale(components: parts)
        if calendar != .gregorian { f.eraSymbols = f.eraSymbols.map { _ in T("cert_era") } }
        if Press.arabic, template != "EEEE" { f.dateFormat = "d MMMM y G" } else { f.setLocalizedDateFormatFromTemplate(template) }
        return NajwaFormat.render(f.string(from: calendar == .gregorian ? day : NajwaFormat.hijriDay(day, zone: prefs.city.timeZone, offset: prefs.hijriOffset)), prefs.digits)
    }
    func hijri(_ d: Date) -> String { date(d, "dMMMMyG", .islamicUmmAlQura) }
    func gregorian(_ d: Date) -> String { date(d, "dMMMMy") }
    /// "حُرّرت يوم الخميس ١٥ رجب ١٤٤٨ هـ، الموافق ٢٤ ديسمبر ٢٠٢٦ م".
    /// "قسم القرآن", "القرآن، الفقه", "جميع الأقسام: …".
    static func about(_ t: [QuizTopic]) -> String {
        let names = t.map(\.title).joined(separator: Press.arabic || Press.nastaliq ? "، " : ", ")
        return t.isEmpty ? "" : t.count == 1 ? T("cert_subject_one", names) : t.count == QuizTopic.allCases.count ? T("cert_subjects_all", names) : names
    }
    /// The same in a few words, for one level among four.
    func brief(_ t: [QuizTopic]) -> String {
        t.count == QuizTopic.allCases.count ? T("quiz_topics_all") : t.count <= 2 ? Self.about(t) : T("cert_subjects_of", number(t.count), number(QuizTopic.allCases.count))
    }
    func issued(_ d: Date) -> String { T("cert_issued", date(d, "EEEE"), hijri(d), gregorian(d)) }
    /// A sentence with the facts in it set apart.
    func set(_ text: String, facts: [String], percent: String, size: CGFloat, color: Color) -> AttributedString {
        var s = AttributedString(text)
        for fact in facts where !fact.isEmpty {
            // The naskh has no Western digits of its own.
            let bold = fact == percent && Press.arabic && !NajwaFormat.arabicDigits(prefs.digits) ? Press.plain(size * 0.94, .bold) : Press.text(size, bold: true)
            if let r = s.range(of: fact) { s[r].font = Font(bold as CTFont); s[r].foregroundColor = color }
        }
        return s
    }
}

/// The words of a result, the same on both pages.
private struct ResultWords {
    let result: QuizResult, prefs: Preferences
    private var words: PaperWords { PaperWords(prefs: prefs) }
    var name: String { PaperWords.name(result.name) }
    var level: String { T("cert_level_\(result.level.rawValue)") }
    var percent: String { words.percent(result.percent) }
    var score: String { T("cert_right_of", NajwaFormat.number(result.right, prefs), NajwaFormat.number(result.total, prefs)) }
    var bothDates: String { words.hijri(result.day) + " · " + words.gregorian(result.day) }
}

/// Everything one certificate says, whether for one test or for all four levels.
private struct CertPaper {
    /// One of the four levels on the certificate for them all.
    struct Step: Identifiable { let id: Int, level: String, percent: String, date: String, about: String? }
    let passed: Bool, look: QuizLook, level: QuizLevel, stars: Int, percent: Int
    let title: String, opening: String, name: String, plate: String, seal: String
    let sentence: (_ size: CGFloat, _ color: Color) -> AttributedString
    let score: String, scoreLabel: String, detail: String
    let weekday: String, hijri: String, gregorian: String, issued: String, serial: String
    var steps: [Step] = []
    /// What the test was about: the names, and the sentence that holds them.
    var subjects: [String] = [], about = ""
    var dress: Dress { Dress(look: look) }

    init(_ r: QuizResult, _ prefs: Preferences) {
        let w = PaperWords(prefs: prefs), place = T("cert_at_level_\(r.level.rawValue)"), share = w.percent(r.percent), grade = PaperWords.grade(r.grade)
        passed = r.passed; look = r.look.flatMap(QuizLook.init) ?? .woven; level = r.level; stars = r.level.rawValue; percent = r.percent
        title = T(r.passed ? "cert_title_pass" : "cert_title_part"); opening = T(r.passed ? "cert_opening_pass" : "cert_opening_part"); name = PaperWords.name(r.name)
        // "المستوى ٣ من ٤".
        plate = T("cert_level_of", w.number(r.level.rawValue), w.number(QuizLevel.allCases.count))
        seal = r.passed ? grade : T("cert_took_part")
        let body = T(r.passed ? "cert_body_pass" : "cert_body_part", place, share, grade), facts = [place, share, r.passed ? grade : ""]
        sentence = { w.set(body, facts: facts, percent: share, size: $0, color: $1) }
        score = share; scoreLabel = T("cert_score"); detail = T("cert_right") + ": " + T("cert_right_of", w.number(r.right), w.number(r.total))
        weekday = w.date(r.day, "EEEE"); hijri = w.hijri(r.day); gregorian = w.gregorian(r.day); issued = w.issued(r.day); serial = r.serial
        subjects = r.subjects.map(\.title); about = PaperWords.about(r.subjects)
    }
    init(_ c: QuizCompletion, _ prefs: Preferences) {
        let w = PaperWords(prefs: prefs), share = w.percent(c.percent), grade = PaperWords.grade(c.grade)
        passed = true; look = c.look.flatMap(QuizLook.init) ?? .woven; level = .expert; stars = 4; percent = c.percent
        title = T("cert_title_all"); opening = T("cert_opening_pass"); name = PaperWords.name(c.name); plate = T("cert_all_levels"); seal = grade
        let body = T("cert_body_all", share, grade)
        sentence = { w.set(body, facts: [share, grade], percent: share, size: $0, color: $1) }
        score = share; scoreLabel = T("cert_average"); detail = T("cert_all_passed", w.number(c.steps.count), w.number(QuizLevel.allCases.count))
        weekday = w.date(c.day, "EEEE"); hijri = w.hijri(c.day); gregorian = w.gregorian(c.day); issued = w.issued(c.day); serial = c.serial
        steps = c.steps.map { Step(id: $0.level.rawValue, level: T("cert_level_\($0.level.rawValue)"), percent: w.percent($0.percent), date: w.gregorian($0.day), about: $0.subjects.map { w.brief($0.compactMap(QuizTopic.init)) }) }
    }
    /// For whoever listens: the whole certificate, in the order it is read.
    var spoken: String {
        ([title, plate, about, opening, name, String(sentence(17, .black).characters)] + steps.map { [$0.level, $0.percent, $0.about ?? "", $0.date].joined(separator: " ") } + [issued, T("cert_serial") + " " + serial, T("cert_honest")])
            .filter { !$0.isEmpty }.joined(separator: ". ").replacingOccurrences(of: "\n", with: " ")
    }
}

// MARK: The certificate

/// The measures of a sheet: A4 on its side to print and frame, or tall for messages.
private struct CertMeasure {
    var top: CGFloat, bottom: CGFloat, lockup: CGFloat, title: CGSize, plate: CGSize, opening: CGFloat, name: CGSize, sentence: CGSize, body: CGFloat, seal: CGFloat, foot: CGSize, small: CGFloat, centre: CGFloat
    static let a4 = CertMeasure(top: 58, bottom: 57, lockup: 32, title: CGSize(width: 500, height: 64), plate: CGSize(width: 268, height: 26), opening: 15, name: CGSize(width: 600, height: 56), sentence: CGSize(width: 580, height: 54), body: 17, seal: 118, foot: CGSize(width: 640, height: 118), small: 10.5, centre: 0.455)
    /// Room for the four levels between the sentence and the seal.
    func all(_ tall: Bool) -> CertMeasure {
        var m = self
        m.title.height *= tall ? 0.80 : 0.84; m.name.height *= tall ? 0.80 : 0.90; m.sentence.height *= tall ? 0.72 : 0.90; m.seal *= 0.80; m.foot.height *= 0.93; m.opening *= 0.94; m.body *= 0.95
        return m
    }
    /// Room for the subjects under the level, on one line or two.
    func named(_ two: Bool) -> CertMeasure {
        var m = self
        m.title.height *= two ? 0.84 : 0.90; m.name.height *= two ? 0.88 : 0.93; m.seal *= two ? 0.86 : 0.88; m.foot.height *= two ? 0.90 : 0.92
        return m
    }
    static let tall = CertMeasure(top: 38, bottom: 33, lockup: 28, title: CGSize(width: 300, height: 50), plate: CGSize(width: 216, height: 21), opening: 13, name: CGSize(width: 314, height: 46), sentence: CGSize(width: 292, height: 66), body: 14, seal: 104, foot: CGSize(width: 358, height: 104), small: 8.6, centre: 0.44)
}

/// One certificate on its sheet. Below sixty in a hundred it says, honestly, that the person took part.
private struct CertificateSheet: View {
    let paper: CertPaper
    var tall = false
    var body: some View {
        let size = tall ? Press.tall : Press.landscape, m = (tall ? CertMeasure.tall : .a4), plan = tall ? FramePlan.tall(paper.level) : .a4(paper.level), dress = paper.dress
        sheet(size, paper.steps.isEmpty ? (paper.subjects.isEmpty ? m : m.named(tall && paper.subjects.count > 5)) : m.all(tall), plan, dress)
    }
    private func sheet(_ size: CGSize, _ m: CertMeasure, _ plan: FramePlan, _ dress: Dress) -> some View {
        ZStack {
            CertificateField(plan: plan, dress: dress, centre: CGPoint(x: size.width / 2, y: size.height * m.centre), whole: !paper.steps.isEmpty)
            CertificateFrame(plan: plan, dress: dress)
            VStack(spacing: 0) {
                Lockup(light: dress.night, size: m.lockup).frame(height: m.lockup)
                gap(1.2)
                InkLine(text: paper.title, font: Press.title(m.title.height * 1.1), color: dress.ink, width: m.title.width, height: m.title.height, traced: Press.arabic)
                gap(1.2)
                LevelPlate(paper: paper, width: m.plate.width, height: m.plate.height)
                if !paper.subjects.isEmpty { gap(0.7); subjects(m) }
                gap(1)
                Text(verbatim: paper.opening).press(Press.text(m.opening)).foregroundStyle(dress.quiet).lineLimit(1).frame(height: m.opening * 1.5)
                gap(0.3)
                name(m)
                gap(0.6)
                Flourish(width: m.name.width * 0.5, gold: dress.gold, bud: dress.hair)
                gap(0.6)
                Text(paper.sentence(m.body, dress.fact)).press(Press.text(m.body)).foregroundStyle(dress.ink).multilineTextAlignment(.center).lineSpacing(Press.nastaliq ? m.body * 0.5 : 2).minimumScaleFactor(0.6)
                    .frame(width: m.sentence.width, height: m.sentence.height)
                if !paper.steps.isEmpty { gap(0.6); steps(m) }
                gap(1.4)
                foot(m)
                gap(1.4)
                Text(t: "cert_honest").press(Press.plain(tall ? 7.4 : 9)).foregroundStyle(dress.quiet).multilineTextAlignment(.center).lineLimit(tall ? 2 : 1).minimumScaleFactor(0.6).frame(width: tall ? 256 : 560, height: tall ? 21 : 13, alignment: .top)
            }
            .padding(.top, m.top).padding(.bottom, m.bottom)
        }
        .printed(size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(paper.spoken)
    }
    /// What the test was about, right under its level: each subject between two small golden stars.
    private func subjects(_ m: CertMeasure) -> some View {
        var line = AttributedString(""), star = AttributedString("  ✦  ")
        star.foregroundColor = paper.dress.gold; star.font = .system(size: m.small * 0.62)
        // Two even lines on the tall sheet, no star left hanging at the end of the first.
        let half = tall && paper.subjects.count > 5 ? (paper.subjects.count + 1) / 2 : -1
        for (i, name) in (paper.subjects.count == 1 ? [paper.about] : paper.subjects).enumerated() { if i > 0 { line += i == half ? AttributedString("\n") : star }; line += AttributedString(name) }
        return Text(line).press(Press.plain(m.small * 1.3, .semibold)).foregroundStyle(paper.dress.fact).multilineTextAlignment(.center)
            .lineLimit(tall && paper.subjects.count > 5 ? 2 : 1).minimumScaleFactor(0.6).lineSpacing(2)
            .frame(width: tall ? 300 : 620, height: m.small * (tall && paper.subjects.count > 5 ? 3.7 : 1.9))
    }
    /// The room left over is shared out, so nothing stands alone in a corner of it.
    private func gap(_ share: CGFloat) -> some View { Spacer(minLength: 1).frame(maxHeight: 11 * share) }

    /// The name is the hero of the page; without one, a dotted line waits for a pen.
    @ViewBuilder private func name(_ m: CertMeasure) -> some View {
        if paper.name.isEmpty {
            Drawn(path: { var p = Path(); p.move(to: CGPoint(x: 0, y: m.name.height * 0.74)); p.addLine(to: CGPoint(x: m.name.width * 0.7, y: m.name.height * 0.74)); return p }())
                .stroke(paper.dress.ink.opacity(0.7), style: StrokeStyle(lineWidth: 1.2, lineCap: .round, dash: [0.1, 4])).frame(width: m.name.width * 0.7, height: m.name.height)
        } else { InkLine(text: paper.name, font: Press.name(paper.name, m.name.height * 1.31), color: paper.dress.name, width: m.name.width, height: m.name.height) }
    }
    /// The seal between what was reached and when, each over its own gold line.
    private func foot(_ m: CertMeasure) -> some View {
        HStack(alignment: .center, spacing: 0) {
            column(m, lines: [paper.scoreLabel, paper.detail]) {
                Text(verbatim: paper.score).press(Press.plain(m.small * 3, .bold)).foregroundStyle(paper.dress.ink).lineLimit(1).minimumScaleFactor(0.5)
            }
            CertSeal(paper: paper, size: m.seal).frame(width: m.seal * 1.28).offset(y: paper.steps.isEmpty ? -m.seal * 0.05 : 0)
            column(m, lines: [T("cert_date")], serial: true) {
                VStack(spacing: 2) {
                    // Nastaliq needs the height of three lines for two.
                    if !Press.nastaliq { Text(verbatim: paper.weekday).press(Press.plain(m.small * 0.95, .medium)).foregroundStyle(paper.dress.quiet) }
                    Text(verbatim: paper.hijri).press(Press.plain(m.small * (Press.nastaliq ? 1.05 : 1.3), .semibold)).foregroundStyle(paper.dress.ink)
                    Text(verbatim: Press.nastaliq ? paper.weekday + "، " + paper.gregorian : paper.gregorian).press(Press.plain(m.small * 1.05, .medium)).foregroundStyle(paper.dress.ink)
                }
                .lineLimit(1).minimumScaleFactor(0.5)
            }
        }
        .frame(width: m.foot.width, height: m.foot.height)
    }
    private func column<V: View>(_ m: CertMeasure, lines: [String], serial: Bool = false, @ViewBuilder _ value: () -> V) -> some View {
        VStack(spacing: m.small * 0.5) {
            value().frame(height: m.small * 4.4, alignment: .bottom)
            Flourish(width: m.small * 12, gold: paper.dress.gold, bud: paper.dress.hair).scaleEffect(0.8)
            VStack(spacing: m.small * 0.28) {
                ForEach(lines, id: \.self) { Text(verbatim: $0).press(Press.plain(m.small * 0.95, .medium)).foregroundStyle(paper.dress.quiet) }
                if serial {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(t: "cert_serial").press(Press.plain(m.small * 0.86)).foregroundStyle(paper.dress.quiet)
                        Text(verbatim: paper.serial).font(.system(size: m.small * 0.8, weight: .semibold, design: .monospaced)).foregroundStyle(paper.dress.ink).environment(\.layoutDirection, .leftToRight)
                    }
                }
            }
            .lineLimit(1).minimumScaleFactor(0.5)
        }
        .frame(maxWidth: .infinity)
    }
    /// The four levels, each with its percentage and its day.
    private func steps(_ m: CertMeasure) -> some View {
        let columns = tall ? 2 : 4
        return VStack(spacing: 5) {
            ForEach(Array(stride(from: 0, to: paper.steps.count, by: columns)), id: \.self) { row in
                HStack(spacing: tall ? 8 : 12) { ForEach(paper.steps[row..<min(row + columns, paper.steps.count)]) { step($0, m) } }
            }
        }
        .frame(width: tall ? 330 : 640)
    }
    private func step(_ s: CertPaper.Step, _ m: CertMeasure) -> some View {
        let d: CGFloat = tall ? 22 : 27, dress = paper.dress
        return HStack(spacing: 7) {
            ZStack {
                Drawn(path: .khatam(CGPoint(x: d / 2, y: d / 2), d / 2)).fill(Press.foil)
                Drawn(path: .khatam(CGPoint(x: d / 2, y: d / 2), d * 0.40)).fill(Press.ground)
                Image(systemName: "checkmark").font(.system(size: d * 0.32, weight: .heavy)).foregroundStyle(Press.dawn)
            }
            .frame(width: d, height: d)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(verbatim: s.level).press(Press.plain(m.small, .semibold)).foregroundStyle(dress.ink)
                    Text(verbatim: s.percent).press(Press.plain(m.small, .bold)).foregroundStyle(dress.fact)
                }
                if let about = s.about, !about.isEmpty { Text(verbatim: about).press(Press.plain(m.small * 0.78, .medium)).foregroundStyle(dress.ink) }
                Text(verbatim: s.date).press(Press.plain(m.small * 0.78)).foregroundStyle(dress.quiet)
            }
            .lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9).frame(maxWidth: .infinity, minHeight: tall ? 32 : 40)
        // Its own ground, so no orbit runs through the words.
        .background { RoundedRectangle(cornerRadius: 7, style: .continuous).fill(dress.night ? Madar.deep : dress.look == .serene ? .white : Press.ivory) }
        .overlay { RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(dress.gold.opacity(0.55), lineWidth: 0.6) }
    }
}

/// The first sheet of a test's file.
struct QuizCertificatePage: View {
    let result: QuizResult
    let prefs: Preferences
    var body: some View { CertificateSheet(paper: CertPaper(result, prefs)) }
}

// MARK: The questions

/// A tick or a cross in a circle, so that right and wrong are told by the sign as well as by the colour.
private struct Verdict: View {
    let right: Bool, size: CGFloat
    var body: some View {
        let u = size / 12
        var sign = Path()
        if right { sign.addLines([CGPoint(x: 3.4 * u, y: 6.3 * u), CGPoint(x: 5.3 * u, y: 8.2 * u), CGPoint(x: 8.7 * u, y: 4.2 * u)]) }
        else { for (a, b) in [(4.1, 7.9), (7.9, 4.1)] { sign.move(to: CGPoint(x: a * u, y: 4.1 * u)); sign.addLine(to: CGPoint(x: b * u, y: 7.9 * u)) } }
        return ZStack {
            Circle().fill(right ? Press.jade : Press.coral)
            Drawn(path: sign).stroke(.white, style: StrokeStyle(lineWidth: 1.5 * u, lineCap: .round, lineJoin: .round))
        }
        .frame(width: size, height: size)
    }
}

/// How closely the questions are set: the size of the type, and which of them keep their teaching line.
private struct Density {
    enum Notes { case all, missed, none }
    let scale: CGFloat, notes: Notes
    static let all: [Density] = [.init(scale: 1.30, notes: .all), .init(scale: 1.22, notes: .all), .init(scale: 1.14, notes: .all), .init(scale: 1.07, notes: .all), .init(scale: 1, notes: .all), .init(scale: 0.94, notes: .all), .init(scale: 0.89, notes: .all),
                                 .init(scale: 0.94, notes: .missed), .init(scale: 0.89, notes: .missed), .init(scale: 0.92, notes: .none), .init(scale: 0.86, notes: .none), .init(scale: 0.80, notes: .none),
                                 .init(scale: 0.74, notes: .none), .init(scale: 0.68, notes: .none), .init(scale: 0.62, notes: .none), .init(scale: 0.55, notes: .none)]
}

/// One question of the test, always from right to left as it was asked.
private struct QuestionRow: View {
    let answer: QuizAnswer, number: Int, density: Density, prefs: Preferences
    var body: some View {
        let q = answer.question, s = density.scale
        HStack(alignment: .top, spacing: 9 * s) {
            ZStack {
                Drawn(path: .khatam(CGPoint(x: 11 * s, y: 11 * s), 11 * s)).fill(Press.ink)
                Text(verbatim: NajwaFormat.number(number, prefs)).press(Press.plain(9.5 * s, .bold)).foregroundStyle(Madar.ivory)
            }
            .frame(width: 22 * s, height: 22 * s)
            VStack(alignment: .leading, spacing: 3.6 * s) {
                if q.scripture == true {
                    // Verses need the whole width, so the source stands across from the question.
                    ViewThatFits(in: .horizontal) { HStack(alignment: .firstTextBaseline, spacing: 16 * s) { question; Spacer(minLength: 0); source }; VStack(alignment: .leading, spacing: 3 * s) { question; source } }
                } else { question }
                if let quote = q.quote { verse(quote, 14.5 * s).foregroundStyle(Press.jade) }
                if q.scripture == true {
                    VStack(alignment: .leading, spacing: 2 * s) { choices }
                } else {
                    // One line when it holds everything, the source at its far end; else as many as are needed.
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 16 * s) { choices; Spacer(minLength: 0); source }
                        VStack(alignment: .leading, spacing: 3 * s) { HStack(spacing: 16 * s) { choices }; source }
                        VStack(alignment: .leading, spacing: 3 * s) { choices; source }
                    }
                }
                if density.notes == .all || density.notes == .missed && !answer.right, !q.note.isEmpty {
                    Text(verbatim: q.note).press(Press.plain(9 * s, arabic: true)).foregroundStyle(Press.quiet).lineSpacing(1 * s)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .environment(\.layoutDirection, .rightToLeft)
    }
    private var question: some View { Text(verbatim: answer.question.text).press(Press.plain(11 * density.scale, .semibold, arabic: true)).foregroundStyle(Press.ink).padding(.top, 2.5 * density.scale) }
    /// The mushaf's script, whose line box is taller than its highest and lowest marks.
    private func verse(_ text: String, _ size: CGFloat) -> some View { Text(verbatim: text).font(Press.mushaf(size)).lineSpacing(size * 0.05).padding(.vertical, -size * 0.17) }
    /// Two texts, not one: a Latin label must not turn the Arabic source around.
    private var source: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5 * density.scale) {
            Text(t: "cert_source").press(Press.plain(8.6 * density.scale, .semibold)).foregroundStyle(Press.bronze).fixedSize()
            Text(verbatim: answer.question.source).press(Press.plain(8.6 * density.scale, .medium, arabic: true)).foregroundStyle(Press.quiet)
        }
    }
    @ViewBuilder private var choices: some View {
        let q = answer.question
        if let c = answer.chosen, q.options.indices.contains(c) { choice("cert_chosen", q.options[c], answer.right) } else { choice(nil, T("cert_none"), false) }
        if !answer.right, q.options.indices.contains(q.answer) { choice("cert_correct", q.options[q.answer], true) }
    }
    private func choice(_ key: String?, _ text: String, _ right: Bool) -> some View {
        let s = density.scale
        return HStack(alignment: .center, spacing: 4.5 * s) {
            Verdict(right: right, size: 10.5 * s)
            if let key { Text(t: key).press(Press.plain(8.6 * s)).foregroundStyle(Press.quiet).fixedSize() }
            Group {
                if answer.question.scripture == true && key != nil { verse(text, 13.5 * s) } else { Text(verbatim: text).press(Press.plain(10.4 * s, .semibold, arabic: key != nil || Press.arabic)) }
            }
            .foregroundStyle(right ? Press.jade : Press.coral)
        }
    }
}

private struct QuestionList: View {
    let answers: ArraySlice<QuizAnswer>, from: Int, density: Density, prefs: Preferences
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(answers.enumerated()), id: \.offset) { i, a in
                if i > 0 {
                    Spacer(minLength: 5 * density.scale).frame(maxHeight: 13)
                    Rectangle().fill(Press.line).frame(height: 0.6)
                    Spacer(minLength: 5 * density.scale).frame(maxHeight: 13)
                }
                QuestionRow(answer: a, number: from + i, density: density, prefs: prefs)
            }
            Spacer(minLength: 0)
        }
    }
}

/// The sheets that follow: every question as it was asked, what was chosen, what is right, and where it comes from.
struct QuizReviewPage: View {
    let result: QuizResult
    let answers: ArraySlice<QuizAnswer>
    /// The number of the first question on this sheet, from 1.
    let from: Int
    let page: Int, pages: Int
    let prefs: Preferences
    /// The setting shared by all the sheets of one test; without it this sheet finds its own.
    var density: Int? = nil

    private static let step: CGFloat = 555.0 / 27, room = CGSize(width: 511, height: 628)
    private static let sheet = CGRect(x: 20, y: 20, width: 555, height: 802), head = CGRect(x: 20, y: 20, width: 555, height: 104 + step)
    private static let strip = Lattice((0..<27).map { CGPoint(x: 20 + step * (CGFloat($0) + 0.5), y: 20 + 104 + step / 2) }, step: step, strap: 1.02)
    /// The first setting, from the most open, in which each of these sheets keeps to its height.
    @MainActor static func density(for sheets: [ArraySlice<QuizAnswer>], prefs: Preferences) -> Int {
        Density.all.indices.first { i in sheets.allSatisfy { height($0, i, prefs) <= room.height } } ?? Density.all.count - 1
    }
    @MainActor private static func height(_ a: ArraySlice<QuizAnswer>, _ i: Int, _ prefs: Preferences) -> CGFloat {
        let r = ImageRenderer(content: QuestionList(answers: a, from: 1, density: Density.all[i], prefs: prefs).frame(width: room.width).fixedSize().environment(\.dynamicTypeSize, .large).environment(\.legibilityWeight, .regular))
        r.scale = Press.fine
        var h = CGFloat.infinity
        r.render { size, _ in h = size.height }
        return h
    }

    var body: some View {
        let words = ResultWords(result: result, prefs: prefs)
        ZStack(alignment: .top) {
            if result.look == QuizLook.serene.rawValue { Color.white } else { Press.paper }
            header(words)
            Group {
                if let density { QuestionList(answers: answers, from: from, density: Density.all[min(max(density, 0), Density.all.count - 1)], prefs: prefs) } else {
                    ViewThatFits(in: .vertical) { ForEach(Density.all.indices, id: \.self) { QuestionList(answers: answers, from: from, density: Density.all[$0], prefs: prefs) } }
                }
            }
            .frame(width: Self.room.width, height: Self.room.height).padding(.top, Self.head.maxY + 14)
            footer.frame(width: Self.room.width).padding(.top, Self.sheet.maxY - 22)
            Drawn(path: Path(Self.sheet)).stroke(Press.foil, lineWidth: 1.2)
            Drawn(path: inside).stroke(Press.leaf, lineWidth: 0.4)
        }
        .printed(Press.portrait)
    }
    /// The fine line inside the frame, below the header.
    private var inside: Path {
        var p = Path()
        let r = Self.sheet.insetBy(dx: 3.4, dy: 3.4)
        p.addLines([CGPoint(x: r.minX, y: Self.head.maxY), CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.maxX, y: Self.head.maxY)])
        return p
    }
    private func header(_ words: ResultWords) -> some View {
        ZStack(alignment: .top) {
            ZStack {
                Press.ground
                Drawn(path: orbits).stroke(Madar.mint.opacity(0.10), lineWidth: 0.6)
                Drawn(path: Path(CGRect(x: 20, y: 124, width: 555, height: Self.step))).fill(Madar.night)
                Woven(lattice: Self.strip).clipShape(Drawn(path: Path(CGRect(x: 20, y: 124, width: 555, height: Self.step))))
            }
            .clipShape(Drawn(path: Path(Self.head)))
            Drawn(path: rules).stroke(Press.foil, lineWidth: 1.1)
            HStack(spacing: 12) {
                Lockup(light: true, size: 36).frame(width: 128, alignment: .leading)
                VStack(spacing: 4) {
                    Text(t: "cert_review").press(Press.plain(9.5, .medium)).foregroundStyle(Madar.sage).lineLimit(1).minimumScaleFactor(0.7)
                    if words.name.isEmpty { Text(t: "cert_name_of_test").font(.system(size: 19, weight: .bold)).foregroundStyle(Madar.ivory) }
                    else { InkLine(text: words.name, font: Press.name(words.name, 36), color: Madar.ivory, width: 235, height: 30) }
                    HStack(spacing: 7) {
                        LevelStars(level: result.level, size: 8.5, on: Press.dawn, off: Press.dawn.opacity(0.6))
                        Text(verbatim: words.level + " · " + words.score).press(Press.plain(9, .semibold)).foregroundStyle(Press.dawn)
                    }
                    if !result.subjects.isEmpty { Text(verbatim: PaperWords.about(result.subjects)).press(Press.plain(8, .medium)).foregroundStyle(Madar.ivory).lineLimit(1).minimumScaleFactor(0.6) }
                    Text(verbatim: words.bothDates).press(Press.plain(8)).foregroundStyle(Madar.sage).lineLimit(1).minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity)
                PercentRing(result: result, prefs: prefs, size: 82, light: true).frame(width: 128, alignment: .trailing)
            }
            .padding(.horizontal, 18).frame(width: 555, height: 104).padding(.top, 20)
        }
        .frame(maxHeight: .infinity, alignment: .top)
    }
    /// Gold above and below the band of stars.
    private var rules: Path {
        var p = Path()
        for y in [124, Self.head.maxY] { p.move(to: CGPoint(x: 20, y: y)); p.addLine(to: CGPoint(x: 575, y: y)) }
        return p
    }
    private var orbits: Path {
        var p = Path()
        for r in [90, 132, 178, 228] as [CGFloat] { p.addPath(.circle(CGPoint(x: Press.portrait.width / 2, y: 30), r)) }
        return p
    }
    private var footer: some View {
        HStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(t: "cert_serial")
                Text(verbatim: result.serial).font(.system(size: 7.5, weight: .semibold, design: .monospaced)).environment(\.layoutDirection, .leftToRight)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(t: "cert_name_of_test").fontWeight(.semibold).foregroundStyle(Press.jade)
            Text(verbatim: T("cert_page", NajwaFormat.number(page, prefs), NajwaFormat.number(pages, prefs))).frame(maxWidth: .infinity, alignment: .trailing)
        }
        .press(Press.plain(7.8)).foregroundStyle(Press.quiet).lineLimit(1)
    }
}

// MARK: The file

/// A certificate as it is kept: of one test, or of all four levels.
enum QuizDocument: Identifiable, Hashable {
    case test(QuizResult), all(QuizCompletion)
    var id: String { switch self { case .test(let r): r.id; case .all(let c): c.id } }
    var name: String { get { switch self { case .test(let r): r.name; case .all(let c): c.name } } set { switch self { case .test(var r): r.name = newValue; self = .test(r); case .all(var c): c.name = newValue; self = .all(c) } } }
    private var kept: String? { switch self { case .test(let r): r.look; case .all(let c): c.look } }
    var look: QuizLook? { get { kept.flatMap(QuizLook.init) } set { switch self { case .test(var r): r.look = newValue?.rawValue; self = .test(r); case .all(var c): c.look = newValue?.rawValue; self = .all(c) } } }
    var serial: String { switch self { case .test(let r): r.serial; case .all(let c): c.serial } }
    var day: Date { switch self { case .test(let r): r.day; case .all(let c): c.day } }
    var passed: Bool { if case .test(let r) = self { r.passed } else { true } }
    fileprivate func paper(_ prefs: Preferences) -> CertPaper { switch self { case .test(let r): CertPaper(r, prefs); case .all(let c): CertPaper(c, prefs) } }
    /// Its words, for whoever cannot see the picture.
    func spoken(_ prefs: Preferences) -> String { paper(prefs).spoken }
}

/// The certificate as a file to print, and as a picture to share.
enum QuizPDF {
    private static let perSheet = 10

    @MainActor static func file(_ r: QuizResult, prefs: Preferences) -> URL? { file(.test(r), prefs: prefs) }
    /// A PDF of real lines and letters: the certificate, then ten questions to a sheet. Locked while the phone is locked.
    @MainActor static func file(_ d: QuizDocument, prefs: Preferences) -> URL? {
        let data = NSMutableData(), paper = d.paper(prefs), title = paper.title + " · " + T("cert_name_of_test") + (paper.name.isEmpty ? "" : " · " + paper.name)
        let about = [kCGPDFContextTitle: title, kCGPDFContextCreator: T("system_brand"), kCGPDFContextAuthor: T("system_brand"), kCGPDFContextSubject: paper.serial] as CFDictionary
        guard let consumer = CGDataConsumer(data: data), let pdf = CGContext(consumer: consumer, mediaBox: nil, about) else { return nil }
        add(CertificateSheet(paper: paper), Press.landscape, paper.spoken, to: pdf)
        if case .test(let r) = d {
            let sheets = stride(from: 0, to: r.answers.count, by: perSheet).map { r.answers[$0..<min($0 + perSheet, r.answers.count)] }
            let density = QuizReviewPage.density(for: sheets, prefs: prefs), pages = sheets.count + 1
            for (i, a) in sheets.enumerated() { add(QuizReviewPage(result: r, answers: a, from: a.startIndex + 1, page: i + 2, pages: pages, prefs: prefs, density: density), Press.portrait, spoken(a, prefs), to: pdf) }
        }
        pdf.closePDF()
        return write(data as Data, fileName(d) + ".pdf")
    }
    /// The certificate alone, tall, for messages and social pages: a PNG that carries its own description.
    @MainActor static func picture(_ d: QuizDocument, prefs: Preferences) -> URL? {
        let paper = d.paper(prefs), out = NSMutableData()
        guard let image = image(d, prefs: prefs, tall: true)?.cgImage, let to = CGImageDestinationCreateWithData(out, UTType.png.identifier as CFString, 1, nil) else { return nil }
        let words = paper.spoken
        CGImageDestinationAddImage(to, image, [
            kCGImagePropertyPNGDictionary: [kCGImagePropertyPNGTitle: paper.title, kCGImagePropertyPNGDescription: words, kCGImagePropertyPNGAuthor: T("system_brand")],
            kCGImagePropertyIPTCDictionary: [kCGImagePropertyIPTCObjectName: paper.title, kCGImagePropertyIPTCCaptionAbstract: words],
        ] as CFDictionary)
        guard CGImageDestinationFinalize(to) else { return nil }
        return write(out as Data, fileName(d) + ".png")
    }
    @MainActor static func image(_ r: QuizResult, prefs: Preferences) -> UIImage? { image(.test(r), prefs: prefs) }
    /// For the screen as well: `width` pixels across.
    @MainActor static func image(_ d: QuizDocument, prefs: Preferences, tall: Bool = false, width: CGFloat? = nil) -> UIImage? {
        let renderer = ImageRenderer(content: CertificateSheet(paper: d.paper(prefs), tall: tall))
        renderer.scale = width.map { $0 / (tall ? Press.tall : Press.landscape).width } ?? 2.5; renderer.isOpaque = true
        return renderer.uiImage
    }
    private static func write(_ data: Data, _ name: String) -> URL? {
        let url = URL.temporaryDirectory.appending(path: name)
        return (try? data.write(to: url, options: [.atomic, .completeFileProtection])) == nil ? nil : url
    }
    /// Each sheet is tagged with its words in the order they are read, and with their language.
    @MainActor private static func add<V: View>(_ sheet: V, _ size: CGSize, _ words: String, to pdf: CGContext) {
        var box = CGRect(origin: .zero, size: size)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = Press.fine
        renderer.render { _, draw in
            pdf.beginPDFPage([kCGPDFContextMediaBox: Data(bytes: &box, count: MemoryLayout<CGRect>.size)] as CFDictionary)
            CGPDFContextBeginTag(pdf, .section, [CGPDFTagProperty.actualText: words, CGPDFTagProperty.alternativeText: words, CGPDFTagProperty.languageText: Press.language] as CFDictionary)
            draw(pdf)
            CGPDFContextEndTag(pdf)
            pdf.endPDFPage()
        }
    }
    private static func spoken(_ answers: ArraySlice<QuizAnswer>, _ prefs: Preferences) -> String {
        answers.enumerated().map { i, a in
            let q = a.question, chosen = a.chosen.flatMap { q.options.indices.contains($0) ? q.options[$0] : nil }
            return ["\(NajwaFormat.number(answers.startIndex + i + 1, prefs)). " + q.text, q.quote, T("cert_chosen") + ": " + (chosen ?? T("cert_none")), a.right ? nil : T("cert_correct") + ": " + q.options[q.answer], T("cert_source") + ": " + q.source, q.note]
                .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
        }.joined(separator: "\n\n")
    }
    /// "شهادة نجوى - متقدّم - الاسم": letters, digits and spaces only, and never longer than a file system takes.
    static func fileName(_ d: QuizDocument) -> String {
        let kind: String = switch d { case .test(let r): T(r.passed ? "cert_file_pass" : "cert_file_part") + " - " + T("cert_level_\(r.level.rawValue)"); case .all: T("cert_file_pass") + " - " + T("cert_all_levels") }
        let kept = String(String.UnicodeScalarView(PaperWords.name(d.name).unicodeScalars.map { CharacterSet.alphanumerics.contains($0) || $0 == "-" ? $0 : " " }))
        var clean = kept.split(separator: " ").joined(separator: " ")
        while clean.utf8.count > 140 { clean.removeLast() }
        return clean.isEmpty ? kind : kind + " - " + clean
    }
}
