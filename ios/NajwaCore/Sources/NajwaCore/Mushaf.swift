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
    private let searchLock = NSLock()
    private var searchCache: [String]?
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
        verses = []; surahs = []; pageStarts = []; juzStarts = []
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
    /// Verse indexes containing `query` (a spelling without marks works), at most `limit`.
    public func search(_ query: String, limit: Int = 200) -> [Int] {
        let key = Self.searchKey(query).trimmingCharacters(in: .whitespaces)
        guard key.count >= 2 else { return [] }
        // The Uthmani spelling drops many alifs, so compare without them too.
        let bare = key.replacingOccurrences(of: "\u{0627}", with: "")
        var out: [Int] = []
        for (i, k) in searchKeys.enumerated() {
            if k.contains(key) || (bare.count >= 3 && k.replacingOccurrences(of: "\u{0627}", with: "").contains(bare)) {
                out.append(i)
                if out.count >= limit { break }
            }
        }
        return out
    }
    public static func arabicDigits(_ n: Int) -> String { arabicText(String(n)) }
    public static func arabicText(_ text: String) -> String {
        String(String.UnicodeScalarView(text.unicodeScalars.map { (48...57).contains($0.value) ? UnicodeScalar($0.value - 48 + 0x0660)! : $0 }))
    }
}
