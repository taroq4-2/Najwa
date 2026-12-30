import Foundation

/// The twelve rak'at of the confirmed sunnah prayers, as the hadith of Umm Habibah details them (al-Tirmidhi 415,
/// from Muslim 728): two before Fajr, four before Dhuhr and two after it, two after Maghrib and two after Isha.
public enum Ratiba: String, CaseIterable, Codable, Sendable {
    case fajrBefore = "FAJR_BEFORE", dhuhrBefore = "DHUHR_BEFORE", dhuhrAfter = "DHUHR_AFTER", maghribAfter = "MAGHRIB_AFTER", ishaAfter = "ISHA_AFTER"
    public static let dayRakahs = 12
    public var prayer: Prayer { switch self { case .fajrBefore: .fajr; case .dhuhrBefore, .dhuhrAfter: .dhuhr; case .maghribAfter: .maghrib; case .ishaAfter: .isha } }
    public var before: Bool { self == .fajrBefore || self == .dhuhrBefore }
    public var rakahs: Int { self == .dhuhrBefore ? 4 : 2 }
    public static func of(_ prayer: Prayer, before: Bool) -> Ratiba? { allCases.first { $0.prayer == prayer && $0.before == before } }
    /// Fifteen minutes after the iqama for the ones after the prayer.
    public static let afterMinutes = 15
}

public extension PrayerLog {
    /// The five marked on [date]; an older log that only has the whole day's pill counts as all five.
    func rawatibDone(_ date: CivilDate) -> Set<Ratiba> {
        let set = rawatib[date.description] ?? []
        if set.isEmpty && (sunnah[date.description] ?? []).contains(.rawatib) { return Set(Ratiba.allCases) }
        return set
    }
    func rawatibRakahs(_ date: CivilDate) -> Int { rawatibDone(date).reduce(0) { $0 + $1.rakahs } }
    /// One marked or cleared; all five together also mark the day's sunnah rawatib, and one less clears it.
    mutating func setRatiba(_ date: CivilDate, _ r: Ratiba, _ done: Bool) {
        var set = rawatib[date.description] ?? []
        if set.isEmpty && (sunnah[date.description] ?? []).contains(.rawatib) { set = Set(Ratiba.allCases) }
        if done { set.insert(r) } else { set.remove(r) }
        rawatib[date.description] = set.isEmpty ? nil : set
        let whole = set.count == Ratiba.allCases.count
        if whole != (sunnah[date.description] ?? []).contains(.rawatib) { setSunnah(date, .rawatib, whole) }
        let oldest = date.adding(days: -400).description
        rawatib = rawatib.filter { $0.key > oldest }
    }
    /// The day's pill: all five, or none.
    mutating func setAllRawatib(_ date: CivilDate, _ done: Bool) {
        rawatib[date.description] = done ? Set(Ratiba.allCases) : nil
        setSunnah(date, .rawatib, done)
    }
    func rawatibWhole(_ d: CivilDate) -> Bool { rawatibDone(d).count == Ratiba.allCases.count }
    /// Complete days in the last [days]: each a house hoped for in Paradise.
    func rawatibDays(_ today: CivilDate, _ days: Int = 400) -> Int { (0..<days).filter { rawatibWhole(today.adding(days: -$0)) }.count }
    /// `jumuah`: on a Friday prayed as Jumu'ah, the two sunnahs of Dhuhr left unmarked do not break the run.
    func rawatibStreak(_ today: CivilDate, jumuah: Bool = false) -> Int {
        func whole(_ d: CivilDate) -> Bool {
            rawatibWhole(d) || (jumuah && d.isoWeekday == 5 && rawatibDone(d).isSuperset(of: Ratiba.allCases.filter { $0.prayer != .dhuhr }))
        }
        var day = whole(today) ? today : today.adding(days: -1)
        var n = 0
        for _ in 0..<400 {
            if whole(day) { n += 1 } else if !isExcused(day) { break }
            day = day.adding(days: -1)
        }
        return n
    }
}

public extension Preferences {
    /// A sunnah before the prayer a minute after its adhan; one after it fifteen minutes after the iqama. On Friday there is none
    /// before Jumu'ah, and the one after it comes when the prayer's time ends.
    func ratibaReminder(_ r: Ratiba, _ e: PrayerEvent) -> Date? {
        if r.prayer == .dhuhr && isJumuah(e) { return r.before ? nil : e.time.addingTimeInterval(TimeInterval(window(e) * 60)) }
        return r.before ? e.time.addingTimeInterval(60) : e.time.addingTimeInterval(TimeInterval((iqama(e) + Ratiba.afterMinutes) * 60))
    }
}
