import SwiftUI
import WidgetKit
import NajwaCore

// A design as it stands at a moment of the day, and the instants at which the widget is drawn again.

extension LockDesign {
    /// Pages of Al-Kahf (293 to 304) read in this day of worship.
    static func kahfRead(_ state: WorshipState, _ p: Preferences, _ date: Date) -> Int { Set(293...304).intersection(state.readPages(WorshipDay.today(date, p))).count }
    /// The day as this design follows it. Friday's reading is over with its last page, and is not told at all with «hide details».
    func day(_ now: Date, _ p: Preferences, _ state: WorshipState) -> LockDay {
        var on = moments
        if on.contains(.friday), p.hideDetails || WorshipDay.today(now, p).isoWeekday == 5 && Self.kahfRead(state, p, now) == 12 { on.remove(.friday) }
        // Who is excused has no prayer to wait for.
        if p.prayerLog, state.log.excusedNow(WorshipDay.today(now, p)) { on.remove(.prayer) }
        return LockDay(on, around: now, LockData.prefs(p, for: self), log: state.log)
    }
    func worn(_ m: LockMoment?, _ p: Preferences) -> LockDesign { m.map { wearing($0, hidden: p.hideDetails) } ?? self }
    /// What one shape of it holds.
    func slots(_ family: WidgetFamily) -> [LockSlot] {
        switch family { case .accessoryCircular: roundSlots; case .accessoryInline: inline; default: Array(slots.prefix(rect.places)) }
    }
    /// Its drawing follows the clock: the sun on its arc, the day on its orbit, the night on its vault.
    func moves(_ family: WidgetFamily) -> Bool {
        switch family { case .accessoryCircular: [.orbit, .night].contains(round); case .accessoryRectangular: [.arc, .night].contains(rect); default: false }
    }
}

/// The instants of a Lock Screen design: the prayer's own and its silence's, the day's changes, and the steps of what moves between them.
enum LockClock {
    static let most = 120, horizon: TimeInterval = 12 * 3600
    static func moments(from now: Date, _ d: LockDesign, _ day: LockDay, _ family: WidgetFamily, _ p: Preferences, _ silence: SilenceState = SilenceState()) -> [Date] {
        let own = LockData.prefs(p, for: d), zone = p.city.timeZone
        let marks = [now] + stageBoundaries(from: now, prefs: own, horizon: horizon).prefix(30), end = marks.last ?? now
        let all = Set(marks + day.changes(after: now, until: end) + SilenceFact.moments(from: now, to: end, own, silence)).sorted()
        // The adhkar of a prayer come at their own pace, which is not that of the day's.
        let prayers = d.moments.contains(.adhkar) || d.slots(family).contains(.dhikr) ? DhikrPrayer.moments(from: now, to: end, p) : []
        var out: [Date] = []
        for (i, a) in all.enumerated() where out.count < most {
            out.append(a)
            let worn = d.worn(day.moment(at: a), p), until = i + 1 < all.count ? all[i + 1] : end, dhikr = worn.slots(family).contains(.dhikr)
            guard let step = dhikr ? Double(max(p.dhikr.minutes, 1) * 60) : worn.moves(family) ? 900.0 : nil else { continue }
            var t = dhikr ? DhikrDeck.change(after: a, p.dhikr, zone) : Date(timeIntervalSince1970: (floor(a.timeIntervalSince1970 / step) + 1) * step), inside = Set<Date>()
            while t < until, inside.count < most { inside.insert(t); t = t.addingTimeInterval(step) }
            if dhikr { inside.formUnion(prayers.filter { $0 > a && $0 < until }) }
            out += inside.sorted().prefix(most - out.count)
        }
        return out
    }
}

extension LockData {
    var night: LockNight? { LockNight(at: date, prefs) }
    /// The Hijri day and month apart, for the date set as a block.
    var hijri: (day: String, month: String) {
        let p = prefs, c = Hijri.components(CivilDate(date, in: p.city.timeZone), offset: p.hijriOffset), f = DateFormatter()
        f.calendar = Calendar(identifier: .islamicUmmAlQura); f.locale = .current
        let names = f.standaloneMonthSymbols ?? [], m = (c.month ?? 1) - 1
        return (NajwaFormat.number(c.day ?? 1, p), names.indices.contains(m) ? names[m] : "")
    }
    /// The last seven days of worship, today at the end, each with its five prayers.
    enum WeekMark { case prayed, open, excused, ahead }
    var week: [(name: String, marks: [WeekMark])] {
        let p = prefs, log = entry.state.log, today = WorshipDay.today(date, p), times = PrayerCalculator().calculate(today, p)
        var c = Calendar(identifier: .gregorian); c.locale = .current
        let names = c.veryShortStandaloneWeekdaySymbols
        return (0..<7).reversed().map { back in
            let d = today.adding(days: -back)
            return (names[d.isoWeekday % 7], Prayer.daily.map { q in
                log.prayed(d, q) ? .prayed : log.isExcused(d) ? .excused : back == 0 && (times.time(q) ?? .distantPast) > date ? .ahead : .open
            })
        }
    }
    var weekSpoken: String {
        let all = week.flatMap(\.marks)
        return T("lock_week_spoken", NajwaFormat.number(all.filter { $0 == .prayed }.count, prefs), NajwaFormat.number(all.filter { $0 == .prayed || $0 == .open }.count, prefs))
    }
}
