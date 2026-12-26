import WidgetKit
import SwiftUI
import NajwaCore

struct PrayerEntry: TimelineEntry {
    let date: Date
    let prefs: Preferences
    let countdown: Countdown?
    let today: PrayerDay
    var spot = Spot()
    /// The Smart Stack brings Najwa forward from ten minutes before the adhan until the prayer ends.
    var relevance: TimelineEntryRelevance? {
        guard let c = countdown else { return nil }
        let near = c.phase != .adhan || c.target.timeIntervalSince(date) <= 600
        return TimelineEntryRelevance(score: near ? 100 : 5, duration: near ? max(c.target.timeIntervalSince(date), 60) : 0)
    }
    var stage: Stage { countdown?.stage(at: date) ?? .adhan }
    var name: String { countdown.map { prefs.prayerName($0) } ?? T("system_unavailable") }
    /// On the lock screen, hidden details show only that a prayer is near.
    var lockName: String { prefs.hideDetails ? T("system_brand") : name }
    /// The words over the name: on Friday the khutbah comes first, so the prayer is not called begun.
    var heading: String { countdown?.phase == .prayer ? T(countdown?.nowKey(prefs) ?? "widget_prayer_now") : countdown?.phase == .iqama ? T("stage.iqama") : T("stage.next") }
    /// The adhan of the prayer shown, whatever is counted down to now.
    var adhan: Date? { countdown.map { $0.phase == .adhan ? $0.target : today.time($0.prayer) ?? $0.target } }

    static func make(at date: Date, prefs: Preferences, spot: Spot = Spot(), log: PrayerLog? = nil, showing: Countdown? = nil) -> PrayerEntry {
        DigitStyle.refresh(prefs)
        let countdown = showing ?? widgetCountdown(date, prefs, log: log)
        let days = PrayerCalculator().around(date, prefs), civil = CivilDate(date, in: prefs.city.timeZone)
        // The day of the prayer shown: tomorrow's after Isha, and the day before while an Isha runs past midnight.
        let day = countdown.flatMap { c in
            days.last { d in d.time(c.prayer).map { c.phase == .adhan ? abs($0.timeIntervalSince(c.target)) < 1 : $0 <= date } ?? false }
        } ?? days.first { $0.date == civil } ?? days[1]
        return PrayerEntry(date: date, prefs: prefs, countdown: countdown, today: day, spot: spot)
    }
}

/// The running countdown, in the stage's colour.
struct CountdownText: View {
    @Environment(\.najwaPalette) private var palette
    @Environment(\.layoutDirection) private var direction
    let entry: PrayerEntry
    let size: CGFloat
    /// Stands at the reading edge of its place instead of the far one.
    var leading = false
    var body: some View {
        if let c = entry.countdown {
            Text(timerInterval: entry.date...max(c.target, entry.date), countsDown: true)
                .font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(palette.accent(entry.stage))
                // The digits run left to right, so in Arabic the outer edge is their left one.
                .multilineTextAlignment((direction == .rightToLeft) != leading ? .leading : .trailing)
                .contentTransition(.numericText(countsDown: true))
                .timerDigits()
                .lineLimit(1).minimumScaleFactor(0.5)
                .widgetAccentable()
        }
    }
}

/// Mark, name and Hijri date; the city and Android's ↻.
struct WidgetHeader: View {
    @Environment(\.najwaPalette) private var palette
    let entry: PrayerEntry
    var tall = false
    var body: some View {
        HStack(alignment: tall ? .top : .center, spacing: 7) {
            NajwaMark().fill(palette.mark).frame(width: 14, height: 17).widgetAccentable()
            if tall {
                VStack(alignment: .leading, spacing: 1) { name; hijri }
            } else { name; hijri }
            Spacer(minLength: 4)
            Text(entry.prefs.city.name).font(.system(size: 11)).foregroundStyle(palette.secondary).lineLimit(1)
                .padding(.horizontal, 9).padding(.vertical, 3).pane(palette, radius: 11)
            Button(intent: RefreshWidgetsIntent()) { Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.secondary).frame(width: 22, height: 22).padding(11).contentShape(Rectangle()).padding(-11) }
                .buttonStyle(.plain).accessibilityLabel(T("system_refresh"))
        }
    }
    private var name: some View { Text("app.name").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.text) }
    private var hijri: some View {
        Text(NajwaFormat.hijri(entry.date, zone: entry.prefs.city.timeZone, offset: entry.prefs.hijriOffset, digits: entry.prefs.digits)).font(.system(size: 11)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.7)
    }
}

/// What is next: the stage, the prayer with its times beside it, and the countdown.
struct WidgetHero: View {
    @Environment(\.najwaPalette) private var palette
    let entry: PrayerEntry
    var name: CGFloat = 26
    var timer: CGFloat = 30
    /// Small cards leave the times to the row below.
    var detail = true
    /// The tall card has room to write the iqama under the adhan where one line is too short.
    var lines = 1
    var body: some View {
        let accent = palette.accent(entry.stage), warm = entry.stage != .adhan
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(heading).font(.system(size: 11.5, weight: .medium)).foregroundStyle(warm ? accent : palette.secondary).lineLimit(1)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) { title; if detail { times } }
                    VStack(alignment: .leading, spacing: 0) { title; if detail { times } }
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 0) {
                Text(label).font(.system(size: 11.5)).foregroundStyle(warm ? accent : palette.secondary).lineLimit(1)
                CountdownText(entry: entry, size: timer).frame(maxWidth: timer * 4.2, alignment: .trailing)
            }
            .layoutPriority(1)
        }
    }
    private var title: some View { Text(entry.name).font(.system(size: name, weight: .bold)).foregroundStyle(palette.text).lineLimit(1).minimumScaleFactor(0.6).fixedSize(horizontal: false, vertical: true) }
    @ViewBuilder private var times: some View {
        if let c = entry.countdown { Text(c.detail(entry.prefs)).font(.system(size: 12)).foregroundStyle(palette.secondary).lineLimit(lines).minimumScaleFactor(0.7) }
    }
    private var heading: String { T(entry.countdown?.phase == .iqama ? "label.iqama" : entry.countdown?.phase == .prayer ? entry.countdown?.nowKey(entry.prefs) ?? "" : "system_next") }
    private var label: String { T(entry.countdown?.phase == .iqama ? "system_to_iqama" : entry.countdown?.phase == .prayer ? "widget_prayer_ends" : "system_to_adhan") }
}

struct WidgetBar: View {
    @Environment(\.najwaPalette) private var palette
    let entry: PrayerEntry
    var body: some View {
        if let c = entry.countdown, let start = c.start, start < c.target {
            if RunningBar.live { RunningBar(range: start...c.target, color: palette.accent(entry.stage)) }
            else { StageBar(value: c.progress(at: entry.date), color: palette.accent(entry.stage), track: palette.secondary.opacity(0.25), height: 5, dot: false) }
        }
    }
}

struct WidgetRow: View {
    let entry: PrayerEntry
    var size: CGFloat = 11
    var body: some View {
        HStack(spacing: 3) {
            ForEach(prayerCells(entry.prefs, log: nil, day: entry.today, countdown: entry.countdown, now: entry.date)) { PrayerCell(cell: $0, stage: entry.stage, size: size) }
        }
    }
}

struct NajwaWidgetView: View {
    @Environment(\.layoutDirection) private var direction
    @Environment(\.widgetFamily) private var environmentFamily
    @Environment(\.colorScheme) private var scheme
    private var palette: WidgetPalette { WidgetPalette.resolve(entry.prefs.widgetTheme, scheme) }
    let entry: PrayerEntry
    private let forcedFamily: WidgetFamily?
    /// `family` lets the app's preview gallery render a given size outside WidgetKit.
    init(entry: PrayerEntry, family: WidgetFamily? = nil) { self.entry = entry; self.forcedFamily = family }
    private var family: WidgetFamily { forcedFamily ?? environmentFamily }
    var body: some View {
        content.onGlass(entry.prefs, light: palette.light).widgetURL(URL(string: "najwa://home")).environment(\.najwaPalette, palette)
    }
    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryInline:
            if let at = entry.adhan { Text("\(entry.lockName) \(NajwaFormat.time(at, entry.prefs))").privacySensitive(entry.prefs.hideDetails) }
            else { Text(entry.name) }
        case .accessoryCircular:
            if let c = entry.countdown, let start = c.start {
                ProgressView(timerInterval: start...max(c.target, start), countsDown: false) { Text(entry.lockName) } currentValueLabel: {
                    VStack(spacing: -1) {
                        Text(entry.lockName).font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(NajwaFormat.time(entry.adhan ?? c.target, entry.prefs)).font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }.progressViewStyle(.circular)
            } else {
                // A day without this time (far north): the mark, not an empty slot.
                ZStack { AccessoryWidgetBackground(); NajwaMark().frame(width: 16, height: 19) }
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) { NajwaMark().frame(width: 9, height: 11); Text(entry.heading).font(.caption2.weight(.semibold)) }
                if let c = entry.countdown {
                    HStack(alignment: .firstTextBaseline) {
                        Text(entry.lockName).font(.headline).widgetAccentable().privacySensitive(entry.prefs.hideDetails)
                        Spacer()
                        Text(timerInterval: entry.date...max(c.target, entry.date), countsDown: true).font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit()).multilineTextAlignment(direction == .rightToLeft ? .leading : .trailing).timerDigits()
                    }
                    if let start = c.start { ProgressView(timerInterval: start...max(c.target, start), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }.progressViewStyle(.linear) }
                }
            }
        case .systemSmall:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    NajwaMark().fill(palette.mark).frame(width: 13, height: 16)
                    Text(entry.heading).font(.system(size: 11, weight: .medium)).foregroundStyle(entry.stage == .adhan ? palette.secondary : palette.accent(entry.stage)).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                Text(entry.name).font(.system(size: 27, weight: .bold)).foregroundStyle(palette.text).lineLimit(1).minimumScaleFactor(0.6)
                CountdownText(entry: entry, size: 30, leading: true).frame(maxWidth: .infinity, alignment: .leading)
                WidgetBar(entry: entry).padding(.vertical, 3)
                if let c = entry.countdown { Text(c.detail(entry.prefs)).font(.system(size: 10.5)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.6) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemLarge:
            VStack(alignment: .leading, spacing: 0) {
                WidgetHeader(entry: entry, tall: true)
                Spacer(minLength: 6)
                // The room above the countdown holds the verse of prayer's fixed times (An-Nisa 103), quietly.
                Text(verbatim: "﴿إِنَّ الصَّلَاةَ كَانَتْ عَلَى الْمُؤْمِنِينَ كِتَابًا مَّوْقُوتًا﴾")
                    .font(.system(size: 15, weight: .medium, design: .serif)).foregroundStyle(palette.secondary)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity).environment(\.layoutDirection, .rightToLeft)
                    .accessibilityLabel(T("widget_verse_label_ios"))
                Spacer(minLength: 6)
                WidgetHero(entry: entry, name: 34, timer: 44, lines: 2)
                WidgetBar(entry: entry).padding(.top, 14)
                WidgetRow(entry: entry, size: 13).frame(height: 62).padding(.top, 14)
            }
        default:
            VStack(alignment: .leading, spacing: 0) {
                WidgetHeader(entry: entry)
                Spacer(minLength: 2)
                WidgetHero(entry: entry, name: 25, timer: 30, detail: false)
                WidgetBar(entry: entry).padding(.top, 6)
                WidgetRow(entry: entry, size: 11).frame(height: 42).padding(.top, 6)
            }
        }
    }
}

/// All of today's times, the next one framed.
struct ListWidgetView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetFamily) private var environmentFamily
    let entry: PrayerEntry
    var family: WidgetFamily?
    var body: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme)
        Group {
            if (family ?? environmentFamily) == .accessoryRectangular {
                Grid(horizontalSpacing: 4, verticalSpacing: 1) {
                    let cells = prayerCells(entry.prefs, log: nil, day: entry.today, countdown: entry.countdown, now: entry.date)
                    GridRow { ForEach(cells) { c in if entry.prefs.hideDetails { Image(systemName: AlertArt.symbol(c.prayer)).font(.system(size: 10, weight: .semibold)) } else { Text(c.name).font(.system(size: 11, weight: c.active ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.6) } } }
                    GridRow { ForEach(cells) { Text($0.hour).font(.system(size: 12, weight: $0.active ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.5).accessibilityLabel($0.time) } }
                }
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    HStack { NajwaMark().fill(palette.mark).frame(width: 12, height: 14); Text(entry.prefs.city.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.text).lineLimit(1); Spacer() }
                    Text(NajwaFormat.hijri(entry.date, zone: entry.prefs.city.timeZone, offset: entry.prefs.hijriOffset, digits: entry.prefs.digits)).font(.system(size: 10)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 1)
                    ForEach(prayerCells(entry.prefs, log: nil, day: entry.today, countdown: entry.countdown, now: entry.date)) { c in
                        HStack {
                            Text(c.name)
                            Spacer(minLength: 2)
                            Text(c.time).fontWeight(.semibold).monospacedDigit()
                        }
                        .font(.system(size: 11.5)).lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(c.active ? palette.accent(entry.stage) : c.passed ? palette.secondary : palette.text)
                        .padding(.horizontal, 6).padding(.vertical, 1.5)
                        .background { if c.active { RoundedRectangle(cornerRadius: 7, style: .continuous).fill(palette.accent(entry.stage).opacity(0.15)) } }
                    }
                }
            }
        }
        .onGlass(entry.prefs, light: palette.light).environment(\.najwaPalette, palette).widgetURL(URL(string: "najwa://home"))
    }
}

/// The next prayer alone, on the wallpaper.
struct ClearWidgetView: View {
    @Environment(\.layoutDirection) private var direction
    let entry: PrayerEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(entry.heading).font(.system(size: 11, weight: .medium)).opacity(0.85)
            Text(entry.name).font(.system(size: 26, weight: .bold))
            if let c = entry.countdown {
                Text(timerInterval: entry.date...max(c.target, entry.date), countsDown: true).font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit()).multilineTextAlignment(direction == .rightToLeft ? .trailing : .leading).timerDigits().lineLimit(1).minimumScaleFactor(0.5)
                Text(c.detail(entry.prefs) + " · " + entry.prefs.city.name).font(.system(size: 11)).opacity(0.9).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .foregroundStyle(.white).shadow(color: .black.opacity(0.45), radius: 4, y: 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(URL(string: "najwa://home"))
    }
}

/// Behind the clear widget: the Home Screen itself when its picture is known.
struct ClearBackground: View {
    @Environment(\.widgetFamily) private var family
    let entry: PrayerEntry
    var body: some View {
        if entry.prefs.widgetGlass, let image = Wallpaper.load() { WallpaperPiece(family: family, spot: entry.spot, image: image) } else { Color(hex: entry.prefs.accent.nightMid) }
    }
}
