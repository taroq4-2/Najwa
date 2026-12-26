import SwiftUI
import WidgetKit
import NajwaCore

// The two small places of the Lock Screen: the round one under the clock and the line over it.
// iOS paints both in one tint of its own, so rank is told by size, weight and strength alone.

/// The round place, in its eight looks (the last three are in LockRoundMore). It fills whatever square iOS gives (58 to 76 points).
struct LockRoundView: View {
    @Environment(\.isLuminanceReduced) private var dim
    let design: LockDesign
    let data: LockData

    var body: some View {
        GeometryReader { g in
            let side = min(g.size.width, g.size.height)
            face(side).frame(width: side, height: side).position(x: g.size.width / 2, y: g.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(data.spoken([design.roundSlot(1), design.roundSlot(0)]))
    }

    @ViewBuilder private func face(_ side: CGFloat) -> some View {
        let words = RoundWords(design, data), u = side / 76
        switch design.round {
        case .ring:
            ZStack {
                RoundGauge(gauge: words.gauge, side: side)
                RoundTiers(words: words, design: design, side: side, room: 31.5 * u)
            }
        case .dial:
            ZStack {
                RoundGauge(gauge: words.gauge, side: side, open: true)
                RoundTiers(words: words, design: design, side: side, room: 31.5 * u, foot: true)
            }
        case .mark: RoundMark(words: words, design: design, side: side)
        case .orbit: RoundOrbit(words: words, design: design, data: data, side: side)
        case .moon: RoundMoon(words: words, design: design, data: data, side: side)
        case .night: RoundNight(words: words, design: design, data: data, side: side)
        case .stack:
            ZStack {
                if RunningBar.live { AccessoryWidgetBackground() } else { Circle().opacity(0.15) }
                RoundStack(words: words, design: design, side: side)
            }
            .clipShape(Circle())
        case .solid:
            // The words are cut out of the disc, so the wallpaper itself writes them; the wait is a fine groove round them.
            let line = design.bar && words.gauge.share != nil
            ZStack {
                Circle().opacity(dim ? 0.6 : 0.94)
                if line { RoundGauge(gauge: words.gauge, side: side - 6 * u, width: 2.4 * u).blendMode(.destinationOut) }
                RoundTiers(words: words, design: design, side: side, room: (line ? 31 : 34) * u, soft: 1).blendMode(.destinationOut)
            }
            .compositingGroup()
        }
    }
}

extension LockData {
    /// The day's name in the city.
    fileprivate var weekday: String {
        var style = Date.FormatStyle.dateTime.weekday(.wide)
        style.timeZone = prefs.city.timeZone
        return date.formatted(style)
    }
    /// What VoiceOver reads. A wait is told by the hour it ends: the seconds left would be old by the time they are read out.
    func spoken(_ slots: [LockSlot]) -> String {
        var said: [String] = []
        for slot in slots {
            let v = value(slot), words: String
            if v.until != nil, let c = prayer.countdown { words = (c.phase == .adhan ? T("system_adhan") + " " : "") + c.detail(prefs) }
            else { words = v.label.isEmpty || slot == .prayer || v.long ? v.text : v.label + " " + v.text }
            if !words.isEmpty, !said.contains(words) { said.append(words) }
        }
        return said.isEmpty ? T("system_brand") : said.joined(separator: " · ")
    }
}

// MARK: The line over the clock

/// The one line iOS writes over the clock: a symbol and a single text, some twenty-five letters, in iOS's own face.
/// Richer wordings come first and the first that fits is shown, so nothing is ever cut by iOS.
struct LockInlineView: View {
    let design: LockDesign
    let data: LockData

    var body: some View {
        let lines = InlineWords.lines(design, data), symbol = design.mark ? InlineWords.symbol(design, data) : nil
        ViewThatFits(in: .horizontal) {
            ForEach(lines.indices, id: \.self) { i in
                if let symbol { Label { lines[i] } icon: { Image(systemName: symbol) } } else { lines[i] }
            }
        }
        .lineLimit(1)
        .labelStyle(.titleAndIcon)
        .environment(\.locale, DigitStyle.locale)
        .privacySensitive(data.prefs.hideDetails && design.inline.contains { [.prayer, .after].contains($0) })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(data.spoken(design.inline))
    }
}

private enum InlineWords {
    /// The place of the running time inside a sentence.
    private static let hole = "\u{FFFC}"

    static func lines(_ design: LockDesign, _ data: LockData) -> [Text] {
        let slots = shown(design, data)
        var out: [String] = []
        if slots.contains(.prayer), let time = slots.first(where: { [.adhan, .countdown].contains($0) }) {
            let name = data.prayer.lockName
            if time == .adhan { out = [name + " " + own(data.value(.adhan).text)] }
            // Hidden, it is only an adhan that is near.
            else if data.prayer.countdown?.phase == .adhan { out = data.prefs.hideDetails ? [wait(data, nil)] : [wait(data, name), name + " " + hole] }
            else { out = [name + " · " + wait(data, nil), wait(data, nil)] }
        } else if let long = slots.first(where: { $0 == .dhikr }) {
            let whole = data.value(long).text.replacingOccurrences(of: "\n", with: " "), short = LockSacred.short(data, room: 24)
            // A dhikr with a source is whole or gives its place to a short one; the person's own is shortened between two words.
            let words = data.dhikr?.source.isEmpty == false ? [LockSacred.width(whole) <= 34 ? whole : nil, short].compactMap { $0 } : [whole] + [30, 24, 18].map { LockSacred.shortened(whole, $0) }
            let other = slots.first { $0 != .dhikr }.map { say($0, data) }
            out = (other.map { o in words.map { o + " · " + $0 } } ?? []) + words
        } else {
            let all = slots.map { say($0, data) }
            out = all.count > 1 ? [all.joined(separator: " · "), slots.map { say($0, data, brief: true) }.joined(separator: " · ")] + all : all
            // The person's own words shortened between two words.
            if slots.first == .text { out.insert(contentsOf: [30, 24, 18].map { LockSacred.shortened(say(.text, data), $0) }, at: min(1, out.count)) }
        }
        return (out.isEmpty ? [T("system_brand")] : out).map { line($0, data) }
    }

    static func symbol(_ design: LockDesign, _ data: LockData) -> String? {
        guard let slot = shown(design, data).first, ![.dhikr, .text].contains(slot) else { return nil }
        guard [.prayer, .adhan, .countdown, .iqama].contains(slot) else { return data.value(slot).symbol }
        return data.prefs.hideDetails ? nil : data.prayer.countdown.map { AlertArt.symbol($0.prayer) }
    }

    /// What the design asks for and has something to say, once each.
    private static func shown(_ design: LockDesign, _ data: LockData) -> [LockSlot] {
        var said = Set<String>()
        return design.inline.filter { let v = data.value($0); return !v.isEmpty && said.insert(v.text).inserted }
    }

    /// Times and counts keep their own direction, whatever the language around them.
    private static func own(_ s: String) -> String { "\u{2068}" + s + "\u{2069}" }

    /// One slot in words that stand alone: a number is told what it counts. In brief, a time goes without its "م" and a date without its month.
    private static func say(_ slot: LockSlot, _ data: LockData, brief: Bool = false) -> String {
        let v = data.value(slot)
        switch slot {
        case .countdown: return wait(data, nil)
        case .adhan, .iqama, .after, .sunrise, .lastThird, .silence: return v.label + " " + own(brief ? v.text.components(separatedBy: .whitespaces).first { $0.first?.isNumber == true } ?? v.text : v.text)
        case .prayed, .rawatib, .hasanat, .pages, .adhkar, .tasbeeh, .streak: return data.prefs.hideDetails ? v.text : T("lock_round_short_" + slot.rawValue.lowercased()) + " " + own(v.text)
        case .kahf: return (v.share ?? 0) > 0 ? v.label + " " + own(v.text) : v.text
        case .weekday: return brief ? data.weekday + " " + (v.text.split(whereSeparator: { !$0.isNumber }).first ?? "") : v.text
        case .city: return LockSacred.place(v.text, 22)
        default: return v.text.replacingOccurrences(of: "\n", with: " ")
        }
    }

    /// "العصر بعد 1:23:45"
    private static func wait(_ data: LockData, _ name: String?) -> String {
        guard let c = data.prayer.countdown, c.target > data.date else { return say(.adhan, data) }
        return switch c.phase {
        case .adhan: T("lock_round_in", name ?? T("system_adhan"), hole)
        case .iqama: T("lock_round_in", T("label.iqama"), hole)
        case .prayer: T("widget_prayer_ends") + " " + hole
        }
    }
    private static func line(_ words: String, _ data: LockData) -> Text {
        let parts = words.components(separatedBy: hole)
        guard parts.count == 2, let end = data.prayer.countdown?.target else { return Text(verbatim: words) }
        return Text("\(Text(verbatim: parts[0]))\(Text(timerInterval: data.date...max(end, data.date), countsDown: true))\(Text(verbatim: parts[1]))")
    }
}

// MARK: What stands where

/// One thing in a tier of the round place.
enum RoundBit: Equatable {
    /// `name` is a prayer's, covered by iOS on a locked phone when details are hidden.
    case mark, words(String), name(String), symbol(String), running(ClosedRange<Date>)
    /// A place's name of two long words, which stands on two lines.
    var wide: Bool { if case .words(let s) = self, s.contains(" "), LockSacred.width(s) > 9 { true } else { false } }
}

/// The value of the design sorted into its parts, for each look to set out in its own way.
struct RoundWords {
    struct Gauge { var share: Double?, range: ClosedRange<Date>?, parts = 1 }
    /// The large middle: a time without its "م", the day of a date.
    var big: RoundBit?
    /// The person's small word, and what the value itself says around its number.
    var small: RoundBit?, before: RoundBit?, after: RoundBit?
    /// The value in one line, and what it is.
    var whole: RoundBit?, label: RoundBit?
    /// A dhikr or the person's own words: they take the whole middle.
    var long: String?, sacred = false
    /// What a bare number counts; a time or a date needs none.
    var symbol: String?, glyph: RoundBit?
    var gauge = Gauge()

    init(_ design: LockDesign, _ data: LockData) {
        var first = design.roundSlot(0), second = design.roundSlot(1)
        // The small word alone is not left small.
        if data.value(first).isEmpty { first = second; second = .none }
        if first == second { second = .none }
        let v = data.value(first), now = data.value(second)
        func waits(_ s: LockSlot) -> Bool { [.prayer, .adhan, .countdown, .iqama].contains(s) }
        // The wait, or the day's share: of the value, or else of its small word.
        if let slot = [first, second].first(where: { data.value($0).share != nil }) {
            gauge = Gauge(share: data.value(slot).share, range: waits(slot) ? data.range : nil, parts: slot == .prayed ? 5 : 1)
        }
        guard !v.isEmpty else { return }
        if v.long { long = LockSacred.words(slot: first, data, room: 34); sacred = first == .dhikr; return }
        // A time that is not the next prayer's never stands under its name.
        let own = [.after, .sunrise, .lastThird, .silence].contains(first) && [.none, .prayer].contains(second) || first == .iqama && second == .none
        small = own ? RoundWords.bit(v.label, first, data) : now.text == v.text ? nil : RoundWords.bit(now, second, data)
        whole = RoundWords.bit(v, first, data); big = first == .city ? RoundWords.bit(v.text, first, data, room: 22) : whole
        // A prayer is told by its sun or moon, unless its name is hidden.
        symbol = !waits(first) ? v.symbol : design.mark || data.prefs.hideDetails ? nil : data.prayer.countdown.map { AlertArt.symbol($0.prayer) }
        if first.personal { glyph = .symbol(v.symbol) }
        // Under a symbol a short word is enough: "Namaz", not "Bugünkü namazlar" in tiny letters.
        let what = first.personal && !data.prefs.hideDetails && LockSacred.width(v.label) > 12 ? T("lock_round_short_" + first.rawValue.lowercased()) : v.label
        label = (first == .iqama ? nil : small) ?? (what.isEmpty ? nil : .words(what))
        guard v.until == nil, first != .city, first != .prayer else { return }
        // "٣:١٢ م" is a time and a small letter; "١٥ رجب" a day and its month; a weekday stands over its date.
        let marks = CharacterSet(charactersIn: ",،.").union(.whitespaces)
        var parts = v.text.split(whereSeparator: \.isWhitespace).map { $0.trimmingCharacters(in: marks) }.filter { !$0.isEmpty }
        guard parts.count > 1, let i = parts.firstIndex(where: { $0.first?.isNumber == true }) else { return }
        let number = parts.remove(at: i)
        big = .words(number)
        if first == .weekday {
            let day = parts.remove(at: parts.firstIndex(of: data.weekday) ?? 0)
            before = .words(day); whole = .words(day + " " + number)
        }
        if !parts.isEmpty { after = .words(parts.joined(separator: " ")) }
        if first == .hijri || first == .weekday { label = small ?? after }
        // Beside a word there is no doubt between morning and evening; an iqama is told from its adhan.
        else if small != nil { after = first == .iqama && !own ? .words(v.label) : nil }
    }

    private static func bit(_ v: LockValue, _ slot: LockSlot, _ data: LockData) -> RoundBit? {
        if let end = v.until { return .running(data.date...max(end, data.date)) }
        return v.text.isEmpty || v.long ? nil : bit(v.text, slot, data)
    }
    private static func bit(_ text: String, _ slot: LockSlot, _ data: LockData, room: Int = 15) -> RoundBit {
        if data.prefs.hideDetails, [.prayer, .after].contains(slot) { return .name(text) }
        return .words(slot == .city ? LockSacred.place(text, room) : text)
    }
}

/// Sacred words are never cut: where a dhikr has no room, a short whole one takes its place.
enum LockSacred {
    /// The letters that take width; the marks over and under them do not.
    static func width(_ s: String) -> Int { s.unicodeScalars.filter { ![.nonspacingMark, .enclosingMark, .format].contains($0.properties.generalCategory) }.count }

    /// The words hold Arabic letters or figures, for which the chosen face was drawn.
    static func arabic(_ s: String) -> Bool { s.unicodeScalars.contains { (0x0600...0x08FF).contains($0.value) } }

    /// The short adhkar whole within this room, turning with the dhikr of the moment.
    static func short(_ data: LockData, room: Int) -> String? {
        let fit = Adhkar.shortDhikr.filter { width($0.text) <= room }
        guard let first = fit.first else { return nil }
        guard let now = data.dhikr else { return first.text }
        return fit[width(now.text) % fit.count].text
    }

    /// The slot's words within the room: whole if sacred, shortened between two words if the person's own.
    static func words(slot: LockSlot, _ data: LockData, room: Int) -> String {
        let text = data.value(slot).text.replacingOccurrences(of: "\n", with: " ")
        guard width(text) > room else { return text }
        if slot == .dhikr, data.dhikr?.source.isEmpty == false { return short(data, room: room) ?? T("system_brand") }
        return shortened(text, room)
    }

    /// A place's name without what follows its comma.
    static func place(_ text: String, _ room: Int) -> String {
        shortened(text.split(whereSeparator: { ",،(".contains($0) }).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? text, room)
    }

    static func shortened(_ text: String, _ room: Int) -> String {
        guard width(text) > room else { return text }
        var out = ""
        for word in text.split(separator: " ") {
            let next = out.isEmpty ? String(word) : out + " " + word
            if width(next) > room - 1 { break }
            out = next
        }
        // One endless word is left to shrink by itself.
        return out.isEmpty ? text : out + "…"
    }
}

// MARK: Pieces

/// The line round the edge: the wait or the day's share, whole or open at its foot.
struct RoundGauge: View {
    /// iOS draws its own ring for 58 points, this thick; the dial's dot is as large.
    private static let made: CGFloat = 58, thick: CGFloat = 5.5 / 58
    let gauge: RoundWords.Gauge
    let side: CGFloat
    /// A dial of three quarters, with a dot at the present.
    var open = false
    var width: CGFloat?
    private var band: CGFloat { width ?? side * (open ? 0.05 : 0.068) }
    /// From the edge to the middle of the line.
    private var inset: CGFloat { open ? side * Self.thick / 2 : band / 2 }
    private var sweep: Double { open ? 0.75 : 1 }
    private var start: Angle { .degrees(open ? 135 : -90) }

    var body: some View {
        ZStack {
            if gauge.parts > 1, let share = gauge.share { split(share) }
            else if let share = gauge.share {
                if RunningBar.live, let r = gauge.range { running(r) } else { still(min(max(share, 0), 1)) }
            } else {
                // Nothing to measure: a fine line holds the words together.
                arc(0, 1, width: side * 0.016).opacity(0.45)
            }
        }
        .frame(width: side, height: side)
        // Time runs clockwise in every language.
        .environment(\.layoutDirection, .leftToRight)
    }

    private func arc(_ from: Double, _ to: Double, width: CGFloat? = nil) -> some View {
        Circle().inset(by: inset).trim(from: from * sweep, to: to * sweep)
            .stroke(style: StrokeStyle(lineWidth: width ?? band, lineCap: .round)).rotationEffect(start)
    }

    private func still(_ v: Double) -> some View {
        ZStack {
            if open { arc(0, 1, width: side * Self.thick).opacity(0.12) }
            arc(0, 1).opacity(0.26)
            if v > 0 { arc(0, v).opacity(open ? 0.7 : 1) }
            if open { arc(min(v, 0.999), min(v, 0.999) + 0.001, width: side * Self.thick) }
        }
    }
    /// Five prayers are five pieces of the line.
    private func split(_ share: Double) -> some View {
        let n = gauge.parts, done = Int((share * Double(n)).rounded()), gap = Double(band * 1.8 / (.pi * (side - 2 * inset))) / sweep / 2
        return ForEach(0..<n, id: \.self) { i in
            arc(Double(i) / Double(n) + (open && i == 0 ? 0 : gap), Double(i + 1) / Double(n) - (open && i == n - 1 ? 0 : gap)).opacity(i < done ? 1 : 0.26)
        }
    }

    /// In a widget the line moves by itself. iOS runs only a whole ring, so the dial is a longer one with its foot hidden,
    /// and its dot is where the time passed and the time left, each with a round end, lie over one another.
    private func running(_ r: ClosedRange<Date>) -> some View {
        let turn = r.upperBound.timeIntervalSince(r.lowerBound) / sweep, from = r.lowerBound
        func ring(_ range: ClosedRange<Date>, left: Bool, _ degrees: Double) -> some View {
            ProgressView(timerInterval: range, countsDown: left) { EmptyView() } currentValueLabel: { EmptyView() }
                .progressViewStyle(.circular).tint(.white)
                .frame(width: Self.made, height: Self.made).scaleEffect(x: (left ? -1 : 1) * side / Self.made, y: side / Self.made).frame(width: side, height: side)
                .rotationEffect(.degrees(degrees))
        }
        let passed = ring(from...from.addingTimeInterval(turn), left: false, open ? -135 : 0)
        // The time left runs back from the middle of the hidden foot, so that the two meet in one place alone.
        let left = ring(from.addingTimeInterval(-turn / 8)...from.addingTimeInterval(turn * 7 / 8), left: true, 180)
        return ZStack {
            passed.mask { arc(0, 1) }.opacity(open ? 0.7 : 1)
            // Twice over, so that iOS's own faint track nearly goes.
            if open { passed.mask { left }.mask { passed.mask { left } }.mask { arc(0, 1, width: side * Self.thick) } }
        }
    }
}

/// A word, a symbol or a running time at its height in the circle. Words stand by their baseline, so every face sits alike.
struct RoundTier: View {
    let bit: RoundBit?
    let design: LockDesign
    let size: CGFloat
    let y: CGFloat
    /// Half the circle the words must stay in.
    let room: CGFloat
    var strong = false
    var tight = false
    private var lines: Int { strong && !tight && bit?.wide == true ? 2 : 1 }
    var body: some View {
        let far = abs(y) + size * (lines > 1 ? 0.5 : 0.36), width = 2 * max(room * room - far * far, 16).squareRoot()
        Group {
            switch bit {
            case nil: EmptyView()
            case .mark: NajwaMark().frame(width: size * 0.86, height: size)
            case .symbol(let s): Image(systemName: s).font(.system(size: size, weight: .semibold))
            case .words(let s): line(Text(verbatim: s), width)
            case .name(let s): line(Text(verbatim: s), width).privacySensitive()
            case .running(let r): line(Text(timerInterval: r, countsDown: true), width * 0.94).monospacedDigit().contentTransition(.numericText(countsDown: true)).timerDigits()
            }
        }
        .offset(y: y)
    }
    private func line(_ t: Text, _ width: CGFloat) -> some View {
        let arabic = script, face = arabic ? design.font : design.font.forLatin
        // Urdu's own face stands tall and hangs low.
        let nastaliq = arabic && LockFont.nastaliq && UIFont.lock(face) == nil
        let size = size * (lines > 1 ? 0.6 : 1) * face.even * (nastaliq && strong ? 0.86 : 1)
        let sink = 0.32 / max(UIFont.lock(face)?.lineHeight ?? 1.09, 0.6)
        return t.font(face.font(size, strong ? design.weight : design.weight == .light ? .regular : design.weight))
            .multilineTextAlignment(.center).lineLimit(lines).minimumScaleFactor(0.38)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: width)
            .alignmentGuide(VerticalAlignment.center) { lines > 1 ? $0.height / 2 : $0[.firstTextBaseline] - $0.height * sink }
            .offset(y: nastaliq && !strong ? (y < 0 ? -1 : 2) * size / 10 : 0)
    }
    private var script: Bool {
        switch bit {
        case .words(let s), .name(let s): LockSacred.arabic(s)
        default: NajwaFormat.arabicDigits(DigitStyle.current)
        }
    }
}

private extension LockFont {
    /// The Arabic faces have no Latin letters of their own: iOS's stand in for them.
    var forLatin: LockFont { [.rounded, .plain, .serif].contains(self) ? self : .plain }
    /// Some faces are drawn small for their size.
    var even: CGFloat { self == .nile ? 1.2 : self == .damascus ? 1.1 : 1 }
    static let nastaliq = Bundle.main.preferredLocalizations.first == "ur"
}
private extension UIFont {
    /// A named face at one point, for its measures.
    static func lock(_ f: LockFont) -> UIFont? {
        let name: String? = switch f { case .rounded, .plain, .serif: nil; case .naskh: "KFGQPCHAFSUthmanicScript-Regula"; case .geeza: "GeezaPro"; case .damascus: "Damascus"; case .nile: "AlNile" }
        return name.flatMap { UIFont(name: $0, size: 1) }
    }
}

/// Small over large over small, inside a circle.
struct RoundTiers: View {
    let words: RoundWords
    let design: LockDesign
    let side: CGFloat
    let room: CGFloat
    /// The small word stands in the dial's opening.
    var foot = false
    /// The strength of the small words.
    var soft = 0.82
    var body: some View {
        // Larger words push the small ones outwards, and Najwa's mark gives them its place.
        let u = side / 76, k = 1 + (min(max(design.scale, 0.8), 1.3) - 1) * 0.8, j = min(k, 1.06), out = max(k - 1, 0) * 12
        let mark: RoundBit? = design.mark ? .mark : nil, wide = words.big?.wide == true, last = k > 1.1 || wide ? nil : mark
        ZStack {
            if let long = words.long { LongWords(text: long, sacred: words.sacred, design: design, side: side, room: room) }
            else if words.big == nil { NajwaMark().frame(width: 28 * u, height: 33 * u).widgetAccentable() }
            else if foot {
                let low = words.small ?? words.after ?? words.before ?? words.glyph ?? mark
                let high = (words.small != nil ? words.before ?? words.after : words.after != nil ? words.before : nil) ?? (low == .mark ? nil : last)
                RoundTier(bit: high, design: design, size: (high == .mark ? 9.5 : 9) * u, y: -17 * u, room: room - 2 * u).opacity(soft)
                RoundTier(bit: words.big, design: design, size: 19 * u * k, y: 1 * u, room: room - 3 * u, strong: true).widgetAccentable()
                RoundTier(bit: low, design: design, size: 10.5 * u * j, y: 29.3 * u, room: 38.6 * u).opacity(soft)
            } else {
                let over = words.small ?? words.before ?? words.glyph ?? mark
                let under = (words.small != nil ? words.before ?? words.after : words.after) ?? (over == .mark ? nil : last)
                let three = over != nil && under != nil, lone = over == nil && under == nil
                RoundTier(bit: over, design: design, size: (over == .mark ? 11 : 10.5) * u * j, y: ((three || wide ? -18 : -14) - out) * u, room: room).opacity(soft)
                RoundTier(bit: words.big, design: design, size: (lone ? 21 : 20) * u * k, y: (lone ? 0 : three ? 0.5 : over == nil ? -4 : 5) * u, room: room, strong: true).widgetAccentable()
                RoundTier(bit: under, design: design, size: (under == .mark ? 8 : 9.5) * u * j, y: ((three ? 18.5 : 14) + out) * u, room: room).opacity(soft)
            }
        }
    }
}

/// A dhikr or the person's own words, on a few lines in the middle.
struct LongWords: View {
    let text: String
    let sacred: Bool
    let design: LockDesign
    let side: CGFloat
    let room: CGFloat
    var body: some View {
        let u = side / 76, n = LockSacred.width(text)
        let size: CGFloat = n > 26 ? 11 : n > 16 ? 12.5 : 15
        // An Arabic dhikr is read in naskh, in Urdu too.
        let face: LockFont = !LockSacred.arabic(text) ? design.font.forLatin : sacred && LockFont.nastaliq && UIFont.lock(design.font) == nil ? .geeza : design.font
        Text(verbatim: text).font(face.font(size * face.even * u * min(design.scale, 1.15), design.weight))
            .multilineTextAlignment(.center).minimumScaleFactor(0.5)
            .frame(width: room * 1.56, height: room * 1.5).widgetAccentable()
    }
}

/// Najwa's leaf among its orbits; the outermost one is the line of the wait.
private struct RoundMark: View {
    @Environment(\.layoutDirection) private var direction
    let words: RoundWords
    let design: LockDesign
    let side: CGFloat
    var body: some View {
        let u = side / 76, x: CGFloat = direction == .rightToLeft ? -1 : 1
        ZStack {
            // Three quiet bands entering from the upper corner, as on every surface of Najwa.
            ForEach([58, 45, 32], id: \.self) { (r: Int) in
                let d = CGFloat(r) * 2 * u
                Circle().opacity(0.07).overlay { Circle().stroke(lineWidth: 0.8 * u).opacity(0.24) }
                    .frame(width: d, height: d).offset(x: 17 * u * x, y: -25 * u)
            }
            .frame(width: side, height: side).clipShape(Circle().inset(by: 3.5 * u)).opacity(words.long == nil ? 1 : 0.5)
            RoundGauge(gauge: words.gauge, side: side, width: 2.6 * u)
            if let long = words.long {
                LongWords(text: long, sacred: words.sacred, design: design, side: side, room: 32 * u)
            } else if words.whole != nil {
                NajwaMark().frame(width: 23 * u, height: 27 * u).offset(y: -8.5 * u)
                RoundTier(bit: words.whole, design: design, size: 12.5 * u * min(max(design.scale, 0.8), 1.15), y: 17.8 * u, room: 32.5 * u).widgetAccentable()
            } else {
                NajwaMark().frame(width: 34 * u, height: 40 * u).widgetAccentable()
            }
        }
    }
}

/// A symbol over the value over what it is, on iOS's soft ground.
private struct RoundStack: View {
    let words: RoundWords
    let design: LockDesign
    let side: CGFloat
    var body: some View {
        let u = side / 76, k = 1 + (min(max(design.scale, 0.8), 1.3) - 1) * 0.8, room = 34.5 * u
        ZStack {
            if let long = words.long { LongWords(text: long, sacred: words.sacred, design: design, side: side, room: room) }
            else if words.big == nil { NajwaMark().frame(width: 28 * u, height: 33 * u).widgetAccentable() }
            else {
                RoundTier(bit: words.symbol.map { .symbol($0) } ?? .mark, design: design, size: (words.symbol == nil ? 16 : 14) * u, y: (words.label == nil ? -14 : -20) * u, room: room).opacity(0.9)
                RoundTier(bit: words.big?.wide == true ? words.whole : words.big, design: design, size: 19.5 * u * k, y: (words.label == nil ? 8 : 1.5) * u, room: room, strong: true, tight: true).widgetAccentable()
                RoundTier(bit: words.label, design: design, size: 9 * u * min(k, 1.06), y: 20.5 * u, room: room).opacity(0.8)
            }
        }
    }
}
