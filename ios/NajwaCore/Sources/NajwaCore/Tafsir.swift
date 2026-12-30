import Foundation

/// One step of a tafsir: a phrase of the ayah, quoted, and what it means. An opening remark has an empty phrase.
public struct Gloss: Equatable, Sendable { public let phrase: String; public let meaning: String
    /// Where the phrase sits in the ayah, in characters; nil when it was not looked for.
    public let place: Range<Int>?
    /// The commentator's own wording (another reading, say), not the mushaf's: not shown in the mushaf's letters.
    public let other: Bool
    public init(_ phrase: String, _ meaning: String, place: Range<Int>? = nil, other: Bool = false) { self.phrase = phrase; self.meaning = meaning; self.place = place; self.other = other } }

/// Reads Tafsir al-Jalalayn, where the words of the Quran are quoted in « » and explained after them.
public enum Tafsir {
    public static func key(_ sura: Int, _ aya: Int) -> Int { sura * 1000 + aya }
    /// "sura|ayah|text" lines, comments starting with #, into ayah key → text.
    public static func parse(_ text: String) -> [Int: String] {
        var out: [Int: String] = [:]
        out.reserveCapacity(6300)
        text.enumerateLines { line, _ in
            guard !line.hasPrefix("#") else { return }
            let parts = line.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3, let s = Int(parts[0]), let a = Int(parts[1]), (1...114).contains(s), (1...286).contains(a) else { return }
            var t = parts[2].trimmingCharacters(in: .whitespaces)
            // Some ayahs quote with round brackets all through: the same marks everywhere.
            if !t.contains("«"), !t.contains("»"), t.contains("(") { t = t.replacingOccurrences(of: "(", with: "«").replacingOccurrences(of: ")", with: "»") }
            out[key(s, a)] = t
        }
        return out
    }
    private static func tidy<S: StringProtocol>(_ s: S) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        while let f = t.first, ":،,- ".contains(f) { t.removeFirst() }
        while let l = t.last, " ،,:".contains(l) { t.removeLast() }
        return t.trimmingCharacters(in: .whitespaces)
    }
    /// The same, for one ayah: `ayah` gives the ayah's own words for a phrase, nil when the phrase is not in it. The tafsir also
    /// quotes other ayahs and readings: those stay inside the explanation, never shown as words of this ayah.
    public static func glosses(_ text: String, ayah: (String) -> String?) -> [Gloss] {
        var out: [Gloss] = []
        for g in glosses(text, joined: false) {
            if g.phrase.isEmpty { out.append(g); continue }
            if let own = ayah(g.phrase) { out.append(Gloss(own, g.meaning)); continue }
            let more = "«" + g.phrase + "»" + (g.meaning.isEmpty ? "" : " " + g.meaning)
            if let last = out.popLast() { out.append(Gloss(last.phrase, last.meaning.isEmpty ? more : last.meaning + " " + more)) } else { out.append(Gloss("", more)) }
        }
        return join(out)
    }
    /// The steps with the place of each phrase in the ayah. The commentator goes through the ayah in order, so each phrase is
    /// looked for after the one before it first; a word that comes twice is then the one he explains.
    public static func glosses(_ text: String, in ayah: String) -> [Gloss] {
        var out: [Gloss] = [], from = ayah.startIndex
        for g in glosses(text, joined: false) {
            if g.phrase.isEmpty { out.append(g); continue }
            if let r = find(ayah, g.phrase, after: from) ?? find(ayah, g.phrase) {
                from = r.upperBound
                let own = String(ayah[r]), same = sameWords(own, g.phrase)
                out.append(Gloss(same ? own : g.phrase, g.meaning, place: ayah.distance(from: ayah.startIndex, to: r.lowerBound)..<ayah.distance(from: ayah.startIndex, to: r.upperBound), other: !same))
                continue
            }
            let more = "«" + g.phrase + "»" + (g.meaning.isEmpty ? "" : " " + g.meaning)
            if let last = out.popLast() { out.append(Gloss(last.phrase, last.meaning.isEmpty ? more : last.meaning + " " + more, place: last.place, other: last.other)) } else { out.append(Gloss("", more)) }
        }
        return join(out)
    }
    /// The letter alone, without the marks it carries in the mushaf. Every alif and hamza is one letter.
    private static func base(_ c: Character) -> Character? {
        guard let u = c.unicodeScalars.first else { return nil }
        let marks = c.unicodeScalars.dropFirst()
        // A small yeh written over the line, and a waw that carries the small alif and is read as one.
        if marks.contains(where: { $0.value == 0x06E7 }) { return "ي" }
        if u.value == 0x0648, marks.contains(where: { $0.value == 0x0670 }), !marks.contains(where: { $0.value == 0x064E }) { return "ا" }
        switch u.value {
        case 0x064B...0x065F, 0x0670, 0x0640, 0x06D6...0x06ED: return nil
        default: break
        }
        let c = Character(u)
        if "أإآٱءؤئا".contains(c) { return "ا" }
        if c == "ى" { return "ي" }
        if c == "ة" { return "ه" }
        return c.isLetter ? c : nil
    }
    /// Where a quoted phrase sits in the ayah, comparing letters only: the tafsir is in plain script, the ayah in the mushaf's.
    public static func find(_ ayah: String, _ phrase: String, after: String.Index? = nil) -> Range<String.Index>? {
        let want = phrase.compactMap(base).filter { $0 != "ا" }, count = want.count
        guard count >= 2 else { return nil }
        var all: [Character] = [], at: [String.Index] = []
        var i = after ?? ayah.startIndex
        while i < ayah.endIndex { if let b = base(ayah[i]), b != "ا" { all.append(b); at.append(i) }; i = ayah.index(after: i) }
        guard all.count >= count else { return nil }
        // Whole words first; then a word that only carries a joined particle (و ف ب ل ك س). Never the middle of another word.
        func opens(_ i: Int) -> Bool { i == 0 || ayah[at[i - 1]..<at[i]].contains(" ") }
        func closes(_ i: Int) -> Bool { i + count == all.count || ayah[at[i + count - 1]..<at[i + count]].contains(" ") }
        let found = (0...(all.count - count)).filter { Array(all[$0..<($0 + count)]) == want && closes($0) }
        guard let start = found.first(where: opens) ?? found.first(where: { i in i > 0 && "وفبلكس".contains(all[i - 1]) && (opens(i - 1) || (i > 1 && opens(i - 2) && "وف".contains(all[i - 2]))) }) else { return nil }
        // Whole words: the alifs left out of the comparison belong to them too.
        let low = ayah[..<at[start]].lastIndex(of: " ").map { ayah.index(after: $0) } ?? ayah.startIndex
        let to = ayah[at[start + count - 1]...].firstIndex(of: " ") ?? ayah.endIndex
        return low..<to
    }
    /// Whether the mushaf's words and the commentator's are the same words. An alif written on the line in one and missing
    /// from the other makes another word (الكافر and الكفار); one written small above the line may be left out in plain script.
    static func sameWords(_ own: String, _ phrase: String) -> Bool {
        enum Sign: Equatable { case letter(Character), alif(sure: Bool) }
        func signs(_ s: String) -> [Sign] {
            var out: [Sign] = []
            func alif(_ sure: Bool) { if case .alif(let was)? = out.last { out[out.count - 1] = .alif(sure: was || sure) } else { out.append(.alif(sure: sure)) } }
            for c in s {
                let v = c.unicodeScalars.map(\.value), small = v.contains(0x0670) || v.contains(0x0654) || v.contains(0x0655)
                if let b = base(c) {
                    if b != "ا" { out.append(.letter(b)); if small { alif(false) } }
                    // The alif after a waw of the plural, and the alif of joining, are written and not read.
                    else { alif(!(c.unicodeScalars.first?.value == 0x0671 || v.contains(0x06DF) || v.contains(0x06E0) || v[0] == 0x0648 || "ءأإؤئ".unicodeScalars.contains(c.unicodeScalars.first!))) }
                } else if small { alif(false) }
            }
            return out
        }
        let a = signs(own), b = signs(phrase)
        // The words may begin inside the mushaf's (a joined و or ف left out of the quotation).
        func match(_ i: Int, _ j: Int) -> Bool {
            var i = i, j = j
            while i < a.count || j < b.count {
                if i < a.count, j < b.count {
                    if case .letter(let x) = a[i], case .letter(let y) = b[j] { if x != y { return false }; i += 1; j += 1; continue }
                    if case .alif = a[i], case .alif = b[j] { i += 1; j += 1; continue }
                }
                if i < a.count, case .alif(let sure) = a[i] { if sure { return false }; i += 1; continue }
                if j < b.count, case .alif(let sure) = b[j] { if sure { return false }; j += 1; continue }
                return false
            }
            return true
        }
        return (0..<max(min(a.count, 4), 1)).contains { match($0, 0) }
    }
    /// A phrase left without a meaning takes the one after it.
    private static func join(_ list: [Gloss]) -> [Gloss] {
        var out = list
        for k in out.indices.reversed() where out[k].meaning.isEmpty && k + 1 < out.count { out[k] = Gloss(out[k].phrase, out[k + 1].meaning, place: out[k].place, other: out[k].other) }
        return out.filter { !$0.meaning.isEmpty || !$0.phrase.isEmpty }
    }
    /// The tafsir as phrase → meaning steps, in order.
    public static func glosses(_ text: String) -> [Gloss] { glosses(text, joined: true) }
    private static func glosses(_ text: String, joined: Bool) -> [Gloss] {
        let chars = Array(text)
        guard let firstOpen = chars.firstIndex(of: "«") else { let t = tidy(text); return t.isEmpty ? [] : [Gloss("", t)] }
        var out: [Gloss] = []
        let intro = tidy(String(chars[..<firstOpen]))
        if !intro.isEmpty { out.append(Gloss("", intro)) }
        var i = firstOpen
        while i < chars.count, let open = chars[i...].firstIndex(of: "«") {
            guard let close = chars[(open + 1)...].firstIndex(of: "»") else { break }
            let next = chars[(close + 1)...].firstIndex(of: "«") ?? chars.count
            let phrase = String(chars[(open + 1)..<close]).trimmingCharacters(in: .whitespaces)
            let meaning = tidy(String(chars[(close + 1)..<next]))
            if !phrase.isEmpty { out.append(Gloss(phrase, meaning)) }
            i = next
        }
        return joined ? join(out) : out
    }
}
