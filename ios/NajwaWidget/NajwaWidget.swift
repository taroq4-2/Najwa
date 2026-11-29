import ActivityKit
import AppIntents
import WidgetKit
import SwiftUI
import NajwaCore

/// One entry per stage boundary (10 min before adhan, adhan, iqama, end of prayer, midnight).
/// Countdown text and the progress bar are rendered live by the system between entries.
struct PrayerProvider: TimelineProvider {
    func placeholder(in context: Context) -> PrayerEntry { PrayerEntry.make(at: Date(), prefs: Preferences()) }
    func getSnapshot(in context: Context, completion: @escaping (PrayerEntry) -> Void) {
        completion(PrayerEntry.make(at: Date(), prefs: SettingsStore.load()))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PrayerEntry>) -> Void) {
        let prefs = SettingsStore.load(), now = Date()
        let points = [now] + stageBoundaries(from: now, prefs: prefs)
        completion(Timeline(entries: points.map { PrayerEntry.make(at: $0, prefs: prefs) }, policy: .after(points.last ?? now.addingTimeInterval(3600))))
    }
}

struct DayProvider: TimelineProvider {
    // The widget needs only the letters per page, read from the app that contains it.
    private var mushaf: Mushaf? {
        Mushaf(lettersIn: Bundle.main.bundleURL.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("quran"))
    }
    func placeholder(in context: Context) -> DayEntry { DayEntry.make(at: Date(), prefs: Preferences(), state: WorshipState(), mushaf: nil) }
    func getSnapshot(in context: Context, completion: @escaping (DayEntry) -> Void) {
        completion(DayEntry.make(at: Date(), prefs: SettingsStore.load(), state: WorshipFile.load(), mushaf: mushaf))
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<DayEntry>) -> Void) {
        let prefs = SettingsStore.load(), state = WorshipFile.load(), now = Date(), m = mushaf
        let points = [now] + stageBoundaries(from: now, prefs: prefs).prefix(24)
        completion(Timeline(entries: points.map { DayEntry.make(at: $0, prefs: prefs, state: state, mushaf: m) }, policy: .after(points.last ?? now.addingTimeInterval(3600))))
    }
}

struct NajwaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NajwaPrayerWidget", provider: PrayerProvider()) { entry in
            NajwaWidgetView(entry: entry).containerBackground(for: .widget) { SceneBackground(entry: entry) }
        }
        .configurationDisplayName("widget.name")
        .description("widget.description")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

struct DayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NajwaDayWidget", provider: DayProvider()) { entry in
            DayWidgetView(entry: entry).containerBackground(for: .widget) { SceneBackground(entry: entry.prayer) }
        }
        .configurationDisplayName("widget_day_label")
        .description("widget_day_description")
        .supportedFamilies([.systemMedium, .systemLarge])
    }
}

struct HasanatWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NajwaHasanatWidget", provider: DayProvider()) { entry in
            HasanatWidgetView(entry: entry).containerBackground(for: .widget) { WidgetBackground(theme: entry.prefs.widgetTheme) }
        }
        .configurationDisplayName("day_hasanat_title")
        .description("widget_hasanat_help")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}

struct QuranWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NajwaQuranWidget", provider: DayProvider()) { entry in
            QuranWidgetView(entry: entry).containerBackground(for: .widget) { WidgetBackground(theme: entry.prefs.widgetTheme) }
        }
        .configurationDisplayName("widget_quran_label")
        .description("widget_desc_quran")
        .supportedFamilies([.systemSmall])
    }
}

struct LogWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NajwaLogWidget", provider: DayProvider()) { entry in
            LogWidgetView(entry: entry).containerBackground(for: .widget) { SceneBackground(entry: entry.prayer) }
        }
        .configurationDisplayName("widget_log_label")
        .description("widget_desc_log")
        .supportedFamilies([.systemMedium])
    }
}

struct TasbeehWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NajwaTasbeehWidget", provider: DayProvider()) { entry in
            TasbeehWidgetView(entry: entry).containerBackground(for: .widget) { WidgetBackground(theme: entry.prefs.widgetTheme) }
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
                .activityBackgroundTint(.clear)
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            let model = TimerModel(attributes: context.attributes, state: context.state, stale: context.isStale)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(model.label).font(.caption.weight(.medium)).foregroundStyle(model.accent).lineLimit(1)
                        Text(model.attributes.prayerName).font(.title2.weight(.bold)).foregroundStyle(.white).lineLimit(1)
                    }
                    .padding(.leading, 22).padding(.top, 10)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    TimerText(model: model, size: 42).frame(maxWidth: 140, alignment: .trailing).padding(.trailing, 22).padding(.top, 6)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ZStack(alignment: .bottom) {
                        TimerScene(model: model, horizon: 0.46, amp: 0.08, fade: true).frame(height: 84)
                        HStack {
                            Label { Text(model.attributes.city) } icon: { Image(systemName: "mappin") }.font(.caption2).foregroundStyle(.white.opacity(0.85))
                            Spacer()
                            if model.attributes.silence, model.phase != .toAdhan, let url = URL(string: "najwa://silence/" + model.attributes.prayer) {
                                Link(destination: url) { Label { Text(t: "timer_silence") } icon: { Image(systemName: "moon.fill") } }.font(.caption.weight(.semibold)).foregroundStyle(.white)
                            }
                            if model.phase != .toAdhan, let p = Prayer(rawValue: model.attributes.prayer) {
                                Button(intent: MarkPrayerIntent(p)) { Label { Text(t: "timer_prayed") } icon: { Image(systemName: "checkmark") } }
                                    .font(.caption.weight(.semibold)).tint(.white).buttonStyle(.bordered).controlSize(.mini)
                            }
                        }
                        .shadow(color: .black.opacity(0.6), radius: 3)
                        .padding(.horizontal, 28).padding(.bottom, 14)
                    }
                }
            } compactLeading: {
                HStack(spacing: 5) {
                    TimerBead(model: model).frame(width: 24, height: 24)
                    if model.attributes.look == .bar { Text(model.attributes.prayerName).font(.caption2.weight(.bold)).foregroundStyle(.white).lineLimit(1) }
                }
            } compactTrailing: {
                TimerText(model: model, size: 15).frame(maxWidth: 48)
            } minimal: {
                TimerBead(model: model).frame(width: 24, height: 24)
            }
            .contentMargins(.all, 0, for: .expanded)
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
        DayWidget()
        HasanatWidget()
        QuranWidget()
        LogWidget()
        TasbeehWidget()
        PrayerTimerActivity()
        TasbeehControl()
        MushafControl()
        AdhkarControl()
    }
}
