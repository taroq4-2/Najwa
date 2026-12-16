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

public enum SessionKind: String, Codable, Sendable { case new = "NEW", review = "REVIEW" }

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
        s.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        s.color = min(max(color, 0), 7); s.newPerWeek = min(max(newPerWeek, 1), 7); s.promiseAt = min(max(promiseAt, 0), Tahfiz.pages)
        s.pages = pages.filter { (1...Tahfiz.pages).contains($0.key) }.mapValues { var p = $0; p.rung = min(max(p.rung, 0), Tahfiz.top); return p }
        s.promise = String(promise.prefix(80)); s.sessions = Array(sessions.suffix(400))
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
