import AppIntents
import SwiftUI
import UserNotifications
import WidgetKit
import NajwaCore

// What a touch on the changing dhikr does: another one (`NextDhikrIntent`), one more said, or kept among the loved.

extension Preferences {
    /// With details hidden no count stands in a widget, so a touch there brings another dhikr.
    var dhikrTap: DhikrTap { hideDetails && dhikr.tap == .count ? .next : dhikr.tap }
    /// The plan where others can read or hear it: with details hidden, without the words the person wrote, loved or not.
    var dhikrForAll: DhikrPlan { var d = dhikr; if hideDetails { d.own = [] }; return d }
}

extension DhikrDeck {
    /// The moment as the widgets show it: who is excused has no adhkar after a prayer.
    static func moment(_ date: Date, _ p: Preferences, _ log: PrayerLog) -> DhikrMoment? {
        moment(date, p, excused: p.prayerLog && log.excusedNow(WorshipDay.today(date, p)))
    }
}

/// How many times it was said, of how many.
struct DhikrSaid: Equatable {
    var count: Int, target: Int
    var full: Bool { count >= target }
    var share: Double { target > 0 ? min(Double(count) / Double(target), 1) : 0 }
    static func of(_ d: Dhikr, _ state: WorshipState, _ p: Preferences, _ date: Date, moment: DhikrMoment?) -> DhikrSaid? {
        state.said(d, moment: moment, plan: p.dhikr, day: WorshipDay.today(date, p)).map { DhikrSaid(count: $0.count, target: $0.target) }
    }
}

/// The dhikr under the finger stays while it is counted: nobody counts words that change every minute.
enum DhikrHold {
    private static let key = "najwa.dhikr.hold"
    /// After the last touch, and once the count is full.
    static let wait = 180.0, rest = 45.0
    static func set(_ text: String, until: Date) { SettingsStore.defaults.set(["text": text, "until": until.timeIntervalSince1970] as [String: Any], forKey: key) }
    static func clear() { SettingsStore.defaults.removeObject(forKey: key) }
    static func now(_ date: Date = Date()) -> (text: String, until: Date)? {
        guard let d = SettingsStore.defaults.dictionary(forKey: key), let text = d["text"] as? String, let until = d["until"] as? Double,
              until > date.timeIntervalSince1970, until < date.timeIntervalSince1970 + 2 * wait else { return nil }
        return (text, Date(timeIntervalSince1970: until))
    }
}

/// One more of the dhikr on the widget. Recorded once: among the adhkar of the hour, or in the tasbeeh of the day.
struct CountDhikrIntent: AppIntent {
    static let title: LocalizedStringResource = "dhikr_count_intent"
    static let isDiscoverable = false
    @Parameter(title: "dhikr_count_intent") var words: String
    init() {}
    init(_ d: Dhikr) { words = d.text }
    func perform() async throws -> some IntentResult {
        let p = SettingsStore.load(), now = Date(), moment = DhikrDeck.moment(now, p, WorshipFile.load().log), day = WorshipDay.today(now, p)
        guard let d = Self.dhikr(words, p, moment) else { return .result() }
        let (state, touch) = WorshipFile.mutate { $0.say(d, moment: moment, plan: p.dhikr, day: day) }
        switch touch {
        case .counted: DhikrHold.set(d.text, until: now.addingTimeInterval(DhikrHold.wait))
        case .complete:
            DhikrHold.set(d.text, until: now.addingTimeInterval(DhikrHold.rest))
            if let hour = moment?.hour, state.left(hour, day) == 0 { await Self.said(hour) }
            reloadNajwaWidgets(["NajwaDayWidget", "NajwaHasanatWidget", "NajwaNowWidget", "NajwaAdhkarWidget"])
        case .nothing:
            // Said in full: the next touch goes on to another, and this one begins again when it returns.
            WorshipFile.mutate { $0.reopen(d) }
            DhikrHold.clear(); DhikrSkip.bump(p)
        }
        reloadDhikrWidgets()
        await MainActor.run { NotificationCenter.default.post(name: .najwaOpenPage, object: nil) }
        return .result()
    }
    /// The hour's own first: «three times» belongs to it.
    static func dhikr(_ words: String, _ p: Preferences, _ moment: DhikrMoment?) -> Dhikr? {
        moment.flatMap { Adhkar.items($0.category).first { $0.text == words } } ?? p.dhikr.find(words)
    }
    /// The last of them: today's reminder has nothing left to say.
    private static func said(_ c: AdhkarCategory) async {
        let center = UNUserNotificationCenter.current(), end = Date().timeIntervalSince1970 + 12 * 3600
        let ids = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix(c.rawValue + "Adhkar:") && ($0.split(separator: ":").last.flatMap { Double($0) } ?? .infinity) < end }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }
}

/// The heart on the widget. It runs in the app, which holds the settings.
struct LoveDhikrIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "dhikr_love"
    static let isDiscoverable = false
    @Parameter(title: "dhikr_love") var words: String
    /// What the heart becomes, so that a touch sent twice changes nothing.
    @Parameter(title: "dhikr_love") var on: Bool
    init() {}
    init(_ d: Dhikr, on: Bool) { words = d.text; self.on = on }
    func perform() async throws -> some IntentResult {
        var p = SettingsStore.load()
        if p.dhikr.find(words) != nil { p.dhikr.love(words, on); SettingsStore.save(p) }
        reloadDhikrWidgets()
        await MainActor.run { NotificationCenter.default.post(name: .najwaOpenPage, object: nil) }
        return .result()
    }
}

/// The heart: full when the dhikr is among the loved.
struct DhikrHeart: View {
    let on: Bool, ink: DhikrInk
    var body: some View {
        Image(systemName: on ? "heart.fill" : "heart").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(ink.mark)
            .frame(width: 24, height: 24).background(ink.mark.opacity(ink.light ? 0.10 : 0.16), in: Circle())
            .padding(10).contentShape(Rectangle()).padding(-10)
            .accessibilityLabel(T(on ? "dhikr_unlove" : "dhikr_love"))
    }
}

/// The count inside its ring.
struct DhikrRing: View {
    let said: DhikrSaid, prefs: Preferences, ink: DhikrInk
    let size: CGFloat
    var body: some View {
        let text = NajwaFormat.number(said.count, prefs), line = max(size * 0.09, 2.2)
        ZStack {
            Circle().fill(ink.mark.opacity(ink.light ? 0.07 : 0.10))
            Circle().inset(by: line / 2).stroke(ink.mark.opacity(0.24), lineWidth: line)
            Circle().inset(by: line / 2).trim(from: 0, to: said.share).stroke(ink.mark, style: StrokeStyle(lineWidth: line, lineCap: .round)).rotationEffect(.degrees(-90))
            // «٠» alone would look like a stray dot; before the first, the ring says what a touch does.
            if said.count == 0 { Image(systemName: "plus").font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(ink.mark) }
            else if said.full { Image(systemName: "checkmark").font(.system(size: size * 0.38, weight: .bold)).foregroundStyle(ink.mark) }
            else {
                Text(text).font(.system(size: size * (text.count > 2 ? 0.36 : 0.44), weight: .bold, design: .rounded)).foregroundStyle(ink.text)
                    .contentTransition(.numericText(value: Double(said.count))).lineLimit(1)
            }
        }
        // From the top and clockwise in every language.
        .environment(\.layoutDirection, .leftToRight)
        .frame(width: size, height: size).widgetAccentable()
        .accessibilityElement(children: .ignore).accessibilityLabel(T("dhikr_count_intent")).accessibilityValue(T("day_of_five", text, NajwaFormat.number(said.target, prefs)))
    }
}
