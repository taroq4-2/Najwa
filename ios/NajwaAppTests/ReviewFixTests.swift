import XCTest
import NajwaCore
@testable import Najwa

@MainActor final class ReviewFixTests: XCTestCase {
    func testAmountsAsPeopleWriteThem() {
        let cases: [(String, Double)] = [("10,000", 10_000), ("10000", 10_000), ("1,234,567", 1_234_567), ("10.5", 10.5), ("١٠٫٥", 10.5), ("١٠٬٠٠٠", 10_000), ("1,234.56", 1234.56), ("1.234,56", 1234.56), ("0.250", 0.25), ("۲۵۰", 250), ("12.345", 12.345), ("", 0), ("abc", 0)]
        for (t, v) in cases { XCTAssertEqual(parseAmount(t, decimalComma: false), v, accuracy: 0.0001, t) }
        XCTAssertEqual(parseAmount("10,5", decimalComma: true), 10.5); XCTAssertEqual(parseAmount("10.000", decimalComma: true), 10_000)
        XCTAssertEqual(parseAmount("0,250", decimalComma: false), 0.25)
    }
    func testTafsirPhrasesAreFoundInTheMushaf() throws {
        let m = try XCTUnwrap(Mushaf.shared())
        // The nineteen ayahs whose quoted words were misspelt in the tafsir file.
        for (s, a, words) in [(39, 6, "لا إله إلا هو"), (10, 90, "فرعون وجنوده"), (28, 9, "وهم لا يشعرون"), (2, 75, "أفتطمعون"), (16, 1, "عما يشركون"), (29, 14, "فلبث فيهم"), (25, 63, "الذين يمشون"), (48, 26, "على رسوله")] {
            let v = try XCTUnwrap(m.verses.first { $0.sura == s && $0.aya == a })
            XCTAssertTrue(TafsirStore.text(s, a)?.contains(words) == true, "\(s):\(a) tafsir")
            XCTAssertNotNil(findPhrase(v.text, words), "\(s):\(a) in the mushaf")
        }
        // A phrase is never lit in the middle of another word; a joined particle is no obstacle.
        XCTAssertNil(findPhrase("وَمَتِّعُوهُنَّ عَلَى", "متع"))
        XCTAssertNotNil(findPhrase("وَٱلۡأَرۡضِ وَمَا", "الأرض"))
        let v236 = try XCTUnwrap(m.verses.first { $0.sura == 2 && $0.aya == 236 })
        if let r = findPhrase(v236.text, "متاعا") { XCTAssertFalse(v236.text[r].contains("هُنَّ"), String(v236.text[r])); XCTAssertEqual(String(v236.text[r]), "مَتَٰعَۢا") }
        var found = 0, all = 0
        for v in m.verses.prefix(600) { for g in Tafsir.glosses(TafsirStore.text(v.sura, v.aya) ?? "") where !g.phrase.isEmpty { all += 1; if findPhrase(v.text, g.phrase) != nil { found += 1 } } }
        XCTAssertGreaterThan(Double(found) / Double(all), 0.85, "\(found) of \(all)")
        // The words the reviewers named: each step now shows the word it explains.
        func words(_ s: Int, _ a: Int) throws -> [Gloss] { let v = try XCTUnwrap(m.verses.first { $0.sura == s && $0.aya == a }); return Tafsir.glosses(TafsirStore.text(s, a) ?? "", in: v.text) }
        XCTAssertTrue(try words(2, 83).contains { $0.phrase.unicodeScalars.starts(with: "حُس".unicodeScalars) })
        XCTAssertTrue(try words(10, 15).contains { $0.phrase == "قُلۡ" || $0.phrase.hasPrefix("قُلۡ ") })
        XCTAssertTrue(try words(13, 42).contains { $0.phrase.contains("الكافر") && $0.other })
        XCTAssertGreaterThan(try words(2, 286).count, 4); XCTAssertGreaterThan(try words(2, 43).filter { $0.place != nil }.count, 0)
        // In the whole mushaf the commentator's own spelling is the exception.
        var other = 0, placed = 0
        for v in m.verses { for g in Tafsir.glosses(TafsirStore.text(v.sura, v.aya) ?? "", in: v.text) where g.place != nil { placed += 1; if g.other { other += 1 } } }
        XCTAssertGreaterThan(placed, 20_000); XCTAssertLessThan(Double(other) / Double(placed), 0.03, "\(other) of \(placed)")
    }
    func testZakatTravelsWithTheBackup() throws {
        let old = ZakatStore.load(), k = ZakatStore.karat, paid = ZakatStore.paid
        defer { ZakatStore.save(old); ZakatStore.karat = k; ZakatStore.paid = paid }
        ZakatStore.paid = [.init(date: 1_790_000_000, amount: 250, currency: "SAR")]
        var i = ZakatInput(); i.cash = 1234; ZakatStore.save(i); ZakatStore.karat = 18
        let a = try Backup.open(try Backup.make(Preferences(), WorshipState(), password: nil), password: nil, current: Preferences(), worship: WorshipState())
        XCTAssertEqual(a.zakat?.cash, 1234); XCTAssertEqual(a.karat, 18)
        XCTAssertEqual(a.zakatPaid?.map(\.amount), [250]); XCTAssertEqual(a.zakatPaid?.first?.currency, "SAR")
        // A damaged file says so, and never stops the app.
        for bad in ["[1,2]", "5", "{\"version\":2,\"prefs\":7,\"worship\":[]}", "{\"version\":2,\"zakat\":\"x\"}"] {
            XCTAssertThrowsError(try Backup.open(Data(bad.utf8), password: nil, current: Preferences(), worship: WorshipState()), bad)
        }
    }
}
