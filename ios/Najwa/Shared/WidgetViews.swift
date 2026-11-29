import WidgetKit
import SwiftUI
import NajwaCore

struct PrayerEntry: TimelineEntry {
    let date: Date
    let prefs: Preferences
    let countdown: Countdown?
    let today: PrayerDay
    var stage: Stage { countdown?.stage(at: date) ?? .adhan }
    var name: String { countdown.map { prefs.prayerName($0) } ?? T("system_unavailable") }

    static func make(at date: Date, prefs: Preferences) -> PrayerEntry {
        DigitStyle.refresh(prefs)
        let countdown = widgetCountdown(date, prefs)
        let days = PrayerCalculator().around(date, prefs), civil = CivilDate(date, in: prefs.city.timeZone)
        // The day of the prayer shown: tomorrow's after Isha, and the day before while an Isha runs past midnight.
        let day = countdown.flatMap { c in
            days.last { d in d.time(c.prayer).map { c.phase == .adhan ? abs($0.timeIntervalSince(c.target)) < 1 : $0 <= date } ?? false }
        } ?? days.first { $0.date == civil } ?? days[1]
        return PrayerEntry(date: date, prefs: prefs, countdown: countdown, today: day)
    }
}

/// The running countdown, in the stage's colour.
struct CountdownText: View {
    @Environment(\.najwaPalette) private var palette
    let entry: PrayerEntry
    let size: CGFloat
    var body: some View {
        if let c = entry.countdown {
            Text(timerInterval: entry.date...max(c.target, entry.date), countsDown: true)
                .font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(palette.accent(entry.stage))
                .multilineTextAlignment(.trailing)
                .contentTransition(.numericText(countsDown: true))
                .timerDigits()
                .lineLimit(1).minimumScaleFactor(0.5)
                .widgetAccentable()
        }
    }
}

/// Mark, name, Hijri date and city.
struct WidgetHeader: View {
    @Environment(\.najwaPalette) private var palette
    let entry: PrayerEntry
    var compact = false
    var body: some View {
        HStack(spacing: 7) {
            NajwaMark().fill(palette.mark).frame(width: 14, height: 17)
            if !compact { Text("app.name").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.text) }
            Text(NajwaFormat.hijri(entry.date, zone: entry.prefs.city.timeZone, offset: entry.prefs.hijriOffset, digits: entry.prefs.digits)).font(.system(size: 11)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 4)
            Text(entry.prefs.city.name).font(.system(size: 11)).foregroundStyle(palette.secondary).lineLimit(1)
                .padding(.horizontal, 9).padding(.vertical, 3)
                .background(palette.chip, in: Capsule()).overlay { Capsule().strokeBorder(palette.secondary.opacity(0.35), lineWidth: 0.7) }
        }
    }
}

/// What is next: the stage, the prayer, its times, and the countdown beside it.
struct WidgetHero: View {
    @Environment(\.najwaPalette) private var palette
    let entry: PrayerEntry
    var name: CGFloat = 26
    var timer: CGFloat = 30
    /// Small cards leave the times to the row below.
    var detail = true
    var body: some View {
        let accent = palette.accent(entry.stage), warm = entry.stage != .adhan
        HStack(alignment: .bottom, spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text(heading).font(.system(size: 11, weight: .medium)).foregroundStyle(warm ? accent : palette.secondary).lineLimit(1)
                Text(entry.name).font(.system(size: name, weight: .bold)).foregroundStyle(palette.text).lineLimit(1).minimumScaleFactor(0.6)
                if detail, let c = entry.countdown { Text(c.detail(entry.prefs)).font(.system(size: 11)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.6) }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 1) {
                Text(label).font(.system(size: 11)).foregroundStyle(warm ? accent : palette.secondary).lineLimit(1)
                CountdownText(entry: entry, size: timer).frame(maxWidth: timer * 4.6, alignment: .trailing)
            }
        }
    }
    private var heading: String { T(entry.countdown?.phase == .iqama ? "system_iqama_remaining" : entry.countdown?.phase == .prayer ? "widget_prayer_now" : "system_next") }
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
    @Environment(\.widgetFamily) private var environmentFamily
    @Environment(\.colorScheme) private var scheme
    private var palette: WidgetPalette { WidgetPalette.resolve(entry.prefs.widgetTheme, scheme) }
    let entry: PrayerEntry
    private let forcedFamily: WidgetFamily?
    /// `family` lets the app's preview gallery render a given size outside WidgetKit.
    init(entry: PrayerEntry, family: WidgetFamily? = nil) { self.entry = entry; self.forcedFamily = family }
    private var family: WidgetFamily { forcedFamily ?? environmentFamily }
    var body: some View {
        content.widgetURL(URL(string: "najwa://home")).environment(\.najwaPalette, palette)
    }
    @ViewBuilder private var content: some View {
        switch family {
        case .accessoryInline:
            if let c = entry.countdown { Text("\(entry.name) \(NajwaFormat.time(c.target, entry.prefs))") }
        case .accessoryCircular:
            if let c = entry.countdown, let start = c.start {
                ProgressView(timerInterval: start...max(c.target, start), countsDown: false) { Text(entry.name) } currentValueLabel: {
                    VStack(spacing: -1) {
                        Text(entry.name).font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(NajwaFormat.time(c.target, entry.prefs)).font(.system(size: 8)).lineLimit(1).minimumScaleFactor(0.5)
                    }
                }.progressViewStyle(.circular)
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) { NajwaMark().frame(width: 9, height: 11); Text(entry.stage.heading).font(.caption2.weight(.semibold)) }
                if let c = entry.countdown {
                    HStack(alignment: .firstTextBaseline) {
                        Text(entry.name).font(.headline).widgetAccentable()
                        Spacer()
                        Text(timerInterval: entry.date...max(c.target, entry.date), countsDown: true).font(.system(size: 17, weight: .semibold, design: .rounded).monospacedDigit()).timerDigits().multilineTextAlignment(.trailing)
                    }
                    if let start = c.start { ProgressView(timerInterval: start...max(c.target, start), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }.progressViewStyle(.linear) }
                }
            }
        case .systemSmall:
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    NajwaMark().fill(palette.mark).frame(width: 13, height: 16)
                    Text(entry.stage.heading).font(.system(size: 11, weight: .medium)).foregroundStyle(entry.stage == .adhan ? palette.secondary : palette.accent(entry.stage)).lineLimit(1).minimumScaleFactor(0.7)
                }
                Spacer(minLength: 0)
                Text(entry.name).font(.system(size: 27, weight: .bold)).foregroundStyle(palette.text).lineLimit(1).minimumScaleFactor(0.6)
                CountdownText(entry: entry, size: 30).frame(maxWidth: .infinity, alignment: .leading)
                WidgetBar(entry: entry).padding(.vertical, 3)
                if let c = entry.countdown { Text(c.detail(entry.prefs)).font(.system(size: 10.5)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.6) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        case .systemLarge:
            VStack(alignment: .leading, spacing: 0) {
                WidgetHeader(entry: entry)
                Spacer(minLength: 10)
                WidgetHero(entry: entry, name: 36, timer: 42)
                WidgetBar(entry: entry).padding(.top, 12)
                WidgetRow(entry: entry, size: 12.5).frame(height: 60).padding(.top, 12)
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
                    GridRow { ForEach(cells) { Text($0.name).font(.system(size: 9, weight: $0.active ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.5) } }
                    GridRow { ForEach(cells) { Text($0.time).font(.system(size: 10, weight: $0.active ? .bold : .medium)).lineLimit(1).minimumScaleFactor(0.45) } }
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
        .environment(\.najwaPalette, palette).widgetURL(URL(string: "najwa://home"))
    }
}

/// The next prayer alone, on the wallpaper.
struct ClearWidgetView: View {
    let entry: PrayerEntry
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(entry.stage.heading).font(.system(size: 11, weight: .medium)).opacity(0.85)
            Text(entry.name).font(.system(size: 26, weight: .bold))
            if let c = entry.countdown {
                Text(timerInterval: entry.date...max(c.target, entry.date), countsDown: true).font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit()).timerDigits().lineLimit(1).minimumScaleFactor(0.5)
                Text(NajwaFormat.time(c.target, entry.prefs) + " · " + entry.prefs.city.name).font(.system(size: 11)).opacity(0.9).lineLimit(1).minimumScaleFactor(0.6)
            }
        }
        .foregroundStyle(.white).shadow(color: .black.opacity(0.45), radius: 4, y: 1)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(URL(string: "najwa://home"))
    }
}

/// The widget's background: the identity's gradient and orbits, following the chosen widget theme.
struct OrbitBackground: View {
    @Environment(\.colorScheme) private var scheme
    let theme: WidgetTheme
    let stage: Stage
    var body: some View {
        let palette = WidgetPalette.resolve(theme, scheme)
        palette.background.overlay { Orbits(accent: palette.accent(stage), fill: palette.light ? .white : Madar.emerald) }
    }
}
