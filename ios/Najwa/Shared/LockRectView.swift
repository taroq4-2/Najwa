import SwiftUI
import UIKit
import WidgetKit
import NajwaCore

// The wide place of the Lock Screen. iOS paints it in one tint of its own: rank is told by size, weight and strength,
// never by colour. Every line is measured before it is drawn, so nothing is cut and no two words of a row differ in size by accident.

/// The wide Lock Screen widget, in the ten layouts a design can choose. The last four are in LockRectMore.
struct LockRectView: View {
    @Environment(\.fontResolutionContext) private var context
    let design: LockDesign
    let data: LockData

    var body: some View {
        GeometryReader { g in
            let pen = LockPen(design: design, data: data, context: context, room: g.size)
            layout(pen).frame(width: g.size.width, height: g.size.height)
        }
        .padding(.horizontal, design.ground ? (design.rect == .times ? 5 : 9) : 0).padding(.vertical, design.ground ? 6 : 0)
        .background {
            if design.ground {
                Group { if RunningBar.live { AccessoryWidgetBackground() } else { Color.white.opacity(0.14) } }
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    @ViewBuilder private func layout(_ pen: LockPen) -> some View {
        if pen.isBare { RectBare(pen: pen) } else {
            switch design.rect {
            case .hero: RectHero(pen: pen)
            case .columns: RectColumns(pen: pen)
            case .lines: RectLines(pen: pen)
            case .times: RectTimes(pen: pen)
            case .arc: RectArc(pen: pen)
            case .words: RectWords(pen: pen)
            case .solo: RectSolo(pen: pen)
            case .date: RectDate(pen: pen)
            case .night: RectNight(pen: pen)
            case .week: RectWeek(pen: pen)
            }
        }
    }

    /// A wait is told by the hour it ends: the minutes left would be old by the time they are read out.
    private var spoken: String {
        let p = data.prefs, c = data.prayer.countdown
        func say(_ slot: LockSlot) -> String {
            let v = data.value(slot)
            if let end = v.until, let c {
                let at = NajwaFormat.time(end, p)
                return c.phase == .prayer ? T("widget_prayer_until", at) : T(c.phase == .iqama ? "label.iqama" : "system_adhan") + " " + at
            }
            return [v.label, v.text].filter { !$0.isEmpty }.joined(separator: " ")
        }
        var all = (0..<design.rect.places).map { say(design.slot($0)) }
        if design.rect == .times {
            all += prayerCells(p, log: nil, day: data.prayer.today, countdown: c, now: data.date).map { p.hideDetails ? $0.time : $0.name + " " + $0.time }
        }
        switch design.rect {
        case .date: all.insert(data.value(.hijri).text, at: 0)
        case .week where !p.hideDetails: all.insert(data.weekSpoken, at: 0)
        default: break
        }
        if c == nil { all.insert(p.city.name, at: 0) }
        var seen = Set<String>()
        all = all.filter { !$0.isEmpty && seen.insert($0).inserted }
        return all.isEmpty ? T("system_brand") : all.joined(separator: " · ")
    }
}

private extension LockSlot {
    /// Needs a prayer's time, which the far north may not have.
    var needsPrayer: Bool { [.prayer, .adhan, .countdown, .iqama, .after].contains(self) }
    /// Says by itself what it is: a date needs no «date» before it.
    var tellsItself: Bool { [.prayer, .hijri, .weekday, .city, .dhikr, .text].contains(self) }
    var namesPrayer: Bool { self == .prayer || self == .after }
}

// MARK: Script

/// Sets words in the design's face and measures them.
struct LockPen {
    enum Role { case words, label }
    struct Item: Identifiable { let id: Int; let slot: LockSlot; let value: LockValue }
    let design: LockDesign
    let data: LockData
    let context: Font.Context
    let room: CGSize

    /// The place against the largest one iOS gives, and the person's own scale.
    var unit: CGFloat { min(room.width / 172, room.height / 76) }
    var scale: CGFloat { min(max(design.scale, 0.8), 1.3) }
    /// Small lines grow less than large ones, or they would push them out.
    var small: CGFloat { unit * min(max(scale, 0.92), 1.14) }
    var centered: Bool { design.align == .center }
    var hidden: Bool { data.prefs.hideDetails }

    /// The filled places, in reading order. What is hidden is said once.
    var items: [Item] {
        var veiled = false
        return (0..<design.rect.places).compactMap { i in
            let slot = design.slot(i), v = data.value(slot)
            if v.isEmpty || (slot.needsPrayer && data.prayer.countdown == nil) { return nil }
            if isVeiled(slot) { if veiled { return nil }; veiled = true }
            return Item(id: i, slot: slot, value: v)
        }
    }
    private func isVeiled(_ slot: LockSlot) -> Bool { hidden && (slot.personal || slot == .text) }
    /// Nothing to say: no time in the far north, no place filled, or all of it hidden.
    var isBare: Bool {
        switch design.rect { case .times, .arc: data.prayer.countdown == nil; case .date: false; case .night: data.night == nil; case .week: hidden; default: items.allSatisfy { isVeiled($0.slot) } }
    }

    // MARK: Faces

    /// What makes the faces look equally large beside one another.
    private func even(_ f: LockFont) -> CGFloat { switch f { case .rounded, .plain, .serif: 1; case .naskh: 1.07; case .geeza: 1.05; case .damascus: 1.22; case .nile: 1.24 } }
    /// The system's face that sits well beside an Arabic one, for Latin words and small lines.
    private var companion: LockFont { switch design.font { case .naskh, .nile: .serif; case .geeza, .damascus: .plain; default: design.font } }

    private struct Run { var text: String; var font: LockFont; var weight: LockWeight; var share: CGFloat = 1 }

    private static func arabic(_ s: Unicode.Scalar) -> Bool { (0x0600...0x06FF).contains(s.value) }
    /// What the mushaf's font can write; in place of the rest it draws a round sign.
    private static func mushaf(_ s: Unicode.Scalar) -> Bool {
        switch s.value { case 0x0621...0x063A, 0x0640...0x0657, 0x0660...0x0669, 0x0670, 0x0671, 0x06D6...0x06DE, 0x06E0...0x06E9, 0x06ED: true; default: !arabic(s) }
    }

    private func runs(_ s: String, _ role: Role) -> [Run] {
        let digits = s.unicodeScalars.contains { $0.properties.numericType != nil }, letters = s.unicodeScalars.contains { $0.properties.isAlphabetic }
        // A time or a count: digits of one width, with «م» or "PM" set small after them.
        if role == .words, digits, s.contains(":") || !letters {
            let eastern = s.unicodeScalars.contains { (0x0660...0x0669).contains($0.value) || (0x06F0...0x06F9).contains($0.value) }
            let face: LockFont = eastern && [.geeza, .damascus].contains(design.font) ? .geeza : companion
            var out: [Run] = []
            for ch in s {
                let share: CGFloat = letters && (ch.isLetter || ch.isWhitespace || ch == ".") ? 0.6 : 1
                if let last = out.last, last.share == share { out[out.count - 1].text.append(ch) }
                else { out.append(Run(text: String(ch), font: face, weight: design.weight, share: share)) }
            }
            return out
        }
        // Small lines are never thinner than can be read over a photograph.
        if role == .label { return [Run(text: s, font: companion, weight: .regular)] }
        guard s.unicodeScalars.contains(where: { Self.arabic($0) && $0.properties.isAlphabetic }) else { return [Run(text: s, font: companion, weight: design.weight)] }
        guard design.font == .naskh else { return [Run(text: s, font: design.font, weight: design.weight)] }
        // The mushaf's font has «آ» only in its two parts, and an Urdu word is kept in one face or its letters would not join.
        let whole = s.replacingOccurrences(of: "\u{0622}", with: "\u{0627}\u{0653}")
        if whole.unicodeScalars.contains(where: { !Self.mushaf($0) && $0.properties.isAlphabetic }) { return [Run(text: s, font: .geeza, weight: design.weight)] }
        var out: [Run] = []
        for u in whole.unicodeScalars {
            let f: LockFont = Self.mushaf(u) ? .naskh : .geeza
            if let last = out.last, last.font == f { out[out.count - 1].text.unicodeScalars.append(u) } else { out.append(Run(text: String(u), font: f, weight: design.weight)) }
        }
        return out
    }
    private func face(_ r: Run, _ size: CGFloat) -> CTFont { r.font.font(size * even(r.font) * r.share, r.weight).monospacedDigit().resolve(in: context).ctFont }

    /// Written with its vowels: a dhikr or a verse, which stays in the Arabic hand where Urdu is written in nastaliq.
    static func vowelled(_ s: String) -> Bool { s.unicodeScalars.filter { (0x064B...0x0652).contains($0.value) }.count > 3 }
    /// Urdu in the system's own face: a slanting hand, much taller than the others.
    func slanting(_ s: String, _ role: Role) -> Bool {
        guard Locale.current.language.languageCode == .urdu, !Self.vowelled(s), s.unicodeScalars.contains(where: { Self.arabic($0) && $0.properties.isAlphabetic }) else { return false }
        return [.rounded, .plain, .serif].contains(role == .label ? companion : design.font)
    }

    func text(_ s: String, _ size: CGFloat, _ role: Role = .words) -> Text {
        var out = AttributedString()
        for r in runs(s, role) {
            var part = AttributedString(r.text)
            part.swiftUI.font = Font(face(r, size))
            out += part
        }
        let t = Text(out)
        return Self.vowelled(s) ? t.typesettingLanguage(.init(languageCode: .arabic)) : t
    }
    private func attributed(_ s: String, _ size: CGFloat, _ role: Role, _ style: NSParagraphStyle? = nil) -> NSAttributedString {
        let whole = NSMutableAttributedString()
        for r in runs(s, role) {
            var a: [NSAttributedString.Key: Any] = [.font: face(r, size)]
            a[.paragraphStyle] = style
            if Self.vowelled(s) { a[NSAttributedString.Key(kCTLanguageAttributeName as String)] = "ar" }
            whole.append(NSAttributedString(string: r.text, attributes: a))
        }
        return whole
    }
    func width(_ s: String, _ size: CGFloat, _ role: Role = .words) -> CGFloat {
        guard !s.isEmpty else { return 0 }
        return ceil(attributed(s, size, role).size().width * 1.02 + sweep(s, role) * size)
    }
    /// The mushaf's last letter runs out beyond its own width, above all «ر» and «و».
    private func sweep(_ s: String, _ role: Role) -> CGFloat {
        guard design.font == .naskh, let last = s.last, runs(s, role).last?.font == .naskh else { return 0 }
        return "رزو".contains(last) ? 0.15 : 0.04
    }
    func width(_ v: LockValue, _ size: CGFloat) -> CGFloat { width(shape(v), size) }
    /// The size at which something this wide stands in its room. Small letters are set wider apart, so it is measured again.
    func sized(_ want: CGFloat, in room: CGFloat, _ width: (CGFloat) -> CGFloat) -> CGFloat {
        var s = want
        for _ in 0..<3 { let w = width(s); if w <= room { break }; s *= max(room, 1) / w }
        return s
    }
    /// The widest a running time will be from now on.
    private func shape(_ v: LockValue) -> String {
        guard let end = v.until else { return v.text }
        let left = end.timeIntervalSince(data.date)
        return NajwaFormat.render(left >= 36_000 ? "00:00:00" : left >= 3600 ? "0:00:00" : "00:00", data.prefs.digits)
    }

    // MARK: Lines

    /// The room over and under the baseline, for letters of one point.
    private func box(_ s: String, _ role: Role) -> (up: CGFloat, down: CGFloat) {
        if slanting(s, role) { return (1.3, 0.42) }
        // The faces of the book hang lower than the system's.
        return role == .words && runs(s, role).contains { [.naskh, .nile, .damascus].contains($0.font) } ? (0.98, 0.42) : (s.unicodeScalars.contains(where: Self.arabic) ? 0.98 : 0.9, 0.28)
    }
    /// The height a line of this size takes.
    func height(_ size: CGFloat, _ s: String = "", _ role: Role = .words) -> CGFloat { let b = box(s, role); return size * (b.up + b.down) }
    /// One line standing on its baseline, so that rows sit alike in every face.
    private func line(_ t: some View, _ size: CGFloat, _ b: (up: CGFloat, down: CGFloat) = (0.9, 0.28)) -> some View {
        t.lineLimit(1).fixedSize()
            .frame(height: size * b.up, alignment: Alignment(horizontal: .center, vertical: .firstTextBaseline))
            .padding(.bottom, size * b.down)
    }
    func line(_ s: String, _ size: CGFloat, _ role: Role = .words) -> some View { line(text(s, size, role), size, box(s, role)).padding(.trailing, sweep(s, role) * size) }
    /// A value: words, or a running time standing in the room of its widest moment.
    @ViewBuilder func line(_ v: LockValue, _ size: CGFloat, _ edge: TextAlignment = .center) -> some View {
        if let end = v.until {
            line(text(shape(v), size).hidden().overlay(alignment: edge == .leading ? .leading : edge == .trailing ? .trailing : .center) {
                Text(timerInterval: data.date...max(end, data.date), countsDown: true)
                    .font(Font(face(Run(text: "", font: runs(shape(v), .words)[0].font, weight: design.weight), size)))
                    .multilineTextAlignment(edge).lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText(countsDown: true)).timerDigits()
            }, size)
        } else { line(v.text, size) }
    }
    /// Najwa's leaf, as tall as the letters beside it.
    func leaf(_ height: CGFloat) -> some View { NajwaMark().frame(width: height * 0.8, height: height) }

    /// The line of time passed, which runs by itself in a widget.
    @ViewBuilder var bar: some View {
        if let range = data.range {
            Group {
                if RunningBar.live { RunningBar(range: range, color: .white) } else { StageBar(value: data.progress, color: .white, track: .white.opacity(0.28), height: 4 * unit, dot: false) }
            }
            .frame(height: 4 * unit)
        }
    }
    var hasBar: Bool { design.bar && data.range != nil }

    // MARK: Long words

    struct Fit { var size: CGFloat, width: CGFloat, height: CGFloat, lines: Int }
    /// The height of a line for the size of its letters: with vowel marks there must be room for a shadda above and a kasra below.
    func pitch(_ s: String) -> CGFloat {
        if slanting(s, .words) { return 2 }
        let f = runs(s, .words).first?.font ?? .plain
        let base: CGFloat = switch f { case .rounded, .plain, .serif: 1.4; case .naskh: 1.52; case .geeza: 1.48; case .damascus: 1.48; case .nile: 1.54 }
        return Self.vowelled(s) ? base : base * 0.86
    }
    func lines(_ s: String, _ size: CGFloat, _ width: CGFloat, _ role: Role = .words) -> Int {
        let style = NSMutableParagraphStyle()
        style.minimumLineHeight = 100; style.maximumLineHeight = 100
        let h = attributed(s, size, role, style).boundingRect(with: CGSize(width: width - 1, height: 100_000), options: .usesLineFragmentOrigin, context: nil).height
        return max(Int((h / 100).rounded()), 1)
    }
    /// The widest word, for letters of one point; measured small, where letters are set widest apart.
    func widest(_ s: String, _ role: Role = .words) -> CGFloat { s.split(whereSeparator: \.isWhitespace).map { width(String($0), 9, role) / 9 }.max() ?? 0 }
    /// The largest size at which the whole stands in the room; nil when even `least` is too large. No word is broken in two.
    func fit(_ s: String, in room: CGSize, least: CGFloat, most: CGFloat) -> Fit? {
        guard room.width > 20, room.height > 6 else { return nil }
        // The last letters of the mushaf's lines need a little of the edge.
        let room = CGSize(width: room.width - (design.font == .naskh ? 3 * unit : 0), height: room.height)
        let word = widest(s), step = pitch(s), brim = brim(s).up + brim(s).down
        func stands(_ size: CGFloat) -> Bool { word * size <= room.width - 1 && (CGFloat(lines(s, size, room.width)) * step + brim) * size <= room.height }
        guard stands(least) else { return nil }
        var low = least, high = max(most, least)
        if stands(high) { low = high } else { while high - low > 0.25 { let mid = (low + high) / 2; if stands(mid) { low = mid } else { high = mid } } }
        // Lines of like length, instead of one word left alone on the last.
        let n = lines(s, low, room.width)
        var narrow = room.width / 2, wide = room.width
        if n > 1 { while wide - narrow > 1 { let mid = (narrow + wide) / 2; if lines(s, low, mid) == n, word * low <= mid - 1 { wide = mid } else { narrow = mid } } }
        return Fit(size: low, width: ceil(wide), height: (CGFloat(n) * step + brim) * low, lines: n)
    }
    func passage(_ s: String, _ f: Fit, _ edge: HorizontalAlignment) -> some View {
        text(s, f.size).lineHeight(.exact(points: f.size * pitch(s)))
            .multilineTextAlignment(edge == .center ? .center : .leading)
            .frame(width: f.width, alignment: edge == .center ? .center : .leading).fixedSize(horizontal: false, vertical: true).padding(.top, brim(s).up * f.size).padding(.bottom, brim(s).down * f.size)
            // Arabic lines begin at the right in every language.
            .transformEnvironment(\.layoutDirection) { if Self.vowelled(s) { $0 = .rightToLeft } }
    }
    /// How far the marks reach over the first line and under the last, for letters of one point.
    private func brim(_ s: String) -> (up: CGFloat, down: CGFloat) {
        guard Self.vowelled(s) else { return (0.06, [.naskh, .nile, .damascus].contains(design.font) ? 0.2 : 0.06) }
        return switch design.font { case .rounded, .plain, .serif: (0.14, 0.05); case .naskh: (0.2, 0.28); case .geeza: (0.24, 0.08); case .damascus: (0, 0.26); case .nile: (0.2, 0.42) }
    }
    /// A dhikr is never cut: where the whole has no room, a short one takes its place. The person's own words end in «…».
    func whole(_ item: Item, in room: CGSize, least: CGFloat, most: CGFloat) -> (text: String, fit: Fit)? {
        let s = item.value.text
        if let f = fit(s, in: room, least: least, most: most) { return (s, f) }
        if item.slot == .dhikr, data.dhikr?.source.isEmpty == false {
            let turn = Adhkar.shortDhikr.sorted { $0.text.count < $1.text.count }
            for d in turn { if let f = fit(d.text, in: room, least: least, most: most) { return (d.text, f) } }
            return nil
        }
        var words = s.split(whereSeparator: \.isWhitespace)
        while words.count > 1 {
            words.removeLast()
            let cut = words.joined(separator: " ") + "…"
            if let f = fit(cut, in: room, least: least, most: most) { return (cut, f) }
        }
        return nil
    }
}

/// Long words as large as their place allows.
struct RectPassage: View {
    let pen: LockPen
    let item: LockPen.Item
    var most: CGFloat = 16
    var edge: HorizontalAlignment = .leading
    var body: some View {
        GeometryReader { g in
            if let w = pen.whole(item, in: g.size, least: 7.5 * pen.unit, most: most) {
                pen.passage(w.text, w.fit, edge).frame(width: g.size.width, height: g.size.height, alignment: edge == .center ? .center : .leading)
            }
        }
    }
}

// MARK: The layouts

/// Without a prayer's time: the leaf and the city, never an empty place. Where all is hidden, Najwa's name.
private struct RectBare: View {
    let pen: LockPen
    var body: some View {
        let u = pen.unit, city = pen.items.isEmpty || pen.data.prayer.countdown == nil ? pen.data.prefs.city.name : T("system_brand"), date = pen.data.value(.hijri).text
        let room = pen.room.width - 40 * u
        let big = pen.sized(21 * u, in: room) { pen.width(city, $0) }, low = 12 * u
        HStack(spacing: 11 * u) {
            pen.leaf(34 * u).widgetAccentable()
            VStack(alignment: .leading, spacing: 2 * u) {
                pen.line(city, big)
                pen.line(date, low, .label).opacity(0.78)
            }
            if !pen.centered { Spacer(minLength: 0) }
        }
    }
}

/// A large name, and a large value at the far edge.
private struct RectHero: View {
    let pen: LockPen
    var body: some View {
        if let long = pen.items.first(where: { $0.value.long }) { mixed(long) } else { plain }
    }

    private var plain: some View {
        let u = pen.unit, W = pen.room.width, H = pen.room.height
        let top = pen.items.filter { $0.id < 2 }, low = pen.items.filter { $0.id >= 2 }
        let head = top.isEmpty ? low : top, foot = top.isEmpty ? [] : low
        let over = 11 * pen.small, note = 11.5 * pen.small, gap = 9 * u, barH = pen.hasBar ? 4 * u : 0
        // The two large ones share one size.
        let want = (head.count > 1 ? 25 : 30) * u * pen.scale
        // Before the iqama the name over the prayer already says what is counted.
        let twice = pen.data.prayer.countdown?.phase == .iqama && head.contains { $0.slot == .prayer }
        let labels = head.map { twice && $0.slot == .countdown ? "" : $0.value.label }
        let name = head.first { $0.slot != .countdown }?.value.text ?? "", said = labels.joined()
        let fixed = (foot.isEmpty ? 0 : max(pen.height(note, foot.map(\.value.label).joined(), .label), pen.height(note, foot.map(\.value.text).joined()))) + barH
        let rows = 1 + (foot.isEmpty ? 0 : 1) + (pen.hasBar ? 1 : 0)
        func size(_ mark: Bool) -> CGFloat {
            pen.sized(want, in: W - gap * CGFloat(head.count - 1)) { s in head.reduce(0) { $0 + pen.width($1.value, s) } + (mark ? s * 0.86 : 0) }
        }
        // The large line gives up a little of its size for the names over it, not more.
        let left = H - pen.height(over, said, .label) - fixed - CGFloat(rows) * 1.8 * u - 1.5 * u, under = min(size(false), left / pen.height(1, name))
        let crowned = !said.isEmpty && under >= size(false) * 0.82
        let main = crowned ? under : size(pen.design.mark)
        let used = fixed + pen.height(main, name) + (crowned ? pen.height(over, said, .label) : 0)
        let space = min(max((H - used) / CGFloat(max(rows + (crowned ? 1 : 0) - 1, 1)), 1.5 * u), 6 * u)
        return VStack(spacing: space) {
            if crowned { crown(labels, over) }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if pen.design.mark && !crowned { pen.leaf(main * 0.72).padding(.trailing, main * 0.28) }
                ForEach(head) { i in
                    if i.id != head[0].id { if pen.centered { Color.clear.frame(width: gap, height: 1) } else { Spacer(minLength: 0) } }
                    pen.line(i.value, main, pen.centered ? .center : i.id == head[0].id ? .leading : .trailing)
                        .privacySensitive(pen.hidden && i.slot == .prayer)
                }
                if head.count == 1 && !pen.centered { Spacer(minLength: 0) }
            }
            if pen.hasBar { pen.bar }
            if !foot.isEmpty { RectNotes(pen: pen, items: foot, size: note) }
        }
    }

    /// What the large ones are, over them.
    private func crown(_ labels: [String], _ size: CGFloat) -> some View {
        let said = labels.filter { !$0.isEmpty }, joined = said.joined(separator: " · ")
        let s = pen.sized(size, in: pen.room.width) { pen.width(joined, $0, .label) + (pen.design.mark ? $0 * 1.2 : 0) }
        return HStack(spacing: s * 0.38) {
            if pen.design.mark { pen.leaf(s) }
            if pen.centered { pen.line(joined, s, .label).opacity(0.78) } else {
                pen.line(labels.first ?? "", s, .label).opacity(0.78)
                Spacer(minLength: 0)
                if labels.count > 1 { pen.line(labels[1], s, .label).opacity(0.78) }
            }
        }
    }

    /// A dhikr takes the middle; the other values stand small over and under it.
    private func mixed(_ long: LockPen.Item) -> some View {
        let u = pen.unit, rest = pen.items.filter { !$0.value.long }
        return VStack(alignment: .leading, spacing: 2 * u) {
            if !rest.isEmpty {
                HStack(spacing: 5 * u) {
                    if pen.design.mark { pen.leaf(12 * pen.small) }
                    RectNotes(pen: pen, items: Array(rest.prefix(2)), size: 13 * pen.small, room: pen.room.width - (pen.design.mark ? 17 * u : 0))
                }
                .frame(maxWidth: .infinity)
            }
            RectPassage(pen: pen, item: long, most: 19 * u * pen.scale, edge: pen.centered ? .center : .leading).widgetAccentable()
            if pen.hasBar { pen.bar }
        }
    }
}

/// One small line: what it is, then the value, at the two edges or in the middle.
struct RectNotes: View {
    let pen: LockPen
    let items: [LockPen.Item]
    let size: CGFloat
    /// The width there is, when something stands beside the line.
    var room: CGFloat?
    var body: some View {
        let s = pen.sized(size, in: room ?? pen.room.width) { s in
            items.reduce(0) { $0 + Self.width(pen, $1, s) } + s * 1.1 * CGFloat(items.count - 1)
        }
        HStack(alignment: .firstTextBaseline, spacing: 0) {
            ForEach(items) { i in
                if i.id != items[0].id { if pen.centered { Color.clear.frame(width: s * 1.1, height: 1) } else { Spacer(minLength: 0) } }
                HStack(alignment: .firstTextBaseline, spacing: s * 0.34) {
                    if !label(i).isEmpty { pen.line(label(i), s, .label).opacity(0.74).privacySensitive(pen.hidden && i.slot == .after) }
                    pen.line(i.value, s).privacySensitive(pen.hidden && i.slot == .prayer)
                }
            }
            if items.count == 1 && !pen.centered { Spacer(minLength: 0) }
        }
        .frame(maxWidth: pen.centered ? nil : .infinity)
    }
    private func label(_ i: LockPen.Item) -> String { Self.label(i) }
    private static func label(_ i: LockPen.Item) -> String { i.slot.tellsItself ? "" : i.value.label }
    /// One fact with its name, in letters of this size.
    static func width(_ pen: LockPen, _ i: LockPen.Item, _ s: CGFloat) -> CGFloat { pen.width(label(i), s, .label) + (label(i).isEmpty ? 0 : s * 0.34) + pen.width(i.value, s) }
}

/// Up to three equal columns: a gauge or a symbol, the value, and what it is.
private struct RectColumns: View {
    let pen: LockPen
    /// What every column shares, so that their rings, values and names stand in line.
    private struct Rule { var wide: CGFloat, ring: CGFloat, value: CGFloat, note: CGFloat, folded: Bool, open: [Int], under: CGFloat }

    var body: some View {
        let u = pen.unit, items = pen.items, long = items.first { $0.value.long }
        var shown = Array(items.filter { !$0.value.long }.prefix(long == nil ? 3 : 2))
        // The leaf opens the row; three columns leave it less room.
        let leaf = pen.design.mark ? (shown.count > 2 ? 18 : 24) * u : 0, bar = pen.hasBar ? 9 * u : 0
        let wide = long == nil ? (pen.room.width - leaf - 9 * u * CGFloat(shown.count - 1)) / CGFloat(max(shown.count, 1)) : 46 * u
        shown = shown.map { short($0, wide) }
        let rule = rule(shown, wide, pen.room.height - bar), columns = shown
        return VStack(spacing: 5 * u) {
            HStack(spacing: 0) {
                if pen.design.mark { pen.leaf(leaf * 0.86).frame(width: leaf, alignment: .leading) }
                if let long {
                    RectPassage(pen: pen, item: long, most: 17 * u * pen.scale, edge: pen.centered || columns.isEmpty ? .center : .leading)
                    if !columns.isEmpty { divider }
                }
                ForEach(columns) { i in
                    if i.id != columns[0].id { divider }
                    column(i, rule)
                }
            }
            if pen.hasBar { pen.bar }
        }
    }
    /// A narrow column has room for «الجمعة ٢٥», not for the month after it; in some languages only for the day's short name.
    private func short(_ i: LockPen.Item, _ wide: CGFloat) -> LockPen.Item {
        guard i.slot == .weekday else { return i }
        let f = DateFormatter(), p = pen.data.prefs
        var parts = Locale.Components(locale: .current)
        parts.numberingSystem = "latn"
        f.locale = Locale(components: parts)
        // Some countries' own calendar is the Hijri one: this day is the civil one, as in the full date.
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = p.city.timeZone
        var v = i.value
        for form in ["EEEE d", "EEE d"] {
            f.dateFormat = form
            v.text = NajwaFormat.render(f.string(from: pen.data.date), p.digits)
            if pen.width(v.text, 12 * pen.unit) <= wide { break }
        }
        return .init(id: i.id, slot: i.slot, value: v)
    }
    private var divider: some View {
        Capsule().fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.42), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
            .frame(width: 0.8).frame(width: 9 * pen.unit)
    }

    private func rule(_ items: [LockPen.Item], _ wide: CGFloat, _ tall: CGFloat) -> Rule {
        let u = pen.unit, want = (items.count > 2 ? 18.5 : 23) * u * pen.scale, most = 9.8 * pen.small
        let sizes = items.map { i in pen.sized(want, in: wide) { pen.width(i.value, $0) } }
        // A date in words does not make the others small: it takes two lines of its own.
        let open = zip(items, sizes).filter { $0.slot.tellsItself && $1 < max(11 * u, most * 1.1) }.map(\.0.id)
        var value = zip(items, sizes).filter { !open.contains($0.0.id) }.map(\.1).min() ?? 15 * u
        let names = items.filter { !open.contains($0.id) }.map(\.value.label).filter { !$0.isEmpty }
        var note = names.map { n in pen.sized(most, in: wide) { pen.width(n, $0, .label) } }.min() ?? 0, folded = false
        // A name is never larger than what it names.
        note = min(note, value * 0.9)
        // A long name is folded in two rather than made too small to read.
        if note > 0, note < 8.6 * u, !names.contains(where: { pen.slanting($0, .label) }) {
            var s = names.map { min(most, value * 0.9, wide / max(pen.widest($0, .label), 0.1)) }.min() ?? most
            while s > note, names.contains(where: { pen.lines($0, s, wide, .label) > 2 }) { s -= 0.25 }
            if s > note + 0.5 { note = s; folded = true }
        }
        // The ring keeps its place over a tall hand.
        let words = items.map(\.value.text).joined()
        value = min(value, (tall - 25 * u - (folded ? note * 2.36 : pen.height(note, names.joined(), .label))) / pen.height(1, words))
        let line = pen.height(value, words)
        let under = max(line + (names.isEmpty ? 0 : folded ? note * 2.36 : pen.height(note, names.joined(), .label)), open.isEmpty ? 0 : 34 * u)
        return Rule(wide: wide, ring: min(25 * u * min(pen.scale, 1.08), max(tall - under - 5 * u, 13 * u)), value: value, note: note, folded: folded, open: open, under: under)
    }
    private func column(_ i: LockPen.Item, _ r: Rule) -> some View {
        let u = pen.unit
        return VStack(spacing: 3 * u) {
            RectGauge(symbol: i.value.symbol, share: i.value.share, side: r.ring).widgetAccentable()
            Group {
                if r.open.contains(i.id) {
                    if let f = pen.fit(i.value.text, in: CGSize(width: r.wide, height: r.under), least: 6 * u, most: 14 * u * pen.scale) { pen.passage(i.value.text, f, .center) }
                    // A city of one long word is broken rather than left out.
                    else { pen.text(i.value.text, 8 * u).multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.8) }
                } else {
                    VStack(spacing: 1.5 * u) {
                        pen.line(i.value, r.value).privacySensitive(pen.hidden && i.slot == .prayer)
                        Group {
                            if r.folded {
                                pen.text(i.value.label, r.note, .label).lineHeight(.exact(points: r.note * 1.12)).lineLimit(2).multilineTextAlignment(.center)
                                    .fixedSize(horizontal: false, vertical: true)
                            } else if r.note > 0 { pen.line(i.value.label, r.note, .label) }
                        }
                        .opacity(0.8).privacySensitive(pen.hidden && i.slot == .after)
                    }
                }
            }
            .frame(height: r.under + 1.5 * u, alignment: r.open.contains(i.id) ? .center : .top)
        }
        .frame(width: r.wide)
    }
}

/// A symbol in a thin ring that shows its share, or on a quiet disc when there is none.
private struct RectGauge: View {
    let symbol: String
    let share: Double?
    let side: CGFloat
    var body: some View {
        let band = side * 0.105
        ZStack {
            if let share {
                Circle().inset(by: band / 2).stroke(lineWidth: band).opacity(0.28)
                Circle().inset(by: band / 2).trim(from: 0, to: min(max(share, 0), 1))
                    .stroke(style: StrokeStyle(lineWidth: band, lineCap: .round)).rotationEffect(.degrees(-90))
                    // From the top and clockwise in every language.
                    .environment(\.layoutDirection, .leftToRight)
            } else { Circle().opacity(0.2) }
            Image(systemName: symbol).font(.system(size: side * (symbol == "person.3.fill" ? 0.32 : 0.4), weight: .semibold))
        }
        .frame(width: side, height: side)
    }
}

/// Up to three rows: the symbol, what it is, and the value at the far edge.
private struct RectLines: View {
    let pen: LockPen
    var body: some View {
        let u = pen.unit, items = pen.items, barH = pen.hasBar ? 8 * u : 0
        // Dates and places say themselves what they are: they stand beside their symbols, and the leaf takes the free edge.
        let bare = items.allSatisfy(\.slot.tellsItself), side = pen.design.mark ? (bare ? 30 : 21) * u : 0
        let wide = pen.room.width - side, each = (pen.room.height - barH) / CGFloat(items.count)
        let want = min((items.count > 2 ? 15 : items.count > 1 ? 19 : 25) * u * pen.scale, each / 1.18)
        let short = items.filter { !$0.value.long }
        // One size for all, unless a long one would make the others too small: that one shrinks alone.
        let size = max(short.map { i in pen.sized(want, in: wide) { $0 * 1.62 + row(i, $0, bare) } }.min() ?? want, want * 0.7)
        func fit(_ i: LockPen.Item) -> CGFloat { pen.sized(size, in: wide - size * 1.62) { row(i, $0, bare) } }
        // In the middle, the rows keep one axis: the symbols of the dates, or the seam between names and values.
        let names = short.map { pen.width($0.value.label, fit($0) * 0.86, .label) }.max() ?? 0, values = short.map { pen.width($0.value, fit($0)) }.max() ?? 0
        let block = min(size * 1.62 + values + (bare ? 0 : names + size * 0.6), wide)
        return HStack(spacing: 0) {
            if pen.design.mark && !bare { pen.leaf(15 * u).widgetAccentable().frame(width: side, alignment: .leading) }
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    ForEach(items) { i in
                        if i.value.long {
                            HStack(spacing: size * 0.42) { symbol(i, size); RectPassage(pen: pen, item: i, most: size * 1.1) }
                        } else { line(i, fit(i), size, bare).frame(maxHeight: each) }
                    }
                }
                .frame(width: pen.centered && short.count == items.count ? block : wide)
                if pen.hasBar { pen.bar.padding(.top, 4 * u) }
            }
            .frame(width: wide)
            if pen.design.mark && bare { pen.leaf(27 * u).widgetAccentable().frame(width: side, alignment: .trailing) }
        }
    }
    private func row(_ i: LockPen.Item, _ s: CGFloat, _ bare: Bool) -> CGFloat {
        (bare ? 0 : pen.width(i.value.label, s * 0.86, .label) + s * 0.6) + pen.width(i.value, s)
    }
    private func symbol(_ i: LockPen.Item, _ s: CGFloat) -> some View {
        // The group of three is far wider than the other symbols.
        Image(systemName: i.value.symbol).font(.system(size: s * (i.slot == .iqama ? 0.56 : 0.76), weight: .semibold)).opacity(0.78).frame(width: s * 1.2, height: s)
    }
    private func line(_ i: LockPen.Item, _ s: CGFloat, _ even: CGFloat, _ bare: Bool) -> some View {
        HStack(spacing: even * 0.42) {
            symbol(i, even)
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                if !bare {
                    pen.line(i.value.label, s * 0.86, .label).opacity(0.78).privacySensitive(pen.hidden && i.slot == .after)
                    Spacer(minLength: 0)
                }
                pen.line(i.value, s, .trailing).privacySensitive(pen.hidden && i.slot == .prayer)
                if bare { Spacer(minLength: 0) }
            }
        }
        .frame(maxWidth: .infinity)
    }
}

/// Today's five prayers, the next one on a plate.
private struct RectTimes: View {
    let pen: LockPen
    var body: some View {
        let u = pen.unit, p = pen.data.prefs
        let cells = prayerCells(p, log: nil, day: pen.data.prayer.today, countdown: pen.data.prayer.countdown, now: pen.data.date)
        let item = pen.items.first, k = pen.small / u
        let gap = 1 * u, pad = 2.6 * u, tall = item == nil ? 1.1 : 1
        let nameWant = 12 * pen.small * tall, timeWant = 15 * u * min(pen.scale, 1.2) * tall
        // Each column is as wide as it needs, and what is left is shared among them.
        func need(_ f: CGFloat) -> [CGFloat] { cells.map { max(pen.hidden ? 0 : pen.width($0.name, nameWant * f, .label), pen.width($0.hour, timeWant * f)) } }
        let free = pen.room.width - gap * 4 - pad * 2 * CGFloat(cells.count), f = pen.sized(1, in: free) { need($0).reduce(0, +) }
        let name = nameWant * f, time = timeWant * f, wide = need(f), spare = max(free - wide.reduce(0, +), 0) / CGFloat(max(cells.count, 1))
        return VStack(spacing: 4 * u) {
            if let item { over(item, 12 * u * k) }
            HStack(spacing: gap) {
                ForEach(Array(cells.enumerated()), id: \.element.id) { n, c in
                    VStack(spacing: 2.5 * u) {
                        if pen.hidden { Image(systemName: sky(c.prayer)).font(.system(size: 11 * u, weight: .semibold)).frame(height: pen.height(name)) }
                        else { pen.line(c.name, name, .label).opacity(c.active ? 1 : 0.86) }
                        pen.line(c.hour, time)
                    }
                    .opacity(c.active ? 1 : c.passed ? 0.75 : 1)
                    .frame(width: wide[n] + pad * 2 + spare).frame(maxHeight: .infinity)
                    .background { if c.active { RoundedRectangle(cornerRadius: 11 * u, style: .continuous).opacity(0.24).widgetAccentable() } }
                }
            }
            .frame(maxHeight: 52 * u * tall)
            if pen.hasBar { pen.bar }
        }
    }
    @ViewBuilder private func over(_ item: LockPen.Item, _ size: CGFloat) -> some View {
        if item.value.long {
            RectPassage(pen: pen, item: item, most: size * 1.1, edge: .center).frame(height: size * 2)
        } else {
            HStack(spacing: size * 0.4) {
                if pen.design.mark { pen.leaf(size * 0.95) }
                RectNotes(pen: pen, items: [item], size: size, room: pen.room.width - size * 1.2)
            }
        }
    }
    /// Hidden details name no prayer: the sky tells the hour.
    private func sky(_ p: Prayer) -> String { switch p { case .fajr: "sun.horizon"; case .sunrise: "sunrise.fill"; case .dhuhr: "sun.max.fill"; case .asr: "sun.min.fill"; case .maghrib: "sunset.fill"; case .isha: "moon.stars.fill" } }
}

/// The day as the sun's path from Fajr to Isha, and the present moment on it.
private struct RectArc: View {
    let pen: LockPen
    var body: some View {
        let u = pen.unit, items = pen.items, W = pen.room.width, H = pen.room.height
        ZStack(alignment: .bottom) {
            if let long = items.first(where: { $0.value.long }) {
                RectSky(pen: pen, drop: 54 * u)
                VStack(spacing: 0) {
                    if let other = items.first(where: { !$0.value.long }) {
                        pen.line(other.value, pen.sized(13 * u, in: 90 * u) { pen.width(other.value, $0) }).privacySensitive(pen.hidden && other.slot == .prayer)
                    }
                    RectPassage(pen: pen, item: long, most: 17 * u * pen.scale, edge: .center)
                }
                .frame(width: 122 * u, height: H - 17 * u)
            } else if pen.centered {
                RectSky(pen: pen, drop: 54 * u)
                under(items).frame(width: W, height: H - 13 * u, alignment: .bottom)
            } else {
                let want = 22 * u * pen.scale, gap = 10 * u
                let size = pen.sized(want, in: W - gap) { s in items.reduce(0) { $0 + pen.width($1.value, s) } }
                RectSky(pen: pen, drop: H - pen.height(size) - 15 * u)
                    .overlay(alignment: .top) { if pen.design.mark { pen.leaf(16 * u).padding(.top, (H - pen.height(size) + 12 * u) / 2 - 8 * u) } }
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    ForEach(items) { i in
                        if i.id != items[0].id { Spacer(minLength: 0) }
                        pen.line(i.value, size, i.id == 0 ? .leading : .trailing).privacySensitive(pen.hidden && i.slot == .prayer)
                    }
                }
            }
        }
    }
    /// The leaf, the name and the wait under the vault.
    private func under(_ items: [LockPen.Item]) -> some View {
        let u = pen.unit
        return VStack(spacing: 0) {
            let alone = items.count < 2
            if pen.design.mark && (alone || pen.scale < 1.15) { pen.leaf((alone ? 16 : 9) * u).padding(.bottom, (alone ? 5 : 1) * u) }
            ForEach(items) { i in
                let want = (i.id == 0 && items.count > 1 ? 17 : 22) * u * pen.scale, room = (i.id == 0 ? 104 : 124) * u
                pen.line(i.value, pen.sized(want, in: room) { pen.width(i.value, $0) }).privacySensitive(pen.hidden && i.slot == .prayer)
            }
        }
    }
}

private struct RectSky: View {
    @Environment(\.layoutDirection) private var direction
    let pen: LockPen
    /// How far the ends stand under the top.
    let drop: CGFloat
    var body: some View {
        let u = pen.unit, place = now, dots = self.dots, next = pen.data.prayer.countdown.flatMap { $0.phase == .adhan ? $0.prayer : nil }
        Canvas { ctx, size in
            let edge = 8 * u, half = size.width / 2 - edge, h = min(drop, half), r = (half * half + h * h) / (2 * h), wide = asin(half / r)
            func point(_ t: Double) -> CGPoint {
                let a = (2 * t - 1) * wide, x = size.width / 2 + r * sin(a) * (direction == .rightToLeft ? -1 : 1)
                return CGPoint(x: x, y: 8 * u + r - r * cos(a))
            }
            func path(_ a: Double, _ b: Double) -> Path { Path { p in p.move(to: point(a)); for i in 1...48 { p.addLine(to: point(a + (b - a) * Double(i) / 48)) } } }
            func disc(_ c: CGPoint, _ q: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - q, y: c.y - q, width: q * 2, height: q * 2)) }
            let line = StrokeStyle(lineWidth: 2.6 * u, lineCap: .round)
            ctx.drawLayer { l in
                l.stroke(path(0, 1), with: .color(.white.opacity(0.34)), style: line)
                if pen.design.bar { l.stroke(path(0, place), with: .color(.white), style: line) }
                l.blendMode = .destinationOut
                for d in dots { l.fill(disc(point(d.at), 4.6 * u), with: .color(.white)) }
                l.fill(disc(point(place), 8.2 * u), with: .color(.white))
            }
            for d in dots where abs(d.at - place) > 0.036 {
                let c = point(d.at)
                if d.prayer == next { ctx.stroke(disc(c, 2.7 * u), with: .color(.white), lineWidth: 1.7 * u) }
                else { ctx.fill(disc(c, 2.5 * u), with: .color(.white.opacity(d.at < place ? 1 : 0.62))) }
            }
            let c = point(place)
            ctx.fill(disc(c, 7.4 * u), with: .color(.white.opacity(0.26)))
            ctx.fill(disc(c, 4.6 * u), with: .color(.white))
        }
        .frame(width: pen.room.width, height: pen.room.height)
    }

    /// The ends of the path are left for the night: before Fajr, and after Isha has been called.
    private static let tail = 0.085
    private var span: (Date, Date)? { pen.data.prayer.today.time(.fajr).flatMap { a in pen.data.prayer.today.time(.isha).flatMap { a < $0 ? (a, $0) : nil } } }
    private func at(_ d: Date) -> Double {
        guard let (a, b) = span else { return 0.5 }
        return Self.tail + (1 - 2 * Self.tail) * d.timeIntervalSince(a) / b.timeIntervalSince(a)
    }
    private var dots: [(prayer: Prayer, at: Double)] { pen.data.prayer.today.prayers.map { ($0.prayer, at($0.time)) } }
    private var now: Double {
        guard let (a, b) = span else { return 0.5 }
        let d = pen.data.date, share = pen.data.progress
        return d < a ? 0.018 * share : d > b ? 0.982 + 0.018 * share : at(d)
    }
}

/// One text alone, as large as it fits, with its source when there is room.
private struct RectWords: View {
    let pen: LockPen
    var body: some View {
        if let item = pen.items.first { if item.value.until != nil { running(item) } else if pen.design.mark, !pen.centered, !item.value.long, item.slot.tellsItself { beside(item) } else { set(item) } }
    }
    /// The wait alone: large, and running.
    private func running(_ item: LockPen.Item) -> some View {
        let u = pen.unit, note = 12 * pen.small, want = 40 * u * pen.scale
        let size = min(pen.sized(want, in: pen.room.width) { pen.width(item.value, $0) }, (pen.room.height - pen.height(note, item.value.label, .label) - (pen.hasBar ? 12 : 3) * u) / 1.18)
        return VStack(alignment: pen.centered ? .center : .leading, spacing: 3 * u) {
            HStack(spacing: 4 * u) {
                if pen.design.mark { pen.leaf(note * 0.95) }
                pen.line(item.value.label, note, .label).opacity(0.78)
            }
            pen.line(item.value, size, pen.centered ? .center : .leading).widgetAccentable()
            if pen.hasBar { pen.bar.padding(.top, 2 * u) }
        }
        .frame(width: pen.room.width, alignment: pen.centered ? .center : .leading)
    }
    /// A short word that needs no name under it has the leaf at its side, not alone on a line of its own.
    private func beside(_ item: LockPen.Item) -> some View {
        let u = pen.unit, leaf = 26 * u, gap = 9 * u, room = CGSize(width: pen.room.width - leaf * 0.8 - gap, height: pen.room.height - (pen.hasBar ? 9 * u : 0))
        return VStack(alignment: .leading, spacing: 5 * u) {
            HStack(spacing: gap) {
                pen.leaf(leaf)
                if let said = pen.whole(item, in: room, least: 7.5 * u, most: 27 * u * pen.scale) { pen.passage(said.text, said.fit, .leading).widgetAccentable() }
            }
            if pen.hasBar { pen.bar }
        }
        .frame(width: pen.room.width, alignment: .leading)
    }
    private func set(_ item: LockPen.Item) -> some View {
        let u = pen.unit, H = pen.room.height, note = 9.5 * pen.small, most = 27 * u * pen.scale
        let source = item.value.long ? item.value.label : item.slot.tellsItself ? "" : item.value.label
        let barH = pen.hasBar ? 9 * u : 0, foot = pen.height(note) + 3 * u
        let alone = pen.whole(item, in: CGSize(width: pen.room.width, height: H - barH), least: 7.5 * u, most: most)
        let shared = pen.whole(item, in: CGSize(width: pen.room.width, height: H - barH - foot), least: 7.5 * u, most: most)
        // The source is left out when the words would shrink too much for it.
        let noted = (!source.isEmpty || pen.design.mark) && shared.map { s in s.text == alone?.text && (s.fit.size >= (pen.design.mark ? 10 : 13) * u || s.fit.size >= (alone?.fit.size ?? 0) * 0.94) } == true
        let said = noted ? shared : alone
        let credit = said?.text == item.value.text ? source : pen.shortSource(said?.text)
        return VStack(alignment: pen.centered ? .center : .leading, spacing: 3 * u) {
            VStack(alignment: pen.centered ? .center : .leading, spacing: 3 * u) {
                if let said { pen.passage(said.text, said.fit, pen.centered ? .center : .leading).widgetAccentable() }
                if noted {
                    let s = pen.sized(note, in: pen.room.width - 14 * u) { pen.width(credit, $0, .label) }
                    HStack(spacing: 4 * u) {
                        if pen.design.mark { pen.leaf(9 * u) }
                        if !credit.isEmpty { pen.line(credit, s, .label).opacity(0.75) }
                    }
                }
            }
            // The source stands under the beginning of its words.
            .transformEnvironment(\.layoutDirection) { if LockPen.vowelled(said?.text ?? "") { $0 = .rightToLeft } }
            if pen.hasBar { pen.bar.padding(.top, 2 * u) }
        }
        .frame(width: pen.room.width, alignment: pen.centered ? .center : .leading)
    }
}

private extension LockPen {
    func shortSource(_ text: String?) -> String { Adhkar.shortDhikr.first { $0.text == text }?.source ?? "" }
}
