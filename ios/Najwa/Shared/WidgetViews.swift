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
            if entry.prefs.face == .astrolabe {
                DialCenter(entry: entry, name: 13, timer: 25)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Text(entry.countdown?.prayer.title ?? "widget.unavailable").font(.system(size: 22, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                    SceneCountdown(entry: entry, size: 38)
                    Spacer(minLength: 0)
                    if let c = entry.countdown { Text(c.detail(entry.prefs)).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.92)).lineLimit(1).minimumScaleFactor(0.6) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
            }
        case .systemLarge:
            VStack(spacing: 0) {
                SceneHeader(entry: entry)
                Spacer(minLength: 4)
                if entry.prefs.face == .astrolabe {
                    DialCenter(entry: entry, name: 15, timer: 38, names: true).frame(height: 210)
                } else {
                    VStack(spacing: 0) {
                        Text(entry.stage.heading).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.9))
                        Text(entry.countdown?.prayer.title ?? "widget.unavailable").font(.system(size: 26, weight: .bold)).foregroundStyle(.white)
                        SceneCountdown(entry: entry, size: 70)
                        if let c = entry.countdown { Text(c.detail(entry.prefs)).font(.caption.weight(.medium)).foregroundStyle(.white.opacity(0.92)).lineLimit(1) }
                    }
                    .shadow(color: .black.opacity(0.3), radius: 4, y: 1)
                }
                Spacer(minLength: 6)
                SceneRow(entry: entry, size: 12.5).frame(height: 66)
            }
        default:
            VStack(spacing: 0) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(entry.countdown?.prayer.title ?? "widget.unavailable").font(.system(size: 23, weight: .bold)).foregroundStyle(.white)
                        if let c = entry.countdown { Text(c.detail(entry.prefs)).font(.caption2.weight(.medium)).foregroundStyle(.white.opacity(0.92)).lineLimit(1).minimumScaleFactor(0.7) }
                    }
                    Spacer()
                    if entry.prefs.face == .astrolabe { DialCenter(entry: entry, name: 0, timer: 0).frame(width: 74, height: 74).padding(.top, -6) }
                    SceneCountdown(entry: entry, size: 40).padding(.top, -6)
                }
                .shadow(color: .black.opacity(0.3), radius: 3, y: 1)
                Spacer(minLength: 2)
                SceneRow(entry: entry, size: 11.5).frame(height: 52)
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

extension PrayerEntry {
    var days: [PrayerDay] { PrayerCalculator().around(date, prefs) }
    var moonDay: Int { Hijri.day(CivilDate(date, in: prefs.city.timeZone), offset: prefs.hijriOffset) ?? 10 }
}

/// The countdown in a scene.
struct SceneCountdown: View {
    let entry: PrayerEntry
    let size: CGFloat
    var body: some View {
        if let c = entry.countdown {
            Text(timerInterval: entry.date...max(c.target, entry.date), countsDown: true)
                .font(.system(size: size, weight: size > 30 ? .thin : .light).monospacedDigit())
                .foregroundStyle(.white)
                .timerDigits()
                .multilineTextAlignment(.center)
                .lineLimit(1).minimumScaleFactor(0.5).widgetAccentable()
        }
    }
}

struct SceneHeader: View {
    let entry: PrayerEntry
    var body: some View {
        HStack(spacing: 6) {
            NajwaMark().fill(.white).frame(width: 13, height: 15)
            Text(NajwaFormat.hijri(entry.date, zone: entry.prefs.city.timeZone, offset: entry.prefs.hijriOffset, digits: entry.prefs.digits)).font(.caption2).foregroundStyle(.white.opacity(0.9)).lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            Label { Text(entry.prefs.city.name) } icon: { Image(systemName: "mappin") }.font(.caption2).foregroundStyle(.white.opacity(0.9)).lineLimit(1)
        }
        .shadow(color: .black.opacity(0.3), radius: 2)
    }
}

/// The astrolabe with the countdown at its heart.
struct DialCenter: View {
    let entry: PrayerEntry
    let name: CGFloat, timer: CGFloat
    var names = false
    var body: some View {
        let zone = entry.prefs.city.timeZone, days = entry.days
        ZStack {
            Astrolabe(hour: AstrolabeDay.hour(entry.date, zone), target: AstrolabeDay.hour(entry.countdown?.target ?? entry.date, zone), day: AstrolabeDay.make(entry.date, days, zone),
                      names: names ? Prayer.daily.map(\.name) : [], ticks: timer > 0)
            if timer > 0 {
                VStack(spacing: -1) {
                    Text(entry.countdown?.prayer.title ?? "widget.unavailable").font(.system(size: name, weight: .semibold)).foregroundStyle(Madar.gold)
                    SceneCountdown(entry: entry, size: timer)
                }
                .padding(.horizontal, timer * 1.2)
            }
        }
    }
}

/// The five prayers in a widget.
struct SceneRow: View {
    let entry: PrayerEntry
    let size: CGFloat
    var body: some View {
        let day = CivilDate(entry.date, in: entry.prefs.city.timeZone)
        HStack(spacing: 3) {
            ForEach(prayerCells(entry.prefs, log: nil, day: PrayerCalculator().calculate(day, entry.prefs), countdown: entry.countdown, now: entry.date)) { PrayerCell(cell: $0, size: size, marks: false) }
        }
    }
}

/// The widget's background: the chosen face at this hour.
struct SceneBackground: View {
    @Environment(\.widgetFamily) private var environmentFamily
    @Environment(\.layoutDirection) private var direction
    let entry: PrayerEntry
    var family: WidgetFamily?
    var body: some View {
        let f = family ?? environmentFamily, phase = DayLight.phase(entry.date, entry.days)
        if entry.prefs.face == .astrolabe { AstrolabeSky(phase: phase) } else {
            DuneScene(phase: phase, moonDay: entry.moonDay, horizon: f == .systemSmall ? 0.66 : f == .systemMedium ? 0.56 : 0.58, amp: f == .systemLarge ? 0.034 : 0.048, stretch: f == .systemMedium ? 1.25 : 1,
                      orb: f == .systemLarge ? 26 : 18, lift: f == .systemLarge ? 0.10 : 0.14, mirrored: direction == .rightToLeft)
                .overlay(alignment: .top) { LinearGradient(colors: [.black.opacity(0.20), .clear], startPoint: .top, endPoint: .bottom).frame(height: f == .systemLarge ? 170 : 90) }
                .overlay(alignment: .bottom) { LinearGradient(colors: [.clear, .black.opacity(0.28)], startPoint: .top, endPoint: .bottom).frame(height: f == .systemLarge ? 130 : 70) }
        }
    }
}
