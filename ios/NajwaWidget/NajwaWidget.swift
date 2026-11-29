import ActivityKit
import AppIntents
import WidgetKit
import SwiftUI
import NajwaCore

/// One entry per stage boundary (10 min before adhan, adhan, iqama, end of prayer, midnight) and every half hour.
/// Countdown text and the progress bar are rendered live by the system between entries.
struct PrayerProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> PrayerEntry { PrayerEntry.make(at: Date(), prefs: SettingsStore.load()) }
    func snapshot(for configuration: NajwaWidgetIntent, in context: Context) async -> PrayerEntry { PrayerEntry.make(at: Date(), prefs: SettingsStore.load(), spot: Spot(configuration)) }
    func timeline(for configuration: NajwaWidgetIntent, in context: Context) async -> Timeline<PrayerEntry> {
        let prefs = SettingsStore.load(), now = Date(), spot = Spot(configuration)
        let points = [now] + stageBoundaries(from: now, prefs: prefs).prefix(50)
        return Timeline(entries: points.map { PrayerEntry.make(at: $0, prefs: prefs, spot: spot) }, policy: .after(min(points.last ?? now, now.addingTimeInterval(12 * 3600))))
    }
}

struct DayProvider: AppIntentTimelineProvider {
    // The widget needs only the letters per page, read from the app that contains it.
    private var mushaf: Mushaf? {
        Mushaf(lettersIn: Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("quran"))
    }
    func placeholder(in context: Context) -> DayEntry { DayEntry.make(at: Date(), prefs: SettingsStore.load(), state: WorshipState(), mushaf: nil) }
    func snapshot(for configuration: NajwaWidgetIntent, in context: Context) async -> DayEntry {
        DayEntry.make(at: Date(), prefs: SettingsStore.load(), state: WorshipFile.load(), mushaf: mushaf, spot: Spot(configuration))
    }
    func timeline(for configuration: NajwaWidgetIntent, in context: Context) async -> Timeline<DayEntry> {
        let prefs = SettingsStore.load(), state = WorshipFile.load(), now = Date(), m = mushaf, spot = Spot(configuration)
        let points = [now] + stageBoundaries(from: now, prefs: prefs).prefix(44)
        return Timeline(entries: points.map { DayEntry.make(at: $0, prefs: prefs, state: state, mushaf: m, spot: spot) }, policy: .after(min(points.last ?? now, now.addingTimeInterval(12 * 3600))))
    }
}

struct NajwaWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaPrayerWidget", intent: NajwaWidgetIntent.self, provider: PrayerProvider()) { entry in
            NajwaWidgetView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.stage, spot: entry.spot) }
        }
        .configurationDisplayName("widget.name")
        .description("widget.description")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct ListWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaListWidget", intent: NajwaWidgetIntent.self, provider: PrayerProvider()) { entry in
            ListWidgetView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.stage, spot: entry.spot) }
        }
        .configurationDisplayName("widget_list_label")
        .description("widget_list_description")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

struct ClearWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaClearWidget", intent: NajwaWidgetIntent.self, provider: PrayerProvider()) { entry in
            ClearWidgetView(entry: entry).containerBackground(for: .widget) { ClearBackground(entry: entry) }
        }
        .configurationDisplayName("widget_minimal_label")
        .description("widget_minimal_description")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaDayWidget", intent: NajwaWidgetIntent.self, provider: DayProvider()) { entry in
            DayWidgetView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.prayer.stage, spot: entry.prayer.spot) }
        }
        .configurationDisplayName("widget_day_label")
        .description("widget_day_description")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct HasanatWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaHasanatWidget", intent: NajwaWidgetIntent.self, provider: DayProvider()) { entry in
            HasanatWidgetView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.prayer.stage, spot: entry.prayer.spot) }
        }
        .configurationDisplayName("day_hasanat_title")
        .description("widget_hasanat_help")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct QuranWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaQuranWidget", intent: NajwaWidgetIntent.self, provider: DayProvider()) { entry in
            QuranWidgetView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.prayer.stage, spot: entry.prayer.spot) }
        }
        .configurationDisplayName("widget_quran_label")
        .description("widget_desc_quran")
        .supportedFamilies([.systemSmall])
    }
}

struct LogWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaLogWidget", intent: NajwaWidgetIntent.self, provider: DayProvider()) { entry in
            LogWidgetView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.prayer.stage, spot: entry.prayer.spot) }
        }
        .configurationDisplayName("widget_log_label")
        .description("widget_desc_log")
        .supportedFamilies([.systemMedium])
    }
}

struct TasbeehWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaTasbeehWidget", intent: NajwaWidgetIntent.self, provider: DayProvider()) { entry in
            TasbeehWidgetView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.prayer.stage, spot: entry.prayer.spot) }
        }
        .configurationDisplayName("widget_tasbeeh_label")
        .description("widget_desc_tasbeeh")
        .supportedFamilies([.systemSmall])
    }
}

// MARK: Dynamic Island

struct PrayerTimerActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrayerTimerAttributes.self) { context in
            TimerActivityContent(model: TimerModel(attributes: context.attributes, state: context.state, stale: context.isStale))
                .activityBackgroundTint(Madar.night)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let model = TimerModel(attributes: context.attributes, state: context.state, stale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 5) {
                            NajwaMark().fill(model.accent).frame(width: 10, height: 12)
                            Text(model.label).font(.caption.weight(.medium)).foregroundStyle(model.accent).lineLimit(1)
                        }
                        Text(model.attributes.name(model.state)).font(.title2.weight(.bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .padding(.leading, 6)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    VStack(alignment: .trailing, spacing: 0) {
                        TimerText(model: model, size: 33).frame(maxWidth: 130, alignment: .trailing)
                        TimerNext(model: model)
                    }
                    .padding(.trailing, 6).padding(.top, 4)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 10) {
                        RunningBar(range: model.range, color: model.accent)
                        TimerFooter(model: model)
                    }
                    .padding(.horizontal, 6).padding(.top, 4)
                }
            } compactLeading: {
                HStack(spacing: 5) {
                    TimerRing(model: model).frame(width: 24, height: 24)
                    if model.attributes.look == .bar { Text(model.attributes.name(model.state)).font(.caption2.weight(.bold)).foregroundStyle(.white).lineLimit(1) }
                }
            } compactTrailing: {
                TimerText(model: model, size: 15).frame(maxWidth: 50)
            } minimal: {
                TimerRing(model: model).frame(width: 24, height: 24)
            }
            .widgetURL(URL(string: "najwa://home"))
            .keylineTint(model.accent)
        }
        .supplementalActivityFamilies([.small])
    }
}

/// The lock-screen card, or the small card on Apple Watch and CarPlay.
struct TimerActivityContent: View {
    @Environment(\.activityFamily) private var family
    let model: TimerModel
    var body: some View {
        if family == .small { TimerSmallView(model: model) } else { TimerLockScreenView(model: model) }
    }
}

// MARK: Control Center, lock-screen buttons and the Action button

struct TasbeehControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NajwaTasbeehControl") {
            ControlWidgetButton(action: TasbeehIntent()) {
                Label { Text(t: "tasbeeh_title") } icon: { Image(systemName: "circle.dotted.circle") }
            }
        }
        .displayName("tasbeeh_title")
    }
}

struct MushafControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NajwaMushafControl") {
            ControlWidgetButton(action: OpenPageIntent(.mushaf)) { Label { Text(t: "tab_mushaf") } icon: { Image(systemName: "book") } }
        }
        .displayName("tab_mushaf")
    }
}

/// The quiet time of the prayer, through the person's own Focus shortcut.
struct SilenceControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NajwaSilenceControl") {
            ControlWidgetButton(action: OpenPageIntent(.silence)) { Label { Text("notify.silence_action") } icon: { Image(systemName: "moon.fill") } }
        }
        .displayName("notify.silence_action")
    }
}

struct QiblaControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NajwaQiblaControl") {
            ControlWidgetButton(action: OpenPageIntent(.qibla)) { Label { Text(t: "qibla_title") } icon: { Image(systemName: "location.north.line.fill") } }
        }
        .displayName("qibla_title")
    }
}

struct AdhkarControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NajwaAdhkarControl") {
            ControlWidgetButton(action: OpenPageIntent(.adhkar)) { Label { Text(t: "tab_adhkar") } icon: { Image(systemName: "sparkles") } }
        }
        .displayName("tab_adhkar")
    }
}

@main
struct NajwaWidgets: WidgetBundle {
    var body: some Widget {
        NajwaWidget()
        ListWidget()
        ClearWidget()
        DayWidget()
        HasanatWidget()
        QuranWidget()
        LogWidget()
        TasbeehWidget()
        PrayerTimerActivity()
        NajwaControls().body
    }
}

struct NajwaControls: WidgetBundle {
    var body: some Widget {
        TasbeehControl()
        MushafControl()
        AdhkarControl()
        SilenceControl()
        QiblaControl()
    }
}
