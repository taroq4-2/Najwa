import Foundation

/// Adhkar progress of one category on one worship day.
public struct AdhkarProgress: Codable, Equatable, Sendable {
    public var date = ""
    public var remaining: [Int] = []
    public var session = 0
}

public struct TasbeehState: Codable, Equatable, Sendable {
    public var phrase = 0, target = 33, count = 0, total = 0, rounds = 0, step = 0
    public var sequence = false
    public var days: [String: Int] = [:]
    /// After-prayer tasbeeh: 33, 33 and 34 (Muslim).
    public static let steps: [(phrase: Int, target: Int)] = [(0, 33), (1, 33), (2, 34)]
    public var currentPhrase: Int { sequence ? Self.steps[min(step, 2)].phrase : phrase }
    public var currentTarget: Int { sequence ? Self.steps[min(step, 2)].target : target }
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
    public struct UndoPoint: Codable, Equatable, Sendable { public var id: String, page: Int, khatmas: Int, count: Int }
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
    public var qadaPerDay = 0
    public var qadaDays: [String: Int] = [:]
    public var sequence = 0
    public init() {}

    // MARK: Adhkar

    public func remaining(_ category: AdhkarCategory, _ day: CivilDate) -> [Int] {
        let items = Adhkar.items(category)
        if let p = adhkar[category.rawValue], p.date == day.description, p.remaining.count == items.count { return p.remaining }
        return items.map(\.count)
    }
    public func left(_ category: AdhkarCategory, _ day: CivilDate) -> Int { remaining(category, day).filter { $0 > 0 }.count }
    public func done(_ category: AdhkarCategory, _ day: CivilDate) -> Int { remaining(category, day).filter { $0 == 0 }.count }
    public mutating func setRemaining(_ category: AdhkarCategory, _ values: [Int], _ day: CivilDate, current: Prayer? = nil) {
        var p = adhkar[category.rawValue] ?? AdhkarProgress()
        if p.date != day.description { p = AdhkarProgress(date: day.description, remaining: values, session: 0) }
        p.remaining = values
        adhkar[category.rawValue] = p
        let prefix = "a:\(category.rawValue):\(p.session):"
        var today = (records[day.description] ?? []).filter { !$0.id.hasPrefix(prefix) }
        today += WorshipRecorder.adhkar(category, values, session: p.session)
        put(today, day)
        if values.allSatisfy({ $0 == 0 }) {
            var done = adhkarDone[category.rawValue] ?? []
            done.insert(day.description)
            adhkarDone[category.rawValue] = done.filter { $0 > day.adding(days: -400).description }
            if category == .after, let current { afterDone.insert("\(day):\(current.rawValue)") }
        }
    }
    public mutating func restart(_ category: AdhkarCategory, _ day: CivilDate) {
        var p = adhkar[category.rawValue] ?? AdhkarProgress(date: day.description)
        p.date = day.description
        p.session += 1
        p.remaining = Adhkar.items(category).map(\.count)
        adhkar[category.rawValue] = p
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
    @discardableResult public mutating func tapTasbeeh(_ day: CivilDate) -> Tap {
        let target = tasbeeh.currentTarget, phrase = tasbeeh.phrase, wasSequence = tasbeeh.sequence
        tasbeeh.count += 1
        tasbeeh.total += 1
        tasbeeh.days[day.description, default: 0] += 1
        tasbeeh.days = tasbeeh.days.filter { $0.key > day.adding(days: -60).description }
        guard target > 0, tasbeeh.count >= target else { return .counted }
        tasbeeh.count = 0
        if wasSequence {
            if tasbeeh.step < 2 { tasbeeh.step += 1; return .round }
            tasbeeh.step = 0
            tasbeeh.rounds += 1
            return .sequence
        }
        tasbeeh.rounds += 1
        let action: String? = phrase == 0 ? Act.tasbih : phrase == 5 ? Act.tasbihBihamdihi : phrase == 6 ? Act.salawat : nil
        if let action { put((records[day.description] ?? []) + [WorshipRecord(newId("t:"), action, target, .day)], day) }
        return .round
    }
    public mutating func undoTasbeeh(_ day: CivilDate) {
        guard tasbeeh.count > 0 else { return }
        tasbeeh.count -= 1
        tasbeeh.total = max(tasbeeh.total - 1, 0)
        tasbeeh.days[day.description] = max((tasbeeh.days[day.description] ?? 0) - 1, 0)
    }

    // MARK: Quran

    public func pagesToday(_ day: CivilDate) -> Int { quran.days[day.description] ?? 0 }
    /// Today's goal: with a dated plan, the pages needed to finish on time.
    public func goal(_ day: CivilDate) -> Int {
        guard let raw = quran.planEnd, let end = CivilDate(iso: raw), end >= day else { return min(max(quran.goal, 1), 120) }
        let left = max(Mushaf.pages - max(quran.page - pagesToday(day), 0), 1)
        let days = max(end.epochDay - day.epochDay + 1, 1)
        return min(max((left + days - 1) / days, 1), 120)
    }
    public mutating func setPlan(days: Int, from day: CivilDate) { quran.planEnd = day.adding(days: min(max(days, 1), 365) - 1).description }
    public mutating func setGoal(_ pages: Int) { quran.planEnd = nil; quran.goal = min(max(pages, 1), 120) }
    public func finishDate(_ day: CivilDate) -> CivilDate {
        if let raw = quran.planEnd, let end = CivilDate(iso: raw), end >= day { return end }
        let g = goal(day), remaining = Mushaf.pages - quran.page, left = max(g - pagesToday(day), 0)
        return remaining <= left ? day : day.adding(days: (remaining - left + g - 1) / g)
    }
    public func readPages(_ day: CivilDate) -> Set<Int> {
        Set((records[day.description] ?? []).filter { $0.action == WorshipRecord.range && $0.count == 1 }.map(\.from))
    }
    /// Pages read outside the reader; passing the last page completes a khatma.
    @discardableResult public mutating func addPages(_ count: Int, _ day: CivilDate) -> Bool {
        guard count > 0 else { return false }
        let before = (quran.page, quran.khatmas), from = quran.page + 1
        var page = quran.page + count, completed = false
        if page >= Mushaf.pages { page -= Mushaf.pages; quran.khatmas += 1; quran.planEnd = nil; completed = true }
        quran.page = min(max(page, 0), Mushaf.pages - 1)
        recordRange(from, count, day, before)
        return completed
    }
    /// One page confirmed in the reader. Re-reading an earlier page counts without moving the position back.
    @discardableResult public mutating func readPage(_ page: Int, _ day: CivilDate) -> Bool {
        let before = (quran.page, quran.khatmas)
        var completed = false
        if page >= Mushaf.pages { quran.page = 0; quran.khatmas += 1; quran.planEnd = nil; completed = true }
        else if page > quran.page { quran.page = page }
        recordRange(page, 1, day, before)
        return completed
    }
    private mutating func recordRange(_ from: Int, _ count: Int, _ day: CivilDate, _ before: (Int, Int)) {
        quran.days[day.description, default: 0] += count
        quran.days = quran.days.filter { $0.key > day.adding(days: -400).description }
        let id = newId("q:")
        put((records[day.description] ?? []) + [WorshipRecord(id, WorshipRecord.range, count, .anyTime, from: from)], day)
        quran.undo = QuranState.UndoPoint(id: id, page: before.0, khatmas: before.1, count: count)
    }
    public mutating func undoRead(_ day: CivilDate) {
        guard let u = quran.undo, (records[day.description] ?? []).contains(where: { $0.id == u.id }) else { return }
        quran.page = u.page
        quran.khatmas = u.khatmas
        quran.days[day.description] = max((quran.days[day.description] ?? 0) - u.count, 0)
        put((records[day.description] ?? []).filter { $0.id != u.id }, day)
        quran.undo = nil
    }
    public func quranStreak(_ day: CivilDate) -> Int { Self.streak(Set(quran.days.filter { $0.value > 0 }.keys), day) }

    // MARK: Prayers

    public mutating func setPrayer(_ day: CivilDate, _ prayer: Prayer, _ status: PrayerStatus?) { log.set(day, prayer, status) }
    public mutating func changeQada(_ delta: Int, _ day: CivilDate) {
        let before = log.qada
        log.qada = min(max(log.qada + delta, 0), 100_000)
        qadaDays[day.description] = max((qadaDays[day.description] ?? 0) + (before - log.qada), 0)
    }
    public func qadaLeft(_ day: CivilDate) -> Int {
        qadaPerDay == 0 ? 0 : min(max(qadaPerDay - (qadaDays[day.description] ?? 0), 0), log.qada)
    }

    private mutating func newId(_ prefix: String) -> String { sequence += 1; return "\(prefix)\(sequence)" }
    private mutating func put(_ list: [WorshipRecord], _ day: CivilDate) {
        records[day.description] = list.isEmpty ? nil : list
        records = records.filter { $0.key > day.adding(days: -400).description }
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
    public static func load() -> WorshipState {
        lock.lock(); defer { lock.unlock() }
        return read()
    }
    private static func read() -> WorshipState {
        guard let data = try? Data(contentsOf: url) else { return WorshipState() }
        return (try? JSONDecoder().decode(WorshipState.self, from: data)) ?? WorshipState()
    }
    @discardableResult public static func mutate<T>(_ change: (inout WorshipState) -> T) -> (WorshipState, T) {
        lock.lock(); defer { lock.unlock() }
        var state = read()
        let result = change(&state)
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
        return (state, result)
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
    public let adhkarNow: AdhkarCategory
    public let virtues: DayVirtues
    public let sources: HasanatSources
    /// Hoped-for hasanat if the portion, the day's adhkar and the prayers are completed (or the personal goal).
    public let target: Int
    public let next: NextStep
    public var hasanat: Int { virtues.hasanat }
    public var progress: Double { target <= 0 ? 1 : min(Double(hasanat) / Double(target), 1) }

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
        let prayers = p.prayerLog ? WorshipRecorder.prayers(state.log, day) : []
        let all = readings + adhkar + prayers
        let virtues = WorshipEngine.evaluate(all)
        func total(_ list: [WorshipRecord]) -> Int { WorshipEngine.evaluate(list).hasanat }
        let goal = state.goal(day), pages = state.pagesToday(day)
        // The day completed: the portion, the morning, evening and sleep adhkar, and the prayers not marked missed.
        func tail(_ id: String) -> String { let f = id.split(separator: ":"); return f.count > 3 ? "\(f[1]):" + f[3...].joined(separator: ":") : id }
        let have = Set(adhkar.map { tail($0.id) })
        var full = [AdhkarCategory.morning, .evening, .sleep].flatMap { WorshipRecorder.adhkar($0, Adhkar.items($0).map { _ in 0 }, session: 0) }
            .filter { !have.contains(tail($0.id)) }
        if p.prayerLog { full += Prayer.daily.filter { state.log.status(day, $0) != .missed }.map { WorshipRecorder.fatihah($0, day) } }
        let due = max(goal - pages, 0)
        if due > 0, let m = mushaf { full.append(WorshipRecord("q:due", Act.letter, m.letters(from: state.quran.page + 1, count: due), .anyTime)) }
        let target = p.hasanatGoal > 0 ? p.hasanatGoal : max(total(all + full), virtues.hasanat)

        let current = p.prayerLog ? DayEngine.currentPrayer(now, times, nextFajr: nextFajr) : nil
        var d = DayProgress()
        d.morningLeft = state.left(.morning, day); d.eveningLeft = state.left(.evening, day); d.sleepLeft = state.left(.sleep, day)
        d.wirdLeft = due
        d.qadaLeft = state.qadaLeft(day)
        if let current {
            if state.log.status(day, current) == nil { d.duePrayer = current }
            else if state.log.prayed(day, current), let adhan = times.time(current),
                    now < adhan.addingTimeInterval(TimeInterval((p.window(PrayerEvent(prayer: current, time: adhan)) + 20) * 60)),
                    !state.afterDone.contains("\(day):\(current.rawValue)") {
                d.afterPrayer = current
                d.afterLeft = max(state.left(.after, day), 0) == 0 ? Adhkar.afterPrayer.count : state.left(.after, day)
            }
        }
        if p.prayerLog {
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
        return DaySummary(day: day, prayed: state.log.prayedCount(day), pages: pages, goal: goal, morningLeft: d.morningLeft, eveningLeft: d.eveningLeft,
                          adhkarNow: moment, virtues: virtues,
                          sources: HasanatSources(quran: total(readings), adhkar: total(adhkar), prayers: total(prayers)), target: target, next: next)
    }
}
