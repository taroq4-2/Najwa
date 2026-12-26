import XCTest
import ImageIO
import PDFKit
import SwiftUI
import NajwaCore
@testable import Najwa

/// The certificates as files: what a printer, a search and a listener find in them.
@MainActor final class QuizCertificateAppTests: XCTestCase {
    private func result(_ level: QuizLevel, right: Int, of total: Int, name: String = "محمد بن عبدالرحمن") throws -> QuizResult {
        let bank = try XCTUnwrap(QuizBank.inNajwa())
        var rng = SeededRandom(9), state = QuizState()
        state.level = level; state.count = total
        let qs = bank.pick(state, level: level, mushaf: nil, using: &rng)
        var r = QuizResult(date: Date(timeIntervalSince1970: 1_798_000_000), level: level, name: name, answers: qs.enumerated().map { i, q in QuizAnswer(question: q, chosen: i < right ? q.answer : (q.answer + 1) % 4) }, seconds: 300)
        r.id = "app-\(level.rawValue)-\(right)-\(total)"
        return r
    }
    private func keep(_ url: URL, _ name: String) { let a = XCTAttachment(contentsOfFile: url); a.name = name; a.lifetime = .keepAlways; add(a) }

    /// Every level, in every template, is one A4 sheet on its side with its number, and then the questions.
    func testEveryLevelInEveryTemplate() throws {
        for (i, look) in QuizLook.allCases.enumerated() {
            for level in QuizLevel.allCases {
                var r = try result(level, right: [9, 8, 17, 20][level.rawValue - 1], of: level < .advanced ? 10 : 20)
                r.look = look.rawValue
                let url = try XCTUnwrap(QuizPDF.file(r, prefs: Preferences())), pdf = try XCTUnwrap(PDFDocument(url: url)), page = try XCTUnwrap(pdf.page(at: 0))
                XCTAssertEqual(page.bounds(for: .mediaBox).size, CGSize(width: 842, height: 595)); XCTAssertEqual(pdf.pageCount, level < .advanced ? 2 : 3)
                XCTAssertTrue((page.string ?? "").contains(r.serial), "\(look) \(level): the number can be copied")
                XCTAssertTrue((pdf.page(at: 1)?.string ?? "").contains(r.serial))
                if level.rawValue == i + 2 { keep(url, "cert-\(look.rawValue)-\(level.rawValue).pdf") }
            }
        }
    }
    func testPDFSaysWhatItIs() throws {
        let r = try result(.medium, right: 8, of: 10), url = try XCTUnwrap(QuizPDF.file(r, prefs: Preferences())), pdf = try XCTUnwrap(PDFDocument(url: url))
        let a = pdf.documentAttributes ?? [:]
        XCTAssertTrue((a[PDFDocumentAttribute.titleAttribute] as? String ?? "").contains(T("cert_title_pass"))); XCTAssertEqual(a[PDFDocumentAttribute.authorAttribute] as? String, T("system_brand")); XCTAssertEqual(a[PDFDocumentAttribute.subjectAttribute] as? String, r.serial)
        // Its title is drawn as shapes: the words still have to be there.
        let words = pdf.page(at: 0)?.string ?? ""
        XCTAssertTrue(words.contains(T("cert_title_pass")), words); XCTAssertTrue(words.contains(T("cert_honest").prefix(12)), words)
        // Tagged, for whoever listens to it.
        var tree: CGPDFDictionaryRef?
        let paper = try XCTUnwrap(CGPDFDocument(url as CFURL)), catalog = try XCTUnwrap(paper.catalog)
        XCTAssertTrue(CGPDFDictionaryGetDictionary(catalog, "StructTreeRoot", &tree), "tagged"); withExtendedLifetime(paper) {}
        XCTAssertTrue(url.lastPathComponent.hasPrefix(T("cert_file_pass"))); XCTAssertTrue(url.lastPathComponent.hasSuffix("محمد بن عبدالرحمن.pdf"), url.lastPathComponent)
    }
    /// The same certificate at any later time: the name may be corrected, the number stays.
    func testNumberStaysWhenRenamedAndDressed() throws {
        let before = QuizStore.load(); defer { QuizModel.shared.restore(before) }
        var s = QuizState(); s.name = "سارة"
        let old = try result(.easy, right: 9, of: 10, name: "سارة"); s.record(old); s.record(try result(.medium, right: 8, of: 10, name: "سارة"))
        let quiz = QuizModel.shared
        quiz.restore(s); quiz.sign(old.id, "  عمر "); quiz.dress(old.id, .night)
        let d = try XCTUnwrap(quiz.document(old.id))
        XCTAssertEqual(d.name, "عمر"); XCTAssertEqual(d.look, .night); XCTAssertEqual(d.serial, old.serial)
        XCTAssertEqual(quiz.state.name, "سارة", "an older one renamed for a child leaves the next ones alone")
        XCTAssertEqual(quiz.document("app-2-8-10")?.look, .woven); XCTAssertEqual(quiz.state.look, "night")
        XCTAssertEqual(QuizStore.load(), quiz.state)
        XCTAssertTrue(PDFDocument(url: try XCTUnwrap(QuizPDF.file(d, prefs: Preferences())))?.page(at: 0)?.string?.contains(old.serial) == true)
    }
    func testCertificateForAllFourLevels() throws {
        let before = QuizStore.load(); defer { QuizModel.shared.restore(before) }
        var s = QuizState(); s.name = "سارة أحمد"
        for l in QuizLevel.allCases { s.record(try result(l, right: 8, of: 10, name: "سارة أحمد")) }
        let c = try XCTUnwrap(s.completions.first), url = try XCTUnwrap(QuizPDF.file(.all(c), prefs: Preferences())), pdf = try XCTUnwrap(PDFDocument(url: url))
        XCTAssertEqual(pdf.pageCount, 1); XCTAssertTrue(pdf.page(at: 0)?.string?.contains(c.serial) == true)
        keep(url, "cert-all.pdf")
        // Kept in the backup with everything else.
        QuizModel.shared.restore(s)
        let data = try Backup.make(Preferences(), WorshipState(), password: nil)
        XCTAssertEqual(try Backup.open(data, password: nil, current: Preferences(), worship: WorshipState()).quiz?.completions, [c])
        QuizModel.shared.restore(QuizState()); XCTAssertTrue(QuizStore.load().completions.isEmpty)
    }
    /// The tall picture is four by five, and carries its words.
    func testPictureCarriesItsDescription() throws {
        let d = QuizDocument.test(try result(.expert, right: 19, of: 20)), url = try XCTUnwrap(QuizPDF.picture(d, prefs: Preferences()))
        XCTAssertEqual(url.pathExtension, "png")
        let source = try XCTUnwrap(CGImageSourceCreateWithURL(url as CFURL, nil)), p = try XCTUnwrap(CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any])
        XCTAssertEqual(p[kCGImagePropertyPixelWidth] as? Int, 1080); XCTAssertEqual(p[kCGImagePropertyPixelHeight] as? Int, 1350)
        XCTAssertTrue(((p[kCGImagePropertyPNGDictionary] as? [CFString: Any])?[kCGImagePropertyPNGDescription] as? String ?? "").contains("محمد"), "\(p)")
        keep(url, "cert-tall.png")
    }
    /// A shelf of certificates is drawn on the page itself: each has to be quick.
    func testThumbnailIsQuick() throws {
        let d = QuizDocument.test(try result(.expert, right: 19, of: 20))
        _ = QuizPDF.image(d, prefs: Preferences(), width: 520)
        let t = Date(); for _ in 0..<5 { _ = QuizPDF.image(d, prefs: Preferences(), width: 520) }
        let each = Date().timeIntervalSince(t) / 5
        print("THUMB \(Int(each * 1000)) ms"); XCTAssertLessThan(each, 0.25)
    }
}
