import Foundation

// «بصيرة»: learning one's religion by doors, branches and short lessons. Every statement carries where it comes from.

/// Where a statement comes from: a verse, a hadith by its number, or a book.
public enum LearnRef: Hashable, Sendable {
    case verse(sura: Int, from: Int, to: Int)
    case hadith(book: String, number: Int)
    /// An item of the lesson's own list of books.
    case source(Int)

    /// "4:103", "4:103-105", "4:103/14-20" (a part of it), "muslim:8", "s0".
    public init?(_ text: String) {
        if text.hasPrefix("s"), let n = Int(text.dropFirst()), n >= 0 { self = .source(n); return }
        let p = text.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        guard p.count == 2 else { return nil }
        if let s = Int(p[0]) {
            let v = p[1].split(separator: "/")[0].split(separator: "-").compactMap { Int($0) }
            guard (1...114).contains(s), let a = v.first, a >= 1, v.count <= 2, v.last! >= a else { return nil }
            self = .verse(sura: s, from: a, to: v.last!)
        } else {
            guard HadithBook.names[p[0]] != nil, let n = Int(p[1]), n > 0 else { return nil }
            self = .hadith(book: p[0], number: n)
        }
    }
}
/// The six books, as they are cited.
public enum HadithBook {
    public static let names = ["bukhari": "صحيح البخاري", "muslim": "صحيح مسلم", "abudawud": "سنن أبي داود", "tirmidhi": "جامع الترمذي", "nasai": "سنن النسائي", "ibnmajah": "سنن ابن ماجه"]
}
/// A book a lesson was learnt from: opened and read, with the page.
public struct LearnBook: Codable, Hashable, Sendable {
    public var book: String, author: String, place: String, url: String?
    public init(book: String, author: String, place: String, url: String? = nil) { self.book = book; self.author = author; self.place = place; self.url = url }
    enum CodingKeys: String, CodingKey { case book = "b", author = "a", place = "w", url = "u" }
    /// Only a secure page is ever opened.
    public var page: URL? { url.flatMap(URL.init(string:)).flatMap { $0.scheme == "https" && $0.host?.isEmpty == false ? $0 : nil } }
}
/// One piece of a lesson: words, points, a verse, or a hadith.
public struct LearnBlock: Codable, Hashable, Sendable {
    public var text: String?, points: [String]?, refs: [String]?
    /// "sura:aya" or "sura:aya-aya", and which of its words ("14-20").
    public var verse: String?, words: String?
    public var hadith: String?, quote: String?, narrator: String?
    /// Words of a Companion or an imam, exactly as their book prints them; `narrator` says whose they are.
    public var saying: String?
    enum CodingKeys: String, CodingKey { case text = "p", points = "l", refs = "r", verse = "v", words = "w", hadith = "h", quote = "x", narrator = "by", saying = "q" }
    public init(text: String? = nil, points: [String]? = nil, refs: [String]? = nil, verse: String? = nil, words: String? = nil, hadith: String? = nil, quote: String? = nil, narrator: String? = nil, saying: String? = nil) {
        self.saying = saying; self.text = text; self.points = points; self.refs = refs; self.verse = verse; self.words = words; self.hadith = hadith; self.quote = quote; self.narrator = narrator
    }
    public var isValid: Bool {
        if let verse { if case .verse? = LearnRef(verse) { return true }; return false }
        if let hadith { if case .hadith? = LearnRef(hadith) { return quote?.isEmpty == false }; return false }
        if saying?.isEmpty == false, narrator?.isEmpty != false { return false }
        return (text?.isEmpty == false || points?.isEmpty == false || saying?.isEmpty == false) && refs?.isEmpty == false && refs!.allSatisfy { LearnRef($0) != nil }
    }
}
public struct Lesson: Codable, Hashable, Sendable, Identifiable {
    public var id: String, title: String
    /// Said to a child, in a line or two.
    public var kid: String
    public var body: [LearnBlock]
    /// One small thing to do today.
    public var act: String
    public var books: [LearnBook]?
    enum CodingKeys: String, CodingKey { case id, title, kid, body, act = "do", books = "src" }
    public init(id: String, title: String, kid: String, body: [LearnBlock], act: String, books: [LearnBook]? = nil) { self.id = id; self.title = title; self.kid = kid; self.body = body; self.act = act; self.books = books }
    public var isValid: Bool { !id.isEmpty && !title.isEmpty && !body.isEmpty && body.allSatisfy(\.isValid) }
    /// Minutes to read it, calmly.
    public var minutes: Int {
        let n = body.reduce(0) { $0 + ($1.text ?? $1.quote ?? $1.saying ?? $1.points?.joined(separator: " ") ?? "").split(separator: " ").count + ($1.verse == nil ? 0 : 18) } + kid.split(separator: " ").count + act.split(separator: " ").count
        return max(1, Int((Double(n) / 130).rounded()))
    }
}
public struct LearnBranch: Codable, Hashable, Sendable, Identifiable {
    public var id: String, title: String, line: String, lessons: [Lesson]
}
public struct LearnDoor: Codable, Hashable, Sendable, Identifiable {
    public var id: String, title: String, line: String, symbol: String, branches: [LearnBranch]
    public var lessons: [Lesson] { branches.flatMap(\.lessons) }
}

/// All the doors, read once from the app's own file.
public struct Library: Sendable {
    public let doors: [LearnDoor]
    /// How scholars graded the hadiths outside the two Sahihs: "tirmidhi:2516" → «صحيح».
    public let grades: [String: String]
    private let places: [String: (door: Int, branch: Int, lesson: Int)]
    /// Lesson ids, in the order of the doors.
    public let order: [String]

    /// Every lesson's words as they are searched, made at the first search: the page asks again at each letter typed.
    private final class Keys: @unchecked Sendable {
        private let lock = NSLock()
        private var kept: [(id: String, title: String, text: String)]?
        func made(_ l: Library) -> [(id: String, title: String, text: String)] {
            lock.lock(); defer { lock.unlock() }
            if let kept { return kept }
            let new = l.order.compactMap(l.lesson).map { x in
                (x.id, Mushaf.searchKey(x.title), Mushaf.searchKey(([x.title, l.branch(of: x.id)?.title ?? "", l.door(of: x.id)?.title ?? "", x.kid] + x.body.map { ($0.text ?? "") + " " + ($0.points ?? []).joined(separator: " ") + " " + ($0.quote ?? "") + " " + ($0.saying ?? "") + " " + ($0.saying == nil ? "" : $0.narrator ?? "") }).joined(separator: " ")))
            }
            kept = new
            return new
        }
    }
    private let keys = Keys()

    private struct File: Codable { var doors: [LearnDoor]; var grades: [String: String]? }
    public init(doors: [LearnDoor], grades: [String: String] = [:]) {
        var seen = Set<String>(), at: [String: (Int, Int, Int)] = [:], order: [String] = []
        self.doors = doors.compactMap { d in
            var d = d
            d.branches = d.branches.compactMap { b in var b = b; b.lessons = b.lessons.filter { $0.isValid && seen.insert($0.id).inserted }; return b.lessons.isEmpty ? nil : b }
            return d.branches.isEmpty ? nil : d
        }
        for (i, d) in self.doors.enumerated() { for (j, b) in d.branches.enumerated() { for (k, l) in b.lessons.enumerated() { at[l.id] = (i, j, k); order.append(l.id) } } }
        self.grades = grades; places = at; self.order = order
    }
    public init?(file: URL) {
        guard let d = Packed.data(file), let f = try? JSONDecoder().decode(File.self, from: d) else { return nil }
        self.init(doors: f.doors, grades: f.grades ?? [:])
        if doors.isEmpty { return nil }
    }
    public func lesson(_ id: String) -> Lesson? { places[id].map { doors[$0.door].branches[$0.branch].lessons[$0.lesson] } }
    public func door(of id: String) -> LearnDoor? { places[id].map { doors[$0.door] } }
    public func branch(of id: String) -> LearnBranch? { places[id].map { doors[$0.door].branches[$0.branch] } }
    /// The lesson after this one, through the branches and then the doors.
    public func after(_ id: String) -> Lesson? { order.firstIndex(of: id).flatMap { order.indices.contains($0 + 1) ? lesson(order[$0 + 1]) : nil } }
    /// What to read next: the first lesson not read after the last one read, else the first not read at all.
    public func next(_ s: LearnState) -> Lesson? {
        if let last = s.last, let i = order.firstIndex(of: last) {
            if s.done[last] == nil { return lesson(last) }
            // Within its own door first: a door begun is finished.
            let rest = order[(i + 1)...] + order[..<i], own = door(of: last)?.id
            if let n = rest.first(where: { s.done[$0] == nil && door(of: $0)?.id == own }) ?? rest.first(where: { s.done[$0] == nil }) { return lesson(n) }
            return nil
        }
        return order.first { s.done[$0] == nil }.flatMap(lesson)
    }
    public func progress(_ door: LearnDoor, _ s: LearnState) -> (done: Int, total: Int) { let l = door.lessons; return (l.count { s.done[$0.id] != nil }, l.count) }

    /// Lessons that hold every word asked for, those with it in their title first.
    public func search(_ query: String, limit: Int = 60) -> [Lesson] {
        let words = Mushaf.searchKey(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        let all = keys.made(self), first = all.filter { k in words.allSatisfy(k.title.holds) }.map(\.id), taken = Set(first)
        let rest = all.filter { k in !taken.contains(k.id) && words.allSatisfy(k.text.holds) }.map(\.id)
        return (first + rest).prefix(limit).compactMap(lesson)
    }
}

/// What the person has read in «بصيرة», kept on the phone.
public struct LearnState: Codable, Equatable, Sendable {
    /// Lessons finished, and the day of each.
    public var done: [String: String] = [:]
    /// Lessons kept to come back to, the latest last.
    public var saved: [String] = []
    /// The lesson last opened.
    public var last: String?
    /// Told to a child: the short words first.
    public var kids = false
    public init() {}
    public func sanitized() -> LearnState {
        var s = self
        func ok(_ id: String) -> Bool { (1...40).contains(id.count) }
        s.done = s.done.filter { ok($0.key) && CivilDate(iso: $0.value) != nil }
        if s.done.count > 2_000 { s.done = Dictionary(uniqueKeysWithValues: s.done.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.suffix(2_000).map { ($0.key, $0.value) }) }
        var seen = Set<String>()
        s.saved = Array(s.saved.filter { ok($0) && seen.insert($0).inserted }.suffix(500))
        if let l = s.last, !ok(l) { s.last = nil }
        return s
    }
    public mutating func finish(_ id: String, _ day: CivilDate) { if done[id] == nil { done[id] = day.description }; last = id }
    public mutating func toggleSaved(_ id: String) { if saved.contains(id) { saved.removeAll { $0 == id } } else { saved.append(id) } }
    public func today(_ day: CivilDate) -> Int { done.values.count { $0 == day.description } }
}
public enum LearnStore {
    private static let key = "najwa.learn.v1"
    public static func load() -> LearnState {
        guard let d = SettingsStore.defaults.data(forKey: key), let s = Tolerant.decode(d, LearnState()) else { return LearnState() }
        return s.sanitized()
    }
    public static func save(_ s: LearnState) { if let d = try? JSONEncoder().encode(s) { SettingsStore.defaults.set(d, forKey: key) } }
    public static func erase() { SettingsStore.defaults.removeObject(forKey: key) }
}

extension Mushaf {
    /// The words of a verse, or of a few verses together, exactly as the mushaf writes them. `words` ("14-20") takes a part of one verse.
    /// The marks of pause that stand alone are not words: they stay beside the word they follow. The sign of a quarter is no part of the verse.
    public func passage(_ place: String, words: String? = nil) -> String? {
        guard case .verse(let s, let a, let b)? = LearnRef(place), surahs.indices.contains(s - 1), b <= surahs[s - 1].verses else { return nil }
        let start = surahs[s - 1].start, lines = (a...b).map { verses[start + $0 - 1].text.replacingOccurrences(of: "\u{06DE} ", with: "") }
        guard let words else { return lines.count == 1 ? lines[0] : zip(a...b, lines).map { "\($1) \u{FD3F}\($0)\u{FD3E}" }.joined(separator: " ") }
        let r = words.split(separator: "-").compactMap { Int($0) }, all = Self.words(of: lines[0])
        guard lines.count == 1, r.count == 2, r[0] >= 1, r[0] <= r[1], r[1] <= all.count else { return nil }
        return all[(r[0] - 1)...(r[1] - 1)].joined(separator: " ")
    }
    static func words(of verse: String) -> [String] {
        verse.split(separator: " ").reduce(into: [String]()) { out, w in
            if !out.isEmpty, !Self.hasLetter(w) || !Self.hasLetter(Substring(out[out.count - 1])) { out[out.count - 1] += " " + w } else { out.append(String(w)) }
        }
    }
    private static func hasLetter(_ w: Substring) -> Bool { w.unicodeScalars.contains { $0.properties.generalCategory == .otherLetter } }
}
