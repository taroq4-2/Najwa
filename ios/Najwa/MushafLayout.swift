import UIKit
import SwiftUI
import NajwaCore

/// Reading colours: paper, night, the app's own light or dark, or two colours of your choice.
struct ReadingPalette: Equatable {
    let page: UIColor, ink: UIColor, muted: UIColor, marker: UIColor, frame: UIColor
    /// Tajweed rules the person has turned off.
    var off: Set<String> = []
    var dark: Bool { page.luminance < 0.4 }

    static func resolve(_ p: Preferences, _ scheme: ColorScheme) -> ReadingPalette {
        var r = base(p, scheme)
        r.off = p.tajweedOff
        return r
    }
    private static func base(_ p: Preferences, _ scheme: ColorScheme) -> ReadingPalette {
        switch p.readingMode {
        case .system: scheme == .dark ? night : paper
        case .paper: paper
        case .night: night
        case .custom: custom(UIColor(hex: p.readingBackground), UIColor(hex: p.readingText))
        }
    }
    static let paper = ReadingPalette(page: UIColor(hex: 0xFBF6EA), ink: UIColor(hex: 0x2B2219), muted: UIColor(hex: 0x7B6B57), marker: UIColor(hex: 0x9C6E35), frame: UIColor(hex: 0xE3D5B8))
    static let night = ReadingPalette(page: UIColor(hex: 0x14120F), ink: UIColor(hex: 0xE6DCC8), muted: UIColor(hex: 0xA39682), marker: UIColor(hex: 0xC4A06A), frame: UIColor(hex: 0x3A342C))
    static func custom(_ page: UIColor, _ ink: UIColor) -> ReadingPalette {
        let dark = page.luminance < 0.4
        return ReadingPalette(page: page, ink: ink, muted: ink.mixed(page, 0.3), marker: UIColor(hex: dark ? 0xD2AE72 : 0x94672E), frame: ink.mixed(page, 0.82))
    }
    /// Background and text choices of the custom mode.
    static let pages: [UInt32] = [0xFFFFFF, 0xFBF6EA, 0xF3E7C9, 0xEAF3EC, 0xE8EEF6, 0xF6E9EE, 0x2A2A2A, 0x1F1C18, 0x0E2A22, 0x0F1C2E, 0x000000]
    static let inks: [UInt32] = [0x111111, 0x2B2219, 0x12362A, 0x14233A, 0x4A2A12, 0xFFFFFF, 0xE6DCC8, 0xEAD9A8, 0xCFEBDD, 0xD6E4F5]

    func color(_ rule: Tajweed.Rule) -> UIColor {
        switch rule {
        case .silent: ink.mixed(page, 0.55)
        case .nasal: UIColor(hex: dark ? 0x6FD39C : 0x13874F)
        case .madd: UIColor(hex: dark ? 0xF2857B : 0xC62F33)
        case .qalqalah: UIColor(hex: dark ? 0x7FB8F2 : 0x1E64B4)
        }
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
    var rgb: (CGFloat, CGFloat, CGFloat) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return (r, g, b)
    }
    var luminance: CGFloat {
        func c(_ v: CGFloat) -> CGFloat { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let (r, g, b) = rgb
        return 0.2126 * c(r) + 0.7152 * c(g) + 0.0722 * c(b)
    }
    func mixed(_ other: UIColor, _ t: CGFloat) -> UIColor {
        let (r, g, b) = rgb, (x, y, z) = other.rgb
        return UIColor(red: r + (x - r) * t, green: g + (y - g) * t, blue: b + (z - b) * t, alpha: 1)
    }
    static func contrast(_ a: UIColor, _ b: UIColor) -> CGFloat {
        let l1 = a.luminance, l2 = b.luminance
        return (max(l1, l2) + 0.05) / (min(l1, l2) + 0.05)
    }
}

enum MushafFont {
    static let name = "KFGQPCHAFSUthmanicScript-Regula"
    static func font(_ size: CGFloat) -> UIFont { UIFont(name: name, size: size) ?? UIFont.systemFont(ofSize: size) }
}

/// Pages laid out once and kept. Fitting a page's words to its fifteen lines is the slow part of turning a page, so the
/// neighbours of the page being read are laid out in the background before a hand turns to them.
final class MushafLayoutCache: @unchecked Sendable {
    static let shared = MushafLayoutCache()
    private struct Key: Hashable { let page: Int, width: CGFloat, height: CGFloat }
    private let lock = NSLock()
    private var store: [Key: MushafPageLayout] = [:]
    private var order: [Key] = []
    private var busy: Set<Key> = []
    private let queue = DispatchQueue(label: "org.najwa.mushaf.layout", qos: .userInitiated)

    func layout(_ m: Mushaf, page: Int, size: CGSize) -> MushafPageLayout {
        let k = Key(page: page, width: size.width, height: size.height)
        lock.lock(); let kept = store[k]; lock.unlock()
        if let kept { return kept }
        let made = MushafPageLayout.make(m, page: page, size: size)
        keep(k, made)
        return made
    }
    func prefetch(_ m: Mushaf, around page: Int, size: CGSize) {
        for p in [page + 1, page - 1, page + 2, page - 2] where (1...Mushaf.pages).contains(p) {
            let k = Key(page: p, width: size.width, height: size.height)
            lock.lock(); let skip = store[k] != nil || busy.contains(k); if !skip { busy.insert(k) }; lock.unlock()
            if skip { continue }
            queue.async { [self] in keep(k, MushafPageLayout.make(m, page: p, size: size)) }
        }
    }
    private func keep(_ k: Key, _ l: MushafPageLayout) {
        lock.lock(); defer { lock.unlock() }
        busy.remove(k)
        guard store[k] == nil else { return }
        store[k] = l; order.append(k)
        // A few dozen pages: the ones near, at the sizes in use.
        if order.count > 48 { store[order.removeFirst()] = nil }
    }
}

/// Lays out a mushaf page as the Android app does: fifteen lines, a surah heading and the basmalah each taking one,
/// and every text line filled to the full width. Pages start and end at the same verses as the Madinah mushaf;
/// how words fall on the lines is worked out here. The Complex's text itself is never changed.
struct MushafPageLayout {
    struct Word { let text: String, verse: Int, isLast: Bool, width: CGFloat }
    enum Row { case heading(Int), basmalah, line([Word]) }
    let rows: [Row]
    let fontSize: CGFloat
    let space: CGFloat

    static let lines = 15
    static func verseMark(_ aya: Int) -> String { "\u{06DD}" + Mushaf.arabicDigits(aya) }

    /// Pause marks written as separate words belong to the word before them; the hizb sign to the word after.
    static func tokens(_ text: String) -> [String] {
        var out: [String] = [], carry: String?
        for w in text.split(separator: " ").map(String.init) {
            if w == "\u{06DE}" { carry = w; continue }
            if !out.isEmpty && w.unicodeScalars.allSatisfy({ (0x06D6...0x06ED).contains($0.value) }) { out[out.count - 1] += " " + w; continue }
            out.append(carry.map { $0 + " " + w } ?? w)
            carry = nil
        }
        if let carry { out.append(carry) }
        return out
    }

    private struct Segment { let surah: Int, opens: Bool; var words: [(String, Int, Bool)] }
    /// The page's words, parted where a surah opens.
    private static func segments(_ m: Mushaf, _ page: Int) -> [Segment] {
        var segments: [Segment] = []
        let base = m.firstIndex(page)
        for (n, v) in m.page(page).enumerated() {
            var t = tokens(v.text)
            if !t.isEmpty { t[t.count - 1] += " " + verseMark(v.aya) }
            let words = t.enumerated().map { ($0.element, base + n, $0.offset == t.count - 1) }
            if segments.isEmpty || v.aya == 1 { segments.append(Segment(surah: v.sura, opens: v.aya == 1, words: words)) }
            else { segments[segments.count - 1].words += words }
        }
        return segments
    }
    private static let reference: CGFloat = 40
    /// Words and their widths at the reference size, which do not change with the zoom.
    nonisolated(unsafe) private static var measured: [Int: ([Segment], [[CGFloat]], CGFloat)] = [:]
    private static func measure(_ m: Mushaf, _ page: Int) -> ([Segment], [[CGFloat]], CGFloat) {
        if let c = measured[page] { return c }
        let font = MushafFont.font(reference), segments = segments(m, page)
        let c = (segments, segments.map { $0.words.map { width($0.0, font) } }, width(" ", font) * 1.1)
        if measured.count > 12 { measured = [:] }
        measured[page] = c
        return c
    }
    /// The same letter size on every page at the largest zoom: three ordinary words still fit on a line.
    private static let threeWords: CGFloat = width("بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ", MushafFont.font(reference)) * 1.18
    private static func width(_ s: String, _ font: UIFont) -> CGFloat { (s as NSString).size(withAttributes: [.font: font]).width }

    /// The same page in larger letters: as many lines as it takes, each filled to the full width.
    static func enlarged(_ m: Mushaf, page: Int, width block: CGFloat, fontSize: CGFloat) -> MushafPageLayout {
        let (segments, widths, space) = measure(m, page)
        // The longest word still fits on a line, and a line holds three words at least, the same on every page.
        let widest = widths.flatMap { $0 }.max() ?? 1
        let scale = min(fontSize / reference, block / max(widest, 1), block / max(threeWords, 1)), cap = block / scale
        var rows: [Row] = []
        for (i, s) in segments.enumerated() {
            if s.opens { rows.append(.heading(s.surah)); if s.surah != 1 && s.surah != 9 { rows.append(.basmalah) } }
            let natural = widths[i].reduce(0, +) + space * CGFloat(max(s.words.count - 1, 0))
            var lines = min(max(Int(ceil(natural / cap)), 1), max(s.words.count, 1)), broken: [Range<Int>]?
            while broken == nil && lines <= s.words.count { broken = breakLines(widths[i], space, lines, cap + 0.5, lone: true); lines += 1 }
            for r in broken ?? [] { rows.append(.line(r.map { k in Word(text: s.words[k].0, verse: s.words[k].1, isLast: s.words[k].2, width: widths[i][k] * scale) })) }
        }
        return MushafPageLayout(rows: rows, fontSize: reference * scale, space: space * scale)
    }

    static func make(_ m: Mushaf, page: Int, size: CGSize) -> MushafPageLayout {
        let segments = segments(m, page), compact = page <= 2
        func furniture(_ s: Segment) -> Int { !s.opens ? 0 : (s.surah == 1 || s.surah == 9) ? 1 : 2 }
        let font = MushafFont.font(reference), space = width(" ", font) * 1.1
        let widths = segments.map { $0.words.map { width($0.0, font) } }
        let natural = zip(segments, widths).map { s, w in w.reduce(0, +) + space * CGFloat(max(s.words.count - 1, 0)) }
        let used = segments.reduce(0) { $0 + furniture($1) }
        let block = compact ? size.width * 0.84 : size.width
        let lineHeight = size.height / CGFloat(compact ? 11 : lines)
        let maxScale = lineHeight / (reference * 1.62)
        let total = natural.reduce(0, +) + space * CGFloat(segments.count)
        var scale = compact ? maxScale : min(maxScale, block * CGFloat(lines - used) * 0.965 / max(total, 1))
        for _ in 0..<60 {
            let cap = block / scale
            let counts = compact ? natural.enumerated().map { min(max(Int(ceil($1 / (cap * 0.94))), 1), segments[$0].words.count) }
                : allocate(natural, segments.map { $0.words.count }, lines - used)
            let broken = segments.indices.map { breakLines(widths[$0], space, counts[$0], cap) }
            if broken.allSatisfy({ $0 != nil }) {
                var rows: [Row] = []
                for (i, s) in segments.enumerated() {
                    if s.opens { rows.append(.heading(s.surah)); if furniture(s) == 2 { rows.append(.basmalah) } }
                    for r in broken[i]! {
                        rows.append(.line(r.map { k in Word(text: s.words[k].0, verse: s.words[k].1, isLast: s.words[k].2, width: widths[i][k] * scale) }))
                    }
                }
                // The first pages may take more rows than planned: smaller letters, never lines into one another.
                if compact, reference * scale * 1.62 > size.height / CGFloat(max(rows.count + 2, 11)) + 0.01 { scale *= 0.97; continue }
                return MushafPageLayout(rows: rows, fontSize: reference * scale, space: space * scale)
            }
            scale *= 0.97
        }
        return MushafPageLayout(rows: [], fontSize: reference * scale, space: space * scale)
    }

    /// Text lines per segment in proportion to its text.
    static func allocate(_ natural: [CGFloat], _ words: [Int], _ lines: Int) -> [Int] {
        let total = max(natural.reduce(0, +), 1), available = max(lines, natural.count)
        let exact = natural.map { $0 / total * CGFloat(available) }
        var out = exact.enumerated().map { min(max(Int($1), 1), words[$0]) }
        var left = available - out.reduce(0, +)
        let order = exact.indices.sorted { exact[$0] - floor(exact[$0]) > exact[$1] - floor(exact[$1]) }
        while left > 0 && order.contains(where: { out[$0] < words[$0] }) {
            for i in order where left > 0 && out[i] < words[i] { out[i] += 1; left -= 1 }
        }
        while out.reduce(0, +) > available, let i = out.indices.max(by: { out[$0] < out[$1] }), out[i] > 1 { out[i] -= 1 }
        return out
    }

    /// Splits words into exactly `lines` lines no wider than `cap`, as evenly as possible (least squares of the slack).
    /// `lone`: a line of one word is avoided while there are more words than lines (it cannot be stretched).
    static func breakLines(_ widths: [CGFloat], _ space: CGFloat, _ lines: Int, _ cap: CGFloat, lone: Bool = false) -> [Range<Int>]? {
        let n = widths.count, l = min(max(lines, 1), n)
        guard n > 0 else { return [] }
        var prefix = [CGFloat](repeating: 0, count: n + 1)
        for (i, w) in widths.enumerated() { prefix[i + 1] = prefix[i] + w }
        var cost = [[CGFloat]](repeating: [CGFloat](repeating: .infinity, count: n + 1), count: l + 1)
        var from = [[Int]](repeating: [Int](repeating: 0, count: n + 1), count: l + 1)
        cost[0][0] = 0
        for k in 1...l {
            for j in k...(n - (l - k)) {
                var i = j - 1
                while i >= k - 1 {
                    let w = prefix[j] - prefix[i] + space * CGFloat(j - i - 1)
                    if w > cap { break }
                    if cost[k - 1][i] < .infinity {
                        let c = cost[k - 1][i] + (cap - w) * (cap - w) + (lone && j - i == 1 && n > l ? cap * cap : 0)
                        if c < cost[k][j] { cost[k][j] = c; from[k][j] = i }
                    }
                    i -= 1
                }
            }
        }
        guard cost[l][n] < .infinity else { return nil }
        var out: [Range<Int>] = [], j = n
        for k in stride(from: l, through: 1, by: -1) { out.append(from[k][j]..<j); j = from[k][j] }
        return out.reversed()
    }
}

/// One verse for VoiceOver: activating it opens the verse's actions.
final class VerseElement: UIAccessibilityElement {
    var activate: (() -> Void)?
    override func accessibilityActivate() -> Bool { activate?(); return activate != nil }
}

/// Draws one page and reports which verse was touched.
final class MushafPageView: UIView {
    var mushaf: Mushaf!
    var page = 1 { didSet { if page != oldValue { invalidate() } } }
    var palette = ReadingPalette.paper { didSet { if palette != oldValue { setNeedsDisplay() } } }
    var tajweed = false { didSet { if tajweed != oldValue { setNeedsDisplay() } } }
    var highlights: [Int: Int] = [:] { didSet { if highlights != oldValue { setNeedsDisplay() } } }
    var selected: Int? { didSet { if selected != oldValue { setNeedsDisplay() } } }
    var ribbons: Set<Int> = [] { didSet { if ribbons != oldValue { setNeedsDisplay() } } }
    /// Memorising: words are covered until touched, in order.
    var memorise = false { didSet { if memorise != oldValue { shown = 0; opened = []; relabel(); setNeedsDisplay() } } }
    var byVerse = false
    private var shown = 0
    private var opened: Set<Int> = []
    private var wordCount = 0
    /// The page's words in order, for reading out the one just uncovered.
    private var pageWords: [String] = []
    private var drawn = 0
    var onVerse: ((Int) -> Void)?
    var onTap: (() -> Void)?
    /// Some rows of the enlarged page, instead of a whole page.
    struct Slice { let layout: MushafPageLayout, rows: Range<Int>, rowHeight: CGFloat; var bleed: CGFloat = 0 }
    var slice: Slice? { didSet { setNeedsDisplay() } }
    private var layoutCache: (CGSize, MushafPageLayout)?
    private var boxes: [(CGRect, Int)] = []
    private var nextWord: [String?] = []
    private var following: String?
    static let marks: [UInt32] = [0xE9C46A, 0x52B788, 0x4EA8DE, 0xE5989B]

    override init(frame: CGRect) {
        super.init(frame: frame)
        isOpaque = false
        contentMode = .redraw
        addGestureRecognizer(UILongPressGestureRecognizer(target: self, action: #selector(press)))
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap)))
        isAccessibilityElement = true
        // VoiceOver turned on with the page open: its verses are drawn again with their elements.
        NotificationCenter.default.addObserver(self, selector: #selector(voiceOver), name: UIAccessibility.voiceOverStatusDidChangeNotification, object: nil)
    }
    @objc private func voiceOver() { setNeedsDisplay() }
    required init?(coder: NSCoder) { fatalError() }
    private func invalidate() {
        layoutCache = nil
        shown = 0; opened = []
        relabel()
        setNeedsDisplay()
    }
    /// Words covered for memorising are not read out either.
    private func relabel() { accessibilityLabel = memorise ? T("mushaf_memorize") : mushaf?.page(page).map(\.text).joined(separator: " ") }
    @objc private func press(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began else { return }
        let p = g.location(in: self)
        // Within its own line, and across half the gap to its neighbours.
        guard let hit = boxes.first(where: { $0.0.insetBy(dx: -10, dy: 0).contains(p) }) else { return }
        if memorise { opened.insert(hit.1); setNeedsDisplay(); say(hit.1) } else { onVerse?(hit.1) }
    }
    /// What was just uncovered is read out too.
    private func say(_ verse: Int) {
        guard let m = mushaf, m.verses.indices.contains(verse) else { return }
        UIAccessibility.post(notification: .announcement, argument: m.verses[verse].text)
    }
    @objc private func tap() {
        guard memorise, shown < wordCount else { onTap?(); return }
        if byVerse {
            // The whole next verse.
            if let n = boxes.enumerated().first(where: { $0.offset >= shown && !opened.contains($0.element.1) })?.element.1 { opened.insert(n); setNeedsDisplay(); say(n) } else { onTap?() }
            return
        }
        // The next word still covered.
        repeat { shown += 1 } while shown < wordCount && shown <= boxes.count && opened.contains(boxes[min(shown - 1, boxes.count - 1)].1)
        setNeedsDisplay()
        if shown > 0, shown <= pageWords.count { UIAccessibility.post(notification: .announcement, argument: pageWords[shown - 1]) }
    }

    override func draw(_ rect: CGRect) {
        if let slice { drawSlice(slice); return }
        guard mushaf != nil, bounds.width > 40, bounds.height > 80 else { return }
        let area = bounds
        let layout: MushafPageLayout
        if let c = layoutCache, c.0 == area.size { layout = c.1 } else {
            layout = MushafLayoutCache.shared.layout(mushaf, page: page, size: area.size)
            layoutCache = (area.size, layout)
        }
        // The pages either side are laid out now, away from the screen, so turning to them does not wait.
        MushafLayoutCache.shared.prefetch(mushaf, around: page, size: area.size)
        let compact = page <= 2
        let rowHeight = area.height / CGFloat(compact ? max(layout.rows.count + 2, 11) : max(layout.rows.count, MushafPageLayout.lines))
        var y = compact ? (area.height - rowHeight * CGFloat(layout.rows.count)) / 2 : 0
        let font = MushafFont.font(layout.fontSize)
        boxes = []
        drawn = 0
        wordCount = layout.rows.reduce(0) { if case .line(let w) = $1 { $0 + w.count } else { $0 } }
        pageWords = memorise ? layout.rows.flatMap { row -> [String] in if case .line(let w) = row { w.map(\.text) } else { [] } } : []
        nextWord = layout.rows.map { if case .line(let w) = $0 { w.first?.text } else { nil } }
        for (index, row) in layout.rows.enumerated() {
            following = index + 1 < nextWord.count ? nextWord[index + 1] : nil
            let r = CGRect(x: 0, y: y, width: area.width, height: rowHeight)
            switch row {
            case .heading(let s): drawHeading(mushaf.surahs[s - 1], in: r)
            case .basmalah: drawCentered(mushaf.basmalah, font: font, color: palette.ink, in: r)
            case .line(let words): drawLine(words, layout: layout, font: font, in: r, width: compact ? area.width * 0.84 : area.width)
            }
            y += rowHeight
        }
        verseElements()
    }

    /// VoiceOver reads the page verse by verse; activating one opens its actions, as a long press does.
    private func verseElements() {
        // Built only for VoiceOver: hundreds of elements would slow every other reader of the page.
        guard mushaf != nil, !memorise, UIAccessibility.isVoiceOverRunning else { accessibilityElements = nil; isAccessibilityElement = true; return }
        var order: [Int] = [], frames: [Int: CGRect] = [:]
        for (r, v) in boxes { if frames[v] == nil { order.append(v) }; frames[v] = frames[v].map { $0.union(r) } ?? r }
        accessibilityElements = order.compactMap { v -> UIAccessibilityElement? in
            guard mushaf.verses.indices.contains(v), let f = frames[v] else { return nil }
            let verse = mushaf.verses[v], e = VerseElement(accessibilityContainer: self)
            e.activate = { [weak self] in self?.onVerse?(v) }
            e.accessibilityLabel = verse.text + " " + MushafPageLayout.verseMark(verse.aya)
            e.accessibilityLanguage = "ar"
            e.accessibilityFrameInContainerSpace = f
            e.accessibilityTraits = .button
            return e
        }
        isAccessibilityElement = (accessibilityElements ?? []).isEmpty
    }


    private func drawSlice(_ s: Slice) {
        guard mushaf != nil else { return }
        let font = MushafFont.font(s.layout.fontSize)
        boxes = []
        drawn = 0; wordCount = 0
        // The marks above and below a line may reach past it: the slice has room for them.
        var y: CGFloat = s.bleed
        for index in s.rows {
            following = nil
            if index + 1 < s.layout.rows.count, case .line(let w) = s.layout.rows[index + 1] { following = w.first?.text }
            let r = CGRect(x: 0, y: y, width: bounds.width, height: s.rowHeight)
            switch s.layout.rows[index] {
            case .heading(let n): drawHeading(mushaf.surahs[n - 1], in: r.insetBy(dx: 0, dy: max((r.height - 84) / 2, 0)))
            case .basmalah:
                // On one line, whatever the size.
                let wide = (mushaf.basmalah as NSString).size(withAttributes: [.font: font]).width
                drawCentered(mushaf.basmalah, font: wide > r.width ? MushafFont.font(s.layout.fontSize * r.width / wide) : font, color: palette.ink, in: r)
            case .line(let words):
                // The last line of a surah's part is stretched only when it nearly fills the line already.
                var closing = index + 1 >= s.layout.rows.count
                if !closing, case .line = s.layout.rows[index + 1] {} else { closing = true }
                drawLine(words, layout: s.layout, font: font, in: r, width: bounds.width, fill: closing ? 0.75 : 0.4)
            }
            y += s.rowHeight
        }
        verseElements()
    }

    private func drawCentered(_ text: String, font: UIFont, color: UIColor, in r: CGRect) {
        let s = NSAttributedString(string: text, attributes: [.font: font, .foregroundColor: color])
        let size = s.size()
        s.draw(at: CGPoint(x: r.midX - size.width / 2, y: r.midY - size.height / 2))
    }

    private func drawHeading(_ s: Mushaf.Surah, in r: CGRect) {
        let box = r.insetBy(dx: 2, dy: r.height * 0.12)
        let path = UIBezierPath(roundedRect: box, cornerRadius: box.height / 2)
        palette.marker.withAlphaComponent(0.10).setFill()
        path.fill()
        palette.marker.withAlphaComponent(0.55).setStroke()
        path.lineWidth = 1
        path.stroke()
        let inner = UIBezierPath(roundedRect: box.insetBy(dx: 4, dy: 4), cornerRadius: box.height / 2 - 4)
        palette.marker.withAlphaComponent(0.25).setStroke()
        inner.lineWidth = 0.7
        inner.stroke()
        drawCentered("سُورَةُ " + s.name, font: MushafFont.font(box.height * 0.46), color: palette.marker, in: box)
    }

    private func drawLine(_ words: [MushafPageLayout.Word], layout: MushafPageLayout, font: UIFont, in r: CGRect, width: CGFloat, fill: CGFloat = 0.72) {
        let text = words.reduce(0) { $0 + $1.width }
        let gaps = CGFloat(max(words.count - 1, 0))
        let natural = text + layout.space * gaps
        // A short closing line is centred; the others fill the width.
        let stretch = natural > width * fill && words.count > 1
        let gap = stretch ? max((width - text) / gaps, layout.space * 0.5) : layout.space
        var x = r.midX + (stretch ? width : natural) / 2
        for (i, w) in words.enumerated() {
            x -= w.width
            let box = CGRect(x: x, y: r.minY, width: w.width, height: r.height)
            boxes.append((box, w.verse))
            if let mark = highlights[w.verse], Self.marks.indices.contains(mark) {
                UIColor(hex: Self.marks[mark]).withAlphaComponent(0.26).setFill()
                UIBezierPath(rect: box.insetBy(dx: i == 0 ? 0 : -gap / 2, dy: r.height * 0.1)).fill()
            }
            if selected == w.verse {
                palette.marker.withAlphaComponent(0.18).setFill()
                UIBezierPath(rect: box.insetBy(dx: -gap / 2, dy: r.height * 0.1)).fill()
            }
            let s = NSMutableAttributedString(string: w.text, attributes: [.font: font, .foregroundColor: palette.ink])
            var body = w.text
            // Looked for by code unit: the mark joins the digits after it into one character, which a plain search never finds.
            let whole = w.text as NSString, mark = whole.range(of: "\u{06DD}", options: .literal)
            if w.isLast, mark.location != NSNotFound {
                s.addAttribute(.foregroundColor, value: palette.marker, range: NSRange(location: mark.location, length: whole.length - mark.location))
                body = whole.substring(to: mark.location).trimmingCharacters(in: .whitespaces)
            }
            if tajweed {
                let first = mushaf.firstIndex(page) <= w.verse && !boxes.dropLast().contains { $0.1 == w.verse } && body == mushaf.verses[w.verse].text.prefix(body.count)
                let next = i + 1 < words.count ? words[i + 1].text : following
                for span in Tajweed.spans(body, following: w.isLast ? nil : next, verseStart: first, verseEnd: w.isLast) where !palette.off.contains(span.rule.rawValue) {
                    s.addAttribute(.foregroundColor, value: palette.color(span.rule), range: span.range)
                }
            }
            drawn += 1
            if memorise && drawn > shown && !opened.contains(w.verse) {
                palette.marker.withAlphaComponent(0.16).setFill()
                UIBezierPath(roundedRect: box.insetBy(dx: 1, dy: r.height * 0.22), cornerRadius: 5).fill()
            } else { s.draw(at: CGPoint(x: x, y: r.midY - s.size().height / 2)) }
            if w.isLast, ribbons.contains(w.verse) {
                UIColor(hex: palette.dark ? 0xFF9E6D : 0xC2541F).setFill()
                UIBezierPath(roundedRect: CGRect(x: box.minX + 2, y: r.minY + r.height * 0.06, width: 6, height: r.height * 0.22), cornerRadius: 1.5).fill()
            }
            x -= gap
        }
    }
}

struct MushafPageCanvas: UIViewRepresentable {
    let mushaf: Mushaf, page: Int, palette: ReadingPalette, tajweed: Bool, highlights: [Int: Int], ribbons: Set<Int>, selected: Int?, memorise: Bool, byVerse: Bool
    var onVerse: (Int) -> Void = { _ in }
    var onTap: () -> Void = {}
    func makeUIView(context: Context) -> MushafPageView { MushafPageView() }
    func updateUIView(_ v: MushafPageView, context: Context) {
        v.mushaf = mushaf
        v.page = page
        v.palette = palette
        v.tajweed = tajweed
        v.highlights = highlights
        v.ribbons = ribbons
        v.selected = selected
        v.memorise = memorise
        v.byVerse = byVerse
        v.onVerse = onVerse
        v.onTap = onTap
        if v.accessibilityLabel == nil { v.accessibilityLabel = mushaf.page(page).map(\.text).joined(separator: " ") }
    }
}

/// The enlarged mushaf: equal lines in larger letters, one page under another. The next page is already below the one being
/// read, and the one before it above. Only the lines near the screen are held.
final class MushafScroll: UIScrollView {
    var mushaf: Mushaf!
    var page = 1, fontSize: CGFloat = 24, spacing: CGFloat = 1
    /// Goes on to the neighbouring pages; a sample stays on its one page.
    var continuous = false
    var palette = ReadingPalette.paper, tajweed = false, highlights: [Int: Int] = [:], ribbons: Set<Int> = [], selected: Int?
    var edges = UIEdgeInsets(top: 20, left: 16, bottom: 120, right: 16)
    var onVerse: ((Int) -> Void)?
    var onTap: (() -> Void)?
    /// The page being read changed by scrolling.
    var onPage: ((Int) -> Void)?
    /// What is written under each page.
    var footer: ((Int) -> String)?

    /// One page in the column.
    private struct Part {
        let page: Int, flow: MushafPageLayout, rowHeight: CGFloat
        var y: CGFloat
        let foot: CGFloat
        var text: CGFloat { rowHeight * CGFloat(flow.rows.count) }
        var end: CGFloat { y + text + foot }
    }
    private struct Made: Equatable { let width: CGFloat, height: CGFloat, font: CGFloat, spacing: CGFloat }
    private struct Key: Hashable { let page: Int, slice: Int }
    private var made: Made?
    private var parts: [Part] = []
    private var slices: [Key: MushafPageView] = [:]
    private var feet: [Int: UILabel] = [:]
    /// The page last asked for, and those said by scrolling that have not come back yet.
    private var given: Int?
    private var said: [Int] = []
    private var reading = 1
    private var lastTarget: Int?
    private var pending: Int?
    private static let each = 5

    @objc private func tapped() { onTap?() }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        alwaysBounceVertical = true
        scrollsToTop = false
        showsVerticalScrollIndicator = false
        contentInsetAdjustmentBehavior = .never
        // A tap anywhere, margins included, shows or hides the controls.
        addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }
    required init?(coder: NSCoder) { fatalError() }

    /// Called with every change from outside.
    func show(target: Int?) {
        if target != lastTarget { lastTarget = target; if let target { pending = target } }
        if page != given {
            // A page this view said itself is only coming back; any other is a wish to go there.
            if let i = said.firstIndex(of: page) { said.removeSubrange(0...i) } else { said = []; made = nil; parts = []; reading = page }
            given = page
        }
        arrange()
        for v in slices.values { dress(v) }
        for v in feet.values { v.textColor = palette.muted }
    }

    private func arrange() {
        // The first call comes before the view has its size.
        guard mushaf != nil, bounds.width > 80, bounds.height > 80 else { return }
        let wish = Made(width: bounds.width - edges.left - edges.right, height: bounds.height, font: fontSize, spacing: spacing)
        if made != wish {
            // The same words stay at the top when the size changes.
            let top = parts.first { $0.end > contentOffset.y + edges.top }
            let word = top.map { p in wordsBefore(Int(max(contentOffset.y + edges.top - p.y, 0) / max(p.rowHeight, 1)), p.flow) } ?? 0
            let start = top?.page ?? page
            made = wish
            for v in slices.values { v.removeFromSuperview() }
            for v in feet.values { v.removeFromSuperview() }
            slices = [:]; feet = [:]
            parts = [part(start, at: edges.top)]
            if continuous && start > 1 { prepend() }
            fill(from: origin(start))
            measure()
            if let p = parts.first(where: { $0.page == start }) { contentOffset.y = reach(p.y - edges.top + (word > 0 ? p.rowHeight * CGFloat(row(ofWord: word, p.flow)) : 0)) }
        }
        if let target = pending {
            pending = nil
            for p in parts {
                guard let r = row(of: target, p.flow) else { continue }
                // Never above its own page, so that page is the one being read.
                contentOffset.y = reach(max(p.y + p.rowHeight * CGFloat(r) - bounds.height * 0.3, p.y - edges.top))
                break
            }
        }
        extend()
        place()
        tell()
    }
    override func layoutSubviews() { super.layoutSubviews(); arrange() }

    // MARK: The column of pages

    private func part(_ page: Int, at y: CGFloat) -> Part {
        let flow = MushafPageLayout.enlarged(mushaf, page: page, width: bounds.width - edges.left - edges.right, fontSize: fontSize)
        return Part(page: page, flow: flow, rowHeight: flow.fontSize * (1.66 + 0.28 * spacing), y: y, foot: continuous ? 64 : 0)
    }
    private func origin(_ page: Int) -> CGFloat { parts.first { $0.page == page }?.y ?? edges.top }
    private func reach(_ y: CGFloat) -> CGFloat { min(max(y, 0), max(contentSize.height - bounds.height, 0)) }
    /// Pages below, until there is more than a screen of them.
    private func fill(from y: CGFloat) {
        guard continuous else { return }
        while let last = parts.last, last.page < Mushaf.pages, last.end < y + bounds.height * 2.2 { parts.append(part(last.page + 1, at: last.end)) }
    }
    /// The page before the first; returns how far everything moved down.
    @discardableResult private func prepend() -> CGFloat {
        guard let first = parts.first, first.page > 1 else { return 0 }
        let new = part(first.page - 1, at: edges.top), by = new.end - edges.top
        for i in parts.indices { parts[i].y += by }
        parts.insert(new, at: 0)
        for v in slices.values { v.frame.origin.y += by }
        for v in feet.values { v.frame.origin.y += by }
        return by
    }
    private func measure() {
        guard let last = parts.last else { return }
        // The last page can come up to the top like any other.
        let under = continuous && last.page == Mushaf.pages ? max(edges.bottom, bounds.height - (last.end - last.y) - edges.top) : edges.bottom
        let size = CGSize(width: bounds.width, height: last.end + under)
        if contentSize != size { contentSize = size }
    }
    private func extend() {
        guard continuous, !parts.isEmpty else { return }
        fill(from: contentOffset.y)
        measure()
        if contentOffset.y < bounds.height * 0.75 {
            let by = prepend()
            if by > 0 { measure(); contentOffset.y += by }
        }
    }
    /// The page a quarter of the way down the screen is the one being read.
    private func tell() {
        guard continuous else { return }
        let line = contentOffset.y + bounds.height * 0.25
        guard let now = (parts.first { $0.end > line } ?? parts.last)?.page, now != reading else { return }
        reading = now
        said.append(now)
        // Not while the interface is being drawn.
        DispatchQueue.main.async { [weak self] in self?.onPage?(now) }
    }

    // MARK: Words and rows

    private func row(of verse: Int, _ flow: MushafPageLayout) -> Int? { flow.rows.firstIndex { if case .line(let w) = $0 { w.contains { $0.verse == verse } } else { false } } }
    private func wordsBefore(_ row: Int, _ flow: MushafPageLayout) -> Int { flow.rows.prefix(row).reduce(0) { if case .line(let w) = $1 { $0 + w.count } else { $0 } } }
    private func row(ofWord n: Int, _ flow: MushafPageLayout) -> Int {
        var seen = 0
        for (i, r) in flow.rows.enumerated() { if case .line(let w) = r { seen += w.count; if seen > n { return i } } }
        return max(flow.rows.count - 1, 0)
    }

    // MARK: What is on the screen

    private func place() {
        let from = contentOffset.y - bounds.height * 0.5, to = contentOffset.y + bounds.height * 1.5
        var wanted = Set<Key>(), under = Set<Int>()
        for p in parts where p.end > from && p.y < to && !p.flow.rows.isEmpty {
            let height = p.rowHeight * CGFloat(Self.each), last = (p.flow.rows.count - 1) / Self.each
            let a = min(max(Int((from - p.y) / height), 0), last), b = min(max(Int((to - p.y) / height), a), last)
            for n in a...b {
                let key = Key(page: p.page, slice: n)
                wanted.insert(key)
                if slices[key] == nil { slices[key] = slice(p, n, height) }
            }
            if continuous { under.insert(p.page); if feet[p.page] == nil { feet[p.page] = foot(p) } }
        }
        for (k, v) in slices where !wanted.contains(k) { v.removeFromSuperview(); slices[k] = nil }
        for (k, v) in feet where !under.contains(k) { v.removeFromSuperview(); feet[k] = nil }
    }
    private func slice(_ p: Part, _ n: Int, _ height: CGFloat) -> MushafPageView {
        let rows = n * Self.each..<min((n + 1) * Self.each, p.flow.rows.count), bleed = p.rowHeight * 0.45
        let v = MushafPageView(frame: CGRect(x: edges.left, y: p.y + height * CGFloat(n) - bleed, width: bounds.width - edges.left - edges.right, height: p.rowHeight * CGFloat(rows.count) + bleed * 2))
        v.mushaf = mushaf
        v.slice = MushafPageView.Slice(layout: p.flow, rows: rows, rowHeight: p.rowHeight, bleed: bleed)
        // Taps go to the scroll view; the slice keeps its long press for the verse.
        v.gestureRecognizers?.filter { $0 is UITapGestureRecognizer }.forEach { $0.isEnabled = false }
        let m = mushaf!
        v.accessibilityLabel = rows.map {
            switch p.flow.rows[$0] { case .line(let w): w.map(\.text).joined(separator: " "); case .heading(let s): "سُورَةُ " + m.surahs[s - 1].name; case .basmalah: m.basmalah }
        }.joined(separator: " ")
        dress(v)
        addSubview(v)
        return v
    }
    /// The end of a page: its number between two short lines.
    private func foot(_ p: Part) -> UILabel {
        let l = UILabel(frame: CGRect(x: edges.left, y: p.y + p.text, width: bounds.width - edges.left - edges.right, height: p.foot))
        l.text = "———  " + (footer?(p.page) ?? "\(p.page)") + "  ———"
        l.textAlignment = .center
        l.font = .preferredFont(forTextStyle: .caption1)
        l.textColor = palette.muted
        addSubview(l)
        return l
    }
    private func dress(_ v: MushafPageView) {
        v.palette = palette; v.tajweed = tajweed; v.highlights = highlights; v.ribbons = ribbons; v.selected = selected
        v.onVerse = onVerse; v.onTap = onTap
    }
}

struct MushafFlow: UIViewRepresentable {
    let mushaf: Mushaf, page: Int, size: CGFloat, palette: ReadingPalette, tajweed: Bool
    var highlights: [Int: Int] = [:], ribbons: Set<Int> = [], selected: Int?, spacing: CGFloat = 1
    /// A verse to bring into view.
    var target: Int?
    var edges = UIEdgeInsets(top: 20, left: 16, bottom: 120, right: 16)
    var onTap: () -> Void = {}
    var onVerse: (Int) -> Void = { _ in }
    /// Given, the pages follow one another downwards, and it hears which one is being read.
    var onPage: ((Int) -> Void)?
    var footer: ((Int) -> String)?
    func makeUIView(context: Context) -> MushafScroll { MushafScroll() }
    func updateUIView(_ v: MushafScroll, context: Context) {
        v.mushaf = mushaf; v.page = page; v.fontSize = size; v.spacing = spacing
        v.palette = palette; v.tajweed = tajweed; v.highlights = highlights; v.ribbons = ribbons; v.selected = selected
        v.edges = edges; v.onTap = onTap; v.onVerse = onVerse
        v.continuous = onPage != nil; v.onPage = onPage; v.footer = footer
        v.show(target: target)
    }
}
