import Foundation

// MARK: Hijri

public enum Hijri {
    private static let calendar: Calendar = {
        var c = Calendar(identifier: .islamicUmmAlQura)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()
    public static func components(_ date: CivilDate, offset: Int) -> DateComponents {
        calendar.dateComponents([.year, .month, .day], from: date.adding(days: offset).utcStart.addingTimeInterval(12 * 3600))
    }
    public static func month(_ date: CivilDate, offset: Int = 0) -> Int? { components(date, offset: offset).month }
    public static func day(_ date: CivilDate, offset: Int = 0) -> Int? { components(date, offset: offset).day }
    public static func isRamadan(_ date: CivilDate, _ p: Preferences) -> Bool { month(date, offset: p.hijriOffset) == 9 }
}

/// Why a day is a recommended fasting day, or nil. Eid days and Ramadan are excluded.
public enum FastReason: String, Sendable { case arafah, tasua, ashura, whiteDays = "white_days", monday, thursday }
public func fastingReason(_ date: CivilDate, _ p: Preferences) -> FastReason? {
    let c = Hijri.components(date, offset: p.hijriOffset)
    guard let month = c.month, let day = c.day else { return nil }
    if month == 9 || (month == 10 && day == 1) || (month == 12 && (10...13).contains(day)) { return nil }
    if month == 12 && day == 9 { return .arafah }
    if month == 1 && day == 9 { return .tasua }
    if month == 1 && day == 10 { return .ashura }
    if (13...15).contains(day) { return .whiteDays }
    if date.isoWeekday == 1 { return .monday }
    if date.isoWeekday == 4 { return .thursday }
    return nil
}

// MARK: Extra times

/// Duha (15 minutes after sunrise), the middle of the night and the start of its last third.
public struct ExtraTimes: Sendable { public let duha, midnight, lastThird: Date }
public func extraTimes(_ today: PrayerDay, _ tomorrow: PrayerDay?) -> ExtraTimes? {
    guard today.complete, let tomorrow, tomorrow.complete, let maghrib = today.time(.maghrib),
          let fajr = tomorrow.time(.fajr), let sunrise = today.time(.sunrise) else { return nil }
    let night = fajr.timeIntervalSince(maghrib)
    return ExtraTimes(duha: sunrise.addingTimeInterval(900), midnight: maghrib.addingTimeInterval(night / 2),
                      lastThird: maghrib.addingTimeInterval(night * 2 / 3))
}

// MARK: Prayer log

public enum PrayerStatus: String, CaseIterable, Codable, Sendable {
    case jamaah = "JAMAAH", onTime = "ON_TIME", late = "LATE", missed = "MISSED"
    public var prayed: Bool { self != .missed }
}
public enum SunnahPrayer: String, CaseIterable, Codable, Sendable { case rawatib = "RAWATIB", duha = "DUHA", witr = "WITR", qiyam = "QIYAM" }

/// A private, on-device record of prayers, how they were prayed, sunnah prayers and prayers to make up.
public struct PrayerLog: Codable, Equatable, Sendable {
    public var detail: [String: [String: PrayerStatus]] = [:]
    public var sunnah: [String: Set<SunnahPrayer>] = [:]
    public var qada = 0
    /// Days of a lawful excuse: they neither break a streak nor add to it, and nothing is asked about them.
    public var excused: Set<String> = []
    /// The first day of an excuse that has not ended.
    public var excusedSince: String?
    /// The day an excuse ended: it stays excused, yet its remaining prayers are asked about again.
    public var resumed: String?
    /// The confirmed sunnah prayers one by one (see Ratiba).
    public var rawatib: [String: Set<Ratiba>] = [:]
    public init() {}

    public func isExcused(_ day: CivilDate) -> Bool { excused.contains(day.description) || excusedSince.map { day.description >= $0 } == true }
    /// Nothing is asked about this day's prayers.
    public func excusedNow(_ day: CivilDate) -> Bool { isExcused(day) && (excusedSince != nil || resumed != day.description) }
    public mutating func startExcuse(_ day: CivilDate) { if excusedSince == nil { excusedSince = day.description; resumed = nil } }
    public mutating func endExcuse(_ today: CivilDate) {
        // Turned on and off in one day: a slip, nothing is kept.
        if let raw = excusedSince, raw < today.description { keepExcuse(until: today) }
        excusedSince = nil
        if excused.contains(today.description) { resumed = today.description }
    }
    /// One day, marked or cleared from the log.
    public mutating func setExcused(_ day: CivilDate, _ on: Bool, today: CivilDate) {
        if on { excused.insert(day.description); trimExcused(today); return }
        if let raw = excusedSince, day.description >= raw { keepExcuse(until: today.adding(days: -1)); excusedSince = today.description }
        excused.remove(day.description)
    }
    private mutating func keepExcuse(until last: CivilDate) {
        guard let raw = excusedSince else { return }
        for i in 0..<400 { let d = last.adding(days: -i).description; if d < raw { break }; excused.insert(d) }
        trimExcused(last)
    }
    private mutating func trimExcused(_ day: CivilDate) { let oldest = day.adding(days: -400).description; excused = excused.filter { $0 > oldest } }
    /// The prayers these days could count: an excused day asks for none.
    public func expected(_ today: CivilDate, _ days: Int) -> Int { (0..<days).reduce(0) { let d = today.adding(days: -$1); return $0 + (isExcused(d) ? prayedCount(d) : 5) } }

    public func status(_ date: CivilDate, _ prayer: Prayer) -> PrayerStatus? { detail[date.description]?[prayer.rawValue] }
    public func prayed(_ date: CivilDate, _ prayer: Prayer) -> Bool { status(date, prayer)?.prayed == true }
    public func prayedCount(_ date: CivilDate) -> Int { Prayer.daily.filter { prayed(date, $0) }.count }
    public mutating func set(_ date: CivilDate, _ prayer: Prayer, _ status: PrayerStatus?) {
        guard prayer.isPrayer else { return }
        var day = detail[date.description] ?? [:]
        day[prayer.rawValue] = status
        detail[date.description] = day.isEmpty ? nil : day
        trim(date)
    }
    public mutating func setSunnah(_ date: CivilDate, _ prayer: SunnahPrayer, _ done: Bool) {
        var set = sunnah[date.description] ?? []
        if done { set.insert(prayer) } else { set.remove(prayer) }
        sunnah[date.description] = set.isEmpty ? nil : set
        trim(date)
    }
    private mutating func trim(_ date: CivilDate) {
        let oldest = date.adding(days: -400).description
        detail = detail.filter { $0.key > oldest }
        sunnah = sunnah.filter { $0.key > oldest }
    }
    public func total(_ today: CivilDate, _ days: Int) -> Int { (0..<days).reduce(0) { $0 + prayedCount(today.adding(days: -$1)) } }
    public func jamaah(_ today: CivilDate, _ days: Int) -> Int {
        (0..<days).reduce(0) { sum, i in sum + (detail[today.adding(days: -i).description]?.values.filter { $0 == .jamaah }.count ?? 0) }
    }
    public func prayerDays(_ prayer: Prayer, _ today: CivilDate, _ days: Int) -> Int { (0..<days).filter { prayed(today.adding(days: -$0), prayer) }.count }
    /// Consecutive complete days (all five) ending today or yesterday.
    public func streak(_ today: CivilDate) -> Int {
        var day = prayedCount(today) == 5 ? today : today.adding(days: -1)
        var n = 0
        for _ in 0..<400 {
            if prayedCount(day) == 5 { n += 1 } else if !isExcused(day) { break }
            day = day.adding(days: -1)
        }
        return n
    }
    /// The longest run of complete days kept in the log.
    public func bestStreak(_ today: CivilDate) -> Int {
        var best = 0, run = 0
        for i in (0..<400).reversed() {
            let d = today.adding(days: -i)
            if prayedCount(d) == 5 { run += 1; best = max(best, run) } else if !isExcused(d) { run = 0 }
        }
        return best
    }
    /// Consecutive days with this prayer, ending today or yesterday.
    public func prayerStreak(_ prayer: Prayer, _ today: CivilDate) -> Int {
        var day = prayed(today, prayer) ? today : today.adding(days: -1), n = 0
        for _ in 0..<400 {
            if prayed(day, prayer) { n += 1 } else if !isExcused(day) { break }
            day = day.adding(days: -1)
        }
        return n
    }
    /// The prayer most often left unmarked lately, when one clearly lags.
    public func weakest(_ today: CivilDate, _ days: Int = 14) -> Prayer? {
        let rates = Prayer.daily.map { p -> (Prayer, Int) in
            let last = prayed(today, p) ? today : today.adding(days: -1)
            return (p, (0..<days).map { last.adding(days: -$0) }.filter { !isExcused($0) && prayed($0, p) }.count)
        }
        guard let low = rates.min(by: { $0.1 < $1.1 }), let high = rates.map(\.1).max(), low.1 < high else { return nil }
        return low.0
    }
}

// MARK: Day engine

public enum StepKind: String, Sendable { case prayer, afterPrayer, morning, evening, wird, qada, sleep, logPrayers, done }
public struct NextStep: Equatable, Sendable {
    public let kind: StepKind, left: Int, prayer: Prayer?
    public init(_ kind: StepKind, _ left: Int, _ prayer: Prayer? = nil) { self.kind = kind; self.left = left; self.prayer = prayer }
}
public struct DayProgress: Sendable {
    public var morningLeft = 0, eveningLeft = 0, sleepLeft = 0, wirdLeft = 0
    public var duePrayer: Prayer?, afterPrayer: Prayer?
    public var afterLeft = 0, qadaLeft = 0, unrecordedEarlier = 0
    public init() {}
}

/// The single answer to "what now?": the one act of worship that fits this moment and is not done yet.
public enum DayEngine {
    public static func next(_ now: Date, fajr: Date, asr: Date, isha: Date, _ d: DayProgress) -> NextStep {
        if let p = d.duePrayer { return NextStep(.prayer, 0, p) }
        if let p = d.afterPrayer, d.afterLeft > 0 { return NextStep(.afterPrayer, d.afterLeft, p) }
        if now >= fajr && now < asr && d.morningLeft > 0 { return NextStep(.morning, d.morningLeft) }
        if now >= asr && now < isha && d.eveningLeft > 0 { return NextStep(.evening, d.eveningLeft) }
        if d.wirdLeft > 0 { return NextStep(.wird, d.wirdLeft) }
        if d.qadaLeft > 0 { return NextStep(.qada, d.qadaLeft) }
        if (now >= isha || now < fajr) && d.sleepLeft > 0 { return NextStep(.sleep, d.sleepLeft) }
        if d.unrecordedEarlier > 0 { return NextStep(.logPrayers, d.unrecordedEarlier) }
        return NextStep(.done, 0)
    }
    /// Morning from Fajr until Asr, evening from Asr until the next Fajr.
    public static func adhkarOfTheMoment(_ now: Date, fajr: Date, asr: Date) -> AdhkarCategory { now >= fajr && now < asr ? .morning : .evening }
    public static func windowEnd(_ prayer: Prayer, _ day: PrayerDay, nextFajr: Date?) -> Date? {
        switch prayer {
        case .fajr: day.time(.sunrise)
        case .dhuhr: day.time(.asr)
        case .asr: day.time(.maghrib)
        case .maghrib: day.time(.isha)
        case .isha: nextFajr
        case .sunrise: nil
        }
    }
    public static func currentPrayer(_ now: Date, _ day: PrayerDay, nextFajr: Date?) -> Prayer? {
        Prayer.daily.last { p in
            guard let start = day.time(p), now >= start else { return false }
            guard let end = windowEnd(p, day, nextFajr: nextFajr) else { return true }
            return now < end
        }
    }
}

/// The worship day runs from Fajr to the next Fajr in the chosen city, not from midnight.
public enum WorshipDay {
    public static func today(_ now: Date, _ p: Preferences, calculator: PrayerCalculator = PrayerCalculator()) -> CivilDate {
        let date = CivilDate(now, in: p.city.timeZone)
        if let fajr = calculator.calculate(date, p).time(.fajr), now < fajr { return date.adding(days: -1) }
        return date
    }
}

extension WorshipDay {
    /// The day a prayer's own adhan belongs to, even when it falls after midnight or at the next Fajr.
    public static func of(_ prayer: Prayer, at: Date, _ p: Preferences, calculator: PrayerCalculator = PrayerCalculator()) -> CivilDate {
        calculator.around(at, p).first { d in d.time(prayer).map { abs($0.timeIntervalSince(at)) < 1 } ?? false }?.date ?? today(at, p, calculator: calculator)
    }
}

// MARK: Mosque codes (shared with Android)

public struct Mosque: Equatable, Sendable {
    public let name: String
    public let iqama: [Prayer: Int]
    /// Length of the Jumu'ah window, when the mosque gives one.
    public var jumuah: Int?
    /// Accepts a shared link, an app link or the bare code (N1|name|fajr,dhuhr,asr,maghrib,isha|friday).
    public static func decode(_ text: String) -> Mosque? {
        var code = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let hash = code.lastIndex(of: "#") { code = String(code[code.index(after: hash)...]) }
        code = code.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while code.count % 4 != 0 { code += "=" }
        guard let data = Data(base64Encoded: code), let raw = String(data: data, encoding: .utf8) else { return nil }
        let parts = raw.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count >= 3, parts[0] == "N1" else { return nil }
        let name = clean(String(parts[1]))
        let minutes = parts[2].split(separator: ",").compactMap { Int($0) }
        guard !name.isEmpty, minutes.count == 5, minutes.allSatisfy({ (1...120).contains($0) }) else { return nil }
        let friday = parts.count > 3 ? Int(parts[3]).flatMap { (5...120).contains($0) ? $0 : nil } : nil
        return Mosque(name: String(String(String.UnicodeScalarView(name.unicodeScalars.prefix(120))).prefix(60)), iqama: Dictionary(uniqueKeysWithValues: zip(Prayer.daily, minutes)), jumuah: friday)
    }
    /// A name from a link or file without hidden characters: no line breaks, no marks that turn the text around.
    public static func clean(_ s: String) -> String {
        // The joiners belong to the spelling of Urdu, Hindi and Bengali names.
        let hidden = CharacterSet.controlCharacters.subtracting(CharacterSet(charactersIn: "\u{200C}\u{200D}")).union(CharacterSet(charactersIn: "\u{200B}\u{200E}\u{200F}")).union(CharacterSet(charactersIn: "\u{202A}"..."\u{202E}"))
            .union(CharacterSet(charactersIn: "\u{2066}"..."\u{2069}")).union(CharacterSet(charactersIn: "\u{FEFF}"))
        return String(String.UnicodeScalarView(s.unicodeScalars.filter { !hidden.contains($0) })).trimmingCharacters(in: .whitespaces)
    }
    public static func link(_ name: String, _ p: Preferences) -> URL? { link(name, Prayer.daily.map { p.iqama($0) }, nil) }
    public static func link(_ m: MosqueProfile) -> URL? { link(m.name, Prayer.daily.map { m.minutes($0) }, m.jumuah) }
    static func link(_ name: String, _ minutes: [Int], _ friday: Int?) -> URL? {
        let safe = name.replacingOccurrences(of: "|", with: " ").prefix(60)
        let raw = "N1|\(safe)|\(minutes.map(String.init).joined(separator: ","))|\(friday.map(String.init) ?? "")"
        let code = Data(raw.utf8).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return URL(string: "https://taroq4-2.github.io/Najwa/m.html#" + code)
    }
}

/// A saved mosque.
public struct MosqueProfile: Codable, Equatable, Hashable, Sendable, Identifiable {
    public var id: String
    public var name: String
    /// Minutes by prayer name, as Android saves them.
    public var iqama: [String: Int]
    public var jumuah: Int?
    public init(id: String = UUID().uuidString, name: String, iqama: [Prayer: Int], jumuah: Int? = nil) {
        self.id = id; self.name = name; self.jumuah = jumuah
        self.iqama = Dictionary(uniqueKeysWithValues: iqama.map { ($0.key.rawValue, $0.value) })
    }
    public func minutes(_ p: Prayer) -> Int { iqama[p.rawValue] ?? defaultIqamaMinutes[p] ?? 15 }
    public var isValid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && Prayer.daily.allSatisfy { (1...120).contains(minutes($0)) } && (jumuah.map { (5...120).contains($0) } ?? true) }
}

extension Preferences {
    /// Follows a mosque's iqama times (and its Jumu'ah window when it has one).
    public mutating func use(_ m: MosqueProfile) {
        if let i = mosques.firstIndex(where: { $0.id == m.id }) { mosques[i] = m } else { mosques.append(m) }
        activeMosque = m.id
        iqamaClock = [:]
        for p in Prayer.daily { iqamaMinutes[p] = m.minutes(p) }
        if let j = m.jumuah { fridaySilenceMinutes = j }
    }
    /// Another city. What was set for the place left behind (its mosque, fixed iqama hours, corrections, height) is put
    /// away and comes back on return; nearby, nothing changes.
    public mutating func move(to new: City) {
        let far = Self.kilometres(city, new) > 50, old = city
        city = new
        guard far else { return }
        placeSetups[setupKey(near: old) ?? Self.placeKey(old)] = PlaceSetup(mosque: activeMosque, clock: iqamaClock, offsets: offsets, elevation: elevation, minutes: iqamaMinutes, friday: fridaySilenceMinutes)
        let there = setupKey(near: new).flatMap { placeSetups[$0] } ?? PlaceSetup()
        // Another mosque's minutes, taken while away, do not follow the person home.
        if let m = there.minutes { iqamaMinutes.merge(m) { $1 } }
        if let f = there.friday { fridaySilenceMinutes = f }
        activeMosque = there.mosque.flatMap { id in mosques.contains { $0.id == id } ? id : nil }
        iqamaClock = there.clock; offsets = there.offsets; elevation = there.elevation
    }
    /// The place kept nearest to this one: "locate me" may name a neighbouring town on return.
    private func setupKey(near c: City) -> String? {
        placeSetups.keys.compactMap { k -> (String, Double)? in
            let p = k.split(separator: ",").compactMap { Double($0) }
            guard p.count == 2 else { return nil }
            let d = Self.kilometres(c, City(name: "", latitude: p[0], longitude: p[1], zone: c.zone))
            return d <= 50 ? (k, d) : nil
        }.min { ($0.1, $0.0) < ($1.1, $1.0) }?.0
    }
    private static func placeKey(_ c: City) -> String { String(format: "%.1f,%.1f", locale: Locale(identifier: "en_US_POSIX"), c.latitude, c.longitude) }
    private static func kilometres(_ a: City, _ b: City) -> Double {
        let r = Double.pi / 180
        let h = pow(sin((a.latitude - b.latitude) * r / 2), 2) + cos(a.latitude * r) * cos(b.latitude * r) * pow(sin((a.longitude - b.longitude) * r / 2), 2)
        return 6371 * 2 * atan2(sqrt(h), sqrt(max(1 - h, 0)))
    }
    /// Phone and city share the same clock again: the next journey to that zone is noticed anew.
    public mutating func settled(phone: TimeZone, now: Date) {
        guard city.timeZone.secondsFromGMT(for: now) == phone.secondsFromGMT(for: now) else { return }
        if phoneZone == nil || phone.identifier == city.zone { phoneZone = phone.identifier }
        if travelSeen != nil, phone.identifier == phoneZone { travelSeen = nil }
    }
    /// The personal goal, when one is chosen (older versions kept only a hasanat number).
    public var goal: (kind: GoalKind, value: Int)? {
        if goalKind != .off, goalValue > 0 { return (goalKind, goalValue) }
        return hasanatGoal > 0 ? (.hasanat, hasanatGoal) : nil
    }
    /// The phone is in another zone than the city: (travelling, or back home).
    public enum Travel: Sendable { case away, home }
    public func travel(phone: TimeZone, now: Date) -> Travel? {
        let clock = phone.secondsFromGMT(for: now), differs = city.timeZone.secondsFromGMT(for: now) != clock
        // The same clock in another country (Istanbul and Makkah): the phone's own zone has changed since the city was chosen.
        let moved = !differs && phoneZone != nil && phone.identifier != phoneZone && phone.identifier != city.zone
        if let home = homeCity, differs && home.timeZone.secondsFromGMT(for: now) == clock || moved && home.zone == phone.identifier { return .home }
        if differs || moved, travelSeen != phone.identifier { return .away }
        return nil
    }
}

/// What belongs to one place rather than to the person.
public struct PlaceSetup: Codable, Equatable, Sendable {
    public var mosque: String?
    public var clock: [Prayer: Int] = [:], offsets: [Prayer: Int] = [:]
    public var elevation = 0
    /// The iqama minutes and the Friday quiet time as they were there.
    public var minutes: [Prayer: Int]?, friday: Int?
    public init(mosque: String? = nil, clock: [Prayer: Int] = [:], offsets: [Prayer: Int] = [:], elevation: Int = 0, minutes: [Prayer: Int]? = nil, friday: Int? = nil) { self.mosque = mosque; self.clock = clock; self.offsets = offsets; self.elevation = elevation; self.minutes = minutes; self.friday = friday }
    func sanitized() -> PlaceSetup {
        PlaceSetup(mosque: mosque, clock: clock.filter { $0.key.isPrayer && (0..<1440).contains($0.value) }, offsets: offsets.mapValues { min(max($0, -60), 60) }, elevation: min(max(elevation, 0), 6000),
                   minutes: minutes?.filter { $0.key.isPrayer && (1...120).contains($0.value) }, friday: friday.map { min(max($0, 5), 120) })
    }
}

// MARK: Week

/// The last seven worship days, for the summary after Jumu'ah.
public struct WeekSummary: Equatable, Sendable {
    public let prayed: Int, pages: Int, adhkarDays: Int, khatmaPercent: Int
    public static func build(_ s: WorshipState, _ day: CivilDate) -> WeekSummary {
        let days = (0..<7).map { day.adding(days: -$0) }
        return WeekSummary(prayed: s.log.total(day, 7), pages: days.reduce(0) { $0 + s.pagesToday($1) },
                           adhkarDays: days.filter { d in s.adhkarDone["morning"]?.contains(d.description) == true && s.adhkarDone["evening"]?.contains(d.description) == true }.count,
                           khatmaPercent: s.quran.page * 100 / Mushaf.pages)
    }
}
