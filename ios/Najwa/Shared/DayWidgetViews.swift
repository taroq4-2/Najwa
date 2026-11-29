import WidgetKit
import SwiftUI
import AppIntents
import NajwaCore

/// Everything the worship widgets show at one moment.
struct DayEntry: TimelineEntry {
    let date: Date
    let prefs: Preferences
    let prayer: PrayerEntry
    let state: WorshipState
    let summary: DaySummary

    static func make(at date: Date, prefs: Preferences, state: WorshipState, mushaf: Mushaf?) -> DayEntry {
        DayEntry(date: date, prefs: prefs, prayer: PrayerEntry.make(at: date, prefs: prefs), state: state,
                 summary: DaySummary.build(state, prefs, now: date, mushaf: mushaf))
    }
    func n(_ value: Int) -> String { NajwaFormat.number(value, prefs) }
}

/// "My day": the next prayer and today's times with their marks (tap one to record it), the hasanat, and the day's tiles.
struct DayWidgetView: View {
    @Environment(\.widgetFamily) private var environmentFamily
    @Environment(\.colorScheme) private var scheme
    let entry: DayEntry
    private let forced: WidgetFamily?
    init(entry: DayEntry, family: WidgetFamily? = nil) { self.entry = entry; forced = family }

    var body: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme), p = entry.prefs
        Group {
            if (forced ?? environmentFamily) == .systemMedium {
                VStack(alignment: .leading, spacing: 0) {
                    WidgetHeader(entry: entry.prayer)
                    Spacer(minLength: 2)
                    WidgetHero(entry: entry.prayer, name: 22, timer: 27, detail: false)
                    WidgetBar(entry: entry.prayer).padding(.top, 5)
                    MarkRow(entry: entry, size: 10.5, height: 52).padding(.top, 4)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    WidgetHeader(entry: entry.prayer)
                    Spacer(minLength: 4)
                    WidgetHero(entry: entry.prayer, name: 27, timer: 33)
                    WidgetBar(entry: entry.prayer).padding(.top, 7)
                    MarkRow(entry: entry, size: 11.5, height: 64).padding(.top, 7)
                    if p.companion && p.widgetReward { hasanat.padding(.top, 8) }
                    if p.companion {
                        HStack(spacing: 6) {
                            if p.prayerLog { tile("day_prayers_title", T("day_of_five", entry.n(entry.summary.prayed), entry.n(5)), "najwa://log", entry.summary.prayed >= 5) }
                            if p.widgetAdhkar { tile(entry.summary.adhkarNow == .morning ? "adhkar_morning" : "adhkar_evening", left == 0 ? T("day_routine_done_mark") : T("next_left", entry.n(left)), "najwa://adhkar/" + entry.summary.adhkarNow.rawValue, left == 0) }
                            if p.widgetExpiation { tile("day_forgiveness_title", entry.n(entry.summary.virtues.expiationActions), "najwa://hasanat", false) }
                        }
                        .padding(.top, 7)
                    }
                }
            }
        }
        .environment(\.najwaPalette, palette)
        .widgetURL(URL(string: "najwa://home"))
    }
    private var palette: WidgetPalette { WidgetPalette.resolve(entry.prefs.widgetTheme, scheme) }
    private var left: Int { entry.summary.adhkarNow == .morning ? entry.summary.morningLeft : entry.summary.eveningLeft }

    private var hasanat: some View {
        let s = entry.summary, gold = palette.accent(.iqama)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(t: "day_hasanat_title").font(.system(size: 11)).foregroundStyle(palette.secondary)
                Spacer(minLength: 2)
                Text(entry.n(s.hasanat)).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(gold).contentTransition(.numericText(value: Double(s.hasanat))).widgetAccentable()
            }
            StageBar(value: s.progress, color: gold, track: palette.secondary.opacity(0.22), height: 4, dot: false)
            HStack(spacing: 4) {
                if s.target > s.hasanat { Text(T("widget_hasanat_left", entry.n(s.target - s.hasanat))).foregroundStyle(palette.secondary) }
                Spacer(minLength: 0)
                part("day_src_quran", s.sources.quran)
                part("day_src_adhkar", s.sources.adhkar)
                part("day_src_prayers", s.sources.prayers)
            }
            .font(.system(size: 9.5)).lineLimit(1).minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(palette.chip, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
    private func part(_ key: String, _ value: Int) -> some View {
        Text("\(Text(t: key).foregroundStyle(palette.secondary)) \(Text(entry.n(value)).foregroundStyle(palette.text))")
    }
    private func tile(_ key: String, _ value: String, _ link: String, _ done: Bool) -> some View {
        Link(destination: URL(string: link)!) {
            VStack(alignment: .leading, spacing: 1) {
                Text(t: key).font(.system(size: 9.5)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.7)
                Text(value).font(.system(size: 12, weight: .semibold)).foregroundStyle(done ? palette.accent(.adhan) : palette.text).lineLimit(1).minimumScaleFactor(0.65)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 9).padding(.vertical, 5)
            .background(palette.chip, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }
}

/// The day's prayers with their marks; tapping one records it, a second tap marks congregation, a third clears it.
struct MarkRow: View {
    let entry: DayEntry
    let size: CGFloat, height: CGFloat
    var body: some View {
        let p = entry.prefs
        let cells = prayerCells(p, log: p.prayerLog ? entry.state.log : nil, day: PrayerCalculator().calculate(entry.summary.day, p), countdown: entry.prayer.countdown, now: entry.date)
        HStack(spacing: 3) {
            ForEach(cells) { cell in
                if p.prayerLog && !cell.future {
                    Button(intent: MarkPrayerIntent(cell.prayer, toggle: true, day: entry.summary.day)) { PrayerCell(cell: cell, stage: entry.prayer.stage, size: size, marks: true) }.buttonStyle(.plain)
                } else { PrayerCell(cell: cell, stage: entry.prayer.stage, size: size, marks: p.prayerLog) }
            }
        }
        .frame(height: height)
    }
}

/// Hasanat alone: small, and on the lock screen.
struct HasanatWidgetView: View {
    @Environment(\.widgetFamily) private var environmentFamily
    @Environment(\.colorScheme) private var scheme
    let entry: DayEntry
    private let forced: WidgetFamily?
    init(entry: DayEntry, family: WidgetFamily? = nil) { self.entry = entry; forced = family }
    var body: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme)
        let s = entry.summary
        Group {
            switch forced ?? environmentFamily {
            case .accessoryCircular:
                Gauge(value: s.progress) { Image(systemName: "sparkles") } currentValueLabel: { Image(systemName: "sparkles") }.gaugeStyle(.accessoryCircularCapacity)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text(t: "day_hasanat_title").font(.caption2)
                    Text(entry.n(s.hasanat)).font(.headline).widgetAccentable()
                    Gauge(value: s.progress) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                }
            default:
                VStack(spacing: 8) {
                    ZStack {
                        Ring(value: s.progress, color: Madar.gold, width: 9)
                        VStack(spacing: 0) {
                            Text(entry.n(s.hasanat)).font(.system(size: 19, weight: .semibold, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
                                .foregroundStyle(palette.text).contentTransition(.numericText(value: Double(s.hasanat)))
                            Text(t: "day_hasanat_title").font(.system(size: 9)).foregroundStyle(palette.secondary)
                        }.padding(10)
                    }.widgetAccentable()
                    if s.target > s.hasanat {
                        Text(T("widget_hasanat_left", entry.n(s.target - s.hasanat))).font(.system(size: 10)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
        }
        .environment(\.najwaPalette, palette)
        .widgetURL(URL(string: "najwa://home"))
    }
}

/// The khatma bookmark and the day's portion; opens the mushaf where you stopped.
struct QuranWidgetView: View {
    @Environment(\.colorScheme) private var scheme
    let entry: DayEntry
    var body: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme)
        let q = entry.state.quran, page = min(q.page + 1, Mushaf.pages), left = max(entry.summary.goal - entry.summary.pages, 0)
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Image(systemName: "book.fill").foregroundStyle(palette.mark)
                Spacer()
                ZStack {
                    Ring(value: Double(q.page) / Double(Mushaf.pages), color: palette.accent(.adhan), width: 5)
                    Text(entry.n(q.page * 100 / Mushaf.pages) + "%").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.text)
                }.frame(width: 42, height: 42).widgetAccentable()
            }
            Spacer(minLength: 0)
            Text(T("quran_position", entry.n(page), entry.n(min(max((page - 2) / 20 + 1, 1), 30)))).font(.system(size: 11)).foregroundStyle(palette.secondary).lineLimit(2).minimumScaleFactor(0.7)
            Text(left == 0 ? T("day_wird_done") : T("day_of_five", entry.n(entry.summary.pages), entry.n(entry.summary.goal))).font(.headline).foregroundStyle(left == 0 ? palette.accent(.adhan) : palette.text)
            StageBar(value: min(Double(entry.summary.pages) / Double(max(entry.summary.goal, 1)), 1), color: palette.accent(.adhan), track: palette.secondary.opacity(0.22), height: 4, dot: false)
        }
        .widgetURL(URL(string: "najwa://page/\(page)"))
    }
}

/// The prayer log, recorded from the home screen.
struct LogWidgetView: View {
    @Environment(\.colorScheme) private var scheme
    let entry: DayEntry
    var body: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                NajwaMark().fill(palette.mark).frame(width: 13, height: 16)
                Text(t: "widget_log_title").font(.footnote.weight(.semibold)).foregroundStyle(palette.text)
                Spacer()
                Text(T("day_of_five", entry.n(entry.summary.prayed), entry.n(5))).font(.footnote.weight(.semibold)).foregroundStyle(palette.mark)
            }
            Spacer(minLength: 0)
            if entry.prefs.prayerLog {
                MarkRow(entry: entry, size: 12, height: 70)
                Text(entry.summary.prayed >= 5 ? T("widget_log_complete", entry.state.log.streak(entry.summary.day)) : T("widget_log_hint")).font(.system(size: 9.5)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.6)
            } else { Text(t: "widget_log_disabled").font(.footnote).foregroundStyle(palette.secondary); Spacer() }
        }
        .environment(\.najwaPalette, palette)
        .widgetURL(URL(string: "najwa://log"))
    }
}

/// A tasbeeh counter on the home screen.
struct TasbeehWidgetView: View {
    @Environment(\.colorScheme) private var scheme
    let entry: DayEntry
    var body: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme)
        let t = entry.state.tasbeeh
        VStack(spacing: 5) {
            Button(intent: TasbeehIntent()) {
                ZStack {
                    Ring(value: t.currentTarget > 0 ? Double(t.count) / Double(t.currentTarget) : 0, color: palette.accent(.adhan), width: 8)
                    VStack(spacing: 0) {
                        Text(entry.n(t.count)).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(palette.text).contentTransition(.numericText(value: Double(t.count)))
                        if t.currentTarget > 0 { Text(T("tasbeeh_of", entry.n(t.currentTarget))).font(.system(size: 10)).foregroundStyle(palette.secondary) }
                    }
                }
                .widgetAccentable().padding(4).contentShape(Circle())
            }
            .buttonStyle(.plain)
            Text(Adhkar.tasbeeh.indices.contains(t.currentPhrase) ? Adhkar.tasbeeh[t.currentPhrase] : "").font(.system(size: 12)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.6)
        }
        .widgetURL(URL(string: "najwa://tasbeeh"))
    }
}
