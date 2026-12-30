import Foundation

/// Files the app carries packed (LZMA), so that it stays small: read whole, exactly as they were.
public enum Packed {
    public static func data(_ url: URL) -> Data? {
        if let small = try? Data(contentsOf: url.appendingPathExtension("lzma")), let raw = try? (small as NSData).decompressed(using: .lzma) { return raw.starts(with: mark) ? rows(raw as Data) : raw as Data }
        return try? Data(contentsOf: url)
    }
    public static func text(_ url: URL) -> String? { data(url).flatMap { String(data: $0, encoding: .utf8) } }

    /// A city list packed by its columns begins with this.
    static let mark = Data("NJC1".utf8)
    /// The rows of a city list again, byte for byte. As scripts/pack_data.swift writes it: the mark, the number of rows, then each row's
    /// id (as a step from the one before), latitude and longitude (in hundred-thousandths), four bytes each and like bytes together,
    /// then the names, the search terms (without the name they begin with), the zones and the regions, a line for each row.
    static func rows(_ d: Data) -> Data? {
        let b = [UInt8](d), tab = UInt8(9), line = UInt8(10)
        guard b.count >= 8 else { return nil }
        let n = Int(b[4]) | Int(b[5]) << 8 | Int(b[6]) << 16 | Int(b[7]) << 24, texts = 8 + n * 12
        guard texts <= b.count else { return nil }
        func number(_ column: Int, _ i: Int) -> Int {
            let at = 8 + column * n * 4 + i
            return Int(Int32(bitPattern: UInt32(b[at]) | UInt32(b[at + n]) << 8 | UInt32(b[at + 2 * n]) << 16 | UInt32(b[at + 3 * n]) << 24))
        }
        // Where each of the four columns of words begins.
        var at = [texts], seen = 0
        for i in texts..<b.count where b[i] == line { seen += 1; if seen % max(n, 1) == 0, at.count < 4 { at.append(i + 1) } }
        guard at.count == 4, seen == n * 4 else { return nil }
        var out = [UInt8](), id = 0
        out.reserveCapacity(b.count * 2)
        func digits(_ v: Int) { out.append(contentsOf: String(v).utf8) }
        func degrees(_ v: Int) {
            if v < 0 { out.append(45) }
            let a = abs(v)
            digits(a / 100_000)
            var rest = a % 100_000, unit = 10_000
            if rest > 0 { out.append(46) }
            while rest > 0 { out.append(48 + UInt8(rest / unit)); rest %= unit; unit /= 10 }
        }
        func word(_ column: Int) -> Range<Int> {
            let from = at[column]
            var to = from
            while b[to] != line { to += 1 }
            at[column] = to + 1
            return from..<to
        }
        for i in 0..<n {
            id += number(0, i)
            let name = word(0), terms = word(1), zone = word(2), region = word(3)
            digits(id); out.append(tab)
            out += b[name]; out.append(tab)
            // 1: terms that do not begin with the name.
            if b[terms.lowerBound] == 1 { out += b[(terms.lowerBound + 1)..<terms.upperBound] } else { out += b[name]; out += b[terms] }
            out.append(tab)
            degrees(number(1, i)); out.append(tab)
            degrees(number(2, i)); out.append(tab)
            out += b[zone]; out.append(tab)
            out += b[region]; out.append(line)
        }
        return Data(out)
    }
}
