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
        return ReadingPalette(page: page, ink: ink, muted: ink.mixed(page, 0.4), marker: UIColor(hex: dark ? 0xD2AE72 : 0x94672E), frame: ink.mixed(page, 0.82))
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

    static func make(_ m: Mushaf, page: Int, size: CGSize) -> MushafPageLayout {
        struct Segment { let surah: Int, opens: Bool; var words: [(String, Int, Bool)] }
        var segments: [Segment] = []
        let base = m.firstIndex(page), compact = page <= 2
        for (n, v) in m.page(page).enumerated() {
            var t = tokens(v.text)
            if !t.isEmpty { t[t.count - 1] += " " + verseMark(v.aya) }
            let words = t.enumerated().map { ($0.element, base + n, $0.offset == t.count - 1) }
            if segments.isEmpty || v.aya == 1 { segments.append(Segment(surah: v.sura, opens: v.aya == 1, words: words)) }
            else { segments[segments.count - 1].words += words }
        }
        func furniture(_ s: Segment) -> Int { !s.opens ? 0 : (s.surah == 1 || s.surah == 9) ? 1 : 2 }
        let reference: CGFloat = 40
        let font = MushafFont.font(reference)
        func width(_ s: String) -> CGFloat { (s as NSString).size(withAttributes: [.font: font]).width }
        let space = width(" ") * 1.1
        let widths = segments.map { $0.words.map { width($0.0) } }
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
    static func breakLines(_ widths: [CGFloat], _ space: CGFloat, _ lines: Int, _ cap: CGFloat) -> [Range<Int>]? {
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
                        let c = cost[k - 1][i] + (cap - w) * (cap - w)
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
    var memorise = false { didSet { if memorise != oldValue { shown = 0; opened = []; setNeedsDisplay() } } }
    var byVerse = false
    private var shown = 0
    private var opened: Set<Int> = []
    private var wordCount = 0
    private var drawn = 0
    var onVerse: ((Int) -> Void)?
    var onTap: (() -> Void)?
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
    }
    required init?(coder: NSCoder) { fatalError() }
    private func invalidate() {
        layoutCache = nil
        shown = 0; opened = []
        accessibilityLabel = mushaf?.page(page).map(\.text).joined(separator: " ")
        setNeedsDisplay()
    }
    @objc private func press(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began else { return }
        let p = g.location(in: self)
        guard let hit = boxes.first(where: { $0.0.insetBy(dx: -4, dy: -6).contains(p) }) else { return }
        if memorise { opened.insert(hit.1); setNeedsDisplay() } else { onVerse?(hit.1) }
    }
    @objc private func tap() {
        guard memorise, shown < wordCount else { onTap?(); return }
        if byVerse {
            // The whole next verse.
            if let n = boxes.enumerated().first(where: { $0.offset >= shown && !opened.contains($0.element.1) })?.element.1 { opened.insert(n); setNeedsDisplay() } else { onTap?() }
            return
        }
        // The next word still covered.
        repeat { shown += 1 } while shown < wordCount && shown <= boxes.count && opened.contains(boxes[min(shown - 1, boxes.count - 1)].1)
        setNeedsDisplay()
    }

    override func draw(_ rect: CGRect) {
        guard mushaf != nil, bounds.width > 40, bounds.height > 80 else { return }
        let area = bounds
        let layout: MushafPageLayout
        if let c = layoutCache, c.0 == area.size { layout = c.1 } else {
            layout = MushafPageLayout.make(mushaf, page: page, size: area.size)
            layoutCache = (area.size, layout)
        }
        let compact = page <= 2
        let rowHeight = area.height / CGFloat(compact ? max(layout.rows.count + 2, 11) : max(layout.rows.count, MushafPageLayout.lines))
        var y = compact ? (area.height - rowHeight * CGFloat(layout.rows.count)) / 2 : 0
        let font = MushafFont.font(layout.fontSize)
        boxes = []
        drawn = 0
        wordCount = layout.rows.reduce(0) { if case .line(let w) = $1 { $0 + w.count } else { $0 } }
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

    private func drawLine(_ words: [MushafPageLayout.Word], layout: MushafPageLayout, font: UIFont, in r: CGRect, width: CGFloat) {
        let text = words.reduce(0) { $0 + $1.width }
        let gaps = CGFloat(max(words.count - 1, 0))
        let natural = text + layout.space * gaps
        // A short closing line is centred; the others fill the width.
        let stretch = natural > width * 0.72 && words.count > 1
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
            if w.isLast, let mark = w.text.range(of: "\u{06DD}") {
                s.addAttribute(.foregroundColor, value: palette.marker, range: NSRange(mark.lowerBound..<w.text.endIndex, in: w.text))
                body = String(w.text[..<mark.lowerBound]).trimmingCharacters(in: .whitespaces)
            }
            if tajweed {
                let next = i + 1 < words.count ? words[i + 1].text : following
                for span in Tajweed.spans(body, following: w.isLast ? nil : next, verseEnd: w.isLast) where !palette.off.contains(span.rule.rawValue) {
                    s.addAttribute(.foregroundColor, value: palette.color(span.rule), range: span.range)
                }
            }
            drawn += 1
            if memorise && drawn > shown && !opened.contains(w.verse) {
                palette.marker.withAlphaComponent(0.16).setFill()
                UIBezierPath(roundedRect: box.insetBy(dx: 1, dy: r.height * 0.22), cornerRadius: 5).fill()
            } else { s.draw(at: CGPoint(x: x, y: r.midY - s.size().height / 2)) }
            if w.isLast, ribbons.contains(w.verse) {
                UIColor(hex: 0xFF9E6D).setFill()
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

extension Mushaf {
    /// Verses as one flowing attributed text (the enlarged, reflowing view).
    func flow(page: Int, size: CGFloat, palette: ReadingPalette, tajweed: Bool, highlights: [Int: Int], ribbons: Set<Int> = [], selected: Int? = nil, spacing: CGFloat = 1) -> NSAttributedString {
        let out = NSMutableAttributedString()
        let font = MushafFont.font(size)
        let p = NSMutableParagraphStyle()
        p.alignment = .center
        p.baseWritingDirection = .rightToLeft
        p.lineSpacing = size * 0.28 * spacing
        let base = firstIndex(page)
        for (n, v) in self.page(page).enumerated() {
            if v.aya == 1 {
                out.append(NSAttributedString(string: (out.length > 0 ? "\n" : "") + "سُورَةُ " + surahs[v.sura - 1].name + "\n", attributes: [.font: MushafFont.font(size * 0.85), .foregroundColor: palette.marker, .paragraphStyle: p]))
                if v.sura != 1 && v.sura != 9 { out.append(NSAttributedString(string: basmalah + "\n", attributes: [.font: font, .foregroundColor: palette.ink, .paragraphStyle: p])) }
            }
            let body = NSMutableAttributedString(string: v.text, attributes: [.font: font, .foregroundColor: palette.ink, .paragraphStyle: p])
            if tajweed { for s in Tajweed.spans(v.text, verseEnd: true) where !palette.off.contains(s.rule.rawValue) { body.addAttribute(.foregroundColor, value: palette.color(s.rule), range: s.range) } }
            if let h = highlights[base + n], MushafPageView.marks.indices.contains(h) {
                body.addAttribute(.backgroundColor, value: UIColor(hex: MushafPageView.marks[h]).withAlphaComponent(0.26), range: NSRange(location: 0, length: body.length))
            }
            if selected == base + n { body.addAttribute(.backgroundColor, value: palette.marker.withAlphaComponent(0.20), range: NSRange(location: 0, length: body.length)) }
            body.append(NSAttributedString(string: " " + MushafPageLayout.verseMark(v.aya) + " ", attributes: [.font: font, .foregroundColor: ribbons.contains(base + n) ? UIColor(hex: 0xFF9E6D) : palette.marker, .paragraphStyle: p]))
            body.addAttribute(.najwaVerse, value: base + n, range: NSRange(location: 0, length: body.length))
            out.append(body)
        }
        return out
    }
}

extension NSAttributedString.Key { static let najwaVerse = NSAttributedString.Key("najwa.verse") }

struct FlowText: UIViewRepresentable {
    let text: NSAttributedString
    /// A verse to bring into view.
    var target: Int?
    var onTap: () -> Void = {}
    var onVerse: (Int) -> Void = { _ in }
    final class Coordinator: NSObject {
        var onTap: () -> Void = {}
        var onVerse: (Int) -> Void = { _ in }
        var shown: NSAttributedString?
        var reached: Int?
        @objc func tap() { onTap() }
        @objc func press(_ g: UILongPressGestureRecognizer) {
            guard g.state == .began, let v = g.view as? UITextView else { return }
            let p = g.location(in: v)
            guard let at = v.closestPosition(to: p) else { return }
            let i = min(v.offset(from: v.beginningOfDocument, to: at), max(v.attributedText.length - 1, 0))
            guard i >= 0, i < v.attributedText.length, let n = v.attributedText.attribute(.najwaVerse, at: i, effectiveRange: nil) as? Int else { return }
            onVerse(n)
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.isEditable = false
        v.isSelectable = false
        v.backgroundColor = .clear
        v.textContainerInset = UIEdgeInsets(top: 20, left: 16, bottom: 120, right: 16)
        v.addGestureRecognizer(UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tap)))
        v.addGestureRecognizer(UILongPressGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.press)))
        return v
    }
    func updateUIView(_ v: UITextView, context: Context) {
        let c = context.coordinator
        c.onTap = onTap
        c.onVerse = onVerse
        // Compared with what was given: the view itself may add attributes of its own.
        if c.shown?.isEqual(to: text) != true { c.shown = text; v.attributedText = text }
        if let target, c.reached != target {
            text.enumerateAttribute(.najwaVerse, in: NSRange(location: 0, length: text.length)) { value, range, stop in
                if value as? Int == target { c.reached = target; stop.pointee = true; DispatchQueue.main.async { v.scrollRangeToVisible(range) } }
            }
        }
    }
}
