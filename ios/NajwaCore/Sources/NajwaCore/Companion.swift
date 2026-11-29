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
    public init() {}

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
        while prayedCount(day) == 5 { n += 1; day = day.adding(days: -1) }
        return n
    }
    /// The prayer most often left unmarked lately, when one clearly lags.
    public func weakest(_ today: CivilDate, _ days: Int = 14) -> Prayer? {
        let rates = Prayer.daily.map { p in (p, prayerDays(p, prayed(today, p) ? today : today.adding(days: -1), days)) }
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

// MARK: Mosque codes (shared with Android)

public struct Mosque: Equatable, Sendable {
    public let name: String
    public let iqama: [Prayer: Int]
    /// Accepts a shared link, an app link or the bare code (N1|name|fajr,dhuhr,asr,maghrib,isha|friday).
    public static func decode(_ text: String) -> Mosque? {
        var code = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let hash = code.lastIndex(of: "#") { code = String(code[code.index(after: hash)...]) }
        code = code.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while code.count % 4 != 0 { code += "=" }
        guard let data = Data(base64Encoded: code), let raw = String(data: data, encoding: .utf8) else { return nil }
        let parts = raw.split(separator: "|", omittingEmptySubsequences: false)
        guard parts.count >= 3, parts[0] == "N1" else { return nil }
        let minutes = parts[2].split(separator: ",").compactMap { Int($0) }
        guard minutes.count == 5, minutes.allSatisfy({ (1...120).contains($0) }) else { return nil }
        return Mosque(name: String(parts[1].prefix(60)), iqama: Dictionary(uniqueKeysWithValues: zip(Prayer.daily, minutes)))
    }
    public static func link(_ name: String, _ p: Preferences) -> URL? {
        let safe = name.replacingOccurrences(of: "|", with: " ").prefix(60)
        let raw = "N1|\(safe)|\(Prayer.daily.map { String(p.iqama($0)) }.joined(separator: ","))|"
        let code = Data(raw.utf8).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        return URL(string: "https://taroq4-2.github.io/Najwa/m.html#" + code)
    }
}
