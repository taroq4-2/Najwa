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

/// The five prayers of the worship day with their marks; tapping one records it.
struct PrayerMarks: View {
    @Environment(\.najwaPalette) private var palette
    let entry: DayEntry
    var showTimes = true
    var body: some View {
        let times = PrayerCalculator().calculate(entry.summary.day, entry.prefs)
        HStack(spacing: 4) {
            ForEach(Prayer.daily, id: \.self) { p in
                let status = entry.state.log.status(entry.summary.day, p)
                let active = p == entry.prayer.countdown?.prayer
                Button(intent: MarkPrayerIntent(p, toggle: true)) {
                    VStack(spacing: 2) {
                        Text(p.title).font(.system(size: 10)).foregroundStyle(active ? palette.accent(entry.prayer.stage) : palette.secondary).lineLimit(1).minimumScaleFactor(0.7)
                        if showTimes, let t = times.time(p) {
                            Text(NajwaFormat.time(t, entry.prefs)).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.text).lineLimit(1).minimumScaleFactor(0.6)
                        }
                        Image(systemName: status?.prayed == true ? (status == .jamaah ? "person.2.circle.fill" : "checkmark.circle.fill") : status == .missed ? "minus.circle" : "circle")
                            .font(.system(size: 12))
                            .foregroundStyle(status == .jamaah ? Madar.gold : status?.prayed == true ? palette.mark : palette.secondary.opacity(0.6))
                            .contentTransition(.symbolEffect(.replace))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 5)
                    .background(active ? palette.accent(entry.prayer.stage).opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Hasanat of the day with its ring and where it comes from.
struct HasanatStrip: View {
    @Environment(\.najwaPalette) private var palette
    let entry: DayEntry
    var sources = true
    var body: some View {
        let s = entry.summary
        HStack(spacing: 12) {
            ZStack {
                Ring(value: s.progress, color: Madar.gold, width: 6)
                Image(systemName: "sparkles").font(.system(size: 14, weight: .semibold)).foregroundStyle(Madar.gold)
            }
            .frame(width: 44, height: 44).widgetAccentable()
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline) {
                    Text(t: "day_hasanat_title").font(.caption2).foregroundStyle(palette.secondary)
                    Spacer(minLength: 2)
                    Text(entry.n(s.hasanat)).font(.system(size: 17, weight: .semibold, design: .rounded)).foregroundStyle(palette.light ? Color(hex: 0x81551E) : Madar.gold)
                        .contentTransition(.numericText(value: Double(s.hasanat)))
                }
                if s.target > s.hasanat {
                    Text(T("day_goal_remaining", entry.n(s.target - s.hasanat), entry.n(s.target))).font(.system(size: 10)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.7)
                }
                if sources {
                    HStack(spacing: 8) {
                        source("day_src_quran", s.sources.quran)
                        source("day_src_adhkar", s.sources.adhkar)
                        source("day_src_prayers", s.sources.prayers)
                    }
                }
            }
        }
    }
    private func source(_ key: String, _ value: Int) -> some View {
        (Text(t: key).foregroundStyle(palette.secondary) + Text(verbatim: " ") + Text(entry.n(value)).foregroundStyle(palette.text))
            .font(.system(size: 10)).lineLimit(1).minimumScaleFactor(0.7)
    }
}

struct DayTile: View {
    @Environment(\.najwaPalette) private var palette
    let title: String, value: String, symbol: String
    var accent = Madar.mint
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Label { Text(t: title).font(.system(size: 10)) } icon: { Image(systemName: symbol).font(.system(size: 9)) }
                .foregroundStyle(palette.secondary).lineLimit(1)
            Text(value).font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.text).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 10).padding(.vertical, 9)
        .background(palette.chip, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// "My day".
struct DayWidgetView: View {
    @Environment(\.widgetFamily) private var environmentFamily
    @Environment(\.colorScheme) private var scheme
    let entry: DayEntry
    private let forced: WidgetFamily?
    init(entry: DayEntry, family: WidgetFamily? = nil) { self.entry = entry; forced = family }
    private var palette: WidgetPalette { WidgetPalette.resolve(entry.prefs.widgetTheme, scheme) }

    var body: some View {
        Group {
            switch forced ?? environmentFamily {
            case .systemMedium: medium
            default: large
            }
        }
        .environment(\.najwaPalette, palette)
        .widgetURL(URL(string: "najwa://home"))
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 0) {
            head(size: 21, timer: 24)
            Spacer(minLength: 4)
            FillingBar(entry: entry.prayer)
            Spacer(minLength: 4)
            PrayerMarks(entry: entry)
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                NajwaMark().fill(palette.mark).frame(width: 13, height: 15)
                Text("app.name").font(.footnote.weight(.semibold)).foregroundStyle(palette.text)
                Text(NajwaFormat.hijri(entry.date, zone: entry.prefs.city.timeZone, offset: entry.prefs.hijriOffset)).font(.caption2).foregroundStyle(palette.secondary).lineLimit(1)
                Spacer()
                Text(entry.prefs.city.name).font(.caption2).foregroundStyle(palette.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            head(size: 27, timer: 29)
            Spacer(minLength: 5)
            FillingBar(entry: entry.prayer)
            Spacer(minLength: 6)
            PrayerMarks(entry: entry)
            Spacer(minLength: 6)
            HasanatStrip(entry: entry)
                .padding(12).background(palette.chip, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            Spacer(minLength: 8)
            HStack(spacing: 7) {
                DayTile(title: "day_prayers_title", value: T("day_of_five", entry.n(entry.summary.prayed), entry.n(5)), symbol: "checkmark.seal")
                DayTile(title: entry.summary.adhkarNow == .morning ? "adhkar_morning" : "adhkar_evening",
                        value: left == 0 ? T("day_routine_done_mark") : T("next_left", entry.n(left)), symbol: entry.summary.adhkarNow == .morning ? "sun.max" : "moon")
                DayTile(title: "day_wird_title", value: T("day_of_five", entry.n(entry.summary.pages), entry.n(entry.summary.goal)), symbol: "book")
            }
        }
    }
    private var left: Int { entry.summary.adhkarNow == .morning ? entry.summary.morningLeft : entry.summary.eveningLeft }

    private func head(size: CGFloat, timer: CGFloat) -> some View {
        HStack(alignment: .bottom) {
            Hero(entry: entry.prayer, nameSize: size)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                Text(entry.prayer.stage.countdownLabel).font(.caption2).foregroundStyle(palette.secondary)
                LiveCountdown(entry: entry.prayer, size: timer)
            }
        }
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
                Text(t: "log_title").font(.footnote.weight(.semibold)).foregroundStyle(palette.text)
                Spacer()
                Text(T("day_of_five", entry.n(entry.summary.prayed), entry.n(5))).font(.footnote.weight(.semibold)).foregroundStyle(palette.mark)
            }
            Spacer(minLength: 0)
            PrayerMarks(entry: entry)
            Spacer(minLength: 0)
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
                ZStack {
                    Ring(value: t.currentTarget > 0 ? Double(t.count) / Double(t.currentTarget) : 0, color: Madar.mint, width: 8)
                    Text(entry.n(t.count)).font(.system(size: 28, weight: .semibold, design: .rounded)).foregroundStyle(palette.text)
                        .contentTransition(.numericText(value: Double(t.count)))
                }.widgetAccentable()
                Text(Adhkar.tasbeeh.indices.contains(t.currentPhrase) ? Adhkar.tasbeeh[t.currentPhrase] : "").font(.system(size: 13)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
