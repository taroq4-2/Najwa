import Foundation

/// A child's record carried between two phones (both parents, home and the mosque, Android and iPhone),
/// and the teacher's view of a whole circle. Nothing goes through a server: the record travels as a file.
public enum TahfizCircle {
    /// Two copies of the same child's record joined into one: every session kept once, each page from the copy
    /// with more sessions behind it (the later review on a tie), each ayah with the higher count of slips.
    public static func merge(_ mine: Student, _ theirs: Student) -> Student {
        var seen = Set<String>()
        let sessions = (mine.sessions + theirs.sessions).filter { seen.insert("\($0)").inserted }.sorted { $0.date < $1.date }
        var pages = mine.pages
        for (page, b) in theirs.pages {
            guard let a = pages[page] else { pages[page] = b; continue }
            pages[page] = a.sessions != b.sessions ? (a.sessions > b.sessions ? a : b) : (b.due > a.due ? b : a)
        }
        var slips = mine.slips
        for (k, v) in theirs.slips { slips[k] = max(slips[k] ?? 0, v) }
        var m = mine
        m.pages = pages; m.slips = slips.filter { $0.value > 0 }; m.sessions = sessions
        m.started = [mine.started, theirs.started].compactMap { $0 }.min()
        return m
    }

    public struct Row: Sendable { public let student: Student; public let due: Int; public let overdueDays: Int; public let wantsNew: Bool }
    /// The circle for today: the children with the oldest reviews waiting first, then those with the most due.
    public static func today(_ students: [Student], _ today: CivilDate) -> [Row] {
        students.map { s in
            let due = s.due(today)
            let oldest = due.compactMap { s.pages[$0]?.due }.min()
            return Row(student: s, due: due.count, overdueDays: oldest.map { today.epochDay - $0.epochDay } ?? 0, wantsNew: s.wantsNew(today))
        }.sorted { a, b in
            if a.overdueDays != b.overdueDays { return a.overdueDays > b.overdueDays }
            if a.due != b.due { return a.due > b.due }
            return a.student.name < b.student.name
        }
    }

    public struct Week: Sendable { public let name: String; public let newPages, reviews, links: Int; public let average: Int?; public let memorized, days: Int }
    public static func week(_ students: [Student], _ today: CivilDate) -> [Week] {
        students.map { s in
            let w = s.sessions.filter { $0.date >= today.adding(days: -6) && $0.date <= today }
            let avg = w.isEmpty ? nil : Int((Double(w.map(\.score).reduce(0, +)) / Double(w.count)).rounded())
            return Week(name: s.name, newPages: w.filter { $0.kind == .new && $0.score >= Tahfiz.pass }.count, reviews: w.filter { $0.kind == .review }.count,
                        links: w.filter { $0.kind == .links }.count, average: avg, memorized: s.memorized, days: Set(w.map(\.date)).count)
        }.sorted { ($0.newPages * 3 + $0.reviews + $0.links) > ($1.newPages * 3 + $1.reviews + $1.links) }
    }

    // MARK: The shared file, the same on Android and iPhone

    public static let kind = "najwa-hifz"
    private static func date(_ s: String) -> CivilDate? {
        let p = s.split(separator: "-").compactMap { Int($0) }
        guard p.count == 3, (1...12).contains(p[1]), (1...31).contains(p[2]) else { return nil }
        return CivilDate(year: p[0], month: p[1], day: p[2])
    }
    public static func export(_ s: Student) -> Data {
        var pages: [String: Any] = [:]
        for (k, p) in s.pages { pages[String(k)] = [p.rung, p.due.description, p.sessions, p.lastScore] as [Any] }
        var slips: [String: Any] = [:]
        for (k, v) in s.slips { slips[String(k)] = v }
        let student: [String: Any] = [
            "id": s.id, "name": s.name, "color": s.color, "direction": s.direction == .fromNas ? "FROM_NAS" : "FROM_FATIHAH",
            "newPerWeek": s.newPerWeek, "promise": s.promise, "promiseAt": s.promiseAt, "started": s.started?.description ?? "",
            "pages": pages, "slips": slips,
            "sessions": s.sessions.map { [$0.date.description, $0.page, $0.kind.rawValue, $0.score, $0.ayat, $0.slips, $0.prompts, $0.seconds] as [Any] }]
        return (try? JSONSerialization.data(withJSONObject: ["kind": kind, "version": 1, "student": student], options: [.sortedKeys])) ?? Data()
    }
    /// The child in a shared file, or nil when the file is not one.
    public static func read(_ data: Data) -> Student? {
        guard data.count < 4_000_000, let o = try? JSONSerialization.jsonObject(with: data) as? [String: Any], o["kind"] as? String == kind,
              let j = o["student"] as? [String: Any], let id = j["id"] as? String, let name = j["name"] as? String else { return nil }
        var s = Student(id: id, name: name, color: j["color"] as? Int ?? 0, direction: j["direction"] as? String == "FROM_FATIHAH" ? .fromFatihah : .fromNas,
                        newPerWeek: j["newPerWeek"] as? Int ?? 3)
        s.promise = j["promise"] as? String ?? ""; s.promiseAt = j["promiseAt"] as? Int ?? 0
        s.started = (j["started"] as? String).flatMap(date)
        for (k, v) in j["pages"] as? [String: Any] ?? [:] {
            guard let page = Int(k), let a = v as? [Any], a.count == 4, let rung = a[0] as? Int, let due = (a[1] as? String).flatMap(date),
                  let n = a[2] as? Int, let last = a[3] as? Int else { continue }
            s.pages[page] = PageProgress(rung: rung, due: due, sessions: n, lastScore: last)
        }
        for (k, v) in j["slips"] as? [String: Any] ?? [:] { if let i = Int(k), let n = v as? Int { s.slips[i] = n } }
        s.sessions = (j["sessions"] as? [Any] ?? []).compactMap { v in
            guard let a = v as? [Any], a.count == 8, let d = (a[0] as? String).flatMap(date), let page = a[1] as? Int,
                  let kind = (a[2] as? String).flatMap(SessionKind.init(rawValue:)), let score = a[3] as? Int, let ayat = a[4] as? Int,
                  let sl = a[5] as? Int, let pr = a[6] as? Int, let sec = a[7] as? Int else { return nil }
            return TahfizSession(date: d, page: page, kind: kind, score: score, ayat: ayat, slips: sl, prompts: pr, seconds: sec)
        }
        let clean = s.sanitized()
        return clean.name.isEmpty ? nil : clean
    }
}
