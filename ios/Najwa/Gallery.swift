import SwiftUI
import WidgetKit
import NajwaCore

/// Sample records for screenshots (launch argument `-NajwaDemo`). Never used by a person's own app.
enum DemoData {
    /// A fixed moment in Jeddah: 4:47 before Asr, so the timer, the orbit and the counters have something to show.
    static let moment: Date = {
        let args = LaunchArguments.all
        let prayer = args.firstIndex(of: "-NajwaMoment").flatMap { args.indices.contains($0 + 1) ? Prayer(rawValue: args[$0 + 1]) : nil } ?? .asr
        let day = CivilDate(year: 2026, month: 12, day: 15)
        return (PrayerCalculator().calculate(day, Preferences()).time(prayer) ?? Date()).addingTimeInterval(prayer == .asr ? -287 : -2840)
    }()
    static let started = Date()
    static func now(_ real: Date) -> Date { moment.addingTimeInterval(real.timeIntervalSince(started)) }

    @MainActor static func apply(_ model: AppModel, args: [String]) {
        func value(_ key: String) -> String? { args.firstIndex(of: key).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil } }
        var p = Preferences()
        p.adhanNotifications = true; p.iqamaNotifications = true; p.fridayReminder = true
        p.tajweed = args.contains("-NajwaTajweed")
        p.mushafFlow = args.contains("-NajwaFlow")
        if let m = value("-NajwaReading").flatMap(ReadingMode.init(rawValue:)) { p.readingMode = m }
        if let d = value("-NajwaDigits").flatMap(Digits.init(rawValue:)) { p.digits = d }
        if let l = value("-NajwaLook").flatMap(TimerLook.init(rawValue:)) { p.timerLook = l }
        p.mosques = [MosqueProfile(id: "demo", name: "جامع الحي", iqama: [.fajr: 25, .dhuhr: 15, .asr: 15, .maghrib: 10, .isha: 15], jumuah: 60)]
        p.secondCity = City(name: "مكة المكرمة", latitude: 21.4225, longitude: 39.8262, zone: "Asia/Riyadh", countryCode: "SA")
        if let o = value("-NajwaOpacity").flatMap(Int.init) { p.widgetOpacity = o }
        model.prefs = p
        model.setupDone = !args.contains("-NajwaSetup")
        model.now = now(Date())
        let day = WorshipDay.today(model.now, p)
        var s = WorshipState()
        for back in 0..<45 {
            let d = day.adding(days: -back)
            for (i, q) in Prayer.daily.enumerated() where back > 0 || i < 2 {
                if back == 12 && q == .fajr { s.setPrayer(d, q, .missed); continue }
                s.setPrayer(d, q, (back * 3 + i) % 5 < 2 ? .jamaah : (back + i) % 13 == 0 ? .late : .onTime)
            }
            if back > 0 { s.quran.days[d.description] = 4 + back % 3; s.tasbeeh.days[d.description] = 120 + back * 7 % 200 }
        }
        s.log.setSunnah(day, .rawatib, true); s.log.setSunnah(day, .duha, true)
        s.quran.page = 247; s.quran.khatmas = 1; s.quran.goal = 5
        for i in 248...250 { s.readPage(i, day) }
        s.quran.viewed = 251
        s.quran.bookmarks = [.init(page: 293, date: Date())]
        s.setRemaining(.morning, Adhkar.morning.map { _ in 0 }, day)
        s.quran.pinned = [18, 67]; s.quran.recent = [36, 2, 55]
        s.quran.notes = [2149: "أراجعها مع الأبناء"]
        s.log.setExcused(day.adding(days: -20), true, today: day)
        var circle = FamilyKhatma(id: "demo123456", name: "ختمة العائلة", end: day.adding(days: 12).description, shares: FamilyKhatma.split(["أبو محمد", "أم محمد", "محمد", "سارة", "عبد الله"]), mine: 0)
        for j in [1, 2, 7, 13, 14, 19, 25] { circle.set(j, done: true) }
        s.families = [circle]
        for back in 1..<13 { s.adhkarDone["morning", default: []].insert(day.adding(days: -back).description) }
        s.tasbeeh.sequence = true; s.tasbeeh.step = 1; s.tasbeeh.count = 21; s.tasbeeh.total = 4870
        s.tasbeeh.days[day.description] = 154
        model.replaceWorship(s)
        switch value("-NajwaTab") {
        case "mushaf": model.tab = .mushaf
        case "adhkar": model.tab = .adhkar
        case "settings": model.tab = .settings
        default: break
        }
        if let r = value("-NajwaRoute") {
            model.homePath = ["log": [HomeRoute.log], "tasbeeh": [.tasbeeh], "qibla": [.qibla], "month": [.timetable], "hasanat": [.hasanat], "manasik": [.manasik], "tawaf": [.manasik, .rite("umrah.tawaf")], "sai": [.manasik, .rite("umrah.sai")]][r] ?? []
            if ["manasik", "tawaf", "sai"].contains(r) { model.prefs.manasikTrial = true }
        }
        if let page = value("-NajwaPage").flatMap(Int.init) { model.tab = .mushaf; model.openPage = page }
        if let c = value("-NajwaAdhkar").flatMap(AdhkarCategory.init(rawValue:)) { model.tab = .adhkar; model.adhkarCategory = c }
    }
}

/// Widgets at their real sizes over a Home Screen, for the settings page and screenshots.
struct WidgetShowcase: View {
    let prefs: Preferences, state: WorshipState, mushaf: Mushaf?
    var date: Date = Date()
    var wallpaper = 0
    static let wallpapers: [[UInt32]] = [[0x081629, 0x38546C, 0x8A6B86], [0xEAD5AA, 0xF9F4E9, 0xC9DCD2], [0x735DA5, 0xD3978F, 0x537E87]]
    var body: some View {
        let entry = DayEntry.make(at: date, prefs: prefs, state: state, mushaf: mushaf), stage = entry.prayer.stage
        VStack(spacing: 18) {
            frame(338, 354, stage) { DayWidgetView(entry: entry, family: .systemLarge) }
            frame(338, 158, stage) { DayWidgetView(entry: entry, family: .systemMedium) }
            frame(338, 354, stage) { NajwaWidgetView(entry: entry.prayer, family: .systemLarge) }
            frame(338, 158, stage) { NajwaWidgetView(entry: entry.prayer, family: .systemMedium) }
            frame(338, 158, stage) { HasanatWidgetView(entry: entry, family: .systemMedium) }
            HStack(spacing: 22) {
                frame(158, 158, stage) { NajwaWidgetView(entry: entry.prayer, family: .systemSmall) }
                frame(158, 158, stage) { ListWidgetView(entry: entry.prayer, family: .systemSmall) }
            }
            HStack(spacing: 22) {
                frame(158, 158, stage) { HasanatWidgetView(entry: entry, family: .systemSmall) }
                frame(158, 158, stage) { QuranWidgetView(entry: entry) }
            }
            frame(338, 158, stage) { LogWidgetView(entry: entry) }
            HStack(spacing: 22) {
                frame(158, 158, stage) { TasbeehWidgetView(entry: entry) }
                ClearWidgetView(entry: entry.prayer).padding(16).frame(width: 158, height: 158)
            }
        }
        .padding(.vertical, 18).frame(maxWidth: .infinity)
        .background { LinearGradient(colors: Self.wallpapers[min(max(wallpaper, 0), 2)].map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing) }
    }
    private func frame<V: View>(_ w: CGFloat, _ h: CGFloat, _ stage: Stage, @ViewBuilder _ content: () -> V) -> some View {
        content().padding(16).frame(width: w, height: h)
            .background { GlassBackground(prefs: prefs, stage: stage, backdrop: AnyView(Rectangle().fill(.ultraThinMaterial).opacity(prefs.widgetOpacity < 100 ? 1 : 0))) }
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .containerShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
            .allowsHitTesting(false)
    }
}

struct WidgetGallery: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        ZStack {
            BrandBackground()
            ScrollView { WidgetShowcase(prefs: model.prefs, state: model.worship, mushaf: model.mushaf, date: model.now, wallpaper: LaunchArguments.all.contains("-NajwaBright") ? 1 : 2).padding(.vertical, 40) }.ignoresSafeArea()
        }
    }
}

/// The timer's phases side by side, for screenshots.
struct IslandGallery: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let now = Date()
        func m(_ kind: TimerKind, _ adhan: Double, _ iqama: Double, stale: Bool, _ prayer: String, continuous: Bool = true) -> TimerModel {
            TimerModel(attributes: .init(prayer: prayer, city: model.prefs.city.name, key: "g", kind: kind, continuous: continuous, look: model.prefs.timerLook, arabicDigits: NajwaFormat.arabicDigits(model.prefs.digits), accent: model.prefs.accent),
                       state: .init(adhan: now.addingTimeInterval(adhan), iqama: now.addingTimeInterval(iqama), end: now.addingTimeInterval(iqama + 900), from: now.addingTimeInterval(min(adhan, iqama) - 300)), stale: stale)
        }
        return ZStack {
            BrandBackground()
            ScrollView { VStack(spacing: 18) {
                ForEach(Array([m(.adhan, 187, 1087, stale: false, "ASR"), m(.adhan, -20, 880, stale: true, "ASR", continuous: false), m(.iqama, -600, 191, stale: false, "MAGHRIB"), m(.iqama, -1300, -400, stale: true, "ISHA")].enumerated()), id: \.offset) { item in
                    VStack(spacing: 10) {
                        TimerExpandedView(model: item.element).clipShape(RoundedRectangle(cornerRadius: 42, style: .continuous))
                        if item.offset == 2 { TimerLockScreenView(model: item.element).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)) }
                    }
                }
            }
            .padding(14).environment(\.colorScheme, .dark) }
        }
    }
}

/// One settings page by name, for screenshots.
struct DemoScreen: View {
    let name: String
    var body: some View {
        switch name {
        case "timer": TimerSettingsView()
        case "alerts": AlertsView()
        case "silence": SilenceView()
        case "silenceauto": SilenceAutoView()
        case "about": InfoView(kind: .about)
        case "widgets": WidgetsView()
        case "links": ConnectionsView()
        case "companion": CompanionView()
        case "reminders": RemindersView()
        case "reading": ReadingStyleSheet()
        case "calculation": CalculationView()
        case "appearance": AppearanceView()
        case "mosques": MosquesView()
        case "iqama": IqamaView()
        case "sounds": SoundsView()
        case "adhkar": AdhkarSettingsView()
        case "home": HomeLayoutView()
        case "backup": BackupView()
        case "family": FamilyListView()
        case "familyone": FamilyView(id: "demo123456")
        case "familynew": FamilyCreateView()
        case "stats": ReadingStatsView()
        case "jump": MushafJump(page: 293) { _ in }
        default: InfoView(kind: .about)
        }
    }
}
