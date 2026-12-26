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

    static func make(at date: Date, prefs: Preferences, state: WorshipState, mushaf: Mushaf?, spot: Spot = Spot()) -> DayEntry {
        DayEntry(date: date, prefs: prefs, prayer: PrayerEntry.make(at: date, prefs: prefs, spot: spot, log: state.log), state: state,
                 summary: DaySummary.build(state, prefs, now: date, mushaf: mushaf))
    }
    func n(_ value: Int) -> String { NajwaFormat.number(value, prefs) }
    /// The prayer's own instants, and those at which the adhkar after a prayer give way (see `DaySummary`).
    static func moments(from now: Date, _ p: Preferences, horizon: TimeInterval) -> [Date] {
        let after = PrayerCalculator().around(now, p).flatMap(\.events).filter(\.prayer.isPrayer).map { $0.time.addingTimeInterval(Double(p.window($0) + 20) * 60) }
        return [now] + Set(stageBoundaries(from: now, prefs: p, horizon: horizon) + after.filter { $0 > now && $0 <= now.addingTimeInterval(horizon) }).sorted().prefix(30)
    }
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
                    HStack(alignment: .top, spacing: 14) {
                        VStack(alignment: .leading, spacing: 0) {
                            HStack(spacing: 6) { NajwaMark().fill(palette.mark).frame(width: 12, height: 15); Text(heading).font(.system(size: 11, weight: .medium)).foregroundStyle(entry.prayer.stage == .adhan ? palette.secondary : palette.accent(entry.prayer.stage)).lineLimit(1) }
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(entry.prayer.name).font(.system(size: 22, weight: .bold)).foregroundStyle(palette.text).lineLimit(1).minimumScaleFactor(0.6)
                                CountdownText(entry: entry.prayer, size: 24, leading: true).frame(maxWidth: 110, alignment: .leading)
                            }
                        }
                        Spacer(minLength: 0)
                        if p.companion && p.widgetReward { badge(palette) }
                    }
                    WidgetBar(entry: entry.prayer).padding(.top, 6)
                    Spacer(minLength: 4)
                    MarkRow(entry: entry, size: 11, height: 58)
                }
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    WidgetHeader(entry: entry.prayer)
                    Spacer(minLength: 4)
                    WidgetHero(entry: entry.prayer, name: 26, timer: 33)
                    WidgetBar(entry: entry.prayer).padding(.top, 8)
                    MarkRow(entry: entry, size: 11.5, height: 55).padding(.top, 6)
                    if p.companion && p.widgetReward { hasanat(palette).padding(.top, 8) }
                    if p.companion {
                        let rests = entry.state.log.excusedNow(entry.summary.day)
                        HStack(spacing: 6) {
                            if p.prayerLog { tile(palette, "day_prayers_title", rests ? T("excuse_day_ios") : T("day_of_five", entry.n(entry.summary.prayed), entry.n(5)), rests ? nil : T("day_jamaah", jamaah), rests ? nil : Double(entry.summary.prayed) / 5, "najwa://log") }
                            tile(palette, "day_wird_title", T("day_of_five", entry.n(entry.summary.pages), entry.n(entry.summary.goal)), T("day_pages_note"), Double(entry.summary.pages) / Double(max(entry.summary.goal, 1)), "najwa://page/\(min(entry.state.quran.page + 1, Mushaf.pages))")
                            if p.widgetAdhkar { tile(palette, entry.summary.adhkarNow == .morning ? "adhkar_morning" : "adhkar_evening", left == 0 ? T("day_routine_done_mark") : entry.n(left), left == 0 ? T("day_routine_blessing") : T("day_src_adhkar"), 1 - Double(left) / Double(max(Adhkar.items(entry.summary.adhkarNow).count, 1)), "najwa://adhkar/" + entry.summary.adhkarNow.rawValue) }
                            if p.widgetExpiation { tile(palette, "day_forgiveness_title", entry.n(entry.summary.virtues.expiationActions), nil, nil, "najwa://hasanat") }
                        }
                        .padding(.top, 7)
                    }
                }
            }
        }
        .onGlass(p, light: palette.light)
        .environment(\.najwaPalette, palette)
        .widgetURL(URL(string: "najwa://home"))
    }
    private var heading: String { T(entry.prayer.countdown?.phase == .iqama ? "label.iqama" : entry.prayer.countdown?.phase == .prayer ? entry.prayer.countdown?.nowKey(entry.prayer.prefs) ?? "" : "system_next") }
    private var left: Int { entry.summary.adhkarNow == .morning ? entry.summary.morningLeft : entry.summary.eveningLeft }
    private var jamaah: Int { Prayer.daily.filter { entry.state.log.status(entry.summary.day, $0) == .jamaah }.count }

    /// The day's hasanat in one ring.
    private func badge(_ palette: WidgetPalette) -> some View {
        let s = entry.summary, gold = palette.accent(.iqama)
        return Link(destination: URL(string: "najwa://hasanat")!) {
            HStack(spacing: 8) {
                VStack(alignment: .trailing, spacing: 0) {
                    Text(t: "hasanat_hoped_ios").font(.system(size: 10)).foregroundStyle(palette.secondary).lineLimit(1)
                    Text(entry.n(s.hasanat)).font(.system(size: 16, weight: .bold, design: .rounded)).foregroundStyle(gold).lineLimit(1).minimumScaleFactor(0.6).contentTransition(.numericText(value: Double(s.hasanat))).widgetAccentable()
                }
                ZStack { Ring(value: s.goalProgress, color: gold, width: 4); Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)).foregroundStyle(gold) }.frame(width: 34, height: 34).widgetAccentable()
            }
            .padding(.leading, 10).padding(.trailing, 6).padding(.vertical, 5).pane(palette, radius: 20)
        }
    }
    private func hasanat(_ palette: WidgetPalette) -> some View {
        let s = entry.summary, gold = palette.accent(.iqama)
        return Link(destination: URL(string: "najwa://hasanat")!) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(t: "hasanat_hoped_ios").font(.system(size: 11.5)).foregroundStyle(palette.secondary)
                    Spacer(minLength: 2)
                    Text(entry.n(s.hasanat)).font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(gold).contentTransition(.numericText(value: Double(s.hasanat))).widgetAccentable()
                }
                StageBar(value: s.goalProgress, color: gold, track: palette.secondary.opacity(0.22), height: 4, dot: false).widgetAccentable()
                Text(goalLine(s)).font(.system(size: 9.5)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.8).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 0) {
                    part(palette, "day_src_quran", s.sources.quran)
                    part(palette, "day_src_adhkar", s.sources.adhkar)
                    part(palette, "day_src_prayers", s.sources.prayers)
                }
            }
            .padding(.horizontal, 11).padding(.vertical, 7).pane(palette, radius: 16)
        }
    }
    private func part(_ palette: WidgetPalette, _ key: String, _ value: Int) -> some View {
        VStack(spacing: 0) {
            Text(t: key).font(.system(size: 9.5)).foregroundStyle(palette.secondary)
            Text(entry.n(value)).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.text).lineLimit(1).fixedSize()
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity)
    }
    private func tile(_ palette: WidgetPalette, _ key: String, _ value: String, _ note: String?, _ share: Double?, _ link: String) -> some View {
        let done = (share ?? 0) >= 1
        return Link(destination: URL(string: link)!) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t: key).font(.system(size: 9)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.6)
                Text(value).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(done ? palette.accent(.adhan) : palette.text).lineLimit(1).minimumScaleFactor(0.55)
                if let share { StageBar(value: share, color: palette.accent(done ? .adhan : .iqama), track: palette.secondary.opacity(0.22), height: 2.5, dot: false) } else { Spacer(minLength: 2.5) }
                if let note { ViewThatFits(in: .horizontal) { Text(note).font(.system(size: 9.5)).foregroundStyle(palette.secondary).lineLimit(1); Text(note).font(.system(size: 8.5)).foregroundStyle(palette.secondary).lineLimit(1); Color.clear.frame(height: 1) } }
            }
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 48).padding(.horizontal, 7).padding(.vertical, 4).pane(palette, radius: 13)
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
                if p.prayerLog && !cell.future && !entry.state.log.excusedNow(entry.summary.day) {
                    Button(intent: WidgetPrayerIntent(cell.prayer, toggle: true, day: entry.summary.day)) { PrayerCell(cell: cell, stage: entry.prayer.stage, size: size, marks: true) }.buttonStyle(.plain)
                } else { PrayerCell(cell: cell, stage: entry.prayer.stage, size: size, marks: p.prayerLog) }
            }
        }
        .frame(height: height)
    }
}

/// A small Lock Screen widget with details hidden: Najwa's name in place of what was done.
struct HiddenAccessory: View {
    let family: WidgetFamily
    var body: some View {
        Group {
            if family == .accessoryCircular { ZStack { AccessoryWidgetBackground(); NajwaMark().frame(width: 20, height: 24) } }
            else { HStack(spacing: 7) { NajwaMark().frame(width: 16, height: 20); Text(t: "system_brand").font(.headline); Spacer(minLength: 0) } }
        }
        .widgetAccentable().accessibilityElement(children: .ignore).accessibilityLabel(T("system_brand"))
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
            case let f where entry.prefs.hideDetails && [.accessoryCircular, .accessoryRectangular].contains(f): HiddenAccessory(family: f)
            case .accessoryCircular:
                Gauge(value: s.goalProgress) { Text(t: "hasanat_hoped_ios") } currentValueLabel: { Image(systemName: "sparkles") }.gaugeStyle(.accessoryCircularCapacity)
                    .accessibilityLabel(T("hasanat_hoped_ios")).accessibilityValue(entry.n(s.hasanat))
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 1) {
                    Text(t: "hasanat_hoped_ios").font(.caption2)
                    Text(entry.n(s.hasanat)).font(.headline).widgetAccentable()
                    Gauge(value: s.goalProgress) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                }
            case .systemMedium:
                HStack(spacing: 18) {
                    ZStack {
                        Ring(value: s.goalProgress, color: palette.accent(.iqama), width: 9)
                        VStack(spacing: 0) {
                            Text(entry.n(s.hasanat)).font(.system(size: 20, weight: .bold, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1).foregroundStyle(palette.text).contentTransition(.numericText(value: Double(s.hasanat)))
                            Text(t: "hasanat_hoped_ios").font(.system(size: 9)).foregroundStyle(palette.secondary)
                        }.padding(12)
                    }
                    .frame(width: 112, height: 112).widgetAccentable()
                    VStack(alignment: .leading, spacing: 9) {
                        source(palette, "day_src_quran", s.sources.quran, s.hasanat)
                        source(palette, "day_src_adhkar", s.sources.adhkar, s.hasanat)
                        source(palette, "day_src_prayers", s.sources.prayers, s.hasanat)
                        Text(goalLine(s, short: true)).font(.system(size: 10)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.6)
                    }
                }
            default:
                VStack(spacing: 8) {
                    ZStack {
                        Ring(value: s.goalProgress, color: palette.accent(.iqama), width: 9)
                        VStack(spacing: 0) {
                            Text(entry.n(s.hasanat)).font(.system(size: 19, weight: .semibold, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1)
                                .foregroundStyle(palette.text).contentTransition(.numericText(value: Double(s.hasanat)))
                            Text(t: "hasanat_hoped_ios").font(.system(size: 9)).foregroundStyle(palette.secondary)
                        }.padding(10)
                    }.widgetAccentable()
                    if let g = s.personal, g.kind != .hasanat {
                        Text(goalLine(s, short: true)).font(.system(size: 10)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    } else if s.target > s.hasanat {
                        Text(T("widget_hasanat_left", entry.n(s.target - s.hasanat))).font(.system(size: 10)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
            }
        }
        .onGlass(entry.prefs, light: palette.light)
        .environment(\.najwaPalette, palette)
        .widgetURL(URL(string: entry.prefs.hideDetails && [.accessoryCircular, .accessoryRectangular].contains(forced ?? environmentFamily) ? "najwa://home" : "najwa://hasanat"))
    }
    private func source(_ palette: WidgetPalette, _ key: String, _ value: Int, _ total: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack { Text(t: key).font(.system(size: 11)).foregroundStyle(palette.secondary); Spacer(minLength: 2); Text(entry.n(value)).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.text) }
            StageBar(value: total > 0 ? Double(value) / Double(total) : 0, color: palette.accent(.iqama), track: palette.secondary.opacity(0.22), height: 3, dot: false)
        }
    }
}

/// The khatma bookmark and the day's portion; opens the mushaf where you stopped.
struct QuranWidgetView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetFamily) private var environmentFamily
    let entry: DayEntry
    private let forced: WidgetFamily?
    init(entry: DayEntry, family: WidgetFamily? = nil) { self.entry = entry; forced = family }
    private var family: WidgetFamily { forced ?? environmentFamily }
    /// The khatma's next page: the one the widget speaks of.
    private var resume: Int { min(entry.state.quran.page + 1, Mushaf.pages) }
    var body: some View {
        switch family {
        case .accessoryCircular where entry.prefs.hideDetails, .accessoryRectangular where entry.prefs.hideDetails: HiddenAccessory(family: family).widgetURL(URL(string: "najwa://home"))
        case .accessoryCircular:
            Gauge(value: Double(min(entry.summary.pages, max(entry.summary.goal, 1))), in: 0...Double(max(entry.summary.goal, 1))) { Image(systemName: "book.fill") } currentValueLabel: { Text(entry.n(entry.summary.pages)) }
                .gaugeStyle(.accessoryCircularCapacity).widgetURL(URL(string: "najwa://page/\(resume)"))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Label(T("day_wird_title"), systemImage: "book.fill").font(.caption2.weight(.semibold))
                Text(entry.summary.pages >= entry.summary.goal ? T("day_wird_done") : T("day_of_five", entry.n(entry.summary.pages), entry.n(entry.summary.goal))).font(.headline).widgetAccentable()
                Gauge(value: Double(min(entry.summary.pages, max(entry.summary.goal, 1))), in: 0...Double(max(entry.summary.goal, 1))) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
            }
            .widgetURL(URL(string: "najwa://page/\(resume)"))
        default: home
        }
    }
    private var home: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme)
        let q = entry.state.quran, page = min(q.page + 1, Mushaf.pages), left = max(entry.summary.goal - entry.summary.pages, 0)
        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Image(systemName: "book.fill").foregroundStyle(palette.mark)
                Spacer()
                ZStack {
                    Ring(value: Double(q.page) / Double(Mushaf.pages), color: palette.accent(.adhan), width: 5)
                    Text(entry.n(q.page * 100 / Mushaf.pages) + (NajwaFormat.arabicDigits(entry.prefs.digits) ? "٪" : "%")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.text)
                }.frame(width: 42, height: 42).widgetAccentable()
            }
            Spacer(minLength: 0)
            Text(T("quran_position", entry.n(page), entry.n(Mushaf.juz(page: page)))).font(.system(size: 11)).foregroundStyle(palette.secondary).lineLimit(2).minimumScaleFactor(0.7)
            Text(left == 0 ? T("day_wird_done") : T("day_of_five", entry.n(entry.summary.pages), entry.n(entry.summary.goal))).font(.headline).foregroundStyle(left == 0 ? palette.accent(.adhan) : palette.text)
            StageBar(value: min(Double(entry.summary.pages) / Double(max(entry.summary.goal, 1)), 1), color: palette.accent(.adhan), track: palette.secondary.opacity(0.22), height: 4, dot: false)
        }
        .onGlass(entry.prefs, light: palette.light)
        .widgetURL(URL(string: "najwa://page/\(resume)"))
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
                if !entry.state.log.excusedNow(entry.summary.day) { Text(T("day_of_five", entry.n(entry.summary.prayed), entry.n(5))).font(.footnote.weight(.semibold)).foregroundStyle(palette.mark) }
            }
            Spacer(minLength: 0)
            if entry.prefs.prayerLog {
                MarkRow(entry: entry, size: 12, height: 70)
                Text(entry.state.log.excusedNow(entry.summary.day) ? T("excuse_day_ios") : entry.summary.prayed >= 5 ? T("widget_log_complete", entry.state.log.streak(entry.summary.day)) : T("widget_log_hint")).font(.system(size: 9.5)).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.6)
            } else { Text(t: "widget_log_disabled").font(.footnote).foregroundStyle(palette.secondary); Spacer() }
        }
        .environment(\.najwaPalette, palette)
        .onGlass(entry.prefs, light: palette.light)
        .widgetURL(URL(string: "najwa://log"))
    }
}

/// The adhkar of the moment, counted with a tap on the Home Screen.
struct AdhkarWidgetView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetFamily) private var environmentFamily
    let entry: DayEntry
    private let forced: WidgetFamily?
    init(entry: DayEntry, family: WidgetFamily? = nil) { self.entry = entry; forced = family }
    private var family: WidgetFamily { forced ?? environmentFamily }
    var body: some View { if family == .accessoryCircular || family == .accessoryRectangular { lock } else { home } }
    /// On the lock screen: which adhkar, and how many are left.
    @ViewBuilder private var lock: some View {
        if entry.prefs.hideDetails { HiddenAccessory(family: family).widgetURL(URL(string: "najwa://home")) } else { progress }
    }
    @ViewBuilder private var progress: some View {
        let c: AdhkarCategory = entry.summary.next.kind == .sleep ? .sleep : entry.summary.adhkarNow
        let r = entry.state.remaining(c, WorshipDay.today(entry.date, entry.prefs)), done = r.filter { $0 == 0 }.count, share = r.isEmpty ? 0 : Double(done) / Double(r.count)
        Group {
            if family == .accessoryCircular {
                Gauge(value: share) { Image(systemName: c.symbol) } currentValueLabel: { Image(systemName: share >= 1 ? "checkmark" : c.symbol) }.gaugeStyle(.accessoryCircularCapacity)
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Label(T(c.titleKey), systemImage: c.symbol).font(.headline).lineLimit(1).minimumScaleFactor(0.8).widgetAccentable()
                    Text(share >= 1 ? T("day_routine_done_mark") : T("next_left", entry.n(r.count - done))).font(.subheadline)
                    Gauge(value: share) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(T(c.titleKey) + ", " + entry.n(done) + "/" + entry.n(r.count))
        .widgetURL(URL(string: "najwa://adhkar/" + c.rawValue))
    }
    @ViewBuilder private var home: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme)
        let c: AdhkarCategory = entry.summary.next.kind == .sleep ? .sleep : entry.summary.adhkarNow
        let day = WorshipDay.today(entry.date, entry.prefs), r = entry.state.remaining(c, day), items = Adhkar.items(c)
        let i = r.firstIndex { $0 > 0 }
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: c.symbol).foregroundStyle(palette.mark)
                Text(T(c.titleKey)).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.secondary)
                Spacer()
                Text(entry.n(r.filter { $0 == 0 }.count) + "/" + entry.n(items.count)).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.secondary)
            }
            if let i, items.indices.contains(i) {
                Button(intent: AdhkarTapIntent(c, i)) {
                    VStack(alignment: .leading, spacing: 4) {
                        DhikrFont.text(items[i].text, entry.prefs.arabicFont, 13).foregroundStyle(palette.text).lineLimit(3).multilineTextAlignment(.leading)
                            .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity, alignment: .leading)
                        Spacer(minLength: 0)
                        HStack {
                            Text(entry.n(r[i])).font(.system(size: 26, weight: .bold, design: .rounded)).foregroundStyle(palette.accent(.adhan)).contentTransition(.numericText(value: Double(r[i])))
                            Spacer()
                            Image(systemName: "hand.tap.fill").foregroundStyle(palette.accent(.adhan))
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel(items[i].text).accessibilityValue(entry.n(r[i]))
            } else {
                Spacer(minLength: 0)
                Label(T("adhkar_done_title", T(c.titleKey)), systemImage: "checkmark.seal.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accent(.adhan))
                Spacer(minLength: 0)
            }
        }
        .onGlass(entry.prefs, light: palette.light)
        .widgetURL(URL(string: "najwa://adhkar/" + c.rawValue))
    }
}

/// A verse each day, chosen in the app from the mushaf it carries; the widget only shows it.
struct VerseOfDay: Codable { var date: String, text: String, place: String, page: Int }
enum VerseStore {
    static let key = "najwa.verses"
    static func today(_ day: CivilDate) -> VerseOfDay? {
        guard let data = SettingsStore.defaults.data(forKey: key), let list = try? JSONDecoder().decode([VerseOfDay].self, from: data) else { return nil }
        return list.first { $0.date == day.description }
    }
}

struct VerseWidgetView: View {
    @Environment(\.colorScheme) private var scheme
    let entry: DayEntry
    var body: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme)
        let v = VerseStore.today(WorshipDay.today(entry.date, entry.prefs))
        VStack(spacing: 8) {
            HStack { Image(systemName: "book.closed.fill").foregroundStyle(palette.mark); Text(t: "widget_verse_title_ios").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.secondary); Spacer() }
            Spacer(minLength: 0)
            Group {
                if let v { Text(v.text).font(.custom("KFGQPCHAFSUthmanicScript-Regula", size: 20)).environment(\.layoutDirection, .rightToLeft) }
                // The mushaf's face has not the letters of Urdu.
                else { Text(t: "widget_verse_open_ios").font(.system(size: 16, weight: .medium)) }
            }
            .foregroundStyle(palette.text).multilineTextAlignment(.center).lineLimit(4).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
            Spacer(minLength: 0)
            if let v { Text(v.place).font(.system(size: 11)).foregroundStyle(palette.accent(.iqama)) }
        }
        .onGlass(entry.prefs, light: palette.light)
        .widgetURL(URL(string: "najwa://page/\(v?.page ?? 1)"))
    }
}

/// The day's goal in one line, the same as at home: the person's own goal (pages, adhkar or hasanat) when there is one.
func goalLine(_ s: DaySummary, short: Bool = false) -> String {
    let p = SettingsStore.load(), n = { NajwaFormat.number($0, p) }
    if let g = s.personal, g.kind != .hasanat {
        let unit = g.kind == .pages ? "day_unit_pages" : "day_unit_adhkar"
        return g.value >= g.target ? T("day_goal_reached") : T(unit, n(g.value)) + " · " + T("day_of_five", n(g.value), n(g.target))
    }
    if s.target > s.hasanat { return short ? T("widget_hasanat_left", n(s.target - s.hasanat)) : T("day_goal_remaining", n(s.target - s.hasanat), n(s.target)) }
    return T(s.personal?.kind == .hasanat ? "day_goal_reached" : "day_reward_note")
}

/// The one act of worship that fits this moment, the same as at home.
struct NowWidgetView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetFamily) private var environmentFamily
    let entry: DayEntry
    var family: WidgetFamily?
    var body: some View {
        let palette = WidgetPalette.resolve(entry.prefs.widgetTheme, scheme), step = entry.summary.next, title = step.title(entry.prefs, on: entry.summary.day)
        Group {
            if (family ?? environmentFamily) == .accessoryRectangular {
                VStack(alignment: .leading, spacing: 2) {
                    Label(T("next_title"), systemImage: entry.prefs.hideDetails ? "lock.fill" : step.symbol).font(.caption2.weight(.semibold))
                    // With details hidden, what is recorded is nobody else's to read.
                    Text(entry.prefs.hideDetails ? T("system_brand") : title).font(.headline).lineLimit(2).minimumScaleFactor(0.7).widgetAccentable()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Image(systemName: step.symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(palette.accent(.adhan)).widgetAccentable()
                        Text(t: "next_title").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.secondary)
                        Spacer(minLength: 0)
                    }
                    Spacer(minLength: 0)
                    Text(title).font(.system(size: 19, weight: .bold)).foregroundStyle(palette.text).lineLimit(3).minimumScaleFactor(0.7)
                    if step.left > 0 { Text(T("next_left", entry.n(step.left))).font(.system(size: 12)).foregroundStyle(palette.secondary).lineLimit(1) }
                    if step.kind == .prayer, let p = step.prayer {
                        Button(intent: WidgetPrayerIntent(p, day: entry.summary.day)) {
                            Text(t: "action_prayed").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.text).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity).padding(.vertical, 7).pane(palette, radius: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            }
        }
        .onGlass(entry.prefs, light: palette.light)
        .widgetURL(URL(string: "najwa://" + step.path(entry.state)))
    }
}

/// A tasbeeh counter on the home screen.
struct TasbeehWidgetView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetFamily) private var environmentFamily
    let entry: DayEntry
    private let forced: WidgetFamily?
    init(entry: DayEntry, family: WidgetFamily? = nil) { self.entry = entry; forced = family }
    private var family: WidgetFamily { forced ?? environmentFamily }
    var body: some View {
        if family == .accessoryCircular, entry.prefs.hideDetails {
            // It goes on counting at a touch, and tells nobody how far.
            Button(intent: TasbeehIntent()) { ZStack { AccessoryWidgetBackground(); Image(systemName: "hand.tap.fill").font(.title3) } }.buttonStyle(.plain).accessibilityLabel(T("tasbeeh_title"))
        } else if family == .accessoryCircular {
            let t = entry.state.tasbeeh
            Button(intent: TasbeehIntent()) {
                Gauge(value: t.currentTarget > 0 ? min(Double(t.count) / Double(t.currentTarget), 1) : 0) { Image(systemName: "hand.tap.fill") } currentValueLabel: { Text(entry.n(t.count)) }.gaugeStyle(.accessoryCircularCapacity)
            }.buttonStyle(.plain).accessibilityLabel(T("tasbeeh_title")).accessibilityValue(entry.n(t.count))
        } else { home }
    }
    @ViewBuilder private var home: some View {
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
            .accessibilityLabel(t.currentWords.isEmpty ? T("tasbeeh_title") : t.currentWords)
            .accessibilityValue(entry.n(t.count) + (t.currentTarget > 0 ? " " + T("tasbeeh_of", entry.n(t.currentTarget)) : ""))
            .buttonStyle(.plain)
            Text(t.currentWords).font(.system(size: 12)).foregroundStyle(palette.secondary).multilineTextAlignment(.center).lineLimit(t.sequence || t.words == nil ? 1 : 2).minimumScaleFactor(0.6)
        }
        .onGlass(entry.prefs, light: palette.light)
        .widgetURL(URL(string: "najwa://tasbeeh"))
    }
}
