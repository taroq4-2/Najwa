import Foundation

// A design as a link, for another phone. A link may come from anywhere: only what could have been made in the studio is read.

extension LockDesign {
    static let codeMost = 3_000
    /// L1|wide|its places|round|its places|line|face|weight|side|size|mark, bar, ground|moments|name|words
    /// `words`: the person's own text goes with it only when they say so.
    public func code(words: Bool) -> String {
        let d = sanitized()
        func list(_ s: [LockSlot]) -> String { s.map(\.rawValue).joined(separator: ",") }
        let flags = (d.mark ? 1 : 0) + (d.bar ? 2 : 0) + (d.ground ? 4 : 0), size = Int((d.scale * 100).rounded())
        let raw = ["L1", d.rect.rawValue, list(d.slots), d.round.rawValue, list(d.roundSlots), list(d.inline), d.font.rawValue, d.weight.rawValue, d.align.rawValue, "\(size)", "\(flags)",
                   d.moments.map(\.rawValue).sorted().joined(separator: ","), FamilyKhatma.plain(d.name, 40), words ? Self.clean(d.text) : ""].joined(separator: "|")
        return Data(raw.utf8).base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
    }
    public func link(words: Bool) -> String { "najwa://design#" + code(words: words) }

    /// Finds the link inside a whole message, or takes the bare code. Always a design of its own, never one that is already here.
    public static func decode(_ message: String) -> LockDesign? {
        guard message.utf8.count <= 20_000 else { return nil }
        var code = message.trimmingCharacters(in: .whitespacesAndNewlines)
        if let r = code.range(of: "design#") { code = String(code[r.upperBound...]) }
        code = String(code.prefix { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") })
        guard !code.isEmpty, code.count <= codeMost else { return nil }
        code = code.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while code.count % 4 != 0 { code += "=" }
        guard let data = Data(base64Encoded: code), let raw = String(data: data, encoding: .utf8) else { return nil }
        let f = raw.split(separator: "|", maxSplits: 13, omittingEmptySubsequences: false).map(String.init)
        guard f.count == 14, f[0] == "L1" else { return nil }
        func list(_ s: String, _ most: Int) -> [LockSlot]? {
            let parts = s.split(separator: ",", omittingEmptySubsequences: false), slots = parts.compactMap { LockSlot(rawValue: String($0)) }
            return slots.count == parts.count && (1...most).contains(slots.count) ? slots : nil
        }
        let times = f[11].split(separator: ","), moments = times.compactMap { LockMoment(rawValue: String($0)) }
        guard let rect = LockRect(rawValue: f[1]), let slots = list(f[2], 4), let round = LockRound(rawValue: f[3]), let roundSlots = list(f[4], 2), let inline = list(f[5], 2),
              let font = LockFont(rawValue: f[6]), let weight = LockWeight(rawValue: f[7]), let align = LockAlign(rawValue: f[8]),
              let size = Int(f[9]), (80...130).contains(size), let flags = Int(f[10]), (0...7).contains(flags), moments.count == times.count else { return nil }
        var d = LockDesign(id: UUID().uuidString, name: FamilyKhatma.plain(f[12], 40), rect: rect, slots: slots, round: round, roundSlots: roundSlots, inline: inline, font: font, weight: weight, align: align,
                           mark: flags & 1 > 0, bar: flags & 2 > 0, ground: flags & 4 > 0, moments: Set(moments))
        d.scale = Double(size) / 100; d.text = clean(f[13])
        return d.sanitized()
    }
    /// Words without hidden characters: the lines stay, five at most, but no marks that turn the text around.
    static func clean(_ s: String) -> String {
        let short = String(String.UnicodeScalarView(s.unicodeScalars.prefix(400)))
        let lines = short.split(whereSeparator: \.isNewline).map { Mosque.clean(String($0)) }.filter { !$0.isEmpty }
        return String(String.UnicodeScalarView(lines.prefix(5).joined(separator: "\n").unicodeScalars.prefix(200)))
    }
}
