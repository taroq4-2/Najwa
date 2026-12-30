import SwiftUI
import WidgetKit
import NajwaCore

// Four more layouts of the wide place: one value beside a ring, the Hijri day as a block, the vault of the night, and the week's prayers.

/// One value, as large as the place allows, beside a fine ring that shows its share or the wait.
struct RectSolo: View {
    let pen: LockPen
    var body: some View {
        let u = pen.unit, items = pen.items, side = min(62 * u, pen.room.height - 6 * u), gap = 11 * u, wide = pen.room.width - side - gap
        HStack(spacing: gap) {
            if let first = items.first { ring(first, side).widgetAccentable() }
            if let long = items.first(where: { $0.value.long }) { RectPassage(pen: pen, item: long, most: 18 * u * pen.scale, edge: pen.centered ? .center : .leading) }
            else if let first = items.first { words(first, items.dropFirst().first, wide).frame(width: wide, alignment: pen.centered ? .center : .leading) }
        }
    }
    private func words(_ i: LockPen.Item, _ under: LockPen.Item?, _ wide: CGFloat) -> some View {
        let u = pen.unit, name = [.hijri, .weekday, .city].contains(i.slot) ? "" : i.value.label
        let over = name.isEmpty ? 0 : pen.sized(12 * pen.small, in: wide) { pen.width(name, $0, .label) }, foot = under == nil ? 0 : 12.5 * pen.small
        let left = pen.room.height - (name.isEmpty ? 0 : pen.height(over, name, .label)) - (under == nil ? 0 : pen.height(foot, under?.value.label ?? "", .label)) - 5 * u
        let size = min(pen.sized((under == nil ? 36 : 31) * u * pen.scale, in: wide) { pen.width(i.value, $0) }, left / pen.height(1, i.value.text))
        return VStack(alignment: pen.centered ? .center : .leading, spacing: 1.5 * u) {
            if !name.isEmpty { pen.line(name, over, .label).opacity(0.78).privacySensitive(pen.hidden && i.slot == .after) }
            pen.line(i.value, size, pen.centered ? .center : .leading).privacySensitive(pen.hidden && i.slot == .prayer)
            if let under { RectNotes(pen: pen, items: [under], size: foot, room: wide) }
        }
    }
    private func ring(_ i: LockPen.Item, _ side: CGFloat) -> some View {
        let waits = [.prayer, .adhan, .countdown, .iqama].contains(i.slot)
        let share = i.value.share ?? (waits ? pen.data.progress : nil)
        // A prayer's sun or moon, unless Najwa's leaf is wanted or the prayer's name is hidden.
        let symbol = !waits ? i.value.symbol : pen.design.mark || pen.hidden ? nil : pen.data.prayer.countdown.map { AlertArt.symbol($0.prayer) }
        return ZStack {
            RoundGauge(gauge: .init(share: share, range: waits ? pen.data.range : nil, parts: i.slot == .prayed ? 5 : 1), side: side, width: side * 0.062)
            if let symbol { Image(systemName: symbol).font(.system(size: side * 0.36, weight: .semibold)) } else { pen.leaf(side * 0.46) }
        }
    }
}

/// The Hijri day as a block: its number very large, its month in the face chosen, and a line or two of the person's own under it.
struct RectDate: View {
    let pen: LockPen
    var body: some View {
        let u = pen.unit, H = pen.room.height, d = pen.data.hijri, items = pen.items, long = items.first { $0.value.long }
        let notes = long == nil ? Array(items.prefix(2)) : [], gap = 10 * u
        let number = pen.sized(min(62 * u * min(pen.scale, 1.12), H * 0.86), in: (notes.count > 1 ? 54 : 66) * u) { pen.width(d.day, $0) }, block = pen.width(d.day, number), wide = pen.room.width - block - gap * 2 - 1.4 * u
        // Two lines under the month are of one size.
        let note = notes.map { i in pen.sized(13 * pen.small, in: wide) { RectNotes.width(pen, i, $0) } }.min() ?? 13 * pen.small
        let under = notes.reduce(0) { $0 + pen.height(note, $1.value.text) + 2 * u } + (long == nil ? 0 : H * 0.48)
        let month = min(pen.sized(30 * u * pen.scale, in: wide) { pen.width(d.month, $0) }, (H - under) / pen.height(1, d.month))
        return HStack(spacing: gap) {
            // Figures stand on their line: raised a little, they stand in the middle to the eye.
            pen.text(d.day, number).lineLimit(1).fixedSize().frame(width: block, height: H).widgetAccentable()
            Capsule().fill(LinearGradient(colors: [.white.opacity(0), .white.opacity(0.55), .white.opacity(0)], startPoint: .top, endPoint: .bottom)).frame(width: 1.4 * u, height: H * 0.9)
            VStack(alignment: pen.centered ? .center : .leading, spacing: 2 * u) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    pen.line(d.month, month)
                    if pen.design.mark, !pen.centered, pen.width(d.month, month) + 18 * u < wide { Spacer(minLength: 0); pen.leaf(15 * u) }
                }
                if let long { RectPassage(pen: pen, item: long, most: 14 * u * pen.scale, edge: pen.centered ? .center : .leading).frame(height: H * 0.48) }
                ForEach(notes) { i in RectNotes(pen: pen, items: [i], size: note, room: wide).opacity(0.92) }
            }
            .frame(width: wide, alignment: pen.centered ? .center : .leading)
        }
    }
}

/// The night as a vault from Maghrib to Fajr in three equal parts, the last the strongest, with the moon where the night has come to.
struct RectNight: View {
    let pen: LockPen
    var body: some View {
        let u = pen.unit, H = pen.room.height, item = pen.items.first, p = pen.data.prefs, foot = 11 * pen.small
        // The room under the vault ends above the two times.
        let vault = VaultShape(width: pen.room.width, drop: H - 28 * u, unit: u), top = 18 * u, inside = H - top - pen.height(foot) - 2 * u
        if let n = pen.data.night {
            ZStack(alignment: .top) {
                NightVault(night: n, now: pen.data.date, runs: pen.design.bar, shape: vault)
                Group {
                    if let item, item.value.long { RectPassage(pen: pen, item: item, most: 15 * u * pen.scale, edge: .center).frame(width: vault.room(at: top + 4 * u), height: inside) }
                    else if let item { value(item, vault, top, inside) }
                    else if pen.design.mark { pen.leaf(28 * u).frame(height: inside) }
                }
                .padding(.top, top)
                HStack(spacing: 0) {
                    end("sunset.fill", NajwaFormat.time(n.maghrib, p), foot); Spacer(minLength: 0); end("sun.horizon.fill", NajwaFormat.time(n.fajr, p), foot)
                }
                // The leaf stands between the two times, where it takes nothing from the words.
                .overlay { if pen.design.mark, item != nil { pen.leaf(foot * 1.05).widgetAccentable() } }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
        }
    }
    private func value(_ i: LockPen.Item, _ vault: VaultShape, _ top: CGFloat, _ inside: CGFloat) -> some View {
        let u = pen.unit, name = [.hijri, .weekday, .city].contains(i.slot) ? "" : i.value.label
        // Each line is as wide as the vault leaves it at its own height.
        let over = name.isEmpty ? 0 : pen.sized(11.5 * pen.small, in: vault.room(at: top + 2 * u)) { pen.width(name, $0, .label) }, named = name.isEmpty ? 0 : pen.height(over, name, .label)
        let size = min(pen.sized(27 * u * min(pen.scale, 1.12), in: vault.room(at: top + named + 4 * u)) { pen.width(i.value, $0) }, (inside - named) / pen.height(1, i.value.text))
        return VStack(spacing: 0) {
            if !name.isEmpty { pen.line(name, over, .label).opacity(0.82).privacySensitive(pen.hidden && i.slot == .after) }
            pen.line(i.value, size).privacySensitive(pen.hidden && i.slot == .prayer)
        }
        .frame(height: inside)
    }
    /// Its two ends, by the sun that sets and the one that comes.
    private func end(_ symbol: String, _ time: String, _ size: CGFloat) -> some View {
        HStack(spacing: size * 0.3) { Image(systemName: symbol).font(.system(size: size * 0.86, weight: .semibold)).opacity(0.8); pen.line(time, size) }
    }
}
/// The curve of the vault, and the room it leaves beneath it.
private struct VaultShape {
    let width: CGFloat, half: CGFloat, radius: CGFloat, unit: CGFloat
    init(width: CGFloat, drop: CGFloat, unit: CGFloat) {
        let half = width / 2 - 9 * unit, h = max(min(drop, half), 1)
        (self.width, self.half, radius, self.unit) = (width, half, (half * half + h * h) / (2 * h), unit)
    }
    /// How wide words may be whose top stands here, clear of the line and of the moon on it.
    func room(at y: CGFloat) -> CGFloat {
        let up = max(radius - (y - 7 * unit), 0)
        return max(2 * (min((radius * radius - up * up).squareRoot(), half) - 8 * unit), 24 * unit)
    }
}
private struct NightVault: View {
    @Environment(\.layoutDirection) private var direction
    let night: LockNight, now: Date
    /// The part of the night that has passed is drawn stronger.
    let runs: Bool
    let shape: VaultShape
    var body: some View {
        let u = shape.unit, share = night.share(at: now)
        Canvas { ctx, size in
            let r = shape.radius, wide = asin(min(shape.half / r, 1)), flip: CGFloat = direction == .rightToLeft ? -1 : 1
            func point(_ t: Double) -> CGPoint { let a = (2 * t - 1) * wide; return CGPoint(x: size.width / 2 + r * sin(a) * flip, y: 7 * u + r - r * cos(a)) }
            func path(_ a: Double, _ b: Double) -> Path { Path { p in p.move(to: point(a)); for i in 1...30 { p.addLine(to: point(a + (b - a) * Double(i) / 30)) } } }
            func disc(_ c: CGPoint, _ q: CGFloat) -> Path { Path(ellipseIn: CGRect(x: c.x - q, y: c.y - q, width: q * 2, height: q * 2)) }
            ctx.drawLayer { l in
                for i in 0..<3 {
                    // Round ends reach past their part: the gaps leave them room.
                    let last = i == 2, line = (last ? 7.4 : 4.4) * u, gap = 0.021, a = Double(i) / 3 + (i == 0 ? 0 : gap), b = Double(i + 1) / 3 - (last ? 0 : gap), style = StrokeStyle(lineWidth: line, lineCap: .round)
                    l.stroke(path(a, b), with: .color(.white.opacity(last ? share == nil ? 1 : 0.5 : 0.34)), style: style)
                    if runs, let share, share > a { l.stroke(path(a, min(share, b)), with: .color(.white), style: style) }
                }
                if let share { l.blendMode = .destinationOut; l.fill(disc(point(share), 9.2 * u), with: .color(.white)) }
            }
            if let share {
                // A crescent, open towards what is left of the night.
                let c = point(share)
                ctx.drawLayer { l in
                    l.fill(disc(c, 6.4 * u), with: .color(.white))
                    l.blendMode = .destinationOut
                    l.fill(disc(CGPoint(x: c.x + 2.9 * u * flip, y: c.y - 1.7 * u), 5.1 * u), with: .color(.white))
                }
            }
        }
        .widgetAccentable()
    }
}

/// The last seven days, each with its five prayers: full where one is recorded, open where it is not, a line on a day of excuse.
struct RectWeek: View {
    let pen: LockPen
    var body: some View {
        let u = pen.unit, H = pen.room.height, item = pen.items.first, week = pen.data.week, letter = 9 * u, gap = 2.8 * u
        let side = (H - pen.height(letter) - gap * 5) / 5, wide = item == nil ? (pen.room.width - gap * 1.5 * 6) / 7 : side
        HStack(spacing: 10 * u) {
            if let item {
                if item.value.long { RectPassage(pen: pen, item: item, most: 13 * u * pen.scale) } else { beside(item).frame(maxWidth: .infinity, alignment: pen.centered ? .center : .leading) }
            }
            HStack(spacing: gap * (item == nil ? 1.5 : 1.2)) {
                ForEach(week.indices, id: \.self) { d in
                    VStack(spacing: gap) {
                        ForEach(0..<5, id: \.self) { q in cell(week[d].marks[q], side * 0.32).frame(width: wide, height: side) }
                        let s = pen.sized(letter, in: wide + gap) { pen.width(week[d].name, $0, .label) }
                        pen.line(week[d].name, s, .label).frame(width: wide, height: pen.height(letter)).opacity(d == 6 ? 1 : 0.68)
                    }
                }
            }
            .widgetAccentable()
        }
    }
    @ViewBuilder private func cell(_ m: LockData.WeekMark, _ r: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: r, style: .continuous)
        switch m {
        case .prayed: shape
        case .open: shape.opacity(0.24)
        case .ahead: shape.strokeBorder(lineWidth: 1.1 * pen.unit).opacity(0.5)
        case .excused: Capsule().frame(height: 2.2 * pen.unit).opacity(0.5)
        }
    }
    private func beside(_ i: LockPen.Item) -> some View {
        let u = pen.unit, room = 62 * u, size = pen.sized(28 * u * pen.scale, in: room) { pen.width(i.value, $0) }, edge: HorizontalAlignment = pen.centered ? .center : .leading
        let name = i.slot == .hijri || i.slot == .weekday || i.slot == .city ? "" : i.value.label, note = min(11 * pen.small, room / max(pen.widest(name, .label), 1))
        return VStack(alignment: edge, spacing: 2 * u) {
            if pen.design.mark { pen.leaf(15 * u) }
            pen.line(i.value, size, pen.centered ? .center : .leading)
            if !name.isEmpty { pen.text(name, note, .label).lineLimit(2).multilineTextAlignment(pen.centered ? .center : .leading).fixedSize(horizontal: false, vertical: true).opacity(0.8) }
        }
        .frame(width: room, alignment: pen.centered ? .center : .leading)
    }
}
