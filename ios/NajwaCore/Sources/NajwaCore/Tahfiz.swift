import Foundation

/// "Halaqat al-Bayt": a parent follows a child's memorization page by page. The child recites with the page veiled;
/// the parent marks each ayah (clean, a hesitation, a prompt, missed). Each session moves the page up or down a ladder
/// of mastery, schedules its next review, and remembers the exact ayat where the child slips, so the next session
/// starts with them. Everything stays on the phone. The same rules as Android's Tahfiz.kt.
public enum Tahfiz {
    public static let pages = 604
    /// Days until the next review, by rung of the ladder (rung 0: not memorized yet).
    public static let intervals = [0, 1, 2, 4, 7, 14, 30, 60]
    public static let top = 7
    public static let memorized = 1, mastered = 5
    public static let pass = 80, excellent = 95
}

public enum TahfizDirection: String, Codable, Sendable, CaseIterable { case fromNas = "FROM_NAS", fromFatihah = "FROM_FATIHAH" }

public enum AyahMark: String, Codable, Sendable, CaseIterable {
    case clean = "CLEAN", hesitation = "HESITATION", prompted = "PROMPTED", missed = "MISSED"
    public var weight: Double { switch self { case .clean: 1; case .hesitation: 0.75; case .prompted: 0.4; case .missed: 0 } }
}

/// A new page, a page reviewed, or a round of ayah links across what is memorized.
public enum SessionKind: String, Codable, Sendable { case new = "NEW", review = "REVIEW", links = "LINKS" }

public struct PageProgress: Codable, Equatable, Sendable {
    public var rung: Int, due: CivilDate, sessions: Int, lastScore: Int
    public var memorized: Bool { rung >= Tahfiz.memorized }
    public var mastered: Bool { rung >= Tahfiz.mastered }
}

public struct TahfizSession: Codable, Equatable, Sendable {
    public var date: CivilDate, page: Int, kind: SessionKind, score: Int, ayat: Int, slips: Int, prompts: Int, seconds: Int
}

/// One child. `slips` counts, per ayah (index in the whole mushaf), the sessions in which it was not clean.
public struct Student: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var name: String
    public var color = 0
    public var direction: TahfizDirection = .fromNas
    /// New pages to add in a week (1–7); reviews come on top.
    public var newPerWeek = 3
    public var pages: [Int: PageProgress] = [:]
    public var slips: [Int: Int] = [:]
    public var sessions: [TahfizSession] = []
    public var promise = ""
    public var promiseAt = 0
    public var started: CivilDate?
    public init(id: String, name: String, color: Int = 0, direction: TahfizDirection = .fromNas, newPerWeek: Int = 3) {
        self.id = id; self.name = name; self.color = color; self.direction = direction; self.newPerWeek = newPerWeek
    }

    /// Values from a file brought back inside what the app offers.
    public func sanitized() -> Student {
        var s = self
        s.name = String(Mosque.clean(name).prefix(40))
        s.color = min(max(color, 0), 7); s.newPerWeek = min(max(newPerWeek, 1), 7); s.promiseAt = min(max(promiseAt, 0), Tahfiz.pages)
        func c(_ v: Int, _ top: Int) -> Int { min(max(v, 0), top) }
        // The id names the recordings' folder: letters, digits and hyphens only.
        s.id = String(id.unicodeScalars.filter { $0.isASCII && ($0.properties.isAlphabetic || $0.properties.numericType != nil || $0 == "-") }.prefix(64).map(Character.init))
        if s.id.isEmpty { s.id = "child" }
        s.pages = pages.filter { (1...Tahfiz.pages).contains($0.key) && $0.value.due.isReal }.mapValues { var p = $0; p.rung = c(p.rung, Tahfiz.top); p.sessions = c(p.sessions, 10_000); p.lastScore = c(p.lastScore, 100); return p }
        s.slips = slips.filter { (0..<6236).contains($0.key) && $0.value > 0 }.mapValues { min($0, 10_000) }
        s.started = started.flatMap { $0.isReal ? $0 : nil }
        s.promise = String(Mosque.clean(promise).prefix(80))
        s.sessions = Array(sessions.filter { $0.date.isReal && (1...Tahfiz.pages).contains($0.page) }.suffix(400)).map {
            var t = $0
            t.score = c(t.score, 100); t.ayat = c(t.ayat, 6236); t.slips = c(t.slips, 6236); t.prompts = c(t.prompts, 6236); t.seconds = c(t.seconds, 86_400)
            return t
        }
        return s
    }
    public func path() -> [Int] { direction == .fromNas ? Array((1...Tahfiz.pages).reversed()) : Array(1...Tahfiz.pages) }
    public var memorized: Int { pages.values.filter(\.memorized).count }
    public var mastered: Int { pages.values.filter(\.mastered).count }
    public func nextNew() -> Int? { path().first { pages[$0]?.memorized != true } }
    /// Memorized pages due on `today`, most overdue first, then the weakest.
    public func due(_ today: CivilDate) -> [Int] {
        pages.filter { $0.value.memorized && $0.value.due <= today }
            .sorted { ($0.value.due, $0.value.rung, $0.key) < ($1.value.due, $1.value.rung, $1.key) }.map(\.key)
    }
    public func streak(_ today: CivilDate) -> Int {
        let days = Set(sessions.map(\.date))
        var d = days.contains(today) ? today : today.adding(days: -1)
        var n = 0
        while days.contains(d) && n < 1000 { n += 1; d = d.adding(days: -1) }
        return n
    }
    public func newThisWeek(_ today: CivilDate) -> Int { sessions.filter { $0.kind == .new && $0.score >= Tahfiz.pass && $0.date >= today.adding(days: -6) }.count }
    public func wantsNew(_ today: CivilDate) -> Bool { newThisWeek(today) < newPerWeek && nextNew() != nil }
    public func weakest(_ verses: [Int], limit: Int = 3) -> [Int] {
        Array(verses.filter { (slips[$0] ?? 0) > 0 }.sorted { (slips[$0] ?? 0, -$0) > (slips[$1] ?? 0, -$1) }.prefix(limit))
    }
    /// The longest run of days in a row with a session, ever.
    public func bestStreak() -> Int {
        var best = 0, run = 0, last: CivilDate?
        for d in Set(sessions.map(\.date)).sorted() {
            run = last.map { $0.adding(days: 1) == d } == true ? run + 1 : 1
            best = max(best, run); last = d
        }
        return best
    }
    /// New pages a week at the pace of the last four weeks; the parent's plan until there is a pace to speak of.
    public func pace(_ today: CivilDate) -> Double {
        let recent = sessions.filter { $0.kind == .new && $0.score >= Tahfiz.pass && $0.date >= today.adding(days: -27) }
        let since = started.map { today.epochDay - $0.epochDay + 1 } ?? 0
        if recent.count < 2 || since < 7 { return Double(newPerWeek) }
        return Double(recent.count) * 7 / Double(min(28, since))
    }
    /// When `left` more pages will be memorized at this pace, or nil when nothing is left.
    public func finishBy(_ today: CivilDate, left: Int) -> CivilDate? {
        guard left > 0 else { return nil }
        let weekly = max(pace(today), 0.25)
        return today.adding(days: Int((Double(left) * 7 / weekly).rounded(.up)))
    }
    /// The best score of each of the last `days` days, oldest first; nil on a day with no session.
    public func calendar(_ today: CivilDate, days: Int = 28) -> [Int?] {
        (0..<days).reversed().map { back in
            let d = today.adding(days: -back)
            return sessions.filter { $0.date == d }.map(\.score).max()
        }
    }
    /// A round of ayah links, marked join by join (keyed by the answer's mushaf index). Pages keep their place on the
    /// ladder; the slips move: a join missed is counted, a join now clean takes one count away.
    public func reciteLinks(_ marks: [Int: AyahMark], page: Int, today: CivilDate, seconds: Int = 0) -> Student {
        guard (1...Tahfiz.pages).contains(page), !marks.isEmpty else { return self }
        var s = self
        for (verse, mark) in marks {
            if mark != .clean { s.slips[verse, default: 0] += 1 }
            else if let n = s.slips[verse] { s.slips[verse] = n <= 1 ? nil : n - 1 }
        }
        s.sessions = Array((sessions + [TahfizSession(date: today, page: page, kind: .links, score: TahfizScore.of(Array(marks.values)), ayat: marks.count,
            slips: marks.values.filter { $0 == .missed || $0 == .hesitation }.count, prompts: marks.values.filter { $0 == .prompted }.count, seconds: max(seconds, 0))]).suffix(400))
        if s.started == nil { s.started = today }
        return s
    }
    /// Whether a round of links makes sense: two memorized pages at least.
    public var canLink: Bool { memorized >= 2 }
    public func linkedToday(_ today: CivilDate) -> Bool { sessions.contains { $0.kind == .links && $0.date == today } }

    /// One recitation of `page`, marked ayah by ayah (keyed by mushaf index).
    public func recite(_ page: Int, _ marks: [Int: AyahMark], today: CivilDate, seconds: Int = 0) -> Student {
        guard (1...Tahfiz.pages).contains(page), !marks.isEmpty else { return self }
        let score = TahfizScore.of(Array(marks.values))
        let before = pages[page]
        let kind: SessionKind = before?.memorized == true ? .review : .new
        let rung = TahfizScore.nextRung(before?.rung ?? 0, score)
        let due = today.adding(days: rung == 0 ? 1 : Tahfiz.intervals[rung])
        var s = self
        s.pages[page] = PageProgress(rung: rung, due: due, sessions: (before?.sessions ?? 0) + 1, lastScore: score)
        for (verse, mark) in marks where mark != .clean { s.slips[verse, default: 0] += 1 }
        s.sessions = Array((sessions + [TahfizSession(date: today, page: page, kind: kind, score: score, ayat: marks.count,
            slips: marks.values.filter { $0 == .missed || $0 == .hesitation }.count, prompts: marks.values.filter { $0 == .prompted }.count, seconds: max(seconds, 0))]).suffix(400))
        if s.started == nil { s.started = today }
        return s
    }
}

/// "Wasl al-Ayat": the parent reads out the end of one memorized ayah and the child carries on with the next.
public struct LinkQuestion: Equatable, Hashable, Sendable { public var cue: Int, answer: Int
    public init(cue: Int, answer: Int) { self.cue = cue; self.answer = answer } }

public enum TahfizLinks {
    public static let count = 5
    /// Up to `count` joins inside the memorized pages: the ayat this child slips on first, then joins at random.
    /// `versesOf` gives the verse indexes of a page, `surahOf` a verse's surah (a join never crosses a surah).
    public static func pick<R: RandomNumberGenerator>(_ s: Student, versesOf: (Int) -> Range<Int>, surahOf: (Int) -> Int, count: Int = count, using random: inout R) -> [LinkQuestion] {
        let joins = s.pages.filter { $0.value.memorized }.keys.sorted().flatMap { page -> [LinkQuestion] in
            let v = Array(versesOf(page))
            return zip(v, v.dropFirst()).filter { surahOf($0.0) == surahOf($0.1) }.map { LinkQuestion(cue: $0.0, answer: $0.1) }
        }
        guard !joins.isEmpty else { return [] }
        let weak = Array(joins.filter { (s.slips[$0.answer] ?? 0) > 0 }.sorted { (s.slips[$0.answer] ?? 0) > (s.slips[$1.answer] ?? 0) }.prefix((count + 1) / 2))
        let rest = joins.filter { !weak.contains($0) }.shuffled(using: &random)
        return Array((weak + rest).prefix(count)).shuffled(using: &random)
    }
    public static func pick(_ s: Student, versesOf: (Int) -> Range<Int>, surahOf: (Int) -> Int, count: Int = count) -> [LinkQuestion] {
        var g = SystemRandomNumberGenerator()
        return pick(s, versesOf: versesOf, surahOf: surahOf, count: count, using: &g)
    }
}

/// What a child has reached that deserves a word from the parent. `value` is the surah, the juz or the count.
public enum MilestoneKind: String, Sendable { case firstPage, surah, juz, pages50, half, khatm, streak7, streak30, excellent10 }
public struct Milestone: Equatable, Hashable, Sendable { public var kind: MilestoneKind, value: Int
    public init(_ kind: MilestoneKind, _ value: Int = 0) { self.kind = kind; self.value = value } }

public enum TahfizMilestones {
    /// Every milestone reached, in the order a child usually meets them. `juzPages` and `surahPages` are page ranges.
    public static func of(_ s: Student, juzPages: [ClosedRange<Int>], surahPages: [ClosedRange<Int>]) -> [Milestone] {
        let held = Set(s.pages.filter { $0.value.memorized }.keys)
        var out: [Milestone] = []
        if !held.isEmpty { out.append(Milestone(.firstPage)) }
        let surahs = surahPages.enumerated().filter { $0.element.allSatisfy(held.contains) }.map { $0.offset + 1 }
        let juzs = juzPages.enumerated().filter { $0.element.allSatisfy(held.contains) }.map { $0.offset + 1 }
        out += (s.direction == .fromNas ? surahs.reversed() : surahs).map { Milestone(.surah, $0) }
        out += (s.direction == .fromNas ? juzs.reversed() : juzs).map { Milestone(.juz, $0) }
        if held.count >= 50 { out.append(Milestone(.pages50, 50)) }
        if held.count >= Tahfiz.pages / 2 { out.append(Milestone(.half)) }
        if held.count >= Tahfiz.pages { out.append(Milestone(.khatm)) }
        let best = s.bestStreak()
        if best >= 7 { out.append(Milestone(.streak7, 7)) }
        if best >= 30 { out.append(Milestone(.streak30, 30)) }
        if s.sessions.filter({ $0.score >= Tahfiz.excellent }).count >= 10 { out.append(Milestone(.excellent10, 10)) }
        return out
    }
    /// What `after` has that `before` had not: the milestones a session just earned.
    public static func earned(_ before: Student, _ after: Student, juzPages: [ClosedRange<Int>], surahPages: [ClosedRange<Int>]) -> [Milestone] {
        let had = Set(of(before, juzPages: juzPages, surahPages: surahPages))
        return of(after, juzPages: juzPages, surahPages: surahPages).filter { !had.contains($0) }
    }
}

public enum TahfizScore {
    public static func of(_ marks: [AyahMark]) -> Int { marks.isEmpty ? 0 : Int((100 * marks.reduce(0) { $0 + $1.weight } / Double(marks.count)).rounded()) }
    public static func nextRung(_ rung: Int, _ score: Int) -> Int {
        let next: Int
        if score >= Tahfiz.excellent { next = rung + (rung == 0 ? 2 : 1) }
        else if score >= Tahfiz.pass { next = rung + 1 }
        else if rung == 0 { next = 0 }
        else { next = max(1, rung - 1) }
        return min(max(next, 0), Tahfiz.top)
    }
    public enum Grade: String, Sendable { case excellent = "excellent", veryGood = "very_good", good = "good", again = "again" }
    public static func grade(_ score: Int) -> Grade { score >= Tahfiz.excellent ? .excellent : score >= 88 ? .veryGood : score >= Tahfiz.pass ? .good : .again }
}
