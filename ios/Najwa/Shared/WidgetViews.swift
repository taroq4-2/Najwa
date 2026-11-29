import WidgetKit
import SwiftUI
import NajwaCore

struct PrayerEntry: TimelineEntry {
    let date: Date
    let prefs: Preferences
    let countdown: Countdown?
    let today: [PrayerEvent]
    var stage: Stage { countdown?.stage(at: date) ?? .adhan }
    var accent: Color { Madar.accent(stage) }

    static func make(at date: Date, prefs: Preferences) -> PrayerEntry {
        DigitStyle.refresh(prefs)
        let countdown = widgetCountdown(date, prefs)
        let day = CivilDate((countdown?.phase == .adhan ? countdown?.target : nil) ?? date, in: prefs.city.timeZone)
        return PrayerEntry(date: date, prefs: prefs, countdown: countdown, today: PrayerCalculator().calculate(day, prefs).prayers)
    }
}

// MARK: - Views

struct StageLabel: View {
    @Environment(\.najwaPalette) private var palette
    let entry: PrayerEntry
    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(palette.accent(entry.stage)).frame(width: 6, height: 6)
            Text(entry.stage.heading).font(.caption2.weight(.bold)).foregroundStyle(entry.stage == .adhan ? palette.secondary : palette.accent(entry.stage))
        }
    }
}

struct LiveCountdown: View {
    @Environment(\.najwaPalette) private var palette
    let entry: PrayerEntry
    let size: CGFloat
    var body: some View {
        if let c = entry.countdown {
            Text(timerInterval: entry.date...c.target, countsDown: true)
                .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(palette.accent(entry.stage))
                .timerDigits()
                .lineLimit(1).minimumScaleFactor(0.6)
                .widgetAccentable()
        }
    }
}

struct FillingBar: View {
    @Environment(\.najwaPalette) private var palette
    let entry: PrayerEntry
    var body: some View {
        if let c = entry.countdown, let start = c.start, start < c.target {
            ProgressView(timerInterval: start...c.target, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .progressViewStyle(.linear).tint(palette.accent(entry.stage))
        }
    }
}

struct DayStrip: View {
    @Environment(\.najwaPalette) private var palette
    let entry: PrayerEntry
    var vertical = false
    var body: some View {
        let layout = vertical ? AnyLayout(VStackLayout(spacing: 2)) : AnyLayout(HStackLayout(spacing: 4))
        layout {
            ForEach(entry.today, id: \.prayer) { event in
                let active = event.prayer == entry.countdown?.prayer
                let passed = !active && event.time <= entry.date
                Group {
                    if vertical {
                        HStack {
                            Text(event.prayer.title).font(.caption)
                            Spacer()
                            Text(NajwaFormat.time(event.time, entry.prefs)).font(.caption.weight(.bold))
                        }
                    } else {
                        VStack(spacing: 1) {
                            Text(event.prayer.title).font(.system(size: 10))
                            Text(NajwaFormat.time(event.time, entry.prefs)).font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.7)
                        }.frame(maxWidth: .infinity)
                    }
                }
                .foregroundStyle(active ? palette.accent(entry.stage) : (passed ? palette.secondary.opacity(0.7) : palette.text))
                .padding(.vertical, vertical ? 3 : 5).padding(.horizontal, 6)
                .background(active ? palette.accent(entry.stage).opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? palette.accent(entry.stage).opacity(0.45) : .clear, lineWidth: 1))
            }
        }
    }
}

struct Hero: View {
    @Environment(\.najwaPalette) private var palette
    let entry: PrayerEntry
    let nameSize: CGFloat
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            StageLabel(entry: entry)
            if let c = entry.countdown {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(c.prayer.title).font(.system(size: nameSize, weight: .bold)).foregroundStyle(palette.text)
                    Text(c.detail(entry.prefs)).font(.caption).foregroundStyle(palette.secondary).lineLimit(1).minimumScaleFactor(0.7)
                }
            } else {
                Text("widget.unavailable").font(.headline).foregroundStyle(palette.text)
            }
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
            if let c = entry.countdown { Text("\(c.prayer.name) \(NajwaFormat.time(c.target, entry.prefs))") }
        case .accessoryCircular:
            if let c = entry.countdown, let start = c.start {
                ProgressView(timerInterval: start...c.target, countsDown: false) { Text(c.prayer.title) } currentValueLabel: {
                    Text(c.prayer.title).font(.system(size: 10, weight: .bold))
                }.progressViewStyle(.circular)
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 1) {
                Text(entry.stage.heading).font(.caption2.weight(.bold))
                if let c = entry.countdown {
                    Text(c.prayer.title).font(.headline)
                    Text(timerInterval: entry.date...c.target, countsDown: true).font(.caption.monospacedDigit())
                }
            }
        case .systemSmall:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(entry.stage.heading).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.7)
                        Text(entry.countdown?.prayer.title ?? "widget.unavailable").font(.system(size: 25, weight: .heavy)).foregroundStyle(.white)
                    }
                    Spacer(minLength: 0)
                    CelestialBody(sky: entry.sky, progress: entry.countdown?.progress(at: entry.date) ?? 0, size: 26).padding(.top, 4)
                }
                SceneCountdown(entry: entry, size: 31)
                if let c = entry.countdown { Text(c.detail(entry.prefs)).font(.caption2).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.6) }
                Spacer(minLength: 0)
            }
            .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
        case .systemLarge:
            VStack(alignment: .leading, spacing: 0) {
                SceneHeader(entry: entry)
                Spacer(minLength: 6)
                VStack(spacing: 0) {
                    CelestialBody(sky: entry.sky, progress: entry.countdown?.progress(at: entry.date) ?? 0, size: 52).padding(.bottom, 16)
                    Text(entry.stage.heading).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                    Text(entry.countdown?.prayer.title ?? "widget.unavailable").font(.system(size: 34, weight: .heavy)).foregroundStyle(.white)
                    SceneCountdown(entry: entry, size: 46)
                }
                .frame(maxWidth: .infinity).shadow(color: .black.opacity(0.3), radius: 4, y: 1)
                Spacer(minLength: 8)
                SceneArcade(entry: entry, height: 92)
            }
        default:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(entry.stage.heading).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                        Text(entry.countdown?.prayer.title ?? "widget.unavailable").font(.system(size: 24, weight: .heavy)).foregroundStyle(.white)
                    }
                    Spacer()
                    SceneCountdown(entry: entry, size: 33)
                }
                .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                Spacer(minLength: 4)
                SceneArcade(entry: entry, height: 78)
            }
        }
    }
}

extension PrayerEntry {
    /// The sky of this moment; after adhan it stays with the prayer.
    var sky: Sky {
        guard let c = countdown else { return .isha }
        if c.phase != .adhan { return Sky.of(c.prayer) }
        let civil = CivilDate(date, in: prefs.city.timeZone)
        return Sky.at(date, day: PrayerCalculator().calculate(civil, prefs))
    }
}

/// The countdown in a scene.
struct SceneCountdown: View {
    let entry: PrayerEntry
    let size: CGFloat
    var body: some View {
        if let c = entry.countdown {
            Text(timerInterval: entry.date...max(c.target, entry.date), countsDown: true)
                .font(.system(size: size, weight: .light, design: .rounded).monospacedDigit())
                .foregroundStyle(LinearGradient(colors: [.white, Madar.accent(entry.stage)], startPoint: .top, endPoint: .bottom))
                .timerDigits()
                .lineLimit(1).minimumScaleFactor(0.5).widgetAccentable()
        }
    }
}

struct SceneHeader: View {
    let entry: PrayerEntry
    var body: some View {
        HStack(spacing: 6) {
            NajwaMark().fill(.white).frame(width: 13, height: 15)
            Text(NajwaFormat.hijri(entry.date, zone: entry.prefs.city.timeZone, offset: entry.prefs.hijriOffset, digits: entry.prefs.digits)).font(.caption2).foregroundStyle(.white.opacity(0.85)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            Label { Text(entry.prefs.city.name) } icon: { Image(systemName: "mappin") }.font(.caption2).foregroundStyle(.white.opacity(0.85)).lineLimit(1)
        }
        .shadow(color: .black.opacity(0.3), radius: 2)
    }
}

/// The five prayers as small mihrabs.
struct SceneArcade: View {
    let entry: PrayerEntry
    var height: CGFloat = 80
    var body: some View {
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(entry.today, id: \.prayer) { e in
                let active = e.prayer == entry.countdown?.prayer
                // After Isha the leading arch is tomorrow's Fajr.
                let coming = active && entry.countdown?.phase == .adhan ? max(e.time, entry.countdown?.target ?? e.time) : e.time
                ArchTile(prayer: e.prayer, name: e.prayer.name, time: NajwaFormat.time(coming, entry.prefs), active: active, passed: !active && e.time <= entry.date, status: nil, compact: true)
                    .frame(maxWidth: .infinity).frame(height: active ? height : height - 10)
            }
        }
    }
}

/// The widget's background: the sky with the skyline filling with light, or a quiet theme when one is chosen.
struct SceneBackground: View {
    @Environment(\.widgetFamily) private var environmentFamily
    let entry: PrayerEntry
    var family: WidgetFamily?
    var body: some View {
        let f = family ?? environmentFamily
        ZStack(alignment: .bottom) {
            SkyCanvas(sky: entry.sky)
            SkylineView(sky: entry.sky, fraction: entry.countdown?.progress(at: entry.date) ?? 0, light: Madar.accent(entry.stage)).frame(height: f == .systemSmall ? 62 : f == .systemMedium ? 80 : 130)
            if f != .systemSmall { LinearGradient(colors: [.clear, entry.sky.ground.opacity(0.75)], startPoint: .top, endPoint: .bottom).frame(height: 90) }
        }
    }
}
