import Foundation

/// The six daily events; sunrise is shown but is not a prayer.
public enum Prayer: String, CaseIterable, Codable, Sendable, Hashable {
    case fajr = "FAJR", sunrise = "SUNRISE", dhuhr = "DHUHR", asr = "ASR", maghrib = "MAGHRIB", isha = "ISHA"
    public var isPrayer: Bool { self != .sunrise }
    public static let daily: [Prayer] = [.fajr, .dhuhr, .asr, .maghrib, .isha]
}

/// Calculation authorities, identical to Android's (angles, fixed Isha intervals, minute corrections).
public enum Method: String, CaseIterable, Codable, Sendable {
    case ummAlQura = "UMM_AL_QURA", mwl = "MWL", egyptian = "EGYPTIAN", isna = "ISNA", karachi = "KARACHI", dubai = "DUBAI",
         kuwait = "KUWAIT", qatar = "QATAR", singapore = "SINGAPORE", turkey = "TURKEY", france = "FRANCE",
         moonsighting = "MOONSIGHTING", tehran = "TEHRAN", jafari = "JAFARI", morocco = "MOROCCO", tunisia = "TUNISIA", malaysia = "MALAYSIA", indonesia = "INDONESIA", custom = "CUSTOM"

    public var fajrAngle: Double {
        switch self {
        case .ummAlQura: 18.5; case .mwl: 18; case .egyptian: 19.5; case .isna: 15; case .karachi: 18; case .dubai: 18.2
        case .kuwait: 18; case .qatar: 18; case .singapore, .indonesia: 20; case .turkey: 18; case .france: 12; case .moonsighting: 18
        case .tehran: 17.7; case .jafari: 16; case .morocco: 19; case .tunisia, .malaysia: 18; case .custom: 18
        }
    }
    public var ishaAngle: Double {
        switch self {
        case .ummAlQura: 0; case .mwl: 17; case .egyptian: 17.5; case .isna: 15; case .karachi: 18; case .dubai: 18.2
        case .kuwait: 17.5; case .qatar: 0; case .singapore, .indonesia: 18; case .turkey: 17; case .france: 12; case .moonsighting: 18
        case .tehran: 14; case .jafari: 14; case .morocco: 17; case .tunisia, .malaysia: 18; case .custom: 17
        }
    }
    /// Fixed minutes after maghrib instead of an angle.
    public var ishaInterval: Int { self == .ummAlQura || self == .qatar ? 90 : 0 }
    /// Maghrib when the sun is this far below the horizon (Shia methods) instead of sunset.
    public var maghribAngle: Double { self == .tehran ? 4.5 : self == .jafari ? 4 : 0 }
    /// The Moonsighting Committee's seasonal twilight limits.
    public var seasonal: Bool { self == .moonsighting }
    /// The authority's published minute corrections.
    public var adjustments: [Prayer: Int] {
        switch self {
        case .dubai: [.sunrise: -3, .dhuhr: 3, .asr: 3, .maghrib: 3]
        case .singapore: [.dhuhr: 1]
        case .turkey: [.sunrise: -7, .dhuhr: 5, .asr: 4, .maghrib: 7]
        case .moonsighting: [.dhuhr: 5, .maghrib: 3]
        // Compared with the timetables of the Habous ministry, Tunisia's weather institute and JAKIM (December 2026).
        case .morocco: [.dhuhr: 5, .maghrib: 5]
        case .tunisia: [.dhuhr: 7, .maghrib: 3]
        // Compared with the published timetable that names the Indonesian ministry as its source (Jakarta and Surabaya; March, June, December 2026).
        case .indonesia: [.fajr: 3, .sunrise: -3, .dhuhr: 4, .asr: 3, .maghrib: 4, .isha: 3]
        case .malaysia: [.fajr: 2, .dhuhr: 2, .asr: 1, .maghrib: 1, .isha: 1]
        default: [:]
        }
    }
    /// The usual authority for a country, where one is clear.
    public static func suggested(_ country: String?) -> Method? {
        switch country?.uppercased() ?? "" {
        case "SA", "YE", "BH": .ummAlQura
        case "AE": .dubai
        case "KW": .kuwait
        case "QA": .qatar
        case "EG", "SD", "LY", "SY", "LB", "JO", "PS", "IQ": .egyptian
        case "TR": .turkey
        case "MY": .malaysia
        case "MA": .morocco
        case "TN": .tunisia
        case "SG", "BN": .singapore
        case "ID": .indonesia
        case "PK", "IN", "BD", "AF": .karachi
        case "US", "CA": .isna
        case "GB", "IE": .moonsighting
        case "FR": .france
        case "IR": .tehran
        case "DZ", "OM", "MR", "DE", "NL", "BE", "AT", "CH", "SE", "NO", "DK", "IT", "ES", "RU", "AU", "NZ": .mwl
        default: nil
        }
    }
}

public enum HighLatitude: String, CaseIterable, Codable, Sendable { case middle = "MIDDLE", seventh = "SEVENTH", angle = "ANGLE" }
public enum ThemeChoice: String, CaseIterable, Codable, Sendable { case system = "SYSTEM", dark = "DARK", light = "LIGHT" }
public enum WidgetTheme: String, CaseIterable, Codable, Sendable { case auto = "AUTO", dark = "DARK", light = "LIGHT" }
/// Digits for counts and times: by the app language, Arabic-Indic or Western.
public enum Digits: String, CaseIterable, Codable, Sendable { case auto = "AUTO", arabic = "ARABIC", latin = "LATIN" }
/// The sound of the adhan alert.
public enum AdhanSound: String, CaseIterable, Codable, Sendable { case adhan1 = "ADHAN_1", adhan2 = "ADHAN_2", system = "SYSTEM", custom = "CUSTOM", none = "NONE" }
/// The colour of Najwa's accents.
public enum Accent: String, CaseIterable, Codable, Sendable { case jade = "JADE", sky = "SKY", gold = "GOLD", violet = "VIOLET", rose = "ROSE" }
/// The script of adhkar and duas.
public enum ArabicFont: String, CaseIterable, Codable, Sendable { case geeza = "GEEZA", naskh = "NASKH", damascus = "DAMASCUS", nile = "NILE", system = "SYSTEM" }
/// The parts of home, in the person's own order.
public enum HomeBlock: String, CaseIterable, Codable, Sendable { case tools = "TOOLS", ramadan = "RAMADAN", kahf = "KAHF", day = "DAY", times = "TIMES", manasik = "MANASIK", extras = "EXTRAS", second = "SECOND", dua = "DUA", rawatib = "RAWATIB", quiz = "QUIZ" }
/// The look of the Dynamic Island and lock-screen timer.
public enum TimerLook: String, CaseIterable, Codable, Sendable { case ring = "RING", bar = "BAR", minimal = "MINIMAL" }
/// What the daily goal counts; automatic is today's hoped-for hasanat.
public enum GoalKind: String, CaseIterable, Codable, Sendable { case off = "OFF", hasanat = "HASANAT", pages = "QURAN_PAGES", adhkar = "ADHKAR_ITEMS" }
/// Reading appearance of the mushaf.
public enum ReadingMode: String, CaseIterable, Codable, Sendable { case system = "SYSTEM", paper = "PAPER", night = "NIGHT", custom = "CUSTOM" }

public struct City: Codable, Equatable, Hashable, Sendable {
    public var name: String
    public var latitude: Double
    public var longitude: Double
    public var zone: String
    public var countryCode: String?
    public var catalogId: String?
    public init(name: String, latitude: Double, longitude: Double, zone: String, countryCode: String? = nil, catalogId: String? = nil) {
        self.name = name; self.latitude = latitude; self.longitude = longitude; self.zone = zone
        self.countryCode = countryCode; self.catalogId = catalogId
    }
    public var timeZone: TimeZone { TimeZone(identifier: zone) ?? .current }
    public var isValid: Bool {
        latitude.isFinite && (-90...90).contains(latitude) && longitude.isFinite && (-180...180).contains(longitude) && TimeZone(identifier: zone) != nil
    }
    /// Arabic script is read in Arabic and Urdu; other languages see the Latin name.
    public static var readsArabic: Bool { ["ar", "ur", "fa"].contains(Locale.current.language.languageCode?.identifier ?? "") }
    public static let jeddah = City(name: readsArabic ? "جدة" : "Jeddah", latitude: 21.5433, longitude: 39.1728, zone: "Asia/Riyadh", countryCode: "SA")
}

public let defaultIqamaMinutes: [Prayer: Int] = [.fajr: 25, .dhuhr: 20, .asr: 20, .maghrib: 10, .isha: 20]
public let defaultSilenceMinutes: [Prayer: Int] = [.fajr: 35, .dhuhr: 30, .asr: 30, .maghrib: 20, .isha: 30]
public let defaultFridayLeadMinutes = 30
/// Gap kept between iqama and the end of the prayer window.
public let silenceAfterIqamaMinutes = 5

/// The same settings as Android, with Apple's own surfaces (Dynamic Island timer, Focus) in place of ringer control.
public struct Preferences: Codable, Equatable, Sendable {
    // Place and calculation
    public var city: City = .jeddah
    public var secondCity: City?
    /// The home city, kept while travelling.
    public var homeCity: City?
    /// The cities chosen last, the newest first: one tap to go back.
    public var recentCities: [City] = []
    /// Phone time zone for which the travel card was dismissed.
    public var travelSeen: String?
    /// The phone's own time zone when the city was chosen: two countries may share the same clock.
    public var phoneZone: String?
    public var method: Method = .ummAlQura
    public var hanafi = false
    public var highLatitude: HighLatitude = .middle
    public var customFajr = 18.0
    public var customIsha = 17.0
    /// Manual minute corrections per time (including sunrise).
    public var offsets: [Prayer: Int] = [:]
    /// Days added to the Umm al-Qura Hijri date.
    public var hijriOffset = 0
    /// Where the sun does not rise or set for weeks: the times of the nearest latitude where it does. An estimate, chosen by the person.
    public var polarEstimate = false
    /// Height above sea level in metres.
    public var elevation = 0
    public var showExtraTimes = false
    // Appearance
    public var theme: ThemeChoice = .system
    /// Larger prayer names and times on home.
    public var largeDisplay = false
    /// Home keeps to the next prayer, the day's times and the tools, written large.
    public var simpleMode = false
    /// The guide to Hajj and Umrah, before a scholar has reviewed it.
    public var manasikTrial = false
    public var accent: Accent = .jade
    public var homeOrder: [HomeBlock] = HomeBlock.allCases
    public var homeHidden: Set<HomeBlock> = []
    public var hour24 = false
    public var digits: Digits = .auto
    public var dailyDua = true
    // Alerts
    public var adhanNotifications = false
    public var iqamaNotifications = false
    public var fridayReminder = false
    public var fridayLeadMinutes = defaultFridayLeadMinutes
    public var adhanPrayers: Set<Prayer> = Set(Prayer.daily)
    public var iqamaPrayers: Set<Prayer> = Set(Prayer.daily)
    public var iqamaMinutes: [Prayer: Int] = defaultIqamaMinutes
    /// An iqama at the same hour every day (minutes from midnight in the city), in place of minutes after the adhan.
    public var iqamaClock: [Prayer: Int] = [:]
    /// Iqama times of mosques, switched with one tap.
    public var mosques: [MosqueProfile] = []
    public var activeMosque: String?
    /// Length of the prayer window, counted from adhan (Android's silence window).
    public var prayerMinutes: [Prayer: Int] = defaultSilenceMinutes
    public var adhanSound: AdhanSound = .adhan2
    /// A prayer's own adhan, by its name.
    public var soundFor: [String: AdhanSound] = [:]
    public var iqamaSound: AdhanSound = .none
    public var customSoundName = ""
    /// Alerts say only that there is one, until Najwa is opened.
    public var hideDetails = false
    /// A picture of the prayer beside its alert.
    public var alertPicture = true
    /// The adhan may break through a Focus.
    public var timeSensitive = true
    /// Fajr has its own adhan; off, it follows the main one.
    public var fajrOwnSound = false
    public var fajrSound: AdhanSound = .adhan1
    public var showIqamaCountdown = true
    public var jumuah = true
    public var fridaySilenceMinutes = 60
    public var preAdhanReminder = false
    public var preAdhanMinutes = 10
    // Gentle reminders
    public var ramadanMode = true
    public var suhoorReminder = false
    public var suhoorMinutes = 45
    public var taraweehReminder = false
    public var taraweehMinutes = 20
    public var sunriseReminder = false
    public var sunriseLeadMinutes = 15
    public var duhaReminder = false
    /// Reminders for the twelve rak'at of the confirmed sunnah prayers.
    public var rawatibReminder = false
    public var qiyamReminder = false
    public var adhkarReminders = false
    public var kahfReminder = false
    public var fastingReminders = false
    /// The suhoor reminder on the days of voluntary fasting as well.
    public var fastingSuhoor = false
    /// One day the person means to fast (a made-up day, or any other), for its suhoor alone.
    public var fastPlanned: String?
    /// The last third of the night, in the last ten nights of Ramadan only.
    public var lastTenQiyam = false
    /// Zakat al-fitr, on the 28th of Ramadan.
    public var fitrReminder = false
    /// The memorised pages whose review is due, after a chosen prayer.
    public var memoReminder = false
    public var memoReminderAfter: Prayer = .asr
    /// The home hifz circle, on days with something to hear.
    public var circleReminder = false
    public var circleReminderAfter: Prayer = .asr
    /// The Hijri day the zakat year comes round, as month*100+day; 0 when not set.
    public var zakatHawl = 0
    /// The day the zakat year began, as days since 1970, when a date was picked; 0 when only its Hijri day is known.
    public var zakatSince = 0
    public var sleepReminder = false
    public var sleepReminderMinutes = 90
    public var wirdReminder = false
    public var wirdReminderAfter: Prayer = .isha
    public var afterPrayerCard = false
    /// "Have you prayed?" before a prayer's time runs out.
    public var logCheckIn = false
    /// The week's summary after Jumu'ah.
    public var weeklySummary = false
    /// The question of the day, at a minute of the city's own day.
    public var quizReminder = false
    public var quizReminderAt = 17 * 60
    /// Hijri year in which the Ramadan card was answered.
    public var ramadanAsked = 0
    // Timer (Dynamic Island, lock screen, StandBy, Apple Watch Smart Stack, CarPlay)
    public var timerAdhan = true
    public var timerAdhanLead = 5
    public var timerIqama = true
    public var timerIqamaLead = 5
    /// After iqama, keep "the prayer has begun" until the prayer window ends.
    public var timerPrayer = true
    public var timerPrayers: Set<Prayer> = Set(Prayer.daily)
    /// One timer per prayer: after the adhan it goes on counting to the iqama.
    public var timerContinuous = true
    /// The system alarm (AlarmKit): rings at the moment itself, even in silent mode or a Focus.
    public var alarmAdhan = false
    public var alarmIqama = false
    public var alarmPrayers: Set<Prayer> = [.fajr]
    /// A system alarm to wake up, so many minutes before Fajr (for suhoor or the night prayer) or before sunrise.
    public var wakeAlarm = false
    public var wakeBefore: Prayer = .fajr
    public var wakeMinutes = 30
    public var timerLook: TimerLook = .bar
    public var timerAlert = true
    // Silence during prayer (Focus and Shortcuts)
    public var silenceButton = false
    public var silencePrayers: Set<Prayer> = Set(Prayer.daily)
    public var silenceShortcutName = "صمت نجوى"
    /// In Ramadan the silence of Isha lasts through tarawih.
    public var taraweehSilence = false
    public var taraweehSilenceMinutes = 90
    /// The automatic silence rests until then (seconds since 1970); 0 when it does not.
    public var silencePausedUntil = 0.0
    /// No automatic silence while a day of excuse is open in the log.
    public var silenceRestsExcused = false
    /// The adhan and iqama arrive without sound until then (seconds since 1970).
    public var adhanMutedUntil = 0.0
    // Widgets
    public var widgetTheme: WidgetTheme = .auto
    /// Strength of the widget's colour over what lies behind it, 0…100.
    public var widgetOpacity = 85
    /// Show the person's own Home Screen picture behind the widgets.
    public var widgetGlass = false
    /// Lock Screen designs the person made, after Najwa's own.
    public var lockDesigns: [LockDesign] = []
    /// The adhkar that change on the Lock Screen and the Home Screen.
    public var dhikr = DhikrPlan()
    // Worship companion
    public var prayerLog = true
    public var companion = true
    public var companionSummary = true
    public var companionFocus = false
    public var goalKind: GoalKind = .off
    public var goalValue = 0
    public var hasanatGoal = 0
    public var widgetReward = true
    public var widgetAdhkar = true
    public var widgetExpiation = true
    // Mushaf and adhkar
    public var readingMode: ReadingMode = .system
    public var readingBackground: UInt32 = 0xF7F0DC
    public var readingText: UInt32 = 0x1B1B1B
    public var tajweed = false
    public var mushafFlow = false
    /// Two facing pages when an iPad is held sideways.
    public var mushafSpread = true
    public var mushafScale = 1.0
    public var mushafSpacing = 1.0
    public var mushafAwake = true
    /// Seconds on a page before it counts as read.
    public var readDwell = 20
    public var tajweedOff: Set<String> = []
    public var memoriseByVerse = false
    public var arabicFont: ArabicFont = .geeza
    public var adhkarSpacing = 1.0
    public var adhkarAutoNext = true
    public var adhkarSource = true
    public var adhkarColors = false
    public var adhkarAwake = true
    /// What belongs to a place (its mosque, fixed iqama hours, corrections, height), kept for when the person comes back to it.
    public var placeSetups: [String: PlaceSetup] = [:]
    public var autoRecord = true
    public var adhkarList = false
    public var adhkarScale = 1.0
    public var haptics = true
    public var tasbeehHaptics = true
    public init() {}

    public func iqama(_ prayer: Prayer) -> Int { iqamaMinutes[prayer] ?? defaultIqamaMinutes[prayer] ?? 15 }
    public func prayerWindow(_ prayer: Prayer) -> Int { prayerMinutes[prayer] ?? defaultSilenceMinutes[prayer] ?? 30 }
    public func offset(_ prayer: Prayer) -> Int { offsets[prayer] ?? 0 }
    public func isFriday(_ event: PrayerEvent) -> Bool { CivilDate(event.time, in: city.timeZone).isoWeekday == 5 }
    /// Minutes from this very adhan to its iqama: none on Friday, when the khutbah follows the adhan.
    public func iqama(_ event: PrayerEvent) -> Int { isJumuah(event) ? 0 : clockIqama(event) ?? iqama(event.prayer) }
    /// Minutes from this adhan to the fixed hour of its iqama; nil when none is set, or when the adhan has moved past it
    /// or more than two hours before it: then the usual minutes hold.
    public func clockIqama(_ event: PrayerEvent) -> Int? {
        guard let clock = iqamaClock[event.prayer] else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = city.timeZone
        let t = calendar.dateComponents([.hour, .minute], from: event.time)
        // An Isha before midnight may have its iqama after it.
        let wait = (clock - (t.hour ?? 0) * 60 - (t.minute ?? 0) + 1440) % 1440
        return (1...120).contains(wait) ? wait : nil
    }
    public func isJumuah(_ event: PrayerEvent) -> Bool { jumuah && event.prayer == .dhuhr && isFriday(event) }
    /// The prayer window of [event], never shorter than its iqama plus a small gap. Friday has no iqama: its minutes are as chosen.
    public func window(_ event: PrayerEvent) -> Int {
        max(isJumuah(event) ? fridaySilenceMinutes : prayerWindow(event.prayer), iqama(event) + silenceAfterIqamaMinutes)
    }
    /// How long the phone is silent from this adhan: the prayer window, and tarawih after it on the nights of Ramadan.
    public func silence(_ event: PrayerEvent) -> Int {
        guard taraweehSilence, ramadanMode, event.prayer == .isha else { return window(event) }
        // An Isha after midnight belongs to the evening before.
        let evening = CivilDate(event.time.addingTimeInterval(-6 * 3600), in: city.timeZone)
        return Hijri.isRamadan(evening.adding(days: 1), self) ? max(window(event), taraweehSilenceMinutes) : window(event)
    }
    public func silencePaused(_ now: Date) -> Bool { silencePausedUntil > now.timeIntervalSince1970 }
    public func adhanMuted(_ at: Date) -> Bool { adhanMutedUntil >= at.timeIntervalSince1970 }
    /// Remembers a city left or chosen, three at most and each once.
    public mutating func remember(_ c: City) {
        guard c.isValid else { return }
        recentCities = Array(([c] + recentCities.filter { $0.name != c.name || abs($0.latitude - c.latitude) > 0.2 || abs($0.longitude - c.longitude) > 0.2 }).prefix(4))
    }
    public func sound(_ prayer: Prayer) -> AdhanSound { soundFor[prayer.rawValue] ?? (prayer == .fajr && fajrOwnSound ? fajrSound : adhanSound) }
    /// Every part of home once, newer parts at the end.
    public var homeBlocks: [HomeBlock] {
        var seen: [HomeBlock] = []
        for b in homeOrder + HomeBlock.allCases where !seen.contains(b) { seen.append(b) }
        return seen
    }
    /// Any of the gentle reminders is on.
    public var anyReminder: Bool {
        adhkarReminders || kahfReminder || fastingReminders || fitrReminder || memoReminder || circleReminder || sunriseReminder || duhaReminder || rawatibReminder || qiyamReminder || sleepReminder || wirdReminder || weeklySummary || quizReminder
            || (prayerLog && (afterPrayerCard || logCheckIn)) || (ramadanMode && (suhoorReminder || taraweehReminder || lastTenQiyam))
    }
    public var mosque: MosqueProfile? { mosques.first { $0.id == activeMosque } }

    /// Values outside what the app itself offers are brought back inside: a file from elsewhere can never harm the calculations.
    public func sanitized() -> Preferences {
        var p = self
        func c(_ v: Int, _ r: ClosedRange<Int>) -> Int { Swift.min(Swift.max(v, r.lowerBound), r.upperBound) }
        func d(_ v: Double, _ r: ClosedRange<Double>, _ fallback: Double) -> Double { v.isFinite ? Swift.min(Swift.max(v, r.lowerBound), r.upperBound) : fallback }
        if !p.city.isValid { p.city = .jeddah }
        if let s = p.secondCity, !s.isValid { p.secondCity = nil }
        if let s = p.homeCity, !s.isValid { p.homeCity = nil }
        p.recentCities = Array(p.recentCities.filter(\.isValid).prefix(4)).map { var c = $0; c.name = String(c.name.prefix(80)); return c }
        p.wakeMinutes = c(p.wakeMinutes, 0...180); if ![.fajr, .sunrise].contains(p.wakeBefore) { p.wakeBefore = .fajr }
        p.taraweehSilenceMinutes = c(p.taraweehSilenceMinutes, 30...240)
        // A pause from a file or a wrong clock never lasts for ever.
        let soon = Date().timeIntervalSince1970
        if !p.silencePausedUntil.isFinite || p.silencePausedUntil > soon + 40 * 86_400 || p.silencePausedUntil < soon { p.silencePausedUntil = 0 }
        if !p.adhanMutedUntil.isFinite || p.adhanMutedUntil > soon + 2 * 86_400 || p.adhanMutedUntil < soon { p.adhanMutedUntil = 0 }
        if !p.memoReminderAfter.isPrayer { p.memoReminderAfter = .asr }; if !p.circleReminderAfter.isPrayer { p.circleReminderAfter = .asr }
        p.customFajr = d(p.customFajr, 1...30, 18); p.customIsha = d(p.customIsha, 1...30, 17)
        p.offsets = p.offsets.mapValues { c($0, -60...60) }
        p.zakatHawl = Zakat.cleanHawl(p.zakatHawl); p.zakatSince = p.zakatHawl == 0 ? 0 : c(p.zakatSince, 0...60_000); p.hijriOffset = c(p.hijriOffset, -2...2); p.elevation = c(p.elevation, 0...6000)
        p.fridayLeadMinutes = c(p.fridayLeadMinutes, 1...120); p.fridaySilenceMinutes = c(p.fridaySilenceMinutes, 5...120)
        p.iqamaMinutes = p.iqamaMinutes.mapValues { c($0, 1...120) }; p.prayerMinutes = p.prayerMinutes.mapValues { c($0, 5...120) }
        p.iqamaClock = p.iqamaClock.filter { $0.key.isPrayer && (0..<1440).contains($0.value) }
        p.preAdhanMinutes = c(p.preAdhanMinutes, 1...60); p.suhoorMinutes = c(p.suhoorMinutes, 10...180); p.taraweehMinutes = c(p.taraweehMinutes, 0...120)
        p.sunriseLeadMinutes = c(p.sunriseLeadMinutes, 5...60); p.sleepReminderMinutes = c(p.sleepReminderMinutes, 15...300); p.quizReminderAt = c(p.quizReminderAt, 0...1439)
        p.timerAdhanLead = c(p.timerAdhanLead, 1...30); p.timerIqamaLead = c(p.timerIqamaLead, 0...60)
        // Names from a file stay short: iOS refuses a timer whose content is too large.
        func short(_ s: String, _ n: Int) -> String { String(String.UnicodeScalarView(s.unicodeScalars.prefix(n))) }
        p.city.name = short(p.city.name, 80)
        if let s = p.secondCity { p.secondCity?.name = short(s.name, 80) }
        if let s = p.homeCity { p.homeCity?.name = short(s.name, 80) }
        p.mosques = Array(p.mosques.filter(\.isValid).prefix(50)).map { var m = $0; m.name = Mosque.clean(short(m.name, 60)); return m }
        p.tajweedOff = Set(p.tajweedOff.prefix(64)); p.soundFor = p.soundFor.filter { Prayer(rawValue: $0.key) != nil }; p.homeOrder = Array(p.homeOrder.prefix(64))
        if !p.mosques.contains(where: { $0.id == p.activeMosque }) { p.activeMosque = nil }
        p.goalValue = c(p.goalValue, 0...1_000_000_000); p.hasanatGoal = c(p.hasanatGoal, 0...1_000_000_000)
        var designs = Set<String>()
        p.lockDesigns = Array(p.lockDesigns.map { $0.sanitized() }.filter { designs.insert($0.id).inserted }.prefix(24)); p.dhikr = p.dhikr.sanitized()
        p.widgetOpacity = c(p.widgetOpacity, 0...100); p.readDwell = c(p.readDwell, 3...300)
        p.mushafScale = d(p.mushafScale, 0.8...2.8, 1); p.mushafSpacing = d(p.mushafSpacing, 0.4...2.4, 1)
        p.adhkarScale = d(p.adhkarScale, 0.7...2.2, 1); p.adhkarSpacing = d(p.adhkarSpacing, 0.3...2.4, 1)
        p.readingBackground &= 0xFFFFFF; p.readingText &= 0xFFFFFF
        p.placeSetups = Dictionary(uniqueKeysWithValues: p.placeSetups.sorted { $0.key < $1.key }.prefix(20).map { ($0.key, $0.value.sanitized()) })
        p.silenceShortcutName = String(p.silenceShortcutName.prefix(80)); if p.silenceShortcutName.trimmingCharacters(in: .whitespaces).isEmpty { p.silenceShortcutName = Preferences().silenceShortcutName }; p.customSoundName = String(p.customSoundName.prefix(60))
        return p
    }
    /// Settings saved by an older version keep their values and new fields take defaults.
    public static func decode(_ data: Data, limit: Int = .max) -> Preferences? {
        guard var p = Tolerant.decode(data, Preferences(), limit: limit) else { return nil }
        // A city kept without a country does not take the default city's.
        if let c = ((try? JSONSerialization.jsonObject(with: data)) as? [String: Any])?["city"] as? [String: Any], c["countryCode"] == nil { p.city.countryCode = nil }
        return p
    }
}

/// Reads saved JSON over its defaults: fields added by a newer version take defaults, and one unreadable value never loses the rest.
public enum Tolerant {
    /// `limit`: how many bytes of readings a file from elsewhere may take before it is refused.
    public static func decode<T: Codable>(_ data: Data, _ defaults: T, limit: Int = .max) -> T? { read(data, defaults, limit: limit)?.value }
    /// `whole` is false when something in the file could not be read and was left out.
    public static func read<T: Codable>(_ data: Data, _ defaults: T, limit: Int = .max) -> (value: T, whole: Bool)? {
        // What this version wrote itself needs no mending.
        if let v = try? JSONDecoder().decode(T.self, from: data) { return (v, true) }
        var readings = 0
        guard let stored = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
              let base = try? JSONEncoder().encode(defaults), let start = (try? JSONSerialization.jsonObject(with: base)) as? [String: Any] else { return nil }
        func attempt(_ value: Any) -> T? {
            guard readings <= limit, JSONSerialization.isValidJSONObject(value), let d = try? JSONSerialization.data(withJSONObject: value) else { return nil }
            readings += d.count
            guard readings <= limit else { return nil }
            return try? JSONDecoder().decode(T.self, from: d)
        }
        if let whole = attempt(merge(start, stored)) { return (whole, true) }
        guard let kept = prune(stored, start, { attempt($0) != nil }), readings <= limit else { return nil }
        return attempt(kept).map { ($0, false) }
    }
    /// The largest part of a value that still reads: objects key by key, lists item by item.
    private static func prune(_ value: Any, _ base: Any?, _ ok: (Any) -> Bool) -> Any? {
        if let d = value as? [String: Any] {
            let start = base as? [String: Any] ?? [:]
            let full = merge(start, d)
            if ok(full) { return full }
            guard ok(start) else { return nil }
            var out = start
            for (k, v) in d {
                let now = out
                if let p = prune(v, now[k], { x in var t = now; t[k] = x; return ok(t) }) { out[k] = p }
            }
            return out
        }
        if ok(value) { return value }
        if let a = value as? [Any] {
            var out: [Any] = []
            guard ok(out) else { return nil }
            // Minutes by prayer are kept as pairs (name, value, name, value…): one bad value loses its own pair only.
            func name(_ v: Any) -> Bool { (v as? String).flatMap(Prayer.init(rawValue:)) != nil }
            if a.count >= 2, a.count % 2 == 0, a.indices.allSatisfy({ ($0 % 2 == 0) == name(a[$0]) }) {
                for i in stride(from: 0, to: a.count, by: 2) where ok(out + [a[i], a[i + 1]]) { out += [a[i], a[i + 1]] }
                return out
            }
            for v in a {
                let now = out
                if let p = prune(v, nil, { x in ok(now + [x]) }) { out.append(p) }
            }
            return out
        }
        return nil
    }
    private static func merge(_ base: [String: Any], _ over: [String: Any]) -> [String: Any] {
        base.merging(over) { old, new in
            if let a = old as? [String: Any], !a.isEmpty, let b = new as? [String: Any] { return merge(a, b) }
            return new
        }
    }
}

public struct PrayerEvent: Equatable, Sendable {
    public let prayer: Prayer
    public let time: Date
    public init(prayer: Prayer, time: Date) { self.prayer = prayer; self.time = time }
}

public struct PrayerDay: Equatable, Sendable {
    public let date: CivilDate
    public let events: [PrayerEvent]
    public let warning: String?
    public var complete: Bool { events.count == 6 }
    public var prayers: [PrayerEvent] { events.filter { $0.prayer.isPrayer } }
    public func time(_ prayer: Prayer) -> Date? { events.first { $0.prayer == prayer }?.time }
}

/// The Kaaba, for the qibla bearing.
public enum Qibla {
    public static let latitude = 21.422487, longitude = 39.826206
    /// Initial great-circle bearing to the Kaaba, degrees clockwise from true north.
    public static func bearing(latitude lat: Double, longitude lon: Double) -> Double {
        let r = Double.pi / 180
        let dLon = (longitude - lon) * r
        let y = sin(dLon) * cos(latitude * r)
        let x = cos(lat * r) * sin(latitude * r) - sin(lat * r) * cos(latitude * r) * cos(dLon)
        return (atan2(y, x) / r + 360).truncatingRemainder(dividingBy: 360)
    }
    public static func distanceKm(latitude lat: Double, longitude lon: Double) -> Double {
        let r = Double.pi / 180
        let a = pow(sin((latitude - lat) * r / 2), 2) + cos(lat * r) * cos(latitude * r) * pow(sin((longitude - lon) * r / 2), 2)
        return 6371 * 2 * atan2(sqrt(a), sqrt(1 - a))
    }
}
