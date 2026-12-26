import ActivityKit
import AppIntents
import WidgetKit
import SwiftUI
import NajwaCore

/// One entry per stage boundary (10 min before adhan, adhan, iqama, end of prayer, midnight) and every half hour.
/// Countdown text and the progress bar are rendered live by the system between entries.
struct PrayerProvider: AppIntentTimelineProvider {
    /// The timeline is renewed after this at most; drawing further ahead only spends the widget's CPU allowance,
    /// which iOS enforces by freezing a widget that goes over it.
    static let horizon: TimeInterval = 12 * 3600
    func placeholder(in context: Context) -> PrayerEntry { PrayerEntry.make(at: Date(), prefs: SettingsStore.load()) }
    func snapshot(for configuration: NajwaWidgetIntent, in context: Context) async -> PrayerEntry { PrayerEntry.make(at: Date(), prefs: SettingsStore.load(), spot: Spot(configuration), log: WorshipFile.load().log) }
    func timeline(for configuration: NajwaWidgetIntent, in context: Context) async -> Timeline<PrayerEntry> {
        // Najwa may be closed when a prayer comes in: its button in Control Center is named again here.
        ControlCenter.shared.reloadControls(ofKind: "NajwaPrayedControl")
        let prefs = SettingsStore.load(), now = Date(), spot = Spot(configuration), log = WorshipFile.load().log
        let points = [now] + stageBoundaries(from: now, prefs: prefs, horizon: Self.horizon).prefix(30)
        return Timeline(entries: points.map { PrayerEntry.make(at: $0, prefs: prefs, spot: spot, log: log) }, policy: .after(min(points.last ?? now, now.addingTimeInterval(PrayerProvider.horizon))))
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
        let points = DayEntry.moments(from: now, prefs, horizon: PrayerProvider.horizon)
        return Timeline(entries: points.map { DayEntry.make(at: $0, prefs: prefs, state: state, mushaf: m, spot: spot) }, policy: .after(min(points.last ?? now, now.addingTimeInterval(PrayerProvider.horizon))))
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
            WideDayView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.prayer.stage, spot: entry.prayer.spot) }
        }
        .configurationDisplayName("widget_day_label")
        .description("widget_day_description")
        .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
    }
}

/// On iPad's widest size, the prayer stands beside the day's hasanat and prayers.
struct WideDayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DayEntry
    var body: some View {
        if family == .systemExtraLarge {
            HStack(spacing: 18) {
                NajwaWidgetView(entry: entry.prayer, family: .systemLarge).frame(maxWidth: .infinity, maxHeight: .infinity)
                VStack(spacing: 12) {
                    panel { HasanatWidgetView(entry: entry, family: .systemMedium) }
                    panel { LogWidgetView(entry: entry) }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else { DayWidgetView(entry: entry) }
    }
    private func panel<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        content().padding(12).frame(maxWidth: .infinity, maxHeight: .infinity).background(.black.opacity(0.16), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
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
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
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

struct AdhkarWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaAdhkarWidget", intent: NajwaWidgetIntent.self, provider: DayProvider()) { entry in
            AdhkarWidgetView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.prayer.stage, spot: entry.prayer.spot) }
        }
        .configurationDisplayName("tab_adhkar")
        .description("widget_adhkar_desc_ios")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
    }
}

struct VerseWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaVerseWidget", intent: NajwaWidgetIntent.self, provider: DayProvider()) { entry in
            VerseWidgetView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.prayer.stage, spot: entry.prayer.spot) }
        }
        .configurationDisplayName("widget_verse_title_ios")
        .description("widget_verse_desc_ios")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

/// What fits this moment, and a button to record the prayer that is due.
struct NowWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaNowWidget", intent: NajwaWidgetIntent.self, provider: DayProvider()) { entry in
            NowWidgetView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.prayer.stage, spot: entry.prayer.spot) }
        }
        .configurationDisplayName("widget_now_title_ios")
        .description("widget_now_desc_ios")
        .supportedFamilies([.systemSmall, .accessoryRectangular])
    }
}

struct TasbeehWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NajwaTasbeehWidget", intent: NajwaWidgetIntent.self, provider: DayProvider()) { entry in
            TasbeehWidgetView(entry: entry).containerBackground(for: .widget) { GlassBackground(prefs: entry.prefs, stage: entry.prayer.stage, spot: entry.prayer.spot) }
        }
        .configurationDisplayName("widget_tasbeeh_label")
        .description("widget_desc_tasbeeh")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

// MARK: Dynamic Island

struct PrayerTimerActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PrayerTimerAttributes.self) { context in
            TimerActivityContent(model: TimerModel(attributes: context.attributes, state: context.state, stale: context.isStale))
                .widgetURL(URL(string: islandLink(TimerModel(attributes: context.attributes, state: context.state, stale: context.isStale))))
                .activityBackgroundTint(Madar.night)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let model = TimerModel(attributes: context.attributes, state: context.state, stale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Color.clear.frame(height: IslandStage.top) }
                DynamicIslandExpandedRegion(.trailing) { Color.clear.frame(height: IslandStage.top) }
                DynamicIslandExpandedRegion(.bottom) { IslandStage(model: model) }
            } compactLeading: {
                TimerCompact(model: model).islandGlow(model, leading: true)
            } compactTrailing: {
                TimerText(model: model, size: 15).lineLimit(1).minimumScaleFactor(0.75).frame(maxWidth: 56).islandGlow(model, leading: false)
            } minimal: {
                Seal(accent: model.attributes.accent, size: 25, color: model.accent, range: model.range)
                    .accessibilityElement(children: .ignore).accessibilityLabel(model.attributes.name(model.state) + ", " + model.label)
            }
            .contentMargins(.all, 0, for: .expanded)
            .contentMargins(.all, 0, for: .compactLeading)
            .contentMargins(.all, 0, for: .compactTrailing)
            .widgetURL(URL(string: islandLink(model)))
            .keylineTint(model.accent)
        }
        .supplementalActivityFamilies([.small])
    }
}

/// Where a tap on the timer leads: the dua after the adhan while it is heard, the adhkar after the prayer once prayed.
func islandLink(_ m: TimerModel) -> String {
    if m.state.prayed { return "najwa://adhkar/after" }
    if m.attributes.hidden { return "najwa://home" }
    return m.phase == .adhan ? "najwa://adhkar/adhan" : m.phase == .toIqama ? "najwa://adhkar/mosque" : "najwa://home"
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

/// Today's dhikr and its count, so a press of the Action button shows where it is.
struct TasbeehValue: ControlValueProvider {
    var previewValue: String { "0" }
    func currentValue() async throws -> String {
        let prefs = SettingsStore.load()
        // Control Center opens over the locked phone too.
        if prefs.hideDetails { return T("tasbeeh_title") }
        let t = WorshipFile.load().tasbeeh
        let phrase = t.currentWords.isEmpty ? T("tasbeeh_title") : t.currentWords
        return phrase + " · " + NajwaFormat.number(t.count, prefs)
    }
}

struct TasbeehControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NajwaTasbeehControl", provider: TasbeehValue()) { value in
            ControlWidgetButton(action: TasbeehIntent()) {
                Label { Text(value) } icon: { Image(systemName: "hand.tap.fill") }
            }
        }
        .displayName("tasbeeh_title")
    }
}

struct MushafControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NajwaMushafControl") {
            ControlWidgetButton(action: OpenPageIntent(.reading)) { Label { Text(t: "mushaf_continue") } icon: { Image(systemName: "book") } }
        }
        .displayName("mushaf_continue")
    }
}

/// The quiet time of the prayer, through the person's own Focus shortcut.
struct SilenceControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NajwaSilenceControl") {
            ControlWidgetButton(action: SilenceNowIntent()) { Label { Text(t: "notify.silence_action") } icon: { Image(systemName: "moon.fill") } }
        }
        .displayName("notify.silence_action")
    }
}

/// The prayer whose time it is now, and whether it is recorded.
struct PrayedValue: ControlValueProvider {
    struct Now { let text: String, done: Bool }
    var previewValue: Now { Now(text: T("action_prayed"), done: false) }
    func currentValue() async throws -> Now {
        let prefs = SettingsStore.load(), now = Date(), calc = PrayerCalculator(), today = WorshipDay.today(now, prefs)
        guard prefs.prayerLog, !prefs.hideDetails, let p = DayEngine.currentPrayer(now, calc.calculate(today, prefs), nextFajr: calc.calculate(today.adding(days: 1), prefs).time(.fajr)) else { return previewValue }
        let state = WorshipFile.load().log
        // A day of excuse asks for no prayer.
        if state.excusedNow(today) { return previewValue }
        let name = calc.calculate(today, prefs).events.first { $0.prayer == p }.map { prefs.prayerName($0) } ?? p.name
        return Now(text: T("action_prayed") + " · " + name, done: WorshipFile.load().log.prayed(p == .fajr ? CivilDate(now, in: prefs.city.timeZone) : today, p))
    }
}

/// Records the prayer whose time it is now.
struct PrayedControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "NajwaPrayedControl", provider: PrayedValue()) { v in
            ControlWidgetButton(action: MarkPrayerIntent()) { Label { Text(v.text) } icon: { Image(systemName: v.done ? "checkmark.circle.fill" : "circle") } }
        }
        .displayName("action_prayed")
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
            ControlWidgetButton(action: OpenPageIntent(.adhkar)) { Label { Text(t: "tab_adhkar") } icon: { Image(systemName: "circle.dotted.circle.fill") } }
        }
        .displayName("tab_adhkar")
    }
}

@main
struct NajwaWidgets: WidgetBundle {
    var body: some Widget {
        NajwaWidget()
        LockWidgets().body
        ListWidget()
        ClearWidget()
        DayWidget()
        HasanatWidget()
        QuranWidget()
        WorshipWidgets().body
        PrayerTimerActivity()
        NajwaControls().body
    }
}

/// A bundle holds ten at most: the worship widgets together.
struct WorshipWidgets: WidgetBundle {
    var body: some Widget {
        LogWidget()
        TasbeehWidget()
        AdhkarWidget()
        VerseWidget()
        NowWidget()
    }
}

struct NajwaControls: WidgetBundle {
    var body: some Widget {
        TasbeehControl()
        MushafControl()
        AdhkarControl()
        SilenceControl()
        PrayedControl()
        QiblaControl()
    }
}
