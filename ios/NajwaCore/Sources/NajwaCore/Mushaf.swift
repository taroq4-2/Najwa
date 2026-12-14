import Foundation

/// The mushaf text: the King Fahd Complex (KFGQPC) Hafs text with the page, surah and juz index of the 604-page
/// Madinah mushaf, read from the same files as the Android app (app/src/main/assets/quran).
public final class Mushaf: @unchecked Sendable {
    public static let pages = 604
    public struct Surah: Hashable, Identifiable, Sendable {
        public let number: Int, start: Int, verses: Int, name: String, latin: String, meccan: Bool, page: Int
        public var id: Int { number }
        /// Typed as in Arabic, or in Latin letters without marks, hyphens or the article: "kahf", "al kahf", "ya sin".
        public func matches(_ query: String) -> Bool {
            let arabic = Mushaf.searchKey(query).trimmingCharacters(in: .whitespaces)
            if !arabic.isEmpty { return Mushaf.searchKey(name).contains(arabic) }
            func plain(_ s: String) -> String { String(s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en")).filter { $0.isLetter }) }
            let key = plain(query)
            return key.count >= 2 && plain(latin).contains(key)
        }
    }
    public struct Verse: Hashable, Sendable { public let sura: Int, aya: Int, text: String }

    public let verses: [Verse]
    public let surahs: [Surah]
    public let pageLetters: [Int]
    private let pageStarts: [Int], juzStarts: [Int]
    /// First verse of each quarter of a hizb (1...240), and the verses that carry the sajdah mark in the text.
    public let quarterStarts: [Int], sajdahs: [Int]
    /// The 240 quarters as sura * 1000 + aya. Each is a ۞ of the mushaf's own text, or the opening of a surah, where none is printed.
    static let quarters: [Int] = [
        1001, 2026, 2044, 2060, 2075, 2092, 2106, 2124, 2142, 2158, 2177, 2189, 2203, 2219, 2233, 2243,
        2253, 2263, 2272, 2283, 3015, 3033, 3052, 3075, 3093, 3113, 3133, 3153, 3171, 3186, 4001, 4012,
        4024, 4036, 4058, 4074, 4088, 4100, 4114, 4135, 4148, 4163, 5001, 5012, 5027, 5041, 5051, 5067,
        5082, 5097, 5109, 6013, 6036, 6059, 6074, 6095, 6111, 6127, 6141, 6151, 7001, 7031, 7047, 7065,
        7088, 7117, 7142, 7156, 7171, 7189, 8001, 8022, 8041, 8061, 9001, 9019, 9034, 9046, 9060, 9075,
        9093, 9111, 9122, 10011, 10026, 10053, 10071, 10090, 11006, 11024, 11041, 11061, 11084, 11108, 12007, 12030,
        12053, 12077, 12101, 13005, 13019, 13035, 14010, 14028, 15001, 15049, 16001, 16030, 16051, 16075, 16090, 16111,
        17001, 17023, 17050, 17070, 17099, 18017, 18032, 18051, 18075, 18099, 19022, 19059, 20001, 20055, 20083, 20111,
        21001, 21029, 21051, 21083, 22001, 22019, 22038, 22060, 23001, 23036, 23075, 24001, 24021, 24035, 24053, 25001,
        25021, 25053, 26001, 26052, 26111, 26181, 27001, 27027, 27056, 27082, 28012, 28029, 28051, 28076, 29001, 29026,
        29046, 30001, 30031, 30054, 31022, 32011, 33001, 33018, 33031, 33051, 33060, 34010, 34024, 34046, 35015, 35041,
        36028, 36060, 37022, 37083, 37145, 38021, 38052, 39008, 39032, 39053, 40001, 40021, 40041, 40066, 41009, 41025,
        41047, 42013, 42027, 42051, 43024, 43057, 44017, 45012, 46001, 46021, 47010, 47033, 48018, 49001, 49014, 50027,
        51031, 52024, 53026, 54009, 55001, 56001, 56075, 57016, 58001, 58014, 59011, 60007, 62001, 63004, 65001, 66001,
        67001, 68001, 69001, 70019, 72001, 73020, 75001, 76019, 78001, 80001, 82001, 84001, 87001, 90001, 94001, 100009]
    private let searchLock = NSLock()
    private var searchCache: [String]?
    private let looseLock = NSLock()
    private var looseMade: [(String, String?)]?
    private var searchKeys: [String] {
        searchLock.lock(); defer { searchLock.unlock() }
        if let c = searchCache { return c }
        let keys = verses.map { Self.searchKey($0.text) }
        searchCache = keys
        return keys
    }

    public init?(folder: URL) {
        guard let text = try? String(contentsOf: folder.appendingPathComponent("quran-hafs.txt"), encoding: .utf8),
              let index = try? String(contentsOf: folder.appendingPathComponent("index.txt"), encoding: .utf8) else { return nil }
        var verses: [Verse] = []
        verses.reserveCapacity(6236)
        for line in text.split(whereSeparator: \.isNewline) where !line.hasPrefix("#") {
            let f = line.split(separator: "|", maxSplits: 2)
            guard f.count == 3, let s = Int(f[0]), let a = Int(f[1]) else { continue }
            verses.append(Verse(sura: s, aya: a, text: String(f[2])))
        }
        let rows = index.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("#") }.map { $0.split(separator: "|", omittingEmptySubsequences: false).map(String.init) }
        let surahRows = rows.filter { $0.first == "S" }
        let starts = surahRows.compactMap { Int($0[2]) }
        var pages = [Int](repeating: 0, count: Self.pages), juz = [Int](repeating: 0, count: 30)
        for f in rows where f.first == "P" || f.first == "J" {
            guard let n = Int(f[1]), let s = Int(f[2]), let a = Int(f[3]), starts.indices.contains(s - 1) else { return nil }
            if f[0] == "P" { pages[n - 1] = starts[s - 1] + a - 1 } else { juz[n - 1] = starts[s - 1] + a - 1 }
        }
        guard verses.count == 6236, surahRows.count == 114, starts.count == 114 else { return nil }
        self.verses = verses
        pageStarts = pages
        juzStarts = juz
        quarterStarts = Self.quarters.map { starts[$0 / 1000 - 1] + $0 % 1000 - 1 }
        sajdahs = verses.indices.filter { verses[$0].text.unicodeScalars.contains("\u{06E9}") }
        surahs = surahRows.map { f in
            let start = Int(f[2])!
            return Surah(number: Int(f[1])!, start: start, verses: Int(f[3]) ?? 0, name: f[4], latin: f[5], meccan: f[6] == "Meccan",
                         page: (pages.lastIndex { $0 <= start } ?? 0) + 1)
        }
        let letters = (try? String(contentsOf: folder.appendingPathComponent("page_letters.txt"), encoding: .utf8)) ?? ""
        pageLetters = letters.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("#") }.compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
    }

    /// Only the letters per page (enough for the widgets' numbers), without loading the whole text.
    public init?(lettersIn folder: URL) {
        guard let letters = try? String(contentsOf: folder.appendingPathComponent("page_letters.txt"), encoding: .utf8) else { return nil }
        pageLetters = letters.split(whereSeparator: \.isNewline).filter { !$0.hasPrefix("#") }.compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        verses = []; surahs = []; pageStarts = []; juzStarts = []; quarterStarts = []; sajdahs = []
    }

    private static let cacheLock = NSLock()
    nonisolated(unsafe) private static var cache: Mushaf?
    /// Loaded once from the app bundle's `quran` folder.
    public static func shared(bundle: Bundle = .main) -> Mushaf? {
        cacheLock.lock(); defer { cacheLock.unlock() }
        if let cache { return cache }
        guard let url = bundle.resourceURL?.appendingPathComponent("quran") else { return nil }
        cache = Mushaf(folder: url)
        return cache
    }

    private func clamp(_ page: Int) -> Int { min(max(page, 1), Self.pages) }
    public func firstIndex(_ page: Int) -> Int { pageStarts[clamp(page) - 1] }
    /// Verses printed on `page` (1...604).
    public func page(_ page: Int) -> ArraySlice<Verse> {
        let p = clamp(page)
        return verses[pageStarts[p - 1]..<(p < Self.pages ? pageStarts[p] : verses.count)]
    }
    public func surah(on page: Int) -> Surah { surahs[verses[firstIndex(page)].sura - 1] }
    public func juz(of page: Int) -> Int { (juzStarts.lastIndex { $0 <= firstIndex(page) } ?? 0) + 1 }
    public func page(ofVerse index: Int) -> Int { (pageStarts.lastIndex { $0 <= index } ?? 0) + 1 }
    public func page(ofJuz juz: Int) -> Int { page(ofVerse: juzStarts[min(max(juz, 1), 30) - 1]) }
    /// The hizb (1...60) a page opens in.
    public func hizb(of page: Int) -> Int { (quarterStarts.lastIndex { $0 <= firstIndex(page) } ?? 0) / 4 + 1 }
    public func page(ofHizb hizb: Int) -> Int { page(ofVerse: quarterStarts[min(max(hizb, 1), 60) * 4 - 4]) }
    /// The quarter that begins on this page (0...239), as the mushaf's margin marks it.
    public func quarter(startingOn page: Int) -> Int? {
        let first = firstIndex(page), end = first + self.page(page).count
        return quarterStarts.firstIndex { $0 >= first && $0 < end }
    }
    public func hasSajdah(_ page: Int) -> Bool {
        let first = firstIndex(page), end = first + self.page(page).count
        return sajdahs.contains { $0 >= first && $0 < end }
    }
    /// The pages of a juz, with the page it shares with its neighbour. Needs no text.
    public static func juzPages(_ juz: Int) -> ClosedRange<Int> {
        let j = min(max(juz, 1), 30)
        func start(_ j: Int) -> Int { switch j { case 1: 1; case 4: 62; case 7: 121; case 11: 201; case 26: 502; default: (j - 1) * 20 + 2 } }
        return start(j)...(j == 30 ? pages : [3, 6, 10, 25].contains(j) ? start(j + 1) : start(j + 1) - 1)
    }

    // MARK: Going somewhere by name

    public enum Jump: Hashable, Sendable { case verse(Int), surah(Int), page(Int), juz(Int), hizb(Int) }
    /// Where typed words lead: "18", "18:10", "الكهف 10", "جزء 5", "hizb 12", "page 300".
    public func jumps(_ query: String) -> [Jump] {
        let text = query.unicodeScalars.map { s -> Character in
            switch s.value {
            case 0x0660...0x0669: return Character(UnicodeScalar(s.value - 0x0660 + 48)!)
            case 0x06F0...0x06F9: return Character(UnicodeScalar(s.value - 0x06F0 + 48)!)
            default: return Character(s)
            }
        }
        let ascii: (Character) -> Bool = { ("0"..."9").contains($0) }
        let numbers = String(text).split { !ascii($0) }.compactMap { Int($0) }
        let words = String(text.filter { !ascii($0) && !":-/,،".contains($0) }).trimmingCharacters(in: .whitespaces)
        func verse(_ s: Int, _ a: Int) -> Jump? { (1...114).contains(s) && (1...surahs[s - 1].verses).contains(a) ? .verse(surahs[s - 1].start + a - 1) : nil }
        if words.isEmpty {
            if numbers.count == 2 { return verse(numbers[0], numbers[1]).map { [$0] } ?? [] }
            guard numbers.count == 1, let n = numbers.first else { return [] }
            var out: [Jump] = []
            if (1...114).contains(n) { out.append(.surah(n)) }
            if (1...Self.pages).contains(n) { out.append(.page(n)) }
            if (1...30).contains(n) { out.append(.juz(n)) }
            return out
        }
        guard numbers.count == 1, let n = numbers.first else { return [] }
        let key = Self.searchKey(words).trimmingCharacters(in: .whitespaces), latin = words.lowercased()
        func named(_ names: [String]) -> Bool { names.contains(key) || names.contains(latin) }
        if named(["جزء", "الجزء", "juz", "juz'", "cüz"]) { return (1...30).contains(n) ? [.juz(n)] : [] }
        if named(["حزب", "الحزب", "hizb", "hizip"]) { return (1...60).contains(n) ? [.hizb(n)] : [] }
        if named(["صفحه", "الصفحه", "ص", "page", "p", "sayfa", "halaman"]) { return (1...Self.pages).contains(n) ? [.page(n)] : [] }
        if named(["سوره", "السوره", "surah", "sura"]) { return (1...114).contains(n) ? [.surah(n)] : [] }
        return surahs(named: words).prefix(3).compactMap { verse($0.number, n) }
    }
    /// Surahs by name, with or without the word "surah" before it.
    public func surahs(named query: String) -> [Surah] {
        var q = query.trimmingCharacters(in: .whitespaces)
        for w in ["سورة ", "سوره ", "surah ", "sura "] where q.lowercased().hasPrefix(w) { q = String(q.dropFirst(w.count)) }
        guard !q.contains(where: \.isNumber) else { return [] }
        return surahs.filter { $0.matches(q) }
    }
    /// The part of a verse that the search found, to show it.
    public static func match(_ query: String, in text: String) -> Range<String.Index>? {
        let key = Array(searchKey(query).trimmingCharacters(in: .whitespaces).unicodeScalars)
        guard key.count >= 2 else { return nil }
        let view = text.unicodeScalars
        var letters: [(Unicode.Scalar, String.Index)] = []
        for i in view.indices { if let k = searchKey(String(view[i])).unicodeScalars.first { letters.append((k, i)) } }
        func find(_ key: [Unicode.Scalar], _ list: [(Unicode.Scalar, String.Index)]) -> Range<String.Index>? {
            guard !key.isEmpty, list.count >= key.count else { return nil }
            for s in 0...(list.count - key.count) where key.indices.allSatisfy({ list[s + $0].0 == key[$0] }) {
                // With the marks of its last letter.
                let end = s + key.count < list.count ? list[s + key.count].1 : view.endIndex
                return list[s].1..<end
            }
            return nil
        }
        if let r = find(key, letters) { return r }
        let bare = looseQuery(query)
        return bare.count >= 3 ? find(bare, loose(text)) ?? find(bare, loose(text, waw: true)) : nil
    }
    public var basmalah: String { verses[0].text }
    /// The juz of a page without the full index (two pages of the Madinah mushaf begin their juz one page later).
    public static func juz(page: Int) -> Int { min(max((page - 2 - (page == 62 || page == 502 ? 1 : 0)) / 20 + 1, 1), 30) }
    /// Letters of pages from..<from+count, wrapping after the last page.
    public func letters(from: Int, count: Int) -> Int {
        guard pageLetters.count == Self.pages else { return 0 }
        return (0..<max(count, 0)).reduce(0) { $0 + pageLetters[((from - 1 + $1) % Self.pages + Self.pages) % Self.pages] }
    }

    /// Plain letters for search: marks removed, hamza and alif forms unified.
    public static func searchKey(_ text: String) -> String {
        var out = String.UnicodeScalarView()
        for s in text.unicodeScalars {
            switch s.value {
            case 0x0622, 0x0623, 0x0625, 0x0671: out.append("\u{0627}")
            case 0x0624: out.append("\u{0648}")
            case 0x0649, 0x0626: out.append("\u{064A}")
            case 0x0629: out.append("\u{0647}")
            case 0x0621...0x063A, 0x0641...0x064A, 0x20: out.append(s)
            default: continue
            }
        }
        return String(out)
    }
    /// The letters of a verse as today's spelling and the Uthmani one share them: without alif and hamza, and, with `waw`, without
    /// the waw that stands for an alif (ٱلصَّلَوٰة, ٱلزَّكَوٰة, ٱلۡحَيَوٰة). Each with its place in the text.
    static func loose(_ text: String, waw: Bool = false) -> [(Unicode.Scalar, String.Index)] {
        let view = text.unicodeScalars
        var out: [(Unicode.Scalar, String.Index)] = []
        var i = view.startIndex
        while i < view.endIndex {
            let next = view.index(after: i), s = view[i]
            // The small high yeh of إِبۡرَٰهِـۧم and ٱلنَّبِيِّـۧن is a letter too.
            let k: Unicode.Scalar? = s.value == 0x06E7 ? "\u{064A}" : searchKey(String(s)).unicodeScalars.first
            let stands = waw && s.value == 0x0648 && next < view.endIndex && view[next].value == 0x0670
            if let k, k != "\u{0627}", k != "\u{0621}", !stands { out.append((k, i)) }
            i = next
        }
        return out
    }
    /// The query in the same letters: "يا أيها" is one word in the mushaf, and الليل has one lam.
    static func looseQuery(_ query: String) -> [Unicode.Scalar] {
        let key = (" " + searchKey(query).trimmingCharacters(in: .whitespaces)).replacingOccurrences(of: " يا ", with: " يا").replacingOccurrences(of: "لليل", with: "ليل")
        return loose(key.trimmingCharacters(in: .whitespaces)).map { $0.0 }
    }
    private static func string(_ letters: [Unicode.Scalar]) -> String { var v = String.UnicodeScalarView(); v.append(contentsOf: letters); return String(v) }
    /// Both spellings of every verse, made at the first search.
    private var looseKeys: [(String, String?)] {
        looseLock.lock(); defer { looseLock.unlock() }
        if let made = looseMade { return made }
        let made = verses.map { v -> (String, String?) in
            let a = Self.string(Self.loose(v.text).map { $0.0 }), b = Self.string(Self.loose(v.text, waw: true).map { $0.0 })
            return (a, a == b ? nil : b)
        }
        looseMade = made
        return made
    }
    /// Verse indexes containing `query` (a spelling without marks works), at most `limit`.
    public func search(_ query: String, limit: Int = 200) -> [Int] {
        let key = Self.searchKey(query).trimmingCharacters(in: .whitespaces)
        guard key.count >= 2 else { return [] }
        let letters = Self.looseQuery(query), bare = letters.count >= 3 ? Self.string(letters) : nil
        let exact = searchKeys, other = looseKeys
        var out: [Int] = []
        for i in verses.indices where exact[i].contains(key) || bare.map({ other[i].0.contains($0) || other[i].1?.contains($0) == true }) == true {
            out.append(i)
            if out.count >= limit { break }
        }
        return out
    }
    public static func arabicDigits(_ n: Int) -> String { arabicText(String(n)) }
    public static func arabicText(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { (48...57).contains($0.value) ? UnicodeScalar($0.value - 48 + 0x0660)! : $0 }))
    }
}
