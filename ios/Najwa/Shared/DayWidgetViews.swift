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

/// "My day": the scene, the prayers (tap one to record it) and the day's tiles.
struct DayWidgetView: View {
    @Environment(\.widgetFamily) private var environmentFamily
    let entry: DayEntry
    private let forced: WidgetFamily?
    init(entry: DayEntry, family: WidgetFamily? = nil) { self.entry = entry; forced = family }

    var body: some View {
        Group {
            if (forced ?? environmentFamily) == .systemMedium {
                VStack(alignment: .leading, spacing: 0) {
                    head(23, 40)
                    Spacer(minLength: 4)
                    MarkRow(entry: entry, size: 12, height: 68)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    SceneHeader(entry: entry.prayer)
                    Spacer(minLength: 4)
                    head(27, 50)
                    Spacer(minLength: 6)
                    MarkRow(entry: entry, size: 12.5, height: 74)
                    Spacer(minLength: 8)
                    hasanat
                    Spacer(minLength: 6)
                    HStack(spacing: 6) {
                        tile("day_prayers_title", T("day_of_five", entry.n(entry.summary.prayed), entry.n(5)))
                        tile(entry.summary.adhkarNow == .morning ? "adhkar_morning" : "adhkar_evening", left == 0 ? T("day_routine_done_mark") : T("next_left", entry.n(left)))
                        tile("day_wird_title", T("day_of_five", entry.n(entry.summary.pages), entry.n(entry.summary.goal)))
                    }
                }
            }
        }
        .environment(\.najwaPalette, WidgetPalette(light: false))
        .widgetURL(URL(string: "najwa://home"))
    }
    private var left: Int { entry.summary.adhkarNow == .morning ? entry.summary.morningLeft : entry.summary.eveningLeft }

    private func head(_ name: CGFloat, _ timer: CGFloat) -> some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 0) {
                Text(entry.prayer.stage.heading).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                Text(entry.prayer.countdown?.prayer.title ?? "widget.unavailable").font(.system(size: name, weight: .bold)).foregroundStyle(.white).lineLimit(1)
            }
            Spacer(minLength: 4)
            SceneCountdown(entry: entry.prayer, size: timer)
        }
        .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
    }
    private var hasanat: some View {
        HStack(spacing: 11) {
            ZStack {
                Ring(value: entry.summary.progress, color: Madar.gold, width: 5)
                Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(Madar.gold)
            }.frame(width: 38, height: 38).widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                HStack(alignment: .firstTextBaseline) {
                    Text(t: "day_hasanat_title").font(.caption2).foregroundStyle(.white.opacity(0.8))
                    Spacer(minLength: 2)
                    Text(entry.n(entry.summary.hasanat)).font(.system(size: 18, weight: .semibold, design: .rounded)).foregroundStyle(Madar.gold).contentTransition(.numericText(value: Double(entry.summary.hasanat)))
                }
                HStack(spacing: 8) {
                    part("day_src_quran", entry.summary.sources.quran)
                    part("day_src_adhkar", entry.summary.sources.adhkar)
                    part("day_src_prayers", entry.summary.sources.prayers)
                }
            }
        }
        .padding(.horizontal, 11).padding(.vertical, 8)
        .background(.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    private func part(_ key: String, _ value: Int) -> some View {
        Text("\(Text(t: key).foregroundStyle(.white.opacity(0.7))) \(Text(entry.n(value)).foregroundStyle(.white))").font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.65)
    }
    private func tile(_ key: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(t: key).font(.system(size: 9.5)).foregroundStyle(.white.opacity(0.75)).lineLimit(1)
            Text(value).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.65)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 9).padding(.vertical, 6)
        .background(.black.opacity(0.24), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// The day's prayers with their marks; tapping one records it.
struct MarkRow: View {
    let entry: DayEntry
    let size: CGFloat, height: CGFloat
    var body: some View {
        let cells = prayerCells(entry.prefs, log: entry.state.log, day: PrayerCalculator().calculate(entry.summary.day, entry.prefs), countdown: entry.prayer.countdown, now: entry.date)
        HStack(spacing: 3) {
            ForEach(cells) { cell in
                Button(intent: MarkPrayerIntent(cell.prayer, toggle: true)) { PrayerCell(cell: cell, size: size) }
                    .buttonStyle(.plain).disabled(cell.coming)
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

/// Khatma and the day's portion.
struct QuranWidgetView: View {
    @Environment(\.colorScheme) private var scheme
    let entry: DayEntry
    var body: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme)
        let q = entry.state.quran
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ZStack {
                    Ring(value: Double(q.page) / 604, color: Madar.green, width: 6)
                    Text(entry.n(q.page * 100 / 604) + "%").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.text)
                }.frame(width: 48, height: 48).widgetAccentable()
                Spacer()
                Image(systemName: "book.fill").foregroundStyle(palette.mark)
            }
            Spacer(minLength: 0)
            Text(t: "day_wird_title").font(.caption2).foregroundStyle(palette.secondary)
            Text(T("day_of_five", entry.n(entry.summary.pages), entry.n(entry.summary.goal))).font(.headline).foregroundStyle(palette.text)
            ProgressView(value: min(Double(entry.summary.pages) / Double(max(entry.summary.goal, 1)), 1)).tint(Madar.green)
        }
        .widgetURL(URL(string: "najwa://mushaf"))
    }
}

/// The prayer log, recorded from the home screen.
struct LogWidgetView: View {
    @Environment(\.colorScheme) private var scheme
    let entry: DayEntry
    var body: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(t: "log_title").font(.footnote.weight(.semibold)).foregroundStyle(.white)
                Spacer()
                Text(T("day_of_five", entry.n(entry.summary.prayed), entry.n(5))).font(.footnote.weight(.semibold)).foregroundStyle(Madar.gold)
            }
            Spacer(minLength: 4)
            MarkRow(entry: entry, size: 12.5, height: 84)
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
        Button(intent: TasbeehIntent()) {
            VStack(spacing: 6) {
                GeometryReader { g in
                    let share = t.currentTarget > 0 ? Double(t.count) / Double(t.currentTarget) : 0
                    ZStack {
                        Mihrab(corner: 12).fill(palette.mark.opacity(0.16))
                        Mihrab(corner: 12).fill(LinearGradient(colors: [Madar.mint, Madar.green], startPoint: .top, endPoint: .bottom)).mask(alignment: .bottom) { Rectangle().frame(height: g.size.height * share) }
                        Mihrab(corner: 12).stroke(palette.mark.opacity(0.6), lineWidth: 1.2)
                        Text(entry.n(t.count)).font(.system(size: 34, weight: .semibold, design: .rounded)).foregroundStyle(palette.text).contentTransition(.numericText(value: Double(t.count))).padding(.top, 16)
                    }
                    .frame(width: min(g.size.width, 92)).frame(maxWidth: .infinity)
                }.widgetAccentable()
                Text(Adhkar.tasbeeh.indices.contains(t.currentPhrase) ? Adhkar.tasbeeh[t.currentPhrase] : "").font(.system(size: 13)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
