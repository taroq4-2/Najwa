import AppIntents
import SwiftUI
import UIKit
import WidgetKit
import NajwaCore

// The changing adhkar in every shape of a widget. A dhikr is never cut: its size is chosen for the room there is, and
// `DhikrFace.fits` says when a shape has no room for it at a size that can be read.

// MARK: Script

/// Sets a dhikr in the chosen face: line room for the marks above and below, and the signs a face lacks taken from another.
struct DhikrScript {
    let font: LockFont
    init(font: LockFont) { self.font = font }
    /// The font for these words: one that lacks a sign of theirs (Al Nile has no dagger alef) would leave iOS to borrow it in the middle of a word,
    /// and the letters around it would come apart. Such words are set whole in Geeza, which has every sign.
    init(font: LockFont, for text: String) {
        self.font = font == .nile && text.unicodeScalars.contains { (0x0600...0x06FF).contains($0.value) && !Self.nile.contains($0) } ? .geeza : font
    }
    private static let nile: CharacterSet = UIFont(name: "AlNile", size: 20).map { CTFontCopyCharacterSet($0 as CTFont) as CharacterSet } ?? CharacterSet()
    /// What makes the faces look equally large beside one another.
    private var even: CGFloat { switch font { case .rounded, .plain, .serif: 1; case .naskh: 1.2; case .geeza: 1.1; case .damascus: 1.26; case .nile: 1.28 } }
    /// The height of a line for the size of its letters: enough for a shadda with its vowel above and a kasra below.
    private var pitch: CGFloat { switch font { case .rounded, .plain, .serif: 1.46; case .naskh: 1.5; case .geeza: 1.56; case .damascus: 1.38; case .nile: 1.6 } }

    /// How far the tallest marks rise over the first line, and the lowest fall under the last (measured on every dhikr in Najwa).
    private var over: CGFloat { switch font { case .rounded, .plain, .serif: 0.28; case .naskh: 0.2; case .geeza: 0.23; case .damascus: 0; case .nile: 0.18 } }
    private var under: CGFloat { font == .damascus ? 0.1 : 0.03 }

    private func face(_ size: CGFloat) -> UIFont {
        func system(_ d: UIFontDescriptor.SystemDesign) -> UIFont {
            let f = UIFont.systemFont(ofSize: size, weight: .medium)
            return f.fontDescriptor.withDesign(d).map { UIFont(descriptor: $0, size: size) } ?? f
        }
        func named(_ n: String) -> UIFont { UIFont(name: n, size: size) ?? .systemFont(ofSize: size) }
        switch font {
        case .rounded: return system(.rounded)
        case .plain: return system(.default)
        case .serif: return system(.serif)
        case .naskh: return named("KFGQPCHAFSUthmanicScript-Regula")
        case .geeza: return named("GeezaPro")
        case .damascus: return named("Damascus")
        case .nile: return named("AlNile")
        }
    }

    /// The mushaf's font draws a round sign in place of «،» and of letters that are not Arabic, and has no «آ» in one piece.
    func runs(_ text: String) -> [(text: String, borrowed: Bool)] {
        guard font == .naskh else { return [(text, false)] }
        // The same letter in its two parts, which the font joins as the mushaf does.
        let whole = text.replacingOccurrences(of: "\u{0622}", with: "\u{0627}\u{0653}")
        func arabic(_ s: Unicode.Scalar) -> Bool { (0x0600...0x06FF).contains(s.value) }
        func known(_ s: Unicode.Scalar) -> Bool {
            switch s.value { case 0x0621...0x063A, 0x0640...0x0657, 0x0660...0x0669, 0x0670, 0x0671, 0x06D6...0x06DE, 0x06E0...0x06E9, 0x06ED, 0x20, 0x0A, 0xA0: true; default: false }
        }
        // A word in Urdu or Persian is kept in one face, or its letters would not join.
        if whole.unicodeScalars.contains(where: { arabic($0) && !known($0) && $0.properties.isAlphabetic }) { return [(text, true)] }
        var out: [(text: String, borrowed: Bool)] = []
        for s in whole.unicodeScalars {
            let b = !known(s)
            if let last = out.last, last.borrowed == b { out[out.count - 1].text.unicodeScalars.append(s) } else { out.append((String(s), b)) }
        }
        return out
    }
    private func font(_ size: CGFloat, borrowed: Bool) -> UIFont { borrowed ? UIFont(name: "GeezaPro", size: size * 0.9) ?? .systemFont(ofSize: size) : face(size) }

    /// `size` is as the system's own face would be written.
    func text(_ s: String, _ size: CGFloat) -> Text {
        var out = AttributedString()
        for r in runs(s) {
            var part = AttributedString(r.text)
            part.swiftUI.font = Font(font(size * even, borrowed: r.borrowed) as CTFont)
            out += part
        }
        return Text(out).typesettingLanguage(Self.arabic)
    }
    /// Set as Arabic in every language of the app: beside Urdu iOS would write it in Nastaliq, whose lines slope and need another height.
    static let arabic = Locale.Language(languageCode: .arabic)
    private func written(_ r: (text: String, borrowed: Bool), _ size: CGFloat) -> NSMutableAttributedString {
        NSMutableAttributedString(string: r.text, attributes: [.font: font(size * even, borrowed: r.borrowed), NSAttributedString.Key(kCTLanguageAttributeName as String): "ar"])
    }
    func line(_ size: CGFloat) -> CGFloat { (size * even * pitch).rounded(.up) }
    func edges(_ size: CGFloat) -> EdgeInsets { EdgeInsets(top: size * even * over, leading: 0, bottom: size * even * under, trailing: 0) }
    private func height(_ lines: Int, _ size: CGFloat) -> CGFloat { CGFloat(lines) * line(size) + size * even * (over + under) }

    private func lines(_ s: String, _ size: CGFloat, _ width: CGFloat) -> Int {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = 100; style.maximumLineHeight = 100
        let whole = NSMutableAttributedString()
        for r in runs(s) { whole.append(written(r, size)) }
        whole.addAttribute(.paragraphStyle, value: style, range: NSRange(location: 0, length: whole.length))
        return max(Int((whole.boundingRect(with: CGSize(width: width, height: 100_000), options: [.usesLineFragmentOrigin], context: nil).height / 100).rounded()), 1)
    }
    /// The widest word, for a size of one point: no word is ever broken in two.
    private func widest(_ s: String) -> CGFloat {
        s.split(whereSeparator: \.isWhitespace).map { w in runs(String(w)).reduce(0) { $0 + written($1, 40).size().width } }.max().map { $0 / 40 } ?? 0
    }

    struct Fit: Equatable { var size: CGFloat, width: CGFloat, height: CGFloat, lines: Int }
    /// What was measured once is remembered: a page draws the same words many times, and a widget prepares two hours of them.
    private final class Kept { let fit: Fit?; init(_ f: Fit?) { fit = f } }
    private static let kept: NSCache<NSString, Kept> = { let c = NSCache<NSString, Kept>(); c.countLimit = 600; return c }()
    private func remember(_ key: String, _ make: () -> Fit?) -> Fit? {
        let k = (font.rawValue + key) as NSString
        if let old = Self.kept.object(forKey: k) { return old.fit }
        let new = make()
        Self.kept.setObject(Kept(new), forKey: k)
        return new
    }
    /// The largest size at which the whole dhikr stands in the room, up to `most`; nil when even `least` is too large.
    func fit(_ s: String, in room: CGSize, least: CGFloat, most: CGFloat) -> Fit? {
        remember("f\(room.width) \(room.height) \(least) \(most) " + s) { measured(s, room, least, most) }
    }
    private func measured(_ s: String, _ room: CGSize, _ least: CGFloat, _ most: CGFloat) -> Fit? {
        let width = room.width - 1
        guard width > 20, room.height > 8 else { return nil }
        let word = widest(s), top = word > 0 ? min(most, width / word) : most
        func stands(_ size: CGFloat) -> Bool { height(lines(s, size, width), size) <= room.height }
        guard top >= least, stands(least) else { return nil }
        var low = least, high = top
        if stands(top) { low = top } else { while high - low > 0.2 { let mid = (low + high) / 2; if stands(mid) { low = mid } else { high = mid } } }
        return laid(s, low, room.width)
    }
    /// The words at a size, in lines of like length: no word is left alone on the last.
    func laid(_ s: String, _ size: CGFloat, _ room: CGFloat) -> Fit {
        remember("l\(size) \(room) " + s) { balanced(s, size, room) } ?? balanced(s, size, room)
    }
    private func balanced(_ s: String, _ size: CGFloat, _ room: CGFloat) -> Fit {
        let n = lines(s, size, room - 1), word = widest(s) * size
        var low = room / 2, high = room
        if n > 1 { while high - low > 1 { let mid = (low + high) / 2; if lines(s, size, mid - 1) == n, word <= mid - 1 { high = mid } else { low = mid } } }
        return Fit(size: size, width: high.rounded(.up), height: height(n, size), lines: n)
    }
}

// MARK: Colours

/// The colours of the words on each paper, in the accent chosen for the adhkar or Najwa's own. Every pair reaches 4.5:1.
struct DhikrInk {
    let light: Bool
    var text: Color, soft: Color, mark: Color
    /// `bare`: no paper behind the words, as in StandBy, whose ground is black.
    static func resolve(_ plan: DhikrPlan, _ prefs: Preferences, _ scheme: ColorScheme, bare: Bool = false) -> DhikrInk {
        let accent = plan.accent ?? prefs.accent
        let night = DhikrInk(light: false, text: Madar.ivory, soft: Madar.ivory.opacity(0.84), mark: Color(hex: accent.dark))
        let day = DhikrInk(light: true, text: Madar.ink, soft: Madar.ink.opacity(0.84), mark: Color(hex: accent.light))
        if bare { return night }
        switch plan.paper {
        case .glass: return WidgetPalette.resolve(prefs.widgetTheme, scheme).light ? day : night
        case .deep: return night
        case .paper: return day
        // The gold of dawn asks for the deeper green by day, and for the brighter ivory by night.
        case .dawn: return scheme == .light ? DhikrInk(light: true, text: Madar.ink, soft: Madar.ink.opacity(0.88), mark: Color(hex: accent.light)) : DhikrInk(light: false, text: Madar.ivory, soft: Madar.ivory.opacity(0.95), mark: Madar.gold)
        }
    }
}

// MARK: Face

/// One dhikr in a widget's shape. `next` is the button that brings another, given by the widget with its intent
/// (its picture is `DhikrNextLabel`); it stands in the lower corner of the Home Screen sizes.
struct DhikrFace: View {
    @Environment(\.widgetFamily) private var environmentFamily
    let plan: DhikrPlan
    let dhikr: Dhikr
    let prefs: Preferences
    var family: WidgetFamily?
    var next: AnyView?
    /// How far it was counted, when it is one that is counted.
    var said: DhikrSaid?
    /// In a widget the words count at a touch and the heart keeps them; in a preview both are only drawn.
    var live = false

    var body: some View {
        switch family ?? environmentFamily {
        case .accessoryInline: Text(Self.inline(dhikr)).privacySensitive(secret)
        case .accessoryRectangular, .accessoryCircular: DhikrLockFace(plan: plan, dhikr: dhikr, prefs: prefs, said: said).privacySensitive(secret)
        case let f: DhikrHomeFace(plan: plan, dhikr: dhikr, prefs: prefs, shape: DhikrShape(f), next: next, said: said, live: live).privacySensitive(secret)
        }
    }
    /// The person's own words, when they asked Najwa to hide details.
    private var secret: Bool { prefs.hideDetails && plan.own.contains(dhikr.text) }

    // MARK: What fits

    /// Whether the whole dhikr can be read in this shape. Without a size it answers for the smallest iPhone's.
    static func fits(_ dhikr: Dhikr, _ family: WidgetFamily, plan: DhikrPlan = DhikrPlan(), size: CGSize? = nil) -> Bool {
        switch family {
        case .accessoryInline: return inlineFits(dhikr.text)
        case .accessoryRectangular: return DhikrLockFace.fit(plan, dhikr, size ?? CGSize(width: 157, height: 72)) != nil
        default:
            let shape = DhikrShape(family)
            return DhikrHomeFace.fit(plan, dhikr, shape, size ?? shape.smallest, foot: true, counts: plan.tap == .count) != nil
        }
    }
    /// The line over the clock holds about this much beside the date; it is written there in the system's own face.
    private static func inlineFits(_ s: String) -> Bool {
        s.count < 60 && !s.contains("\n") && NSAttributedString(string: s, attributes: [.font: UIFont.systemFont(ofSize: 17, weight: .semibold)]).size().width <= 200
    }
    private static let inlineAdhkar = Adhkar.shortDhikr.map(\.text).filter(inlineFits)
    /// The dhikr when the line holds it whole, or a short one that it does: still another each time.
    static func inline(_ dhikr: Dhikr) -> String {
        if inlineFits(dhikr.text) || inlineAdhkar.isEmpty { return dhikr.text }
        return inlineAdhkar[dhikr.text.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF } % inlineAdhkar.count]
    }

    /// The dhikr of this moment, or another of the plan's when this shape cannot hold it whole: as the widget itself chooses it.
    /// `skip` is how many times «next» was pressed today; `moment` is `DhikrDeck.moment(date, prefs)`.
    static func pick(_ date: Date, _ p: Preferences, _ family: WidgetFamily, skip: Int, moment: DhikrMoment?, size: CGSize? = nil) -> Dhikr {
        DhikrDeck.at(date, plan: p.dhikr, zone: p.city.timeZone, skip: skip, moment: moment) { fits($0, family, plan: p.dhikr, size: size) }
    }

    /// Where it is from and how often it is said; each part keeps its own direction.
    static func caption(_ plan: DhikrPlan, _ d: Dhikr) -> String {
        [plan.showSource ? d.source : "", d.count > 1 ? T("adhkar_times", NajwaFormat.number(d.count, SettingsStore.load())) : ""].filter { !$0.isEmpty }.map { "\u{2068}" + $0 + "\u{2069}" }.joined(separator: " · ")
    }
    static func spoken(_ d: Dhikr, _ plan: DhikrPlan) -> String { [d.text, caption(plan, d)].filter { !$0.isEmpty }.joined(separator: ", ") }
    /// The person's own words may be in any language.
    static func direction(_ s: String) -> LayoutDirection {
        guard let first = s.unicodeScalars.first(where: { $0.properties.isAlphabetic }) else { return .rightToLeft }
        return (0x0590...0x08FF).contains(first.value) || (0xFB1D...0xFEFF).contains(first.value) ? .rightToLeft : .leftToRight
    }
}

/// The words themselves, at the size chosen for the room.
private struct DhikrWords: View {
    let plan: DhikrPlan, dhikr: Dhikr, fit: DhikrScript.Fit?, room: CGSize
    var body: some View {
        let script = DhikrScript(font: plan.font, for: dhikr.text), way = DhikrFace.direction(dhikr.text), center = plan.align == .center
        // Asked for a shape that has no room, it is still shown whole, only smaller.
        let f = fit ?? script.fit(dhikr.text, in: room, least: 4, most: 12) ?? script.laid(dhikr.text, 6, room.width)
        script.text(dhikr.text, f.size)
            .lineHeight(.exact(points: script.line(f.size)))
            .multilineTextAlignment(center ? .center : .leading)
            .frame(width: f.width, alignment: center ? .center : .leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(script.edges(f.size))
            .frame(width: room.width, height: room.height, alignment: center ? .center : .leading)
            .environment(\.layoutDirection, way)
    }
}

/// White on the Lock Screen: the dhikr as large as the place allows, and its source where that costs it nothing.
private struct DhikrLockFace: View {
    let plan: DhikrPlan, dhikr: Dhikr, prefs: Preferences
    var said: DhikrSaid?
    private static let foot: CGFloat = 12
    static func fit(_ plan: DhikrPlan, _ d: Dhikr, _ room: CGSize) -> DhikrScript.Fit? {
        DhikrScript(font: plan.font, for: d.text).fit(d.text, in: room, least: 11, most: 24 * plan.scale)
    }
    var body: some View {
        GeometryReader { g in
            let caption = DhikrFace.caption(plan, dhikr), room = CGSize(width: g.size.width, height: g.size.height - Self.foot)
            let full = Self.fit(plan, dhikr, g.size), less = caption.isEmpty && !plan.showMark && said == nil ? nil : Self.fit(plan, dhikr, room)
            // The small line stays when the words keep nearly all their size, or are large anyway.
            let foot = less.map { l in said != nil || l.size >= 15 || l.size >= (full?.size ?? 0) * 0.93 } ?? false
            let fit = (foot ? less : full).map { smaller($0, foot ? room : g.size) }
            VStack(spacing: 0) {
                DhikrWords(plan: plan, dhikr: dhikr, fit: fit, room: foot ? room : g.size).widgetAccentable()
                if foot, let said { count(said) } else if foot {
                    HStack(spacing: 4) {
                        if plan.showMark { NajwaMark().frame(width: 8, height: 9.5) }
                        if !caption.isEmpty { Text(caption).font(.system(size: 9.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.6) }
                    }
                    .opacity(0.72).frame(height: Self.foot)
                    .frame(maxWidth: .infinity, alignment: plan.align == .center ? .center : .leading)
                    .environment(\.layoutDirection, DhikrFace.direction(dhikr.text))
                }
            }
        }
        .foregroundStyle(.white).typesettingLanguage(DhikrScript.arabic)
        .accessibilityElement(children: .ignore).accessibilityLabel(DhikrFace.spoken(dhikr, plan))
        .accessibilityValue(said.map { T("day_of_five", NajwaFormat.number($0.count, prefs), NajwaFormat.number($0.target, prefs)) } ?? "")
    }
    /// The count and its line, in place of the source: what the finger is waiting to see.
    private func count(_ s: DhikrSaid) -> some View {
        let n = { (v: Int) in NajwaFormat.number(v, prefs) }
        return HStack(spacing: 6) {
            if s.full { Image(systemName: "checkmark").font(.system(size: 9.5, weight: .bold)) }
            Text(T("day_of_five", n(s.count), n(s.target))).font(.system(size: 10.5, weight: .semibold)).monospacedDigit().lineLimit(1).fixedSize()
            StageBar(value: s.share, color: .white, track: .white.opacity(0.28), height: 3, dot: false).frame(maxWidth: 74)
        }
        .frame(height: Self.foot).frame(maxWidth: .infinity, alignment: plan.align == .center ? .center : .leading).widgetAccentable()
    }
    /// A smaller size asked for is felt in long adhkar too.
    private func smaller(_ f: DhikrScript.Fit, _ room: CGSize) -> DhikrScript.Fit {
        plan.scale >= 1 ? f : DhikrScript(font: plan.font, for: dhikr.text).laid(dhikr.text, max(f.size * plan.scale, 11), room.width)
    }
}

/// The measures of a Home Screen size.
struct DhikrShape {
    let family: WidgetFamily
    init(_ family: WidgetFamily) { self.family = family }
    var least: CGFloat { switch family { case .systemSmall: 11.5; case .systemMedium: 12.5; default: 14 } }
    var most: CGFloat { switch family { case .systemSmall: 21; case .systemMedium: 25; default: 44 } }
    var foot: CGFloat { switch family { case .systemSmall: 24; case .systemMedium: 26; default: 30 } }
    var gap: CGFloat { switch family { case .systemSmall: 4; case .systemMedium: 6; default: 12 } }
    /// Only the large size has room for the mark in its own place, on its orbit; when it counts, the ring stands there.
    func head(mark: Bool, counts: Bool) -> CGFloat { large ? counts ? 84 : mark ? 46 : 0 : 0 }
    var ring: CGFloat { switch family { case .systemSmall: 24; case .systemMedium: 26; default: 66 } }
    var large: Bool { family == .systemLarge || family == .systemExtraLarge }
    /// What is left of a widget inside the margins that iOS keeps around it on the Home Screen; the Lock Screen has none.
    static func inside(_ whole: CGSize, _ family: WidgetFamily) -> CGSize {
        [.accessoryInline, .accessoryCircular, .accessoryRectangular].contains(family) ? whole : CGSize(width: max(whole.width - 32, 0), height: max(whole.height - 32, 0))
    }
    /// Inside the margins iOS keeps around a widget, on the smallest iPhone.
    var smallest: CGSize { switch family { case .systemSmall: CGSize(width: 116, height: 116); case .systemMedium: CGSize(width: 289, height: 116); default: CGSize(width: 289, height: 292) } }
}

private struct DhikrHomeFace: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.showsWidgetContainerBackground) private var papered
    @Environment(\.layoutDirection) private var direction
    let plan: DhikrPlan, dhikr: Dhikr, prefs: Preferences, shape: DhikrShape
    var next: AnyView?
    var said: DhikrSaid?
    var live = false

    private static func room(_ plan: DhikrPlan, _ shape: DhikrShape, _ size: CGSize, foot: Bool, counts: Bool) -> CGSize {
        CGSize(width: size.width, height: size.height - (foot ? shape.foot + shape.gap : 0) - shape.head(mark: plan.showMark, counts: counts))
    }
    static func fit(_ plan: DhikrPlan, _ d: Dhikr, _ shape: DhikrShape, _ size: CGSize, foot: Bool, counts: Bool) -> DhikrScript.Fit? {
        let script = DhikrScript(font: plan.font, for: d.text), room = room(plan, shape, size, foot: foot, counts: counts)
        guard let f = script.fit(d.text, in: room, least: shape.least, most: shape.most * plan.scale) else { return nil }
        // A little air around the words, more or less of it with the size chosen, and never under what can be read.
        let size = max(min(f.size, f.size * 0.96 * plan.scale), shape.least)
        return f.size >= shape.most * plan.scale - 0.1 ? f : script.laid(d.text, size, room.width)
    }
    var body: some View {
        let ink = DhikrInk.resolve(plan, prefs, scheme, bare: !papered), source = plan.showSource ? dhikr.source : ""
        let foot = next != nil || !source.isEmpty || dhikr.count > 1 || (plan.showMark && !shape.large) || said != nil
        GeometryReader { g in
            let head = shape.head(mark: plan.showMark, counts: said != nil)
            VStack(spacing: 0) {
                if shape.large, let said { touch { DhikrRing(said: said, prefs: prefs, ink: ink, size: shape.ring) }.frame(height: shape.ring).padding(.bottom, head - shape.ring) }
                else if head > 0 { DhikrCrest(ink: ink).frame(height: 28).padding(.bottom, head - 28) }
                touch {
                    DhikrWords(plan: plan, dhikr: dhikr, fit: Self.fit(plan, dhikr, shape, g.size, foot: foot, counts: said != nil), room: Self.room(plan, shape, g.size, foot: foot, counts: said != nil))
                        .foregroundStyle(ink.text)
                        .accessibilityElement(children: .ignore).accessibilityLabel(DhikrFace.spoken(dhikr, plan))
                }
                if foot {
                    footer(ink, source).frame(height: shape.foot).padding(.top, shape.gap)
                        // Beside words set to one side, the small line begins where they begin.
                        .environment(\.layoutDirection, plan.align == .center ? direction : DhikrFace.direction(dhikr.text))
                }
            }
        }
        .onGlass(prefs, light: ink.light)
    }
    /// On the widget itself, one more at a touch.
    @ViewBuilder private func touch<V: View>(@ViewBuilder _ v: () -> V) -> some View {
        if live, said != nil { Button(intent: CountDhikrIntent(dhikr)) { v().contentShape(Rectangle()) }.buttonStyle(.plain) } else { v() }
    }
    /// Where there is room for a second finger.
    @ViewBuilder private func heart(_ ink: DhikrInk) -> some View {
        if next != nil, shape.family != .systemSmall {
            let on = plan.loves(dhikr)
            if live { Button(intent: LoveDhikrIntent(dhikr, on: !on)) { DhikrHeart(on: on, ink: ink) }.buttonStyle(.plain) } else { DhikrHeart(on: on, ink: ink) }
        }
    }

    @ViewBuilder private func footer(_ ink: DhikrInk, _ source: String) -> some View {
        let lone = shape.family == .systemSmall || next == nil, first: CGFloat = shape.large ? 0 : said != nil ? shape.ring : plan.showMark ? 12 : 0
        if plan.align == .center {
            // The two corners weigh the same, so that the source stands in the middle.
            let wide = lone ? shape.foot : max(first + (first > 0 ? 12 : 0) + 24, shape.foot)
            HStack(spacing: 6) {
                corner(.leading) { HStack(spacing: 12) { sign(ink); heart(ink) } }.frame(width: wide)
                caption(ink, source, .center).frame(maxWidth: .infinity)
                corner(.trailing) { next }.frame(width: wide)
            }
        } else {
            HStack(spacing: 7) {
                sign(ink)
                caption(ink, source, .leading).frame(maxWidth: .infinity, alignment: .leading)
                heart(ink).padding(.trailing, 6)
                next
            }
        }
    }
    /// Najwa's mark, or the ring in its place while a dhikr is counted.
    @ViewBuilder private func sign(_ ink: DhikrInk) -> some View {
        if !shape.large, let said { touch { DhikrRing(said: said, prefs: prefs, ink: ink, size: shape.ring) } }
        else if !shape.large, plan.showMark { leaf(ink) }
    }
    private func corner<V: View>(_ side: HorizontalAlignment, @ViewBuilder _ v: () -> V) -> some View { ZStack(alignment: Alignment(horizontal: side, vertical: .center)) { Color.clear; v() } }
    private func leaf(_ ink: DhikrInk) -> some View { NajwaMark().fill(ink.mark).frame(width: 12, height: 14.5).widgetAccentable().accessibilityHidden(true) }

    /// The count and the source side by side, else one over the other, else the source's first book; never a word cut short.
    private func caption(_ ink: DhikrInk, _ source: String, _ side: HorizontalAlignment) -> some View {
        let parts = source.components(separatedBy: " · "), size: CGFloat = shape.large ? 12 : 10.5, many = dhikr.count > 1
        func words(_ s: String, _ size: CGFloat) -> some View { Text(s).font(.system(size: size, weight: .medium)).lineLimit(1).fixedSize() }
        func row(_ s: String) -> some View {
            HStack(spacing: 6) {
                if side == .center { times(ink, size) }
                if !s.isEmpty { words(s, size) }
                if side != .center { times(ink, size) }
            }
        }
        return ViewThatFits(in: .horizontal) {
            row(source)
            if parts.count > 1 {
                if !many { VStack(alignment: side, spacing: 0) { ForEach(parts.prefix(2), id: \.self) { words($0, 9.5) } } }
                row(parts[0])
            }
            if many, !source.isEmpty {
                VStack(alignment: side, spacing: 0) {
                    words(timesText, 9.5).fontWeight(.semibold).foregroundStyle(ink.text)
                    words(parts[0], 9.5)
                }
            }
            if many { times(ink, size) } else { words(parts[0], 9) }
            Color.clear.frame(width: 0, height: 0)
        }
        .foregroundStyle(ink.soft).typesettingLanguage(DhikrScript.arabic).accessibilityHidden(true)
    }
    private var timesText: String { T("adhkar_times", NajwaFormat.number(dhikr.count, prefs)) }
    @ViewBuilder private func times(_ ink: DhikrInk, _ size: CGFloat) -> some View {
        if dhikr.count > 1 {
            Text(timesText).font(.system(size: size, weight: .semibold)).foregroundStyle(ink.text).lineLimit(1).fixedSize()
                .padding(.horizontal, 7).padding(.vertical, 2.5).background(ink.mark.opacity(ink.light ? 0.12 : 0.18), in: Capsule())
        }
    }
}

/// The mark at the top of its orbit.
private struct DhikrCrest: View {
    let ink: DhikrInk
    var body: some View {
        ZStack {
            Canvas { ctx, s in
                let r = s.width * 1.1, c = CGPoint(x: s.width / 2, y: r + s.height / 2), gap = 24 / r
                let fade = Gradient(stops: [.init(color: ink.mark.opacity(0), location: 0.12), .init(color: ink.mark.opacity(0.7), location: 0.5), .init(color: ink.mark.opacity(0), location: 0.88)])
                for (from, to) in [(-CGFloat.pi / 2 - 0.36, -CGFloat.pi / 2 - gap), (-CGFloat.pi / 2 + gap, -CGFloat.pi / 2 + 0.36)] {
                    var p = Path()
                    p.addArc(center: c, radius: r, startAngle: .radians(from), endAngle: .radians(to), clockwise: false)
                    ctx.stroke(p, with: .linearGradient(fade, startPoint: .zero, endPoint: CGPoint(x: s.width, y: 0)), lineWidth: 0.9)
                    let inner = from < -CGFloat.pi / 2 - gap ? to : from, dot = CGPoint(x: c.x + r * cos(inner), y: c.y + r * sin(inner))
                    ctx.fill(Path(ellipseIn: CGRect(x: dot.x - 1.6, y: dot.y - 1.6, width: 3.2, height: 3.2)), with: .color(ink.mark))
                }
            }
            NajwaMark().fill(ink.mark).frame(width: 18, height: 22)
        }
        .widgetAccentable().accessibilityHidden(true)
    }
}

/// The picture of the «next» button: `Button(intent: …) { DhikrNextLabel(plan:prefs:) }.buttonStyle(.plain)`.
struct DhikrNextLabel: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.showsWidgetContainerBackground) private var papered
    let plan: DhikrPlan, prefs: Preferences
    var body: some View {
        let ink = DhikrInk.resolve(plan, prefs, scheme, bare: !papered)
        Image(systemName: "chevron.forward").font(.system(size: 10.5, weight: .bold)).foregroundStyle(ink.mark)
            .frame(width: 24, height: 24).background(ink.mark.opacity(ink.light ? 0.10 : 0.16), in: Circle())
            // A finger's width, without moving anything.
            .padding(10).contentShape(Rectangle()).padding(-10)
            .accessibilityLabel(T("dhikr_next"))
    }
}

// MARK: Papers

/// What lies behind the adhkar on the Home Screen.
struct DhikrPaperView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetFamily) private var environmentFamily
    let plan: DhikrPlan
    let prefs: Preferences
    var spot = Spot()
    var family: WidgetFamily?
    var body: some View {
        let accent = plan.accent ?? prefs.accent, ink = DhikrInk.resolve(plan, prefs, scheme)
        ZStack {
            switch plan.paper {
            case .glass: glass(accent, ink)
            case .deep: deep(accent)
            case .paper: paper(accent)
            case .dawn: if ink.light { day(accent) } else { firstLight(accent) }
            }
        }
        .accessibilityHidden(true)
    }

    /// The same glass as Najwa's other widgets, in the colour chosen here.
    @ViewBuilder private func glass(_ accent: Accent, _ ink: DhikrInk) -> some View {
        let light = ink.light, strength = Double(min(max(prefs.widgetOpacity, 0), 100)) / 100
        if prefs.widgetGlass, let image = Wallpaper.load() { WallpaperPiece(family: family ?? environmentFamily, spot: spot, image: image) }
        else { light ? Color(hex: 0xF5F3EB) : Color(hex: 0x071715) }
        LinearGradient(colors: light ? [Color(hex: 0xFBFAF4), Color(hex: accent == .jade ? 0xE5ECDF : accent.dayStart)] : [accent.nightStart, accent.nightMid, accent.nightEnd].map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing).opacity(strength)
        (light ? Color.white : .black).opacity((1 - strength) * 0.34)
        OrbitBands(accent: ink.mark, light: light)
        LinearGradient(stops: [.init(color: .white.opacity(light ? 0.55 : 0.14), location: 0), .init(color: .white.opacity(light ? 0.12 : 0.03), location: 0.28), .init(color: .clear, location: 0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
            .opacity(0.5 + 0.5 * (1 - strength))
        lip(ink.mark, light)
    }

    /// Night, with the orbits and what travels on them.
    @ViewBuilder private func deep(_ accent: Accent) -> some View {
        LinearGradient(colors: [accent.nightStart, accent.nightMid, accent.nightEnd].map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
        DhikrOrbits(color: Color(hex: accent.dark), star: Madar.gold)
        lip(Color(hex: accent.dark), false)
    }

    /// Ivory with a frame of two fine lines and a rose made of nothing but orbits.
    @ViewBuilder private func paper(_ accent: Accent) -> some View {
        LinearGradient(colors: [Color(hex: 0xFBFAF4), Madar.paper, Color(hex: 0xF8EBD3)], startPoint: .topLeading, endPoint: .bottomTrailing)
        DhikrRose(color: Color(hex: accent.light)).opacity(0.13)
        ContainerRelativeShape().inset(by: 6).strokeBorder(Color(hex: 0xC8923A).opacity(0.55), lineWidth: 0.8)
        ContainerRelativeShape().inset(by: 8.5).strokeBorder(Color(hex: accent.light).opacity(0.28), lineWidth: 0.5)
    }

    /// The sun just over the horizon: gold below, the accent's pale sky above.
    @ViewBuilder private func day(_ accent: Accent) -> some View {
        let sky = accent == .gold ? Accent.jade : accent
        LinearGradient(stops: [.init(color: Color(hex: sky.dark), location: 0), .init(color: Color(hex: sky.dayStart), location: 0.42), .init(color: Color(hex: 0xF8EBD3), location: 0.72), .init(color: Madar.gold, location: 1.05)], startPoint: .top, endPoint: .bottom)
        DhikrSun(core: .white.opacity(0.75), ring: Color(hex: 0x8A5A14).opacity(0.20))
        lip(Madar.gold, true)
    }
    /// The first light under the night.
    @ViewBuilder private func firstLight(_ accent: Accent) -> some View {
        let sky = accent == .gold ? Accent.jade : accent
        LinearGradient(colors: [sky.nightEnd, sky.nightMid, sky.nightStart].map { Color(hex: $0) }, startPoint: .top, endPoint: .bottom)
        DhikrSun(core: Madar.gold.opacity(0.27), ring: Madar.gold.opacity(0.22))
        lip(Madar.gold, false)
    }

    private func lip(_ color: Color, _ light: Bool) -> some View {
        ContainerRelativeShape().strokeBorder(LinearGradient(colors: [.white.opacity(light ? 0.9 : 0.34), color.opacity(0.28), .white.opacity(light ? 0.35 : 0.08), color.opacity(0.34)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
    }
}

/// Wide orbits from the upper corner, each with a small light on its way.
private struct DhikrOrbits: View {
    @Environment(\.layoutDirection) private var direction
    let color: Color, star: Color
    var body: some View {
        Canvas { ctx, s in
            let rtl = direction == .rightToLeft, m = min(s.width, s.height), c = CGPoint(x: rtl ? -m * 0.05 : s.width + m * 0.05, y: -m * 0.08)
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - m, y: c.y - m, width: m * 2, height: m * 2)), with: .radialGradient(Gradient(colors: [color.opacity(0.22), color.opacity(0)]), center: c, startRadius: 0, endRadius: m))
            for (i, k) in [0.42, 0.72, 1.06, 1.46, 1.92].enumerated() {
                let r = m * k, box = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
                ctx.fill(Path(ellipseIn: box), with: .color(.white.opacity(0.016)))
                ctx.stroke(Path(ellipseIn: box), with: .color(color.opacity(0.22 - Double(i) * 0.034)), lineWidth: 0.8)
                // Only in the margin: beside a letter it would be read as one of its dots.
                let low = i % 2 == 1, y = low ? s.height - 8 : 8, reach = r * r - (y - c.y) * (y - c.y)
                guard reach > 0 else { continue }
                let x = c.x + (rtl ? 1 : -1) * reach.squareRoot(), d: CGFloat = low ? 1.8 : 1.5, tone = i == 2 ? star : color
                guard x > 22, x < s.width - 22 else { continue }
                ctx.fill(Path(ellipseIn: CGRect(x: x - d * 3, y: y - d * 3, width: d * 6, height: d * 6)), with: .radialGradient(Gradient(colors: [tone.opacity(0.35), .clear]), center: CGPoint(x: x, y: y), startRadius: 0, endRadius: d * 3))
                ctx.fill(Path(ellipseIn: CGRect(x: x - d, y: y - d, width: d * 2, height: d * 2)), with: .color(tone.opacity(0.85)))
            }
        }
    }
}

/// Circles turned about one point, as in the ornament of a mushaf's page, entering from a corner.
private struct DhikrRose: View {
    @Environment(\.layoutDirection) private var direction
    let color: Color
    var body: some View {
        Canvas { ctx, s in
            let m = min(s.width, s.height), c = CGPoint(x: direction == .rightToLeft ? 0 : s.width, y: 0)
            for (reach, r) in [(0.27, 0.27), (0.40, 0.20)] as [(CGFloat, CGFloat)] {
                for i in 0..<24 {
                    let a = CGFloat(i) * .pi / 12, p = CGPoint(x: c.x + cos(a) * m * reach, y: c.y + sin(a) * m * reach)
                    ctx.stroke(Path(ellipseIn: CGRect(x: p.x - m * r, y: p.y - m * r, width: m * r * 2, height: m * r * 2)), with: .color(color), lineWidth: 0.6)
                }
            }
            for k in [0.62, 0.66] as [CGFloat] { ctx.stroke(Path(ellipseIn: CGRect(x: c.x - m * k, y: c.y - m * k, width: m * k * 2, height: m * k * 2)), with: .color(color), lineWidth: 0.6) }
        }
    }
}

/// A light under the lower edge, and the orbits it opens above it.
private struct DhikrSun: View {
    let core: Color, ring: Color
    var body: some View {
        Canvas { ctx, s in
            let c = CGPoint(x: s.width / 2, y: s.height * 1.12), m = max(s.width * 0.62, s.height * 0.7)
            ctx.fill(Path(CGRect(origin: .zero, size: s)), with: .radialGradient(Gradient(colors: [core, core.opacity(0)]), center: c, startRadius: 0, endRadius: m))
            for (i, k) in [0.42, 0.66, 0.94, 1.26].enumerated() {
                let r = m * k
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(ring.opacity(1 - Double(i) * 0.24)), lineWidth: 0.8)
            }
        }
    }
}

extension DhikrFont {
    /// The words in this script. The mushaf's own font draws a round sign in place of «،» and has no «آ» in one piece: those are borrowed.
    static func text(_ s: String, _ f: ArabicFont, _ size: CGFloat) -> Text {
        guard f == .naskh else { return Text(s).font(font(f, size)) }
        var out = AttributedString()
        for run in DhikrScript(font: .naskh).runs(s) {
            var part = AttributedString(run.text)
            part.swiftUI.font = run.borrowed ? .custom("GeezaPro", size: size * 0.8) : font(f, size)
            out += part
        }
        return Text(out)
    }
}
