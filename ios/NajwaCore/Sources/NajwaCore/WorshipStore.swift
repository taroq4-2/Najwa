import Foundation
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Adhkar progress of one category on one worship day.
public struct AdhkarProgress: Codable, Equatable, Sendable {
    public var date = ""
    public var remaining: [Int] = []
    public var session = 0
    /// The prayer these are the adhkar after; none for the other categories.
    public var prayer: String?
    /// Items finished today in sets before this one.
    public var carried: Int?
    /// The day was already complete before this set began.
    public var doneBefore: Bool?
    public init() {}
    public init(date: String, remaining: [Int] = [], session: Int = 0) { self.date = date; self.remaining = remaining; self.session = session }
}

public struct TasbeehState: Codable, Equatable, Sendable {
    public var phrase = 0, target = 33, count = 0, total = 0, rounds = 0, step = 0
    public var sequence = false
    public var days: [String: Int] = [:]
    /// The last finished round, so its tap can be taken back.
    public struct Round: Codable, Equatable, Sendable { public var target: Int, step: Int, rounds: Int; public var record: String?, after: [Int]?
        /// The day it was finished: yesterday's round is not taken back today.
        public var day: String? }
    public var last: Round?
    /// Other words than the seven phrases, chosen from a dhikr's page.
    public var words: String?
    /// After-prayer tasbeeh: 33, 33 and 34 (Muslim).
    public static let steps: [(phrase: Int, target: Int)] = [(0, 33), (1, 33), (2, 34)]
    public var currentPhrase: Int { sequence ? Self.steps[min(max(step, 0), 2)].phrase : phrase }
    public var currentTarget: Int { sequence ? Self.steps[min(max(step, 0), 2)].target : target }
}

public struct QuranState: Codable, Equatable, Sendable {
    /// Last page read in the khatma (0 = not started).
    public var page = 0
    public var goal = 4
    public var khatmas = 0
    public var viewed = 0
    public var days: [String: Int] = [:]
    public var planEnd: String?
    public var undo: UndoPoint?
    public var bookmarks: [Bookmark] = []
    /// Verse index → colour (0 gold, 1 green, 2 blue, 3 rose).
    public var highlights: [Int: Int] = [:]
    /// Verses kept with a ribbon.
    public var verses: Set<Int> = []
    /// Pages being memorised, each with the day of its next review.
    public var memo: [Int: Memo] = [:]
    public struct Memo: Codable, Equatable, Sendable {
        public var step: Int, due: String, last: String
        /// Days until the next review: wider each time the page is recited well, and from the start when it is not.
        public static let gaps = [1, 3, 7, 14, 30, 60, 120]
    }
    /// Where the khatma stood when the day began, so a dated plan counts only the pages that moved it.
    public var dayStart: DayStart?
    public struct DayStart: Codable, Equatable, Sendable { public var date: String, page: Int }
    public var khatmaStart: String?
    public var khatmaLog: [Khatma] = []
    /// The person's own words about a verse.
    public var notes: [Int: String] = [:]
    /// Surahs kept at hand, and those opened last, by number.
    public var pinned: [Int] = [], recent: [Int] = []
    public mutating func opened(_ surah: Int) {
        guard (1...114).contains(surah) else { return }
        recent = Array(([surah] + recent.filter { $0 != surah }).prefix(8))
    }
    public mutating func note(_ verse: Int, _ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        notes[verse] = t.isEmpty ? nil : String(t.prefix(2_000))
    }
    /// Where "continue reading" leads, from everywhere: the page last open, or the khatma's next one.
    public var resume: Int { min(max(viewed > 0 ? viewed : page + 1, 1), Mushaf.pages) }
    public struct Khatma: Codable, Equatable, Hashable, Sendable { public var date: String, days: Int; public init(date: String, days: Int) { self.date = date; self.days = days } }
    public struct UndoPoint: Codable, Equatable, Sendable { public var id: String, page: Int, khatmas: Int, count: Int; public var planEnd: String?, khatmaStart: String?, finished: Bool?, dayStart: DayStart? }
    public struct Bookmark: Codable, Equatable, Hashable, Sendable, Identifiable {
        public var page: Int, date: Date
        public var id: Int { page }
        public init(page: Int, date: Date) { self.page = page; self.date = date }
    }
}

/// Everything the person records: kept only on the device, in the container shared with the widgets.
public struct WorshipState: Codable, Equatable, Sendable {
    public var log = PrayerLog()
    public var records: [String: [WorshipRecord]] = [:]
    public var adhkar: [String: AdhkarProgress] = [:]
    public var adhkarDone: [String: Set<String>] = [:]
    public var tasbeeh = TasbeehState()
    public var quran = QuranState()
    public var afterDone: Set<String> = []
    /// Days of Ramadan to make up: only counted, never judged.
    public var fastQada = 0
    public var qadaPerDay = 0
    public var qadaDays: [String: Int] = [:]
    /// Missed prayers already counted among those to make up ("day:prayer"). True while correcting the log still takes it back.
    public var qadaFrom: [String: Bool] = [:]
    public var sequence = 0
    /// Days fasted, as the person marked them.
    public var fasts: Set<String> = []
    /// The journey of Umrah or Hajj.
    public var manasik = ManasikState()
    /// Khatmas shared with family or friends, apart from the person's own.
    public var families: [FamilyKhatma] = []
    /// The dhikr being counted from its widget.
    public var tally: DhikrTally?
    public init() {}

    // MARK: Adhkar

    public func remaining(_ category: AdhkarCategory, _ day: CivilDate) -> [Int] {
        let items = Adhkar.items(category)
        if let p = adhkar[category.rawValue], p.date == day.description, p.remaining.count == items.count { return p.remaining }
        return items.map(\.count)
    }
    public func left(_ category: AdhkarCategory, _ day: CivilDate) -> Int { remaining(category, day).filter { $0 > 0 }.count }
    public func done(_ category: AdhkarCategory, _ day: CivilDate) -> Int {
        let carried = adhkar[category.rawValue].flatMap { $0.date == day.description ? $0.carried : nil } ?? 0
        // Bounded: a damaged file must not stop the app.
        return remaining(category, day).filter { $0 == 0 }.count + min(max(carried, 0), 100_000)
    }
    public mutating func setRemaining(_ category: AdhkarCategory, _ values: [Int], _ day: CivilDate, current: Prayer? = nil) {
        var p = adhkar[category.rawValue] ?? AdhkarProgress()
        if p.date != day.description { p = AdhkarProgress(date: day.description, remaining: values, session: 0) }
        p.remaining = values
        if category == .after || category == .mosque || category == .adhan, let current, p.prayer == nil { p.prayer = current.rawValue }
        adhkar[category.rawValue] = p
        let of = category == .after ? (p.prayer ?? current?.rawValue) : nil
        let prefix = "a:\(category.rawValue):\(p.session):"
        var today = (records[day.description] ?? []).filter { !$0.id.hasPrefix(prefix) }
        today += WorshipRecorder.adhkar(category, values, session: p.session)
        put(today, day)
        if values.allSatisfy({ $0 == 0 }) {
            var done = adhkarDone[category.rawValue] ?? []
            done.insert(day.description)
            adhkarDone[category.rawValue] = done.filter { $0 > day.adding(days: -400).description }
            if let of {
                afterDone.insert("\(day):\(of)")
                let oldest = day.adding(days: -3).description
                afterDone = afterDone.filter { String($0.prefix(10)) > oldest }
            }
        } else {
            if !(p.doneBefore ?? false) { adhkarDone[category.rawValue]?.remove(day.description) }
            if let of { afterDone.remove("\(day):\(of)") }
        }
    }
    public mutating func restart(_ category: AdhkarCategory, _ day: CivilDate) {
        var p = adhkar[category.rawValue] ?? AdhkarProgress(date: day.description)
        let same = p.date == day.description
        // What the set before had finished today still counts for the day's adhkar.
        p.carried = (same ? min(max(p.carried ?? 0, 0), 100_000) : 0) + (same ? p.remaining.filter { $0 == 0 }.count : 0)
        p.doneBefore = adhkarDone[category.rawValue]?.contains(day.description) == true
        p.date = day.description
        p.session = same ? p.session + 1 : 0
        p.prayer = nil
        p.remaining = Adhkar.items(category).map(\.count)
        adhkar[category.rawValue] = p
    }
    /// What was counted after another prayer does not count for this one.
    public func afterIsForAnother(_ prayer: Prayer, _ day: CivilDate) -> Bool {
        isForAnother(.after, prayer, day)
    }
    public func isForAnother(_ category: AdhkarCategory, _ prayer: Prayer, _ day: CivilDate) -> Bool {
        guard let p = adhkar[category.rawValue], p.date == day.description, let of = p.prayer else { return false }
        return of != prayer.rawValue
    }
    public func afterLeft(_ prayer: Prayer, _ day: CivilDate) -> Int {
        let n = left(.after, day)
        return n == 0 || afterIsForAnother(prayer, day) ? Adhkar.afterPrayer.count : n
    }
    public func adhkarStreak(_ category: AdhkarCategory, _ day: CivilDate) -> Int { Self.streak(adhkarDone[category.rawValue] ?? [], day) }
    static func streak(_ active: Set<String>, _ today: CivilDate) -> Int {
        var day = active.contains(today.description) ? today : today.adding(days: -1)
        var n = 0
        while active.contains(day.description) { n += 1; day = day.adding(days: -1) }
        return n
    }

    // MARK: Tasbeeh

    public enum Tap: Sendable { case counted, round, sequence }
    @discardableResult public mutating func tapTasbeeh(_ day: CivilDate, after prayer: Prayer? = nil) -> Tap {
        let target = tasbeeh.currentTarget, wasSequence = tasbeeh.sequence
        tasbeeh.count += 1
        tasbeeh.total += 1
        tasbeeh.days[day.description, default: 0] += 1
        tasbeeh.days = tasbeeh.days.filter { $0.key > day.adding(days: -60).description }
        guard target > 0, tasbeeh.count >= target else { tasbeeh.last = nil; return .counted }
        tasbeeh.count = 0
        tasbeeh.last = .init(target: target, step: tasbeeh.step, rounds: tasbeeh.rounds, record: nil, day: day.description)
        if wasSequence {
            if tasbeeh.step < 2 { tasbeeh.step += 1; return .round }
            tasbeeh.step = 0
            tasbeeh.rounds += 1
            // The same tasbeeh is part of the adhkar after the prayer: said once, it is not asked for again.
            if let prayer {
                if afterIsForAnother(prayer, day) { restart(.after, day) }
                var r = remaining(.after, day)
                let same = Adhkar.afterPrayer.indices.filter { Adhkar.afterPrayer[$0].count == 33 && r[$0] > 0 }
                if !same.isEmpty {
                    for i in same { r[i] = 0 }
                    setRemaining(.after, r, day, current: prayer)
                    tasbeeh.last?.after = same
                }
            }
            return .sequence
        }
        tasbeeh.rounds += 1
        if let action = tasbeeh.action { let id = newId("t:"); tasbeeh.last?.record = id; put((records[day.description] ?? []) + [WorshipRecord(id, action, target, .day)], day) }
        return .round
    }
    public mutating func undoTasbeeh(_ day: CivilDate) {
        // The tap that finished a round: the round, its step and its record go back with it.
        if tasbeeh.count == 0, let l = tasbeeh.last {
            guard l.day == nil || l.day == day.description else { tasbeeh.last = nil; return }
            tasbeeh.count = min(max(l.target, 1), 10_000) - 1; tasbeeh.step = min(max(l.step, 0), 2); tasbeeh.rounds = min(max(l.rounds, 0), 1_000_000)
            if let same = l.after {
                var r = remaining(.after, day)
                for i in same where r.indices.contains(i) && r[i] == 0 { r[i] = Adhkar.afterPrayer[i].count }
                setRemaining(.after, r, day)
            }
            if let id = l.record { put((records[day.description] ?? []).filter { $0.id != id }, day) }
            tasbeeh.total = max(tasbeeh.total - 1, 0)
            tasbeeh.days[day.description] = max((tasbeeh.days[day.description] ?? 0) - 1, 0)
            tasbeeh.last = nil
            return
        }
        guard tasbeeh.count > 0 else { return }
        tasbeeh.count -= 1
        tasbeeh.total = max(tasbeeh.total - 1, 0)
        tasbeeh.days[day.description] = max((tasbeeh.days[day.description] ?? 0) - 1, 0)
    }

    // MARK: Fasting

    public func fasted(_ day: CivilDate) -> Bool { fasts.contains(day.description) }
    public mutating func setFasted(_ day: CivilDate, _ done: Bool) {
        if done { fasts.insert(day.description) } else { fasts.remove(day.description) }
        let oldest = day.adding(days: -800).description
        fasts = fasts.filter { $0 > oldest }
    }
    /// Days marked as fasted in the Hijri month of this day.
    public func fastedInMonth(_ day: CivilDate, offset: Int) -> Int {
        guard let n = Hijri.day(day, offset: offset), let month = Hijri.month(day, offset: offset) else { return 0 }
        return (0..<30).map { day.adding(days: $0 - n + 1) }.filter { Hijri.month($0, offset: offset) == month && fasted($0) }.count
    }

    // MARK: Memorising

    /// A page recited from memory: well, its next review is further away; not well, it comes back tomorrow.
    public mutating func reviewed(_ page: Int, _ day: CivilDate, well: Bool) {
        guard (1...Mushaf.pages).contains(page) else { return }
        let gaps = QuranState.Memo.gaps, old = quran.memo[page], today = day.description
        // Twice in one day is one review.
        let step = !well ? 0 : min(max(old.map { $0.last == today ? $0.step : $0.step + 1 } ?? 0, 0), gaps.count - 1)
        quran.memo[page] = .init(step: step, due: day.adding(days: gaps[step]).description, last: today)
    }
    /// The pages whose review has come, the longest waiting first.
    public func memoDue(_ day: CivilDate) -> [Int] {
        quran.memo.filter { $0.value.due <= day.description }.sorted { ($0.value.due, $0.key) < ($1.value.due, $1.key) }.map(\.key)
    }

    // MARK: Quran

    public func pagesToday(_ day: CivilDate) -> Int { quran.days[day.description] ?? 0 }
    /// Today's goal: with a dated plan, the pages needed to finish on time.
    public func goal(_ day: CivilDate) -> Int {
        guard let raw = quran.planEnd, let end = CivilDate(iso: raw), end >= day else { return min(max(quran.goal, 1), 120) }
        // Pages read apart from the khatma (a shared one, al-Kahf, a revision) do not make the portion larger.
        let start = quran.dayStart.flatMap { $0.date == day.description ? $0.page : nil } ?? quran.page - pagesToday(day)
        let left = max(Mushaf.pages - min(max(start, 0), Mushaf.pages), 1)
        let days = max(end.epochDay - day.epochDay + 1, 1)
        return min(max((left + days - 1) / days, 1), 120)
    }
    public mutating func setPlan(days: Int, from day: CivilDate) {
        quran.planEnd = day.adding(days: min(max(days, 1), 365) - 1).description
        quran.goal = goal(day)
        // Taking back a page read before never takes the plan with it.
        quran.undo?.planEnd = quran.planEnd
    }
    /// "I reached page…": moves the bookmark without counting the pages as read.
    public mutating func movePage(_ page: Int, _ day: CivilDate) {
        let old = quran.page
        quran.page = min(max(page, 0), Mushaf.pages - 1)
        // The day's beginning moves with the mark, whatever else was read today apart from the khatma.
        let start = quran.dayStart.flatMap { $0.date == day.description ? $0.page + quran.page - old : nil } ?? quran.page - pagesToday(day)
        quran.dayStart = .init(date: day.description, page: min(max(start, 0), quran.page))
        // "Continue" goes on from here too, not from the page last opened.
        quran.viewed = 0
        quran.undo = nil
        if quran.page > 0 && quran.khatmaStart == nil { quran.khatmaStart = day.description }
    }
    private mutating func finishKhatma(_ day: CivilDate) {
        quran.khatmas += 1
        quran.planEnd = nil
        let days = quran.khatmaStart.flatMap { CivilDate(iso: $0) }.map { max(day.epochDay - $0.epochDay + 1, 1) } ?? 0
        quran.khatmaLog = Array(([QuranState.Khatma(date: day.description, days: days)] + quran.khatmaLog).prefix(60))
        quran.khatmaStart = nil
        // A plan made for the next khatma today counts from its beginning.
        quran.dayStart = .init(date: day.description, page: 0)
    }
    public mutating func setGoal(_ pages: Int) { quran.planEnd = nil; quran.undo?.planEnd = nil; quran.goal = min(max(pages, 1), 120) }
    public func finishDate(_ day: CivilDate) -> CivilDate {
        if let raw = quran.planEnd, let end = CivilDate(iso: raw), end >= day { return end }
        let g = goal(day), remaining = Mushaf.pages - quran.page, left = max(g - pagesToday(day), 0)
        return remaining <= left ? day : day.adding(days: (remaining - left + g - 1) / g)
    }
    public func readPages(_ day: CivilDate) -> Set<Int> {
        Set((records[day.description] ?? []).filter { $0.action == WorshipRecord.range && $0.count == 1 }.map(\.from))
    }
    /// Pages read today for the person's own khatma, apart from those of a shared one.
    public func ownPages(_ day: CivilDate) -> Set<Int> {
        Set((records[day.description] ?? []).filter { $0.action == WorshipRecord.range && $0.count == 1 && $0.id.hasPrefix("q:") }.map(\.from))
    }
    /// Pages read outside the reader; passing the last page completes a khatma.
    @discardableResult public mutating func addPages(_ count: Int, _ day: CivilDate) -> Bool {
        guard count > 0 else { return false }
        let before = quran, from = quran.page + 1
        var page = quran.page + count, completed = false
        if quran.khatmaStart == nil { quran.khatmaStart = day.description }
        if page >= Mushaf.pages { page -= Mushaf.pages; finishKhatma(day); completed = true }
        quran.page = min(max(page, 0), Mushaf.pages - 1)
        quran.viewed = 0
        recordRange(from, count, day, before)
        return completed
    }
    /// Pages read in the reader beyond the khatma's mark that still move it: a turn or two, not a jump.
    public static let khatmaStep = 3
    /// One page confirmed in the reader. Re-reading an earlier page counts without moving the position back,
    /// and a page far ahead (al-Kahf on Friday, a revision) counts for the day without moving the khatma.
    @discardableResult public mutating func readPage(_ page: Int, _ day: CivilDate) -> Bool {
        let before = quran
        var completed = false
        // The very first khatma starts with a page of the first juz, wherever in it. A surah opened on its own (al-Kahf, al-Mulk)
        // is not a khatma nearly done; who is midway says so with "I reached page…".
        let fresh = quran.page == 0 && quran.khatmaStart == nil && quran.khatmas == 0 && page <= 21
        let next = fresh || (page > quran.page && page <= quran.page + Self.khatmaStep)
        if next && quran.khatmaStart == nil { quran.khatmaStart = day.description }
        if page >= Mushaf.pages, next { finishKhatma(day); quran.page = 0; completed = true }
        else if next { quran.page = min(page, Mushaf.pages - 1) }
        recordRange(page, 1, day, before)
        return completed
    }
    /// A page read for a shared khatma: it counts for the day and for the share, and never moves the person's own khatma.
    public mutating func readShared(_ page: Int, _ day: CivilDate, family id: String) {
        guard let i = families.firstIndex(where: { $0.id == id }), (1...Mushaf.pages).contains(page) else { return }
        families[i].mark(page)
        recordRange(page, 1, day, quran, prefix: "k:\(id):")
    }
    private mutating func unmarkShared(_ r: WorshipRecord) {
        for i in families.indices where r.id.hasPrefix("k:\(families[i].id):") { families[i].unmark(r.from) }
    }
    /// Read for the shared khatma on this very day, so it can be taken back from the reader.
    public func sharedToday(_ page: Int, _ day: CivilDate, family id: String) -> Bool {
        (records[day.description] ?? []).contains { $0.id.hasPrefix("k:\(id):") && page >= $0.from && page < $0.from + max($0.count, 1) }
    }
    /// Takes back a page of a shared khatma.
    public mutating func unreadShared(_ page: Int, _ day: CivilDate, family id: String) {
        let list = records[day.description] ?? []
        if let r = list.last(where: { $0.id.hasPrefix("k:\(id):") && $0.from == page }) {
            if quran.undo?.id == r.id { undoRead(day); return }
            quran.days[day.description] = max((quran.days[day.description] ?? 0) - 1, 0)
            put(list.filter { $0.id != r.id }, day)
        }
        if let i = families.firstIndex(where: { $0.id == id }) { families[i].unmark(page) }
    }
    private mutating func recordRange(_ from: Int, _ count: Int, _ day: CivilDate, _ before: QuranState, prefix: String = "q:") {
        let started = before.dayStart?.date == day.description ? before.dayStart! : .init(date: day.description, page: max(before.page - pagesToday(day), 0))
        if quran.dayStart?.date != day.description { quran.dayStart = started }
        quran.days[day.description, default: 0] += count
        quran.days = quran.days.filter { $0.key > day.adding(days: -400).description }
        let id = newId(prefix)
        put((records[day.description] ?? []) + [WorshipRecord(id, WorshipRecord.range, count, .anyTime, from: from)], day)
        quran.undo = QuranState.UndoPoint(id: id, page: before.page, khatmas: before.khatmas, count: count, planEnd: before.planEnd, khatmaStart: before.khatmaStart, finished: quran.khatmas > before.khatmas, dayStart: started)
    }
    public mutating func undoRead(_ day: CivilDate) {
        guard let u = quran.undo, let r = (records[day.description] ?? []).first(where: { $0.id == u.id }) else { return }
        if r.id.hasPrefix("k:") { unmarkShared(r) }
        quran.page = u.page
        quran.khatmas = u.khatmas
        quran.planEnd = u.planEnd
        quran.khatmaStart = u.khatmaStart
        if u.finished == true, !quran.khatmaLog.isEmpty { quran.khatmaLog.removeFirst() }
        quran.days[day.description] = max((quran.days[day.description] ?? 0) - u.count, 0)
        if u.finished == true { quran.dayStart = u.dayStart ?? .init(date: day.description, page: max(u.page - pagesToday(day), 0)) }
        put((records[day.description] ?? []).filter { $0.id != u.id }, day)
        quran.undo = nil
    }
    /// Takes back one page recorded today, whichever it was.
    public mutating func undoRead(page: Int, _ day: CivilDate) {
        let list = records[day.description] ?? []
        func one(_ r: WorshipRecord) -> Bool { r.action == WorshipRecord.range && r.from == page && r.count == 1 }
        // The person's own reading first: a shared khatma's page is taken back from its own reader.
        guard let r = list.last(where: { one($0) && $0.id.hasPrefix("q:") }) ?? list.last(where: one) else { return }
        if quran.undo?.id == r.id { undoRead(day); return }
        quran.days[day.description] = max((quran.days[day.description] ?? 0) - 1, 0)
        put(list.filter { $0.id != r.id }, day)
        if r.id.hasPrefix("k:") { unmarkShared(r); return }
        // The khatma this page completed today is taken back with it.
        if page == Mushaf.pages, quran.khatmaLog.first?.date == day.description, quran.khatmas > 0 {
            let k = quran.khatmaLog.removeFirst()
            quran.khatmas -= 1
            // Back to the last page, with the khatma's start, as before it was completed.
            quran.page = Mushaf.pages - 1
            quran.khatmaStart = k.days > 0 ? day.adding(days: 1 - k.days).description : quran.khatmaStart
            if quran.undo?.page == page { quran.undo = nil }
            return
        }
        // The bookmark falls back to the last page still read in a row before it.
        if quran.page == page { quran.page = page - 1 }
        if quran.undo?.page == page { quran.undo = nil }
    }
    public func quranStreak(_ day: CivilDate) -> Int { Self.streak(Set(quran.days.filter { $0.value > 0 }.keys), day) }
    /// The longest run of days with reading, among those kept.
    public func quranBest(_ day: CivilDate) -> Int {
        var best = 0, run = 0
        for i in (0..<400).reversed() { if pagesToday(day.adding(days: -i)) > 0 { run += 1; best = max(best, run) } else { run = 0 } }
        return best
    }
    /// Pages read over the last days, today with them.
    public func pages(_ day: CivilDate, last days: Int) -> Int { (0..<days).reduce(0) { $0 + pagesToday(day.adding(days: -$1)) } }

    // MARK: Prayers

    public mutating func setPrayer(_ day: CivilDate, _ prayer: Prayer, _ status: PrayerStatus?) {
        log.set(day, prayer, status)
        // A missed prayer corrected in the log leaves the count of those to make up, unless some were made up since.
        let k = Self.qadaKey(day, prayer)
        if status != .missed, qadaFrom[k] == true { qadaFrom[k] = nil; log.qada = max(log.qada - 1, 0) }
    }
    private static func qadaKey(_ day: CivilDate, _ prayer: Prayer) -> String { "\(day):\(prayer.rawValue)" }
    public func isOwed(_ day: CivilDate, _ prayer: Prayer) -> Bool { qadaFrom[Self.qadaKey(day, prayer)] != nil }
    /// Adds a missed prayer to those to make up, once.
    public mutating func oweMissed(_ day: CivilDate, _ prayer: Prayer, today: CivilDate) {
        guard log.status(day, prayer) == .missed, !isOwed(day, prayer), log.qada < 100_000 else { return }
        changeQada(1, today)
        qadaFrom[Self.qadaKey(day, prayer)] = true
        let oldest = today.adding(days: -400).description
        qadaFrom = qadaFrom.filter { String($0.key.prefix(10)) > oldest }
    }
    /// "Prayed" from outside the app: never lowers what was recorded.
    public mutating func markPrayed(_ day: CivilDate, _ prayer: Prayer, jamaah: Bool = false) {
        if jamaah { setPrayer(day, prayer, .jamaah) } else if !log.prayed(day, prayer) { setPrayer(day, prayer, .onTime) }
    }
    public mutating func changeQada(_ delta: Int, _ day: CivilDate) {
        let before = log.qada
        log.qada = min(max(log.qada + delta, 0), 100_000)
        // Only prayers made up count for today's plan; adding owed ones does not take from it.
        if delta < 0 {
            qadaDays[day.description, default: 0] += before - log.qada
            // Which one was made up is not known, so a later correction takes nothing more away.
            if log.qada < before { qadaFrom = qadaFrom.mapValues { _ in false } }
        }
        let oldest = day.adding(days: -400).description
        qadaDays = qadaDays.filter { $0.key > oldest }
    }
    /// One made up by mistake: owed again, and no longer counted for today.
    public mutating func undoQada(_ day: CivilDate) {
        guard let n = qadaDays[day.description], n > 0 else { return }
        qadaDays[day.description] = n == 1 ? nil : n - 1
        log.qada = min(log.qada + 1, 100_000)
    }
    /// The number owed, typed as it is. A correction, not prayers made up: today's plan is untouched.
    public mutating func setQada(_ n: Int) {
        log.qada = min(max(n, 0), 100_000)
        qadaFrom = qadaFrom.mapValues { _ in false }
    }
    public func qadaLeft(_ day: CivilDate) -> Int {
        qadaPerDay == 0 ? 0 : min(max(qadaPerDay - (qadaDays[day.description] ?? 0), 0), log.qada)
    }

    private mutating func newId(_ prefix: String) -> String { sequence += 1; return "\(prefix)\(sequence)" }
    mutating func addRecord(_ prefix: String, _ action: String, _ count: Int, _ day: CivilDate) { let id = newId(prefix); put((records[day.description] ?? []) + [WorshipRecord(id, action, count, .day)], day) }
    private mutating func put(_ list: [WorshipRecord], _ day: CivilDate) {
        records[day.description] = list.isEmpty ? nil : list
        // Only today's are looked up; the days' totals are kept apart. A long list would be read and written again at every tap.
        records = records.filter { $0.key > day.adding(days: -40).description }
    }
}

/// The state file in the App Group container, read by the app, the widgets and the App Intents.
public enum WorshipFile {
    private static let lock = NSLock()
    /// Set by tests.
    nonisolated(unsafe) public static var overrideURL: URL?
    public static var url: URL {
        if let overrideURL { return overrideURL }
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SettingsStore.appGroup)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base.appendingPathComponent("worship.json")
    }
    private static func side(_ name: String) -> URL { url.deletingPathExtension().appendingPathExtension(name) }
    private static var previous: URL { side("prev.json") }
    public static func load() -> WorshipState { locked { (try? read())?.state ?? WorshipState() } }

    /// What is saved, or nil when the file is there and cannot be read: an empty state must never pass for it.
    public static func loadIfReadable() -> WorshipState? { locked { (try? read())?.state } }

    /// One reader or writer at a time, in the app, its widgets and its intents.
    private static func locked<T>(_ work: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        let fd = open(url.deletingPathExtension().appendingPathExtension("lock").path, O_CREAT | O_RDWR, 0o600)
        if fd >= 0 { flock(fd, LOCK_EX) }
        defer { if fd >= 0 { flock(fd, LOCK_UN); close(fd) } }
        return work()
    }
    /// Empty only when nothing was ever saved. A file that cannot be read is never replaced by an empty one.
    /// `sound` says the file itself is good, so it may become the copy kept behind the next one.
    private static func read() throws -> (state: WorshipState, sound: Bool) {
        guard FileManager.default.fileExists(atPath: url.path) else { return (WorshipState(), false) }
        let data = try Data(contentsOf: url)
        if let r = Tolerant.read(data, WorshipState()) {
            if !r.whole { try? data.write(to: side("bad.json"), options: .atomic) }
            return (r.value, r.whole)
        }
        // A damaged file is set aside and the copy before it is used.
        try? data.write(to: side("bad.json"), options: .atomic)
        if let old = try? Data(contentsOf: previous), let state = Tolerant.decode(old, WorshipState()) { return (state, false) }
        throw CocoaError(.coderReadCorrupt)
    }
    @discardableResult public static func mutate<T>(_ change: (inout WorshipState) -> T) -> (WorshipState, T) {
        let r = Self.change(change); return (r.0, r.1)
    }
    /// The same, with whether the change reached the disk.
    public static func change<T>(_ change: (inout WorshipState) -> T) -> (WorshipState, T, saved: Bool) {
        locked {
            let saved = try? read()
            var state = saved?.state ?? WorshipState()
            let result = change(&state)
            guard let saved, let data = try? JSONEncoder().encode(state) else { lastSaved = false; return (state, result, false) }
            if saved.sound {
                try? FileManager.default.removeItem(at: previous)
                try? FileManager.default.copyItem(at: url, to: previous)
            }
            let ok = write(data)
            lastSaved = ok
            return (state, result, ok)
        }
    }
    /// False when the last change could not be written (a full disk): the app says so.
    nonisolated(unsafe) public private(set) static var lastSaved = true
    /// The copy kept behind the file, when records are deleted on purpose.
    public static func forgetCopies() { locked { for u in [previous, side("bad.json")] { try? FileManager.default.removeItem(at: u) } } }
    @discardableResult private static func write(_ data: Data) -> Bool {
        (try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])) != nil
    }
    /// Restoring a backup replaces everything, even a file that could not be read.
    @discardableResult public static func replace(_ state: WorshipState) -> Bool {
        locked {
            let ok = (try? JSONEncoder().encode(state)).map { write($0) } ?? false
            if ok { try? FileManager.default.removeItem(at: side("bad.json")); try? FileManager.default.removeItem(at: previous) }
            return ok
        }
    }
    /// Deletes everything recorded, with the copies kept behind it.
    public static func erase() {
        locked { for u in [url, previous, side("bad.json")] { try? FileManager.default.removeItem(at: u) } }
    }
}

/// The day's hoped-for hasanat by where they come from; the three add up to the day's number.
public struct HasanatSources: Equatable, Sendable { public var quran = 0, adhkar = 0, prayers = 0 }

/// Everything the home card and the widgets show, rebuilt from the records each time.
public struct DaySummary: Sendable {
    public let day: CivilDate
    public let prayed: Int
    public let pages: Int, goal: Int
    public let morningLeft: Int, eveningLeft: Int
    /// Adhkar completed today, in every category.
    public let adhkarItems: Int
    /// The personal goal and what is done of it.
    public let personal: (kind: GoalKind, value: Int, target: Int)?
    public let adhkarNow: AdhkarCategory
    public let virtues: DayVirtues
    public let sources: HasanatSources
    /// Hoped-for hasanat if the portion, the day's adhkar and the prayers are completed (or the personal goal).
    public let target: Int
    public let next: NextStep
    public var hasanat: Int { virtues.hasanat }
    public var progress: Double { target <= 0 ? 1 : min(Double(hasanat) / Double(target), 1) }
    /// How far the goal the person chose has come, be it in pages, adhkar or hasanat.
    public var goalProgress: Double {
        guard let g = personal, g.kind != .hasanat else { return progress }
        return g.target <= 0 ? 1 : min(Double(g.value) / Double(g.target), 1)
    }

    public static func build(_ state: WorshipState, _ p: Preferences, now: Date, mushaf: Mushaf?, calculator: PrayerCalculator = PrayerCalculator()) -> DaySummary {
        let day = WorshipDay.today(now, p, calculator: calculator)
        let times = calculator.calculate(day, p)
        let nextFajr = calculator.calculate(day.adding(days: 1), p).time(.fajr)
        let stored = state.records[day.description] ?? []
        func letters(_ r: WorshipRecord) -> WorshipRecord {
            WorshipRecord(r.id, Act.letter, mushaf?.letters(from: r.from, count: r.count) ?? 0, .anyTime)
        }
        let readings = stored.filter { $0.action == WorshipRecord.range }.map(letters)
        let adhkar = stored.filter { $0.action != WorshipRecord.range }
        let prayers = p.prayerLog ? WorshipRecorder.prayers(state.log, day, jumuah: p.jumuah) : []
        let all = readings + adhkar + prayers
        let virtues = WorshipEngine.evaluate(all)
        func total(_ list: [WorshipRecord]) -> Int { WorshipEngine.evaluate(list).hasanat }
        let goal = state.goal(day), pages = state.pagesToday(day)
        // The day completed: the portion, the morning, evening and sleep adhkar, and the prayers not marked missed.
        func tail(_ id: String) -> String { let f = id.split(separator: ":"); return f.count > 3 ? "\(f[1]):" + f[3...].joined(separator: ":") : id }
        let have = Set(adhkar.map { tail($0.id) })
        var full = [AdhkarCategory.morning, .evening, .sleep].flatMap { WorshipRecorder.adhkar($0, Adhkar.items($0).map { _ in 0 }, session: 0) }
            .filter { !have.contains(tail($0.id)) }
        let excused = state.log.excusedNow(day)
        if p.prayerLog && !excused { full += Prayer.daily.filter { state.log.status(day, $0) != .missed }.map { WorshipRecorder.fatihah($0, day, jumuah: p.jumuah) } }
        let due = max(goal - pages, 0)
        if due > 0, let m = mushaf { full.append(WorshipRecord("q:due", Act.letter, m.letters(from: state.quran.page + 1, count: due), .anyTime)) }
        let items = AdhkarCategory.allCases.reduce(0) { $0 + state.done($1, day) }
        let personal: (kind: GoalKind, value: Int, target: Int)? = p.goal.map { g in
            switch g.kind { case .pages: (g.kind, pages, g.value); case .adhkar: (g.kind, items, g.value); default: (g.kind, virtues.hasanat, g.value) }
        }
        let target = personal?.kind == .hasanat ? personal!.target : max(total(all + full), virtues.hasanat)

        let current = p.prayerLog && !excused ? DayEngine.currentPrayer(now, times, nextFajr: nextFajr) : nil
        var d = DayProgress()
        d.morningLeft = state.left(.morning, day); d.eveningLeft = state.left(.evening, day); d.sleepLeft = state.left(.sleep, day)
        d.wirdLeft = due
        d.qadaLeft = state.log.excusedNow(day) ? 0 : state.qadaLeft(day)
        if let current {
            if state.log.status(day, current) == nil { d.duePrayer = current }
            else if state.log.prayed(day, current), let adhan = times.time(current),
                    now < adhan.addingTimeInterval(TimeInterval((p.window(PrayerEvent(prayer: current, time: adhan)) + 20) * 60)),
                    !state.afterDone.contains("\(day):\(current.rawValue)") {
                d.afterPrayer = current
                d.afterLeft = state.afterLeft(current, day)
            }
        }
        if p.prayerLog && !excused {
            d.unrecordedEarlier = Prayer.daily.filter { q in
                guard q != current, state.log.status(day, q) == nil, let end = DayEngine.windowEnd(q, times, nextFajr: nextFajr) else { return false }
                return now > end
            }.count
        }
        let next: NextStep, moment: AdhkarCategory
        if let fajr = times.time(.fajr), let asr = times.time(.asr), let isha = times.time(.isha) {
            next = DayEngine.next(now, fajr: fajr, asr: asr, isha: isha, d)
            moment = DayEngine.adhkarOfTheMoment(now, fajr: fajr, asr: asr)
        } else {
            next = NextStep(due > 0 ? .wird : .done, due)
            moment = d.morningLeft > 0 ? .morning : .evening
        }
        return DaySummary(day: day, prayed: p.prayerLog ? state.log.prayedCount(day) : 0, pages: pages, goal: goal, morningLeft: d.morningLeft, eveningLeft: d.eveningLeft, adhkarItems: items, personal: personal,
                          adhkarNow: moment, virtues: virtues,
                          sources: HasanatSources(quran: total(readings), adhkar: total(adhkar), prayers: total(prayers)), target: target, next: next)
    }
}
