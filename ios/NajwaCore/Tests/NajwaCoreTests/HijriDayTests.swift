import XCTest
@testable import NajwaCore

/// The Hijri date moved by a day stays one date from midnight to midnight, also when the clocks change.
final class HijriDayTests: XCTestCase {
    func testOneDateThroughTheDayTheClocksChange() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "Europe/London")), en = Locale(identifier: "en_GB")
        var c = Calendar(identifier: .gregorian); c.timeZone = zone
        for (month, day) in [(3, 28), (3, 29), (3, 30), (10, 24), (10, 25), (10, 26)] {
            let start = try XCTUnwrap(c.date(from: DateComponents(year: 2026, month: month, day: day))), end = try XCTUnwrap(c.date(byAdding: .day, value: 1, to: start))
            for offset in -2...2 {
                let all = Set(stride(from: start, to: end, by: 1800).map { NajwaFormat.hijri($0, zone: zone, offset: offset, digits: .latin, locale: en) })
                XCTAssertEqual(all.count, 1, "\(day)/\(month), \(offset): \(all.sorted())")
            }
        }
    }
}
