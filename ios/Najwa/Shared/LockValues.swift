import SwiftUI
import NajwaCore

/// What a place in a Lock Screen widget says now.
struct LockValue: Equatable {
    /// The words themselves, short.
    var text: String
    /// What they are, for a small line above or below: "الإقامة", "صلوات اليوم".
    var label: String
    var symbol: String
    /// 0…1 when it can be drawn as a gauge.
    var share: Double?
    /// Counts down by itself to this moment; `text` is then its spoken form.
    var until: Date?
    /// Adhkar and the person's own words: long, in the script chosen.
    var long = false
    static let empty = LockValue(text: "", label: "", symbol: "circle")
    var isEmpty: Bool { text.isEmpty && until == nil }
}

/// Everything a design can show at one moment.
struct LockData {
    let entry: DayEntry
    var dhikr: Dhikr?
    var text = ""
    var silence = SilenceState()
    var date: Date { entry.date }
    var prefs: Preferences { entry.prefs }
    var prayer: PrayerEntry { entry.prayer }
    /// The wait being passed, for a bar or a ring that fills by itself.
    var range: ClosedRange<Date>? { prayer.countdown.flatMap { c in c.start.flatMap { $0 < c.target ? $0...c.target : nil } } }
    var progress: Double { prayer.countdown?.progress(at: date) ?? 0 }

    static func make(_ design: LockDesign, _ entry: DayEntry) -> LockData {
        let p = entry.prefs
        return LockData(entry: entry, dhikr: DhikrDeck.at(entry.date, plan: p.dhikrForAll, zone: p.city.timeZone, skip: DhikrSkip.today(p, entry.date), moment: DhikrDeck.moment(entry.date, p, excused: p.prayerLog && entry.state.log.excusedNow(entry.summary.day))), text: design.text, silence: .current(p, entry.state))
    }

    /// Hidden details show the name of Najwa in place of what is personal, and no prayer's name.
    func value(_ slot: LockSlot) -> LockValue {
        let p = prefs, s = entry.summary, zone = p.city.timeZone, c = prayer.countdown
        if p.hideDetails, slot.personal || slot == .text { return LockValue(text: T("system_brand"), label: "", symbol: "lock.fill") }
        func n(_ v: Int) -> String { NajwaFormat.number(v, p) }
        func at(_ d: Date?) -> String { d.map { NajwaFormat.time($0, p) } ?? "—" }
        switch slot {
        case .none: return .empty
        case .prayer: return LockValue(text: prayer.lockName, label: prayer.heading, symbol: "building.columns.fill", share: progress)
        case .adhan: return LockValue(text: at(prayer.adhan), label: T("system_adhan"), symbol: "speaker.wave.2.fill", share: progress)
        case .countdown:
            guard let c, c.target > date else { return LockValue(text: at(prayer.adhan), label: prayer.heading, symbol: "timer", share: progress) }
            return LockValue(text: NajwaFormat.spoken(Int(c.target.timeIntervalSince(date))), label: T(c.phase == .iqama ? "system_to_iqama" : c.phase == .prayer ? "widget_prayer_ends" : "system_to_adhan"), symbol: "timer", share: progress, until: c.target)
        case .iqama:
            guard let c, let adhan = prayer.adhan else { return .empty }
            let minutes = p.iqama(PrayerEvent(prayer: c.prayer, time: adhan))
            // Friday's khutbah follows its adhan: no iqama to announce.
            return minutes <= 0 ? .empty : LockValue(text: at(adhan.addingTimeInterval(Double(minutes) * 60)), label: T("label.iqama"), symbol: "person.3.fill")
        case .after:
            // The prayer that follows the one shown.
            guard let a = prayer.adhan, let next = PrayerCalculator().around(date, p).flatMap(\.prayers).filter({ $0.time > a.addingTimeInterval(60) }).min(by: { $0.time < $1.time }) else { return .empty }
            return LockValue(text: at(next.time), label: p.hideDetails ? T("system_brand") : p.prayerName(next), symbol: "arrow.forward.circle.fill")
        case .silence: return silenceValue
        case .rawatib: return LockValue(text: n(entry.state.log.rawatibRakahs(s.day)) + "/" + n(Ratiba.dayRakahs), label: T("lock_slot_rawatib"), symbol: "sun.haze.fill", share: Double(entry.state.log.rawatibRakahs(s.day)) / Double(Ratiba.dayRakahs))
        case .hijri:
            return LockValue(text: LockData.hijriShort(date, p), label: T("lock_slot_hijri"), symbol: "moon.stars.fill")
        case .weekday: return LockValue(text: NajwaFormat.weekdayDate(date, zone: zone, digits: p.digits), label: T("lock_slot_weekday"), symbol: "calendar")
        case .city: return LockValue(text: p.city.name, label: T("lock_slot_city"), symbol: "mappin.and.ellipse")
        case .sunrise: return LockValue(text: at(prayer.today.time(.sunrise)), label: Prayer.sunrise.name, symbol: "sunrise.fill")
        case .lastThird:
            let days = PrayerCalculator().around(date, p), list = zip(days, days.dropFirst()).compactMap { extraTimes($0, $1)?.lastThird }
            return LockValue(text: at(list.first { $0 > date } ?? list.last), label: T("extra_last_third"), symbol: "sparkles")
        case .prayed: return LockValue(text: n(s.prayed) + "/" + n(5), label: T("lock_slot_prayed"), symbol: "checkmark.circle.fill", share: Double(s.prayed) / 5)
        case .hasanat: return LockValue(text: n(s.hasanat), label: T("lock_slot_hasanat"), symbol: "sparkle", share: s.progress)
        case .pages: return LockValue(text: n(s.pages) + (s.goal > 0 ? "/" + n(s.goal) : ""), label: T("lock_slot_pages"), symbol: "book.fill", share: s.goal > 0 ? min(Double(s.pages) / Double(s.goal), 1) : nil)
        case .adhkar:
            let k = s.adhkarNow, r = entry.state.remaining(k, WorshipDay.today(date, p)), done = r.filter { $0 == 0 }.count
            return LockValue(text: n(done) + "/" + n(r.count), label: T("tab_adhkar"), symbol: k.symbol, share: r.isEmpty ? nil : Double(done) / Double(r.count))
        case .tasbeeh:
            let t = entry.state.tasbeeh
            return LockValue(text: n(t.count), label: T("tasbeeh_title"), symbol: "hand.tap.fill", share: t.currentTarget > 0 ? min(Double(t.count) / Double(t.currentTarget), 1) : nil)
        case .streak: return LockValue(text: n(entry.state.log.streak(s.day)), label: T("lock_slot_streak"), symbol: "flame.fill")
        case .kahf:
            // Before its first page it is called by its name; then by the pages read of its twelve.
            let read = LockDesign.kahfRead(entry.state, p, date)
            return LockValue(text: read == 0 ? T("reminder_kahf_title") : n(read) + "/" + n(12), label: T(read == 0 ? "lock_friday" : "reminder_kahf_title"), symbol: "book.pages.fill", share: Double(read) / 12)
        case .dhikr: return dhikr.map { LockValue(text: $0.text, label: $0.source, symbol: "quote.opening", long: true) } ?? .empty
        case .text: return text.isEmpty ? .empty : LockValue(text: text, label: Adhkar.entry(text)?.source ?? "", symbol: "text.quote", long: true)
        }
    }

    /// The Hijri day and month without the year, which a small place has no room for.
    static func hijriShort(_ date: Date, _ p: Preferences) -> String {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = p.city.timeZone
        let f = DateFormatter()
        f.calendar = calendar; f.timeZone = p.city.timeZone
        var parts = Locale.Components(locale: .current)
        parts.numberingSystem = "latn"
        f.locale = Locale(components: parts)
        f.setLocalizedDateFormatFromTemplate("dMMMM")
        return NajwaFormat.render(f.string(from: NajwaFormat.hijriDay(date, zone: p.city.timeZone, offset: p.hijriOffset)), p.digits)
    }
}

/// How many times «next» was pressed today.
enum DhikrSkip {
    private static let key = "najwa.dhikr.skip"
    static func today(_ p: Preferences, _ date: Date = Date()) -> Int {
        guard let d = SettingsStore.defaults.dictionary(forKey: key), d["day"] as? String == CivilDate(date, in: p.city.timeZone).description else { return 0 }
        return d["n"] as? Int ?? 0
    }
    static func bump(_ p: Preferences, _ date: Date = Date()) {
        SettingsStore.defaults.set(["day": CivilDate(date, in: p.city.timeZone).description, "n": (today(p, date) + 1) % 100_000] as [String: Any], forKey: key)
    }
}

extension LockSlot {
    /// Its name in the lists of the studio.
    var title: String { T("lock_slot_" + rawValue.lowercased()) }
}
extension LockFont {
    var title: String { T("lock_font_" + rawValue.lowercased()) }
    /// The face at a size; the mushaf's script stands a little larger to look the same.
    func font(_ size: CGFloat, _ weight: LockWeight = .regular) -> Font {
        let w: Font.Weight = switch weight { case .light: .light; case .regular: .medium; case .bold: .heavy }
        switch self {
        case .rounded: return .system(size: size, weight: w, design: .rounded)
        case .plain: return .system(size: size, weight: w)
        case .serif: return .system(size: size, weight: w, design: .serif)
        case .naskh: return .custom("KFGQPCHAFSUthmanicScript-Regula", fixedSize: size * 1.12)
        case .geeza: return .custom(weight == .bold ? "GeezaPro-Bold" : "GeezaPro", fixedSize: size)
        case .damascus: return .custom(weight == .bold ? "DamascusBold" : weight == .light ? "DamascusLight" : "Damascus", fixedSize: size)
        case .nile: return .custom(weight == .bold ? "AlNile-Bold" : "AlNile", fixedSize: size)
        }
    }
}
