import Foundation

// The challenge beside the rest of the day: when its question may be asked for, and its week in a few numbers.

/// The question of the day comes at the chosen minute. Near a prayer, or while its silence lasts, it waits until five minutes after.
public func quizMoment(_ day: CivilDate, _ prayers: [PrayerEvent], _ p: Preferences) -> Date? {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = p.city.timeZone
    let minute = min(max(p.quizReminderAt, 0), 1439)
    guard var at = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: minute / 60, minute: minute % 60)) else { return nil }
    let spans = prayers.sorted { $0.time < $1.time }.map { $0.time.addingTimeInterval(-600)..<$0.time.addingTimeInterval(Double(max(p.silence($0), 1)) * 60) }
    var before: Date?
    for s in spans where s.contains(at) { before = before ?? s.lowerBound.addingTimeInterval(-300); at = s.upperBound.addingTimeInterval(300) }
    if CivilDate(at, in: p.city.timeZone) == day { return at }
    // After midnight it would be another day's question: then a little before that prayer, or not at all.
    guard let before, CivilDate(before, in: p.city.timeZone) == day, !spans.contains(where: { $0.contains(before) }) else { return nil }
    return before
}

/// The challenge over seven days. Told beside the week's worship and never added to it.
public struct QuizWeek: Equatable, Sendable {
    /// Questions of the day answered, and rightly; tests finished, and the best of them in a hundred.
    public let answered: Int, right: Int, tests: Int, best: Int?
    public var isEmpty: Bool { answered == 0 && tests == 0 }
    public static func build(_ s: QuizState, _ day: CivilDate, zone: TimeZone) -> QuizWeek {
        let first = day.adding(days: -6), daily = (0..<7).compactMap { s.daily[day.adding(days: -$0).description] }
        let tests = s.results.filter { (first...day).contains(CivilDate($0.day, in: zone)) }
        return QuizWeek(answered: daily.count, right: daily.filter { $0 }.count, tests: tests.count, best: tests.map(\.percent).max())
    }
}
