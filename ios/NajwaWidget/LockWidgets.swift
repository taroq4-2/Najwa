import AppIntents
import SwiftUI
import WidgetKit
import NajwaCore

/// The person's own Lock Screen: each widget shows a design made in Najwa or one of the ready ones.
struct LockProvider: AppIntentTimelineProvider {
    struct Entry: TimelineEntry {
        let date: Date, design: LockDesign, data: LockData
        var relevance: TimelineEntryRelevance? { data.prayer.relevance }
    }
    private var mushaf: Mushaf? {
        Mushaf(lettersIn: Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("quran"))
    }
    private func entry(_ date: Date, _ design: LockDesign, _ prefs: Preferences, _ state: WorshipState, _ m: Mushaf?) -> Entry {
        let data = LockData.make(design, DayEntry.make(at: date, prefs: LockData.prefs(prefs, for: design), state: state, mushaf: m))
        return Entry(date: date, design: data.facing(design), data: data)
    }
    func placeholder(in context: Context) -> Entry { entry(Date(), LockDesign.ready[0], SettingsStore.load(), WorshipState(), nil) }
    func snapshot(for configuration: LockDesignIntent, in context: Context) async -> Entry {
        let p = SettingsStore.load()
        let d = LockDesign.find(configuration.design?.id, p), state = WorshipFile.load(), now = Date()
        return entry(now, d.worn(d.day(now, p, state).moment(at: now), p), p, state, mushaf)
    }
    func timeline(for configuration: LockDesignIntent, in context: Context) async -> Timeline<Entry> {
        let p = SettingsStore.load(), state = WorshipFile.load(), now = Date(), m = mushaf, d = LockDesign.find(configuration.design?.id, p)
        // A design that changes with the day changes at the very moment, and wears the same look all along.
        let day = d.day(now, p, state), points = LockClock.moments(from: now, d, day, context.family, p, .current(p, state))
        return Timeline(entries: points.map { entry($0, d.worn(day.moment(at: $0), p), p, state, m) }, policy: .after(min(points.last ?? now, now.addingTimeInterval(PrayerProvider.horizon))))
    }
}

struct LockWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaLockWidget", intent: LockDesignIntent.self, provider: LockProvider()) { e in
            LockWidgetView(design: e.design, data: e.data).containerBackground(for: .widget) { Color.clear }
        }
        .configurationDisplayName("lock_widget_name")
        .description("lock_widget_help")
        .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}
struct LockWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let design: LockDesign, data: LockData
    var body: some View {
        Group {
            switch family {
            case .accessoryCircular: LockRoundView(design: design, data: data)
            case .accessoryInline: LockInlineView(design: design, data: data)
            default: LockRectView(design: design, data: data)
            }
        }
        .widgetURL(DhikrWay.url(design, data, family) ?? data.link(design, family))
    }
}

/// Adhkar that change by themselves, as many and as often as the person chose.
struct DhikrProvider: AppIntentTimelineProvider {
    private func list(_ dates: [Date], _ context: Context, _ p: Preferences, _ spot: Spot = Spot()) -> [DhikrEntry] {
        DhikrEntry.list(dates, prefs: p, family: context.family, size: context.displaySize, spot: spot, state: p.dhikrTap == .count && context.family != .accessoryInline ? WorshipFile.load() : nil)
    }
    func placeholder(in context: Context) -> DhikrEntry { list([Date()], context, SettingsStore.load())[0] }
    func snapshot(for configuration: NajwaWidgetIntent, in context: Context) async -> DhikrEntry { list([Date()], context, SettingsStore.load(), Spot(configuration))[0] }
    func timeline(for configuration: NajwaWidgetIntent, in context: Context) async -> Timeline<DhikrEntry> {
        let p = SettingsStore.load(), now = Date()
        var dates = DhikrClock.moments(from: now, p)
        // The one being counted leaves when its wait is over, not at the turn of the minute.
        if p.dhikrTap == .count, let end = DhikrHold.now(now)?.until { dates = Set(dates + [end]).sorted() }
        return Timeline(entries: list(dates, context, p, Spot(configuration)), policy: .atEnd)
    }
}
struct DhikrWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaDhikrWidget", intent: NajwaWidgetIntent.self, provider: DhikrProvider()) { e in
            DhikrWidgetView(entry: e)
        }
        .configurationDisplayName("dhikr_widget_name")
        .description("dhikr_widget_help")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryInline])
    }
}
struct DhikrWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DhikrEntry
    var body: some View {
        let plan = entry.prefs.dhikr
        Group {
            switch family {
            case .accessoryInline: DhikrFace(plan: plan, dhikr: entry.dhikr, prefs: entry.prefs, family: family)
            case .accessoryRectangular:
                let face = DhikrFace(plan: plan, dhikr: entry.dhikr, prefs: entry.prefs, family: family, said: entry.said)
                switch entry.prefs.dhikrTap {
                case .count where entry.said != nil: Button(intent: CountDhikrIntent(entry.dhikr)) { face }.buttonStyle(.plain)
                case .open: face
                default: Button(intent: NextDhikrIntent()) { face }.buttonStyle(.plain)
                }
            default:
                DhikrFace(plan: plan, dhikr: entry.dhikr, prefs: entry.prefs, family: family, next: AnyView(
                    Button(intent: NextDhikrIntent()) { DhikrNextLabel(plan: plan, prefs: entry.prefs) }.buttonStyle(.plain)), said: entry.said, live: true)
            }
        }
        .widgetURL(DhikrWay.url(entry.dhikr, at: entry.date, entry.prefs, excused: entry.excused))
        .containerBackground(for: .widget) {
            if plan.paper == .glass { GlassBackground(prefs: entry.prefs, stage: .adhan, spot: entry.spot) } else { DhikrPaperView(plan: plan, prefs: entry.prefs) }
        }
    }
}

struct LockWidgets: WidgetBundle {
    var body: some Widget {
        LockWidget()
        DhikrWidget()
    }
}
