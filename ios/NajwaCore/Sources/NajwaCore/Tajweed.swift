import Foundation

/// An approximate tajweed colouring read from the marks the King Fahd Complex already prints (port of core/.../Tajweed.kt).
/// It is a reading aid, not a ruling. Positions are UTF-16 offsets, ready for NSRange.
public enum Tajweed {
    public enum Rule: String, CaseIterable, Sendable { case silent, nasal, madd, qalqalah }
    public struct Span: Equatable, Sendable {
        public let start: Int, end: Int, rule: Rule
        public var range: NSRange { NSRange(location: start, length: end - start) }
    }

    private static func u(_ s: String) -> Set<UInt16> { Set(s.utf16) }
    private static let tatweel: UInt16 = 0x0640, shadda: UInt16 = 0x0651, silentMark: UInt16 = 0x0652, sukun: UInt16 = 0x06E1
    private static let ikhfa = u("تثجدذزسشصضطظفقك"), idgham = u("ينمو"), qalqalah = u("قطبجد"), carriers = u("اىوي"), alifs = u("اأإآٱ")
    private static let noon: UInt16 = 0x0646, meem: UInt16 = 0x0645, ba: UInt16 = 0x0628, lam: UInt16 = 0x0644
    private static let hamza: UInt16 = 0x0621, wasla: UInt16 = 0x0671

    private static func isMark(_ c: UInt16) -> Bool {
        (0x064B...0x065F).contains(c) || c == 0x0670 || (0x06D6...0x06ED).contains(c) || (0x08F0...0x08F3).contains(c)
    }
    private static func isLetter(_ c: UInt16) -> Bool { (0x0621...0x064A).contains(c) && c != tatweel || c == wasla }

    private struct Cluster {
        let start: Int
        var end: Int
        let base: UInt16
        var marks: [UInt16] = []
        var bare: Bool { marks.isEmpty }
        var hasShadda: Bool { marks.contains(shadda) }
        func has(_ c: UInt16...) -> Bool { c.contains { marks.contains($0) } }
    }

    private static func clusters(_ text: [UInt16]) -> [Cluster] {
        var out: [Cluster] = []
        for (i, c) in text.enumerated() {
            if isLetter(c) { out.append(Cluster(start: i, end: i + 1, base: c)) }
            else if isMark(c) || c == tatweel, let last = out.last, last.end == i {
                out[out.count - 1].end = i + 1
                if c != tatweel { out[out.count - 1].marks.append(c) }
            }
        }
        return out
    }

    /// Coloured spans of `text`; `following` is read only to decide noon and tanween rules at its end.
    public static func spans(_ text: String, following: String? = nil, verseStart: Bool = false, verseEnd: Bool = false) -> [Span] {
        let own16 = Array(text.utf16)
        let all = following.map { $0.isEmpty ? own16 : own16 + [0x20] + Array($0.utf16) } ?? own16
        let cs = clusters(all)
        let own = cs.filter { $0.start < own16.count }.count
        var out: [Span] = []
        func next(_ i: Int, skip: Bool) -> Cluster? {
            var j = i + 1
            while j < cs.count {
                if !(skip && carriers.contains(cs[j].base) && cs[j].bare) { return cs[j] }
                j += 1
            }
            return nil
        }
        for i in 0..<own {
            let c = cs[i], n = next(i, skip: false), consonant = next(i, skip: true)
            let rule: Rule?
            // Read when one begins at the ayah or stops at its end: neither is dimmed there.
            if c.has(0x06E0), verseEnd, i == own - 1 { rule = nil }
            else if c.has(silentMark, 0x06E0) { rule = .silent }
            else if c.base == wasla { rule = verseStart && i == 0 ? nil : .silent }
            // The line over the words of a sajdah (U+06E4) is no madd, nor is the mark of a hamza written on its alif (ٱلۡأٓخِرَةِ).
            else if c.has(0x0653), c.base != 0x0623 { rule = .madd }
            else if (c.base == noon || c.base == meem) && c.hasShadda { rule = .nasal }
            else if c.has(0x06E2, 0x06ED) { rule = .nasal }
            else if c.has(0x08F0, 0x08F1, 0x08F2), let k = consonant, ikhfa.contains(k.base) || idgham.contains(k.base) { rule = .nasal }
            else if c.base == noon, c.bare, let n, idgham.contains(n.base), n.hasShadda || n.base == 0x064A || n.base == 0x0648 { rule = .nasal }
            else if c.base == noon, c.bare, let n, ikhfa.contains(n.base) { rule = .nasal }
            else if c.base == meem, c.bare, n?.base == ba { rule = .nasal }
            // The Name of Allah is never dimmed: only its joining alif is.
            else if c.base == lam, c.bare, let n, n.base == lam, n.hasShadda, i + 2 < cs.count, cs[i + 2].base == 0x0647 { rule = nil }
            else if c.bare, !carriers.contains(c.base), c.base != hamza, let n, n.hasShadda { rule = .silent }
            else if qalqalah.contains(c.base), c.has(sukun) { rule = .qalqalah }
            else if verseEnd, i == own - 1, qalqalah.contains(c.base) { rule = .qalqalah }
            else { rule = nil }
            guard let rule else { continue }
            let end = min(c.end, own16.count)
            if let p = out.last, p.rule == rule, p.end == c.start { out[out.count - 1] = Span(start: p.start, end: end, rule: rule) }
            else { out.append(Span(start: c.start, end: end, rule: rule)) }
        }
        return keepLigatures(out, cs, own16.count)
    }

    /// Lam followed by an alif is one ligature: a colour boundary between them would break it apart.
    private static func keepLigatures(_ spans: [Span], _ cs: [Cluster], _ limit: Int) -> [Span] {
        guard !spans.isEmpty else { return spans }
        let byStart = Dictionary(uniqueKeysWithValues: cs.map { ($0.start, $0) })
        let byEnd = Dictionary(uniqueKeysWithValues: cs.map { ($0.end, $0) })
        let adjusted = spans.map { s -> Span in
            var start = s.start, end = s.end
            if let first = byStart[start], let before = byEnd[start], alifs.contains(first.base), before.base == lam { start = before.start }
            if let last = byEnd[end], let after = byStart[end], last.base == lam, alifs.contains(after.base) { end = min(after.end, limit) }
            return Span(start: start, end: end, rule: s.rule)
        }.sorted { $0.start < $1.start }
        var out: [Span] = []
        for s in adjusted {
            if let p = out.last, s.start < p.end {
                if s.end > p.end { out.append(Span(start: p.end, end: s.end, rule: s.rule)) }
            } else { out.append(s) }
        }
        return out.filter { $0.start < $0.end }
    }
}
