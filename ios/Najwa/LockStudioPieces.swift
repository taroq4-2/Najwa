import SwiftUI
import NajwaCore

// The parts of the Lock Screen studio: drawn layouts, cards, rows and the guide. The pages are in LockStudioView and LockEditorView.

/// The three shapes iOS gives on the Lock Screen.
enum StudioShape: String, CaseIterable, Identifiable {
    case wide, round, line
    var id: String { rawValue }
    var title: String { T("studio_shape_" + rawValue) }
}

/// One place the person fills in a shape.
struct StudioPlace: Identifiable, Hashable {
    let shape: StudioShape, index: Int, key: String
    var id: String { shape.rawValue + "\(index)" }
    var title: String { T("studio_place_" + key) }
}

/// The families of what can fill a place, as the picker lists them.
enum StudioGroup: String, CaseIterable, Identifiable {
    case prayer, time, worship, words
    var id: String { rawValue }
    var title: String { T("studio_group_" + rawValue) }
    var slots: [LockSlot] {
        switch self {
        case .prayer: [.prayer, .adhan, .countdown, .iqama, .after, .silence]
        case .time: [.hijri, .weekday, .sunrise, .lastThird, .city]
        case .worship: [.prayed, .rawatib, .streak, .hasanat, .pages, .adhkar, .tasbeeh]
        case .words: [.dhikr, .text]
        }
    }
}

extension LockSlot {
    /// Its sign in the lists, the same whatever the hour.
    var studioSymbol: String {
        switch self {
        case .none: "circle.dashed"; case .prayer: "building.columns.fill"; case .adhan: "speaker.wave.2.fill"; case .countdown: "timer"
        case .iqama: "person.3.fill"; case .after: "arrow.forward.circle.fill"; case .silence: "moon.fill"; case .rawatib: "sun.haze.fill"; case .hijri: "moon.stars.fill"; case .weekday: "calendar"
        case .city: "mappin.and.ellipse"; case .sunrise: "sunrise.fill"; case .lastThird: "sparkles"; case .prayed: "checkmark.circle.fill"
        case .hasanat: "sparkle"; case .pages: "book.fill"; case .adhkar: "text.book.closed.fill"; case .tasbeeh: "hand.tap.fill"
        case .streak: "flame.fill"; case .kahf: "book.pages.fill"; case .dhikr: "quote.opening"; case .text: "character.cursor.ibeam"
        }
    }
    var studioColor: Color {
        switch self {
        case .none: Ui.secondary
        case .prayer, .adhan, .countdown, .iqama, .after, .silence: Ui.mint
        case .hijri, .weekday, .city, .sunrise, .lastThird: Ui.amber
        case .prayed, .rawatib, .streak, .hasanat, .pages, .adhkar, .tasbeeh, .kahf: Madar.deepAccent(.prayer)
        case .dhikr, .text: Ui.coral
        }
    }
    /// Counted from the prayer log: still while it is off.
    var needsLog: Bool { self == .prayed || self == .rawatib || self == .streak }
}

extension LockDesign {
    static let most = 24
    var isReady: Bool { LockDesign.ready.contains { $0.id == id } }
    /// The name the person gave, or that of Najwa's own design.
    var studioTitle: String { isReady ? T("lock_ready_" + id) : name.isEmpty ? T("studio_unnamed") : name }
    /// A line that tells it from the others.
    var studioHelp: String { isReady ? T("lock_ready_" + id + "_help") : moments.isEmpty ? rect.studioTitle + " · " + round.studioTitle : rect.studioTitle + " · " + T("studio_moments") }

    /// The places of a shape as it is laid out now, in reading order.
    func places(_ shape: StudioShape) -> [StudioPlace] {
        let keys: [String] = switch shape {
        case .wide:
            switch rect {
            case .hero: ["big", "side", "below", "beside"]
            case .columns: ["column1", "column2", "column3"]
            case .lines: ["line1", "line2", "line3"]
            case .times: ["over_times"]
            case .arc: ["arc_name", "arc_value"]
            case .words: ["words"]
            case .solo: ["solo", "under_solo"]
            case .date: ["date1", "date2"]
            case .night: ["vault"]
            case .week: ["week"]
            }
        case .round: switch round { case .ring, .dial, .solid, .orbit, .night: ["middle", "small"]; case .mark: ["under_mark"]; case .stack: ["middle"]; case .moon: ["under_moon"] }
        case .line: ["first", "second"]
        }
        return keys.enumerated().map { StudioPlace(shape: shape, index: $0.offset, key: $0.element) }
    }
    subscript(place: StudioPlace) -> LockSlot {
        get { switch place.shape { case .wide: slot(place.index); case .round: roundSlot(place.index); case .line: inline.indices.contains(place.index) ? inline[place.index] : .none } }
        set {
            func put(_ list: inout [LockSlot]) { while list.count <= place.index { list.append(.none) }; list[place.index] = newValue }
            switch place.shape { case .wide: put(&slots); case .round: put(&roundSlots); case .line: put(&inline) }
        }
    }
    /// What a shape shows now, without the places its layout leaves out.
    func shown(_ shape: StudioShape) -> [LockSlot] { places(shape).map { self[$0] } }
    /// The person's words stand somewhere in it.
    var showsWords: Bool { !text.isEmpty && StudioShape.allCases.contains { shown($0).contains(.text) } }
    /// Najwa's or another design's look and content, under this one's own name and words.
    func wearing(_ other: LockDesign) -> LockDesign { var d = other; d.id = id; d.name = name; if d.text.isEmpty { d.text = text }; return d }

    /// A name neither one's own designs nor Najwa's carry yet: «Next prayer 2».
    static func freeName(_ name: String, in list: [LockDesign]) -> String {
        let used = Set((list.filter { !$0.isReady } + ready).map(\.title))
        guard used.contains(name) else { return name }
        return (2...99).lazy.map { name + " " + NajwaFormat.render("\($0)", DigitStyle.current) }.first { !used.contains($0) } ?? name
    }
}
extension LockRect {
    var studioTitle: String { T("studio_rect_" + rawValue.lowercased()) }
    /// The line of time passed has a place in it.
    var hasBar: Bool { ![.solo, .date, .week].contains(self) }
}
extension LockRound { var studioTitle: String { T("studio_round_" + rawValue.lowercased()) } }

/// Changes a design as one step that can be undone.
typealias StudioEdit = ((inout LockDesign) -> Void) -> Void

// MARK: Drawn layouts

/// A layout in a few strokes on a small night ground, with one place lit when its row speaks of it.
struct StudioSketch: View {
    @Environment(\.layoutDirection) private var direction
    let shape: StudioShape
    var rect = LockRect.hero
    var round = LockRound.ring
    var lit: Int?

    var body: some View {
        Canvas { ctx, s in
            // Drawn once from the left; mirrored whole for languages written from the right.
            if direction == .rightToLeft { ctx.translateBy(x: s.width, y: 0); ctx.scaleBy(x: -1, y: 1) }
            switch shape { case .wide: wide(ctx, s); case .round: circle(ctx, s); case .line: line(ctx, s) }
        }
        .overlay { if shape == .round, round == .mark { GeometryReader { g in NajwaMark().fill(ink(nil, 1)).frame(width: g.size.height * 0.34, height: g.size.height * 0.40).position(x: g.size.width / 2, y: g.size.height * 0.40) } } }
        .overlay { if shape == .round, round == .moon { GeometryReader { g in MoonFace(phase: 0.32, south: false).frame(width: g.size.height * 0.62, height: g.size.height * 0.62).position(x: g.size.width / 2, y: g.size.height * 0.36).opacity(lit == nil ? 1 : 0.45) } } }
        .accessibilityHidden(true)
    }

    private func ink(_ place: Int?, _ strength: Double) -> Color {
        guard let lit else { return .white.opacity(strength) }
        return place == lit ? Madar.gold : .white.opacity(strength * 0.42)
    }
    /// A word or a value: a rounded bar in parts of the whole.
    private func bar(_ ctx: GraphicsContext, _ s: CGSize, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ place: Int?, _ strength: Double) {
        let r = CGRect(x: s.width * x, y: s.height * y, width: s.width * w, height: s.height * h)
        ctx.fill(Path(roundedRect: r, cornerRadius: min(r.height / 2, 4), style: .continuous), with: .color(ink(place, strength)))
    }
    private func wide(_ ctx: GraphicsContext, _ s: CGSize) {
        switch rect {
        case .hero:
            bar(ctx, s, 0, 0.12, 0.46, 0.27, 0, 1); bar(ctx, s, 0.66, 0.15, 0.34, 0.21, 1, 0.85)
            bar(ctx, s, 0, 0.55, 1, 0.07, nil, 0.35); bar(ctx, s, 0, 0.55, 0.58, 0.07, nil, 0.9)
            bar(ctx, s, 0, 0.78, 0.32, 0.13, 2, 0.6); bar(ctx, s, 0.68, 0.78, 0.32, 0.13, 3, 0.6)
        case .columns:
            for i in 0..<3 { let x = 0.02 + Double(i) * 0.355; 
                let q = s.height * 0.30
                ctx.stroke(Path(ellipseIn: CGRect(x: s.width * (x + 0.125) - q / 2, y: s.height * 0.05, width: q, height: q)), with: .color(ink(i, 0.6)), lineWidth: max(s.height * 0.06, 1.6))
                bar(ctx, s, x, 0.48, 0.25, 0.22, i, 1); bar(ctx, s, x + 0.03, 0.81, 0.19, 0.11, i, 0.55)
            }
        case .lines:
            for (i, w) in [0.34, 0.24, 0.30].enumerated() { let y = 0.10 + Double(i) * 0.32; bar(ctx, s, 0, y, 0.09, 0.17, i, 0.6); bar(ctx, s, 0.15, y, w, 0.17, i, 0.6); bar(ctx, s, 0.68 + w * 0.2, y, 0.32 - w * 0.2, 0.17, i, 1) }
        case .times:
            bar(ctx, s, 0.24, 0.05, 0.52, 0.13, 0, 0.6)
            let on = CGRect(x: s.width * 0.40, y: s.height * 0.30, width: s.width * 0.20, height: s.height * 0.66)
            ctx.fill(Path(roundedRect: on, cornerRadius: 4, style: .continuous), with: .color(ink(nil, 0.24)))
            for i in 0..<5 { let x = 0.02 + Double(i) * 0.205; bar(ctx, s, x, 0.42, 0.13, 0.12, nil, i == 2 ? 1 : 0.5); bar(ctx, s, x, 0.66, 0.13, 0.18, nil, i == 2 ? 1 : 0.75) }
        case .arc:
            func arc(_ to: Double) -> Path { Path { p in for k in 0...40 { let t = Double(k) / 40 * to, at = CGPoint(x: s.width * (0.03 + 0.94 * t), y: s.height * (0.56 - 0.46 * sin(.pi * t))); k == 0 ? p.move(to: at) : p.addLine(to: at) } } }
            let pen = StrokeStyle(lineWidth: max(s.height * 0.06, 1.6), lineCap: .round)
            ctx.stroke(arc(1), with: .color(ink(nil, 0.35)), style: pen); ctx.stroke(arc(0.62), with: .color(ink(nil, 0.95)), style: pen)
            if let end = arc(0.62).currentPoint { let r = s.height * 0.09; ctx.fill(Path(ellipseIn: CGRect(x: end.x - r, y: end.y - r, width: r * 2, height: r * 2)), with: .color(ink(nil, 1))) }
            bar(ctx, s, 0, 0.74, 0.36, 0.22, 0, 1); bar(ctx, s, 0.66, 0.74, 0.34, 0.22, 1, 0.85)
        case .words:
            for (i, w) in [0.92, 0.78, 0.46].enumerated() { bar(ctx, s, (1 - w) / 2, 0.14 + Double(i) * 0.29, w, 0.15, 0, i == 2 ? 0.7 : 0.95) }
        case .solo:
            let q = s.height * 0.84, c = CGPoint(x: q / 2, y: s.height / 2), pen = StrokeStyle(lineWidth: max(s.height * 0.08, 2), lineCap: .round)
            func ring(_ to: Double) -> Path { Path { $0.addArc(center: c, radius: q / 2 - 1, startAngle: .degrees(-90), endAngle: .degrees(to), clockwise: false) } }
            ctx.stroke(ring(270), with: .color(ink(nil, 0.35)), style: pen); ctx.stroke(ring(130), with: .color(ink(nil, 1)), style: pen)
            bar(ctx, s, 0.53, 0.24, 0.45, 0.32, 0, 1); bar(ctx, s, 0.53, 0.68, 0.30, 0.13, 1, 0.6)
        case .date:
            bar(ctx, s, 0.02, 0.12, 0.13, 0.76, nil, 1); bar(ctx, s, 0.20, 0.12, 0.13, 0.76, nil, 1); bar(ctx, s, 0.41, 0.10, 0.015, 0.80, nil, 0.4)
            bar(ctx, s, 0.50, 0.10, 0.44, 0.28, nil, 1); bar(ctx, s, 0.50, 0.51, 0.46, 0.13, 0, 0.6); bar(ctx, s, 0.50, 0.76, 0.32, 0.13, 1, 0.6)
        case .night:
            for i in 0..<3 {
                let a = Double(i) / 3 + 0.02, b = Double(i + 1) / 3 - 0.02, last = i == 2
                let arc = Path { p in for k in 0...16 { let t = a + (b - a) * Double(k) / 16, at = CGPoint(x: s.width * (0.05 + 0.90 * t), y: s.height * (0.80 - 0.70 * sin(.pi * t))); k == 0 ? p.move(to: at) : p.addLine(to: at) } }
                ctx.stroke(arc, with: .color(ink(nil, last ? 1 : 0.4)), style: StrokeStyle(lineWidth: s.height * (last ? 0.13 : 0.08), lineCap: .round))
            }
            bar(ctx, s, 0.32, 0.46, 0.36, 0.26, 0, 1)
        case .week:
            bar(ctx, s, 0, 0.26, 0.24, 0.26, 0, 1); bar(ctx, s, 0, 0.64, 0.18, 0.12, 0, 0.6)
            let q = s.height * 0.15
            for d in 0..<7 { for p in 0..<5 {
                let r = CGRect(x: s.width * (0.36 + Double(d) * 0.094), y: s.height * (0.03 + Double(p) * 0.2), width: q, height: q)
                ctx.fill(Path(roundedRect: r, cornerRadius: q * 0.3, style: .continuous), with: .color(ink(nil, d == 6 && p > 2 || d == 2 && p == 0 || d == 4 && p == 3 ? 0.28 : 0.95)))
            } }
        }
    }
    private func circle(_ ctx: GraphicsContext, _ s: CGSize) {
        let d = min(s.width, s.height), c = CGPoint(x: s.width / 2, y: s.height / 2), pen = max(d * 0.09, 2)
        func ring(_ from: Double, _ to: Double) -> Path { Path { $0.addArc(center: c, radius: d / 2 - pen / 2, startAngle: .degrees(from), endAngle: .degrees(to), clockwise: false) } }
        /// A bar inside the circle, in parts of its own width.
        func word(_ y: Double, _ w: Double, _ h: Double, _ place: Int?, _ strength: Double, dark: Bool = false) {
            let r = CGRect(x: c.x - d * w / 2, y: c.y - d / 2 + d * y, width: d * w, height: d * h)
            ctx.fill(Path(roundedRect: r, cornerRadius: min(r.height / 2, 4), style: .continuous), with: .color(dark && lit == nil ? Madar.deep.opacity(strength) : ink(place, strength)))
        }
        let style = StrokeStyle(lineWidth: pen, lineCap: .round)
        switch round {
        case .ring:
            ctx.stroke(ring(0, 360), with: .color(ink(nil, 0.3)), style: style); ctx.stroke(ring(-90, 130), with: .color(ink(nil, 1)), style: style)
            word(0.27, 0.26, 0.10, 1, 0.65); word(0.45, 0.46, 0.20, 0, 1)
        case .dial:
            ctx.stroke(ring(135, 405), with: .color(ink(nil, 0.3)), style: style); ctx.stroke(ring(135, 310), with: .color(ink(nil, 1)), style: style)
            word(0.36, 0.46, 0.20, 0, 1); word(0.84, 0.30, 0.12, 1, 0.65)
        case .mark:
            ctx.stroke(ring(0, 360), with: .color(ink(nil, 0.3)), style: style); ctx.stroke(ring(-90, 130), with: .color(ink(nil, 1)), style: style)
            word(0.67, 0.32, 0.12, 0, 0.85)
        case .stack:
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d)), with: .color(ink(nil, 0.16)))
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - d * 0.08, y: c.y - d * 0.36, width: d * 0.16, height: d * 0.16)), with: .color(ink(nil, 0.8)))
            word(0.39, 0.58, 0.23, 0, 1); word(0.71, 0.32, 0.10, nil, 0.6)
        case .solid:
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - d / 2, y: c.y - d / 2, width: d, height: d)), with: .color(ink(nil, 0.95)))
            word(0.26, 0.28, 0.11, 1, 0.6, dark: true); word(0.45, 0.54, 0.22, 0, 1, dark: true)
        case .orbit:
            ctx.stroke(ring(0, 360), with: .color(ink(nil, 0.4)), lineWidth: max(d * 0.035, 1)); ctx.stroke(ring(-30, 40), with: .color(ink(nil, 1)), lineWidth: max(d * 0.06, 1.6))
            for (i, a) in [170.0, -90, -30, 40, 75].enumerated() { let r = d * (i == 2 ? 0.10 : 0.055), q = d / 2 - pen / 2; ctx.fill(Path(ellipseIn: CGRect(x: c.x + q * cos(a * .pi / 180) - r, y: c.y + q * sin(a * .pi / 180) - r, width: r * 2, height: r * 2)), with: .color(ink(nil, 1))) }
            word(0.29, 0.24, 0.10, 1, 0.65); word(0.45, 0.44, 0.20, 0, 1)
        case .moon: word(0.80, 0.36, 0.12, 0, 0.85)
        case .night:
            for i in 0..<3 { ctx.stroke(ring(Double(i) * 120 - 80, Double(i) * 120 + 20), with: .color(ink(nil, i == 2 ? 1 : 0.4)), style: StrokeStyle(lineWidth: pen * (i == 2 ? 1.3 : 0.8), lineCap: .round)) }
            word(0.27, 0.26, 0.10, 1, 0.65); word(0.45, 0.46, 0.20, 0, 1)
        }
    }
    /// The line over the clock, and the clock under it.
    private func line(_ ctx: GraphicsContext, _ s: CGSize) {
        bar(ctx, s, 0.14, 0.08, 0.34, 0.17, 0, 1); bar(ctx, s, 0.54, 0.08, 0.32, 0.17, 1, 1)
        for x in [0.20, 0.35, 0.55, 0.70] { bar(ctx, s, x, 0.42, 0.10, 0.48, nil, 0.45) }
        for y in [0.54, 0.72] { ctx.fill(Path(ellipseIn: CGRect(x: s.width * 0.5 - 1.5, y: s.height * y, width: 3, height: 3)), with: .color(ink(nil, 0.45))) }
    }
}

/// The night ground every sketch and card stands on, in light and dark alike: that of a Lock Screen.
struct StudioGround: View {
    var body: some View { Madar.heroGradient.overlay { OrbitBands(accent: Madar.mint, light: false) } }
}

/// One layout to choose, drawn, with its name under it.
struct StudioChoice<Art: View>: View {
    let title: String
    let on: Bool
    var width: CGFloat = 92
    let pick: () -> Void
    @ViewBuilder let art: Art
    var body: some View {
        Button(action: pick) {
            VStack(spacing: 7) {
                art.padding(13).frame(width: width, height: 62).background(StudioGround())
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding(3)
                    .overlay { RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(on ? Ui.mint : .clear, lineWidth: 2.5) }
                Text(title).font(.caption.weight(on ? .bold : .medium)).foregroundStyle(on ? Ui.mint : Ui.secondary)
                    .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center).frame(width: width + 6)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore).accessibilityLabel(title).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// The layouts of a shape, side by side.
struct StudioLayouts: View {
    let design: LockDesign, shape: StudioShape
    let edit: StudioEdit
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if shape == .round {
                ForEach(LockRound.allCases) { r in StudioChoice(title: r.studioTitle, on: design.round == r, width: 74) { edit { $0.lay(r) } } art: { StudioSketch(shape: .round, round: r) }.id(r) }
            } else {
                ForEach(LockRect.allCases) { r in StudioChoice(title: r.studioTitle, on: design.rect == r) { edit { $0.lay(r) } } art: { StudioSketch(shape: .wide, rect: r) }.id(r) }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

// MARK: What fills it

/// What a place says now, short: a wait runs instead of being told in words.
struct StudioSample: View {
    let value: LockValue, date: Date
    var body: some View {
        Group { if let end = value.until { Text(timerInterval: date...max(end, date), countsDown: true).monospacedDigit().timerDigits() } else { Text(value.text) } }
            .font(.subheadline).foregroundStyle(Ui.secondary).lineLimit(1).minimumScaleFactor(0.7).truncationMode(.tail)
    }
}

/// A place of the design: where it is, what fills it, and what that says now.
struct StudioSlotRow: View {
    @Environment(\.dynamicTypeSize) private var type
    let design: LockDesign, place: StudioPlace, data: LockData
    let open: () -> Void
    var body: some View {
        let slot = design[place], value = data.value(slot)
        Button(action: open) {
            HStack(spacing: 13) {
                StudioSketch(shape: place.shape, rect: design.rect, round: design.round, lit: place.index)
                    .padding(8).frame(width: 60, height: 42).background(StudioGround()).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(place.title).font(.caption).foregroundStyle(Ui.secondary)
                    Text(slot.title).font(.body.weight(.semibold)).foregroundStyle(slot == .none ? Ui.secondary : Ui.text)
                    if type.isAccessibilitySize { StudioSample(value: value, date: data.date) }
                }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 6)
                if !type.isAccessibilitySize { StudioSample(value: value, date: data.date).multilineTextAlignment(.trailing).frame(maxWidth: 116, alignment: .trailing) }
                Image(systemName: "chevron.up.chevron.down").font(.caption.weight(.semibold)).foregroundStyle(Ui.secondary.opacity(0.7))
            }
            .frame(minHeight: 52).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton)
        .accessibilityLabel(place.title).accessibilityValue([slot.title, value.text].filter { !$0.isEmpty }.joined(separator: "، ")).accessibilityHint(T("studio_tap_change"))
    }
}

/// One thing a place can hold, with its value now.
struct StudioFillRow: View {
    @Environment(\.dynamicTypeSize) private var type
    let slot: LockSlot, value: LockValue, date: Date, on: Bool
    var body: some View {
        HStack(spacing: 12) {
            SoftBadge(symbol: slot.studioSymbol, color: slot.studioColor, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(slot.title).font(.body.weight(on ? .semibold : .regular)).foregroundStyle(Ui.text).fixedSize(horizontal: false, vertical: true)
                if type.isAccessibilitySize, !value.isEmpty { StudioSample(value: value, date: date) }
            }.layoutPriority(1)
            Spacer(minLength: 8)
            if !type.isAccessibilitySize { StudioSample(value: value, date: date).multilineTextAlignment(.trailing) }
            Image(systemName: "checkmark").font(.body.weight(.bold)).foregroundStyle(Ui.mint).opacity(on ? 1 : 0)
        }
        .frame(minHeight: 44).contentShape(Rectangle())
        .accessibilityElement(children: .ignore).accessibilityLabel(slot.title).accessibilityValue(value.text).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// The person's own words, up to 200 characters.
struct StudioWords: View {
    @Binding var text: String
    var focus: FocusState<Bool>.Binding
    static let most = 200
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField(T("studio_words_hint"), text: $text, axis: .vertical).lineLimit(2...5).focused(focus).foregroundStyle(Ui.text)
                .padding(14).background(Ui.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(focus.wrappedValue ? Ui.mint : Ui.border, lineWidth: focus.wrappedValue ? 1.5 : 1) }
                .accessibilityIdentifier("studio.words")
                .onChange(of: text) { _, t in let cut = Self.cut(t); if cut != t { text = cut } }
            HStack(alignment: .firstTextBaseline) {
                Text(t: "studio_words_help").fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 12)
                let n = text.unicodeScalars.count
                Text(NajwaFormat.render("\(n)/\(Self.most)", DigitStyle.current)).monospacedDigit().environment(\.layoutDirection, .leftToRight)
                    .foregroundStyle(n >= Self.most ? Ui.amber : Ui.secondary).accessibilityLabel(T("studio_words_count", NajwaFormat.render("\(n)", DigitStyle.current), NajwaFormat.render("\(Self.most)", DigitStyle.current)))
            }
            .font(.caption).foregroundStyle(Ui.secondary)
        }
    }
    /// Cut where the saved design would cut it, so nothing typed is lost later.
    static func cut(_ s: String) -> String { String(String.UnicodeScalarView(s.unicodeScalars.prefix(most))) }
}

// MARK: Style

/// One face, written in itself.
struct StudioFontTile: View {
    let font: LockFont, weight: LockWeight, sample: String, on: Bool
    let pick: () -> Void
    var body: some View {
        Button(action: pick) {
            VStack(spacing: 2) {
                Text(sample).font(font.font(23, weight)).lineLimit(1).minimumScaleFactor(0.6).frame(height: 42)
                Text(font.title).font(.caption2.weight(.medium)).foregroundStyle(on ? Ui.mint : Ui.secondary).lineLimit(1).minimumScaleFactor(0.75)
            }
            .foregroundStyle(Ui.text).padding(.horizontal, 8).padding(.vertical, 8).frame(width: 96, height: 78)
            .background(on ? Ui.selected : Ui.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Ui.mint : Ui.border, lineWidth: on ? 2 : 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore).accessibilityLabel(font.title).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

extension LockFont {
    /// Drawn for Arabic letters alone: other scripts keep the phone's own face.
    var arabicOnly: Bool { [.naskh, .geeza, .damascus, .nile].contains(self) }
    var hasWeights: Bool { self != .naskh }
}

/// All the faces in a row.
struct StudioFonts: View {
    let design: LockDesign, data: LockData
    let edit: StudioEdit
    static let arabicPage: Bool = ["ar", "ur"].contains(Bundle.main.preferredLocalizations.first ?? "ar")
    var body: some View {
        HStack(spacing: 8) {
            ForEach(LockFont.allCases) { f in
                StudioFontTile(font: f, weight: design.weight, sample: f.arabicOnly && !Self.arabicPage ? "نجوى" : data.prayer.lockName, on: design.font == f) { edit { $0.font = f } }.id(f)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }
}

/// Weight, size, place and the small extras; the round shape has no use for all of them.
struct StudioStyle: View {
    let design: LockDesign, shape: StudioShape
    @Binding var scale: Double
    let edit: StudioEdit
    let sliding: (Bool) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            choice("studio_weight", LockWeight.allCases, design.weight) { w in edit { $0.weight = w } } title: { T("studio_weight_" + $0.rawValue.lowercased()) }
                .disabled(!design.font.hasWeights).opacity(design.font.hasWeights ? 1 : 0.45)
            VStack(alignment: .leading, spacing: 6) {
                LabeledContent { Text(NajwaFormat.render("\(Int((scale * 100).rounded()))%", DigitStyle.current)).monospacedDigit().contentTransition(.numericText()).foregroundStyle(Ui.secondary) } label: { label("studio_size") }
                HStack(spacing: 12) {
                    Image(systemName: "textformat.size.smaller").accessibilityHidden(true)
                    Slider(value: $scale, in: 0.8...1.3, step: 0.05) { Text(t: "studio_size") } onEditingChanged: { sliding($0) }
                        .accessibilityValue(NajwaFormat.render("\(Int((scale * 100).rounded()))%", DigitStyle.current)).accessibilityIdentifier("studio.size")
                    Image(systemName: "textformat.size.larger").accessibilityHidden(true)
                }.foregroundStyle(Ui.secondary)
            }
            if shape == .wide {
                choice("studio_align", LockAlign.allCases, design.align) { a in edit { $0.align = a } } title: { T("studio_align_" + $0.rawValue.lowercased()) }
            }
            Divider()
            toggle("studio_mark", design.mark) { on in edit { $0.mark = on } }
            if shape == .wide {
                if design.rect.hasBar { toggle("studio_bar", design.bar) { on in edit { $0.bar = on } } }
                toggle("studio_ground", design.ground) { on in edit { $0.ground = on } }
            }
        }
    }
    private func label(_ key: String) -> some View { Text(t: key).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text) }
    private func choice<V: Hashable & Identifiable>(_ key: String, _ all: [V], _ value: V, set: @escaping (V) -> Void, title: @escaping (V) -> String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            label(key)
            Picker(T(key), selection: Binding(get: { value }, set: { set($0) })) { ForEach(all) { Text(title($0)).tag($0) } }.pickerStyle(.segmented).labelsHidden()
        }
    }
    private func toggle(_ key: String, _ value: Bool, set: @escaping (Bool) -> Void) -> some View {
        Toggle(isOn: Binding(get: { value }, set: { set($0) })) {
            VStack(alignment: .leading, spacing: 2) { label(key); Text(t: key + "_help").font(.caption).foregroundStyle(Ui.secondary) }
        }.accessibilityIdentifier("studio." + key)
    }
}

// MARK: Gallery

/// A shape at its true size on the Lock Screen, made larger or smaller to fill the width given.
struct StudioScaled<Content: View>: View {
    let width: CGFloat, height: CGFloat
    @ViewBuilder let content: Content
    var body: some View {
        Color.clear.aspectRatio(width / height, contentMode: .fit).overlay {
            GeometryReader { g in content.frame(width: width, height: height).scaleEffect(g.size.width / width).frame(width: g.size.width, height: g.size.height) }
        }
    }
}

/// A design among others: its wide shape on a small Lock Screen, its name, and a line about it.
struct StudioCard: View {
    let design: LockDesign, data: LockData, on: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            StudioScaled(width: 184, height: 104) {
                LockRectView(design: design, data: data).frame(width: 160, height: 72).foregroundStyle(.white).environment(\.colorScheme, .dark)
            }
            .background(StudioGround()).clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(design.studioTitle).font(.subheadline.weight(.bold)).foregroundStyle(Ui.text).lineLimit(1).minimumScaleFactor(0.75)
                (Text(design.moments.isEmpty ? "" : "\(Image(systemName: "clock.arrow.2.circlepath")) ") + Text(design.studioHelp)).font(.caption).foregroundStyle(Ui.secondary).lineLimit(2, reservesSpace: true).minimumScaleFactor(0.85)
            }
            .multilineTextAlignment(.leading).padding(.horizontal, 6).padding(.top, 9).padding(.bottom, 6)
        }
        .padding(7)
        .background(on ? Ui.selected : Ui.surface, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 25, style: .continuous).strokeBorder(on ? Ui.mint : Ui.border, lineWidth: on ? 2 : 1) }
        .contentShape([.interaction, .contextMenuPreview], RoundedRectangle(cornerRadius: 25, style: .continuous))
        .accessibilityElement(children: .ignore).accessibilityLabel(design.studioTitle + "، " + design.studioHelp).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// An empty card that begins a new design.
struct StudioNewCard: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "plus").font(.title2.weight(.semibold)).foregroundStyle(Ui.mint).frame(width: 52, height: 52).background(Ui.mint.opacity(0.12), in: Circle())
            Text(t: "studio_new").font(.subheadline.weight(.bold)).foregroundStyle(Ui.text).multilineTextAlignment(.center)
        }
        .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity).frame(minHeight: 150)
        .overlay { RoundedRectangle(cornerRadius: 25, style: .continuous).strokeBorder(Ui.mint.opacity(0.5), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5])) }
        .contentShape(RoundedRectangle(cornerRadius: 25, style: .continuous))
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }
}

/// How a design gets onto the Lock Screen, in three drawn steps.
struct StudioGuide: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(1...3, id: \.self) { i in
                HStack(spacing: 16) {
                    StudioStepArt(step: i).frame(width: 62, height: 92)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(T("studio_step\(i)_title")).font(.subheadline.weight(.bold)).foregroundStyle(Ui.text)
                        Text(T("studio_step\(i)")).font(.footnote).foregroundStyle(Ui.secondary)
                    }.fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// A small phone for each step: a finger held on the screen, the place under the clock, the design chosen in it.
struct StudioStepArt: View {
    let step: Int
    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                StudioGround()
                VStack(spacing: h * 0.045) {
                    Capsule().fill(.white.opacity(0.5)).frame(width: w * 0.34, height: h * 0.028)
                    HStack(spacing: w * 0.05) { ForEach(0..<4, id: \.self) { i in RoundedRectangle(cornerRadius: 1.5).fill(.white.opacity(0.85)).frame(width: w * 0.085, height: h * 0.13).padding(.leading, i == 2 ? w * 0.05 : 0) } }
                    widgets(w, h).padding(.top, h * 0.02)
                    Spacer(minLength: 0)
                }
                .padding(.top, h * 0.13)
                if step == 1 {
                    ZStack {
                        Circle().stroke(Madar.gold.opacity(0.35), lineWidth: 1.5).frame(width: w * 0.62)
                        Circle().stroke(Madar.gold.opacity(0.7), lineWidth: 1.5).frame(width: w * 0.42)
                        Image(systemName: "hand.tap.fill").font(.system(size: w * 0.28)).foregroundStyle(Madar.gold)
                    }.position(x: w / 2, y: h * 0.68)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: w * 0.2, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: w * 0.2, style: .continuous).strokeBorder(Ui.border, lineWidth: 1.5) }
        }
        .accessibilityHidden(true)
    }
    @ViewBuilder private func widgets(_ w: CGFloat, _ h: CGFloat) -> some View {
        switch step {
        case 2:
            RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Madar.gold, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2.5])).frame(width: w * 0.78, height: h * 0.2)
                .overlay { Image(systemName: "plus").font(.system(size: w * 0.17, weight: .bold)).foregroundStyle(Madar.gold) }
        case 3:
            VStack(spacing: h * 0.05) {
                HStack(spacing: w * 0.06) {
                    NajwaMark().fill(Madar.mint).frame(width: w * 0.12, height: h * 0.1)
                    VStack(alignment: .leading, spacing: h * 0.03) { Capsule().fill(.white).frame(width: w * 0.42, height: h * 0.035); Capsule().fill(.white.opacity(0.5)).frame(width: w * 0.28, height: h * 0.025) }
                }.frame(width: w * 0.78, height: h * 0.2).overlay { RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Madar.gold, lineWidth: 1.5) }
                VStack(spacing: h * 0.035) {
                    ForEach(0..<3, id: \.self) { i in
                        HStack(spacing: w * 0.05) { Circle().fill(i == 0 ? Madar.gold : .white.opacity(0.3)).frame(width: w * 0.08); Capsule().fill(.white.opacity(i == 0 ? 0.9 : 0.35)).frame(width: w * [0.4, 0.32, 0.36][i], height: h * 0.03); Spacer(minLength: 0) }
                    }
                }.padding(.horizontal, w * 0.16)
            }
        default: EmptyView()
        }
    }
}

/// A quiet word beside the settings it speaks of, with what to do about it.
struct StudioNote<Action: View>: View {
    let symbol: String, text: String
    @ViewBuilder var action: Action
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.goldInk).padding(.top, 1).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                Text(text).font(.footnote).foregroundStyle(Ui.text).fixedSize(horizontal: false, vertical: true)
                action
            }
            Spacer(minLength: 0)
        }
        .padding(14).background(Ui.goldTint, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}
extension StudioNote where Action == EmptyView { init(symbol: String, text: String) { self.init(symbol: symbol, text: text) { EmptyView() } } }
