import XCTest
@testable import NajwaCore

/// The city lists travel packed: they must read exactly as the plain ones do.
final class PackedTests: XCTestCase {
    private var root: URL { URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../..").standardizedFileURL }
    func testEveryPackedListIsThePlainOne() throws {
        let plain = root.appendingPathComponent("../app/src/main/assets").standardizedFileURL, packed = root.appendingPathComponent("Data"), fm = FileManager.default
        var seen = 0
        for folder in try fm.contentsOfDirectory(atPath: plain.path) where folder.hasPrefix("cities") {
            for f in try fm.contentsOfDirectory(atPath: plain.appendingPathComponent(folder).path) where f.hasSuffix(".tsv") {
                let a = try Data(contentsOf: plain.appendingPathComponent(folder + "/" + f)), b = Packed.data(packed.appendingPathComponent(folder + "/" + f))
                XCTAssertTrue(a == b, folder + "/" + f); seen += 1
            }
        }
        XCTAssertGreaterThan(seen, 200)
        XCTAssertNil(Packed.data(packed.appendingPathComponent("cities/none.tsv")))
    }
    /// The list made ready once finds what looking through it line by line finds, in the same order.
    func testCitiesAreFoundAsLineByLine() throws {
        let c = CityCatalog(root: root.appendingPathComponent("Data"))
        for (code, arab) in [("KW", true), ("JO", true), ("TR", false), ("BD", false)] {
            let country = CatalogCountry(code: code, arabicName: arab ? "x" : nil), text = try XCTUnwrap(Packed.text(root.appendingPathComponent("Data/\(arab ? "cities" : "cities-world")/\(code).tsv")))
            let rows = text.split(separator: "\n").map { $0.split(separator: "\t", maxSplits: 6, omittingEmptySubsequences: false) }
            let keys = rows.map { NajwaFormat.searchKey("\($0[1])|\($0[2])|\($0[6])") }
            for term in ["ال", "الـكويت", "İst", "ist", "ANKARA", "é", "ঢা", "ঢাকা", "عم", "عمّان", " a", "|", "zzzz"] {
                let key = NajwaFormat.searchKey(term)
                XCTAssertEqual(c.search(country, term: term).map(\.id), rows.indices.filter { keys[$0].contains(key) }.prefix(100).map { String(rows[$0][0]) }, code + " " + term)
            }
            XCTAssertEqual(c.search(country, term: "a", limit: 2).count, 2)
        }
    }
    /// Bytes of plain letters say what `contains` says.
    func testHolds() {
        for (a, b) in [("قل هو الله احد", "الله"), ("قل هو الله احد", "احد "), ("", ""), ("ا", ""), ("", "ا"), ("با", "ب"), ("ab", "abc")] { XCTAssertEqual(a.holds(b), a.contains(b), a + "|" + b) }
    }
}
