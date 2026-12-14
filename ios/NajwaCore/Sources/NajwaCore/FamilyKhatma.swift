import Foundation

/// A khatma shared by a family or friends: thirty juz among its people. It travels only inside a link that its people send
/// one another; there is no server, so each phone knows what the last link it opened said.
public struct FamilyKhatma: Codable, Equatable, Hashable, Sendable, Identifiable {
    public struct Share: Codable, Equatable, Hashable, Sendable {
        public var name: String, juz: [Int]
        public init(name: String, juz: [Int]) { self.name = name; self.juz = juz }
    }
    public var id: String, name: String
    /// The day it is meant to end, if one was chosen.
    public var end: String?
    public var shares: [Share]
    public var done: Set<Int> = []
    /// Which share is this phone's, and the pages of it read here.
    public var mine: Int?
    public var read: Set<Int> = []

    public init(id: String = String(UUID().uuidString.filter { $0 != "-" }.prefix(12)), name: String, end: String? = nil, shares: [Share], mine: Int? = nil) {
        self.id = id; self.name = name; self.end = end; self.shares = shares; self.mine = mine
    }
    /// The juz in order, as evenly as thirty divide.
    public static func split(_ names: [String]) -> [Share] {
        let n = min(max(names.count, 1), 30)
        var next = 1
        return names.prefix(n).enumerated().map { i, name in
            let size = 30 / n + (i < 30 % n ? 1 : 0)
            defer { next += size }
            return Share(name: name, juz: Array(next..<next + size))
        }
    }

    public var myJuz: [Int] { mine.flatMap { shares.indices.contains($0) ? shares[$0].juz : nil } ?? [] }
    public var myPages: [Int] { Set(myJuz.flatMap { Array(Mushaf.juzPages($0)) }).sorted() }
    /// Pages of this phone's share still to read.
    public var left: [Int] { Set(myJuz.filter { !done.contains($0) }.flatMap { Array(Mushaf.juzPages($0)) }).subtracting(read).sorted() }
    public var complete: Bool { done.count == 30 }
    public func isDone(_ share: Int) -> Bool { shares.indices.contains(share) && shares[share].juz.allSatisfy(done.contains) }

    mutating func mark(_ page: Int) {
        read.insert(page)
        for j in myJuz where Mushaf.juzPages(j).allSatisfy(read.contains) { done.insert(j) }
    }
    mutating func unmark(_ page: Int) {
        guard read.remove(page) != nil else { return }
        for j in myJuz where Mushaf.juzPages(j).contains(page) { done.remove(j) }
    }
    /// A juz finished elsewhere, or reported by someone, set or cleared by hand.
    public mutating func set(_ juz: Int, done on: Bool) {
        guard (1...30).contains(juz) else { return }
        if on { done.insert(juz) } else { done.remove(juz); read.subtract(Mushaf.juzPages(juz)) }
    }
    /// What another phone knows is added to what this one knows; nothing finished is lost.
    public mutating func merge(_ other: FamilyKhatma) {
        guard other.id == id else { return }
        let me = mine.flatMap { shares.indices.contains($0) ? shares[$0] : nil }
        name = other.name; end = other.end; shares = other.shares
        done.formUnion(other.done)
        // The same person, even if the order changed.
        mine = me.flatMap { m in shares.firstIndex(of: m) ?? shares.firstIndex { $0.name == m.name } }
        if mine == nil { read = [] }
    }
    /// Another khatma with the same people, each taking the share after theirs.
    public func nextRound() -> FamilyKhatma {
        let n = shares.count
        return FamilyKhatma(name: name, shares: shares.indices.map { Share(name: shares[$0].name, juz: shares[($0 + 1) % n].juz) }, mine: mine)
    }
    public var isValid: Bool {
        guard (6...40).contains(id.count), id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return false }
        guard !name.isEmpty, name.count <= 60, (1...30).contains(shares.count) else { return false }
        guard shares.allSatisfy({ !$0.name.isEmpty && $0.name.count <= 40 && !$0.juz.isEmpty }) else { return false }
        // Every juz once.
        guard shares.flatMap(\.juz).sorted() == Array(1...30), done.allSatisfy({ (1...30).contains($0) }) else { return false }
        return end == nil || CivilDate(iso: end!) != nil
    }
    /// A file from elsewhere: only what could have been made here.
    public func sanitized() -> FamilyKhatma? {
        var f = self
        f.name = Self.plain(name, 60)
        f.shares = shares.map { Share(name: Self.plain($0.name, 40), juz: $0.juz) }
        if let m = mine, !shares.indices.contains(m) { f.mine = nil }
        f.read = read.filter { (1...Mushaf.pages).contains($0) }
        return f.isValid ? f : nil
    }

    // MARK: Link

    /// A name without hidden characters or the marks this format uses.
    public static func plain(_ s: String, _ limit: Int) -> String {
        // Only the start is looked at: a name from a link may be any length.
        let short = String(String.UnicodeScalarView(s.unicodeScalars.prefix(limit * 4)))
        return String(Mosque.clean(short.map { "|~=#".contains($0) ? " " : String($0) }.joined()).prefix(limit)).trimmingCharacters(in: .whitespaces)
    }
    /// K1|id|name|end|finished juz|name=1,2~name=3,4 — nobody's pages, only names and juz.
    public var code: String {
        let people = shares.map { Self.plain($0.name, 40) + "=" + $0.juz.map(String.init).joined(separator: ",") }.joined(separator: "~")
        let raw = ["K1", id, Self.plain(name, 60), end ?? "", done.sorted().map(String.init).joined(separator: ","), people].joined(separator: "|")
        return Data(raw.utf8).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    public var link: String { "najwa://khatma#" + code }
    /// Finds the link inside a whole message, or takes the bare code.
    public static func decode(_ text: String) -> FamilyKhatma? {
        guard text.utf8.count <= 40_000 else { return nil }
        var code = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = code.range(of: "khatma#") { code = String(code[r.upperBound...]) }
        code = String(code.prefix { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        code = code.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while code.count % 4 != 0 { code += "=" }
        guard let data = Data(base64Encoded: code), let raw = String(data: data, encoding: .utf8) else { return nil }
        let f = raw.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard f.count == 6, f[0] == "K1" else { return nil }
        let shares = f[5].split(separator: "~").map { part -> Share in
            let p = part.split(separator: "=", maxSplits: 1).map(String.init)
            return Share(name: plain(p.first ?? "", 40), juz: (p.count > 1 ? p[1] : "").split(separator: ",").compactMap { Int($0) })
        }
        var k = FamilyKhatma(id: f[1], name: plain(f[2], 60), end: f[3].isEmpty ? nil : f[3], shares: shares)
        k.done = Set(f[4].split(separator: ",").compactMap { Int($0) })
        return k.isValid ? k : nil
    }
}
