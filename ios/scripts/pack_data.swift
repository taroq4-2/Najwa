// Makes the app small without losing anything: the city lists and Najwa's own texts, compressed (LZMA) as the app reads them.
// Run from the ios folder: swift scripts/pack_data.swift
// Then the core test PackedTests: it reads every list with the app's own reader and compares it with the plain one.
import Foundation
let fm = FileManager.default, here = URL(fileURLWithPath: fm.currentDirectoryPath)
/// A city list by its columns, which pack a fifth smaller than its rows; read back by `Packed.rows`. Nil when a row would not come back exactly.
func columns(_ d: Data) -> Data? {
    guard d.last == 10, let text = String(data: d, encoding: .utf8) else { return nil }
    let rows = text.split(separator: "\n", omittingEmptySubsequences: false).dropLast().map { $0.split(separator: "\t", omittingEmptySubsequences: false).map(String.init) }
    func degrees(_ s: String) -> Int32? {
        let minus = s.hasPrefix("-"), p = s.drop { $0 == "-" }.split(separator: ".", omittingEmptySubsequences: false).map(String.init), f = p.count == 2 ? p[1] : ""
        guard (1...2).contains(p.count), f.count <= 5, !f.hasSuffix("0"), p.count == 1 || !f.isEmpty, let a = Int32(p[0]), String(a) == p[0], let b = Int32(f + String(repeating: "0", count: 5 - f.count)), a > 0 || b > 0 || !minus else { return nil }
        return (minus ? -1 : 1) * (a * 100_000 + b)
    }
    var numbers = [[Int32]](repeating: [], count: 3), words = [String](repeating: "", count: 4), last = 0
    for r in rows {
        guard r.count == 7, let id = Int(r[0]), String(id) == r[0], let step = Int32(exactly: id - last), let lat = degrees(r[3]), let lon = degrees(r[4]), !r.joined().unicodeScalars.contains(where: { $0.value == 1 || $0.value == 13 }) else { return nil }
        last = id
        numbers[0].append(step); numbers[1].append(lat); numbers[2].append(lon)
        words[0] += r[1] + "\n"; words[2] += r[5] + "\n"; words[3] += r[6] + "\n"
        words[1] += (r[2].utf8.starts(with: r[1].utf8) ? String(decoding: r[2].utf8.dropFirst(r[1].utf8.count), as: UTF8.self) : "\u{01}" + r[2]) + "\n"
    }
    var out = Data("NJC1".utf8)
    for k in 0..<4 { out.append(UInt8(truncatingIfNeeded: rows.count >> (8 * k))) }
    for c in numbers { for k in 0..<4 { out.append(contentsOf: c.map { UInt8(truncatingIfNeeded: $0 >> Int32(8 * k)) }) } }
    for w in words { out.append(contentsOf: w.utf8) }
    return out
}
func pack(_ from: URL, _ to: URL) throws {
    let plain = try Data(contentsOf: from), raw = (from.pathExtension == "tsv" ? columns(plain) ?? plain : plain) as NSData, small = try raw.compressed(using: .lzma)
    guard try small.decompressed(using: .lzma) == raw else { fatalError("not the same again: \(from.lastPathComponent)") }
    if (try? Data(contentsOf: to)) != small as Data { try (small as Data).write(to: to) }
}
var before = 0
for folder in ["cities", "cities-world"] {
    let source = here.appendingPathComponent("../app/src/main/assets/\(folder)").standardizedFileURL, target = here.appendingPathComponent("Data/\(folder)")
    try fm.createDirectory(at: target, withIntermediateDirectories: true)
    for n in try fm.contentsOfDirectory(atPath: source.path).sorted() where n.hasSuffix(".tsv") { try pack(source.appendingPathComponent(n), target.appendingPathComponent(n + ".lzma")); before += 1 }
}
for n in ["quiz", "learn"] {
    let source = here.appendingPathComponent("content/\(n).json")
    if fm.fileExists(atPath: source.path) { try pack(source, here.appendingPathComponent("Najwa/\(n).json.lzma")); before += 1 }
}
print(before, "files packed")
