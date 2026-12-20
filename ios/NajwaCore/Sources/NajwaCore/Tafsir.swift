import Foundation

/// One step of a tafsir: a phrase of the ayah, quoted, and what it means. An opening remark has an empty phrase.
public struct Gloss: Equatable, Sendable { public let phrase: String; public let meaning: String
    public init(_ phrase: String, _ meaning: String) { self.phrase = phrase; self.meaning = meaning } }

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
            out[key(s, a)] = parts[2].trimmingCharacters(in: .whitespaces)
        }
        return out
    }
    private static func tidy<S: StringProtocol>(_ s: S) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        while let f = t.first, ":،,- ".contains(f) { t.removeFirst() }
        while let l = t.last, " ،,:".contains(l) { t.removeLast() }
        return t.trimmingCharacters(in: .whitespaces)
    }
    /// Words before a quote that show it is another verse brought as evidence, not a phrase of this ayah.
    private static let citing = ["بدليل", "قال تعالى", "قوله تعالى", "كقوله", "لقوله"]

    /// The tafsir as phrase → meaning steps, in order. A verse quoted from elsewhere as evidence stays inside
    /// the step it supports; `inAyah`, when given, also keeps there a comparison («كـ…») that is not in this ayah.
    public static func glosses(_ text: String, inAyah: ((String) -> Bool)? = nil) -> [Gloss] {
        let chars = Array(text)
        var out: [Gloss] = []
        for (g, open) in steps(chars) {
            let before = String(chars[..<open]).trimmingCharacters(in: .whitespaces)
            let cited = !g.phrase.isEmpty && !out.isEmpty
                && (citing.contains { before.hasSuffix($0) } || (inAyah.map { g.phrase.hasPrefix("ك") && !$0(g.phrase) } ?? false))
            if cited, let p = out.popLast() {
                out.append(Gloss(p.phrase, [p.meaning, "«" + g.phrase + "»", g.meaning].filter { !$0.isEmpty }.joined(separator: " ")))
            } else { out.append(g) }
        }
        return out
    }

    private static func steps(_ chars: [Character]) -> [(Gloss, Int)] {
        guard let firstOpen = chars.firstIndex(of: "«") else { let t = tidy(String(chars)); return t.isEmpty ? [] : [(Gloss("", t), 0)] }
        var out: [Gloss] = [], at: [Int] = []
        let intro = tidy(String(chars[..<firstOpen]))
        if !intro.isEmpty { out.append(Gloss("", intro)); at.append(0) }
        var i = firstOpen
        while i < chars.count, let open = chars[i...].firstIndex(of: "«") {
            guard let close = chars[(open + 1)...].firstIndex(of: "»") else { break }
            let next = chars[(close + 1)...].firstIndex(of: "«") ?? chars.count
            let phrase = String(chars[(open + 1)..<close]).trimmingCharacters(in: .whitespaces)
            let meaning = tidy(String(chars[(close + 1)..<next]))
            if !phrase.isEmpty { out.append(Gloss(phrase, meaning)); at.append(open) }
            i = next
        }
        // A phrase left without a meaning takes the one after it.
        for k in out.indices.reversed() where out[k].meaning.isEmpty && k + 1 < out.count { out[k] = Gloss(out[k].phrase, out[k + 1].meaning) }
        return out.indices.filter { !out[$0].meaning.isEmpty || !out[$0].phrase.isEmpty }.map { (out[$0], at[$0]) }
    }
}
