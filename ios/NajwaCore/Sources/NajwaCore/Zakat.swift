import Foundation

/// Zakat on wealth held for a lunar year: cash, gold, silver, trade goods and money owed to you, less debts due now.
/// The nisab is 85 g of pure gold or 595 g of silver; the person enters today's prices, so nothing is fetched.
public enum NisabBasis: String, Codable, Sendable, CaseIterable { case lower = "LOWER", gold = "GOLD", silver = "SILVER" }

public struct ZakatInput: Codable, Equatable, Sendable {
    public var cash = 0.0
    public var gold24 = 0.0, gold22 = 0.0, gold21 = 0.0, gold18 = 0.0
    public var silver = 0.0, trade = 0.0, receivable = 0.0, debts = 0.0
    public var goldPrice = 0.0, silverPrice = 0.0
    public var basis = NisabBasis.lower
    public var currency = ""
    public init() {}
    public func sanitized() -> ZakatInput {
        func c(_ v: Double) -> Double { v.isFinite ? min(max(v, 0), 1e13) : 0 }
        var i = self
        i.cash = c(cash); i.gold24 = c(gold24); i.gold22 = c(gold22); i.gold21 = c(gold21); i.gold18 = c(gold18)
        i.silver = c(silver); i.trade = c(trade); i.receivable = c(receivable); i.debts = c(debts)
        i.goldPrice = c(goldPrice); i.silverPrice = c(silverPrice); i.currency = String(currency.prefix(8))
        return i
    }
}

public struct ZakatResult: Equatable, Sendable {
    public let pureGold, goldValue, silverValue, total: Double
    /// Nil when the price the chosen nisab needs is missing.
    public let nisab: Double?
    public let due: Double
    /// A price the answer still waits for: with it, zakat could be due though it does not show yet.
    public var missing: Metal? = nil
    public enum Metal: Sendable { case gold, silver }
    public var reached: Bool { if let n = nisab { return total >= n && total > 0 }; return false }
}

public enum Zakat {
    public static let goldNisabGrams = 85.0, silverNisabGrams = 595.0, rate = 0.025
    public static func pureGold(_ i: ZakatInput) -> Double { i.gold24 + i.gold22 * 22 / 24 + i.gold21 * 21 / 24 + i.gold18 * 18 / 24 }
    /// The single metal this wealth is made of, when it is nothing else.
    static func only(_ i: ZakatInput) -> ZakatResult.Metal? {
        guard i.cash + i.trade + i.receivable == 0 else { return nil }
        let gold = pureGold(i) > 0, silver = i.silver > 0
        return gold == silver ? nil : gold ? .gold : .silver
    }
    public static func nisab(_ i: ZakatInput) -> Double? {
        let gold = i.goldPrice > 0 ? i.goldPrice * goldNisabGrams : nil
        let silver = i.silverPrice > 0 ? i.silverPrice * silverNisabGrams : nil
        // Gold alone, or silver alone, is weighed against its own nisab whatever the basis chosen for money.
        switch only(i) { case .gold: return gold; case .silver: return silver; case nil: break }
        switch i.basis {
        case .gold: return gold
        case .silver: return silver
        case .lower: return [gold, silver].compactMap { $0 }.min()
        }
    }
    /// A Hijri day kept as month*100+day, or 0.
    public static func cleanHawl(_ day: Int) -> Int { (1...12).contains(day / 100) && (1...30).contains(day % 100) ? day : 0 }
    public static func of(_ input: ZakatInput) -> ZakatResult {
        let i = input.sanitized()
        let pure = pureGold(i)
        let goldValue = pure * i.goldPrice, silverValue = i.silver * i.silverPrice
        let total = max(i.cash + goldValue + silverValue + i.trade + i.receivable - i.debts, 0)
        let n = nisab(i)
        let due = (n != nil && total >= n! && total > 0) ? total * rate : 0
        // Grams without a price count for nothing, and the lower nisab is not known from one price alone.
        var missing: ZakatResult.Metal?
        if pure > 0 && i.goldPrice == 0 { missing = .gold }
        else if i.silver > 0 && i.silverPrice == 0 { missing = .silver }
        else if due == 0 && total > 0 && i.basis == .lower && only(i) == nil { missing = i.silverPrice == 0 ? .silver : i.goldPrice == 0 ? .gold : nil }
        else if n == nil && total > 0 { missing = i.basis == .silver ? .silver : .gold }
        return ZakatResult(pureGold: pure, goldValue: goldValue, silverValue: silverValue, total: total, nisab: n, due: due, missing: missing)
    }
}

/// Whether [date] is the person's zakat day; a 30th this month does not have falls on its last day.
/// The year must have gone round first: the day it begins, and the months after it, owe nothing.
public func zakatDue(_ date: CivilDate, _ p: Preferences) -> Bool {
    if p.zakatSince > 0 && date.epochDay - p.zakatSince < 353 { return false }
    let hawl = Zakat.cleanHawl(p.zakatHawl)
    guard hawl > 0, let month = Hijri.month(date, offset: p.hijriOffset), let day = Hijri.day(date, offset: p.hijriOffset), month == hawl / 100 else { return false }
    if day == hawl % 100 { return true }
    return hawl % 100 == 30 && day == 29 && Hijri.month(date.adding(days: 1), offset: p.hijriOffset) != month
}
