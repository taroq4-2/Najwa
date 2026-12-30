import AppIntents
import SwiftUI
import WidgetKit
import NajwaCore

// The designs of the Lock Screen as the widget's own list shows them, and the next dhikr at a tap.

extension LockDesign {
    /// The person's own first, then Najwa's.
    static func all(_ p: Preferences) -> [LockDesign] { p.lockDesigns + ready }
    static func find(_ id: String?, _ p: Preferences) -> LockDesign { all(p).first { $0.id == id } ?? p.lockDesigns.first ?? ready[0] }
    var title: String { Self.ready.contains { $0.id == id } ? T("lock_ready_" + id) : name.isEmpty ? T("studio_unnamed") : name }
}

struct LockDesignEntity: AppEntity {
    static let typeDisplayRepresentation = TypeDisplayRepresentation(name: "lock_design_title")
    static let defaultQuery = LockDesignQuery()
    var id: String
    var name: String
    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(name)") }
    init(_ d: LockDesign) { id = d.id; name = d.title }
}
struct LockDesignQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [LockDesignEntity] {
        let all = LockDesign.all(SettingsStore.load())
        return identifiers.compactMap { id in all.first { $0.id == id }.map(LockDesignEntity.init) }
    }
    /// One's own designs first, then Najwa's, each under its heading.
    func suggestedEntities() async throws -> IntentItemCollection<LockDesignEntity> {
        let mine = SettingsStore.load().lockDesigns.map { IntentItem(LockDesignEntity($0)) }, ready = LockDesign.ready.map { IntentItem(LockDesignEntity($0)) }
        guard !mine.isEmpty else { return IntentItemCollection(items: LockDesign.ready.map(LockDesignEntity.init)) }
        return IntentItemCollection(sections: [IntentItemSection("\(T("studio_mine"))", items: mine), IntentItemSection("\(T("studio_ready"))", items: ready)])
    }
    func defaultResult() async -> LockDesignEntity? { LockDesignEntity(LockDesign.find(nil, SettingsStore.load())) }
}
struct LockDesignIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "lock_design_title"
    static let description = IntentDescription("lock_design_help")
    @Parameter(title: "lock_design_title") var design: LockDesignEntity?
    init() {}
}

/// Another dhikr, from the widget itself. iOS asks for the phone to be unlocked first.
struct NextDhikrIntent: AppIntent {
    static let title: LocalizedStringResource = "dhikr_next_intent"
    static let isDiscoverable = false
    func perform() async throws -> some IntentResult {
        DhikrHold.clear()
        DhikrSkip.bump(SettingsStore.load())
        reloadDhikrWidgets()
        return .result()
    }
}
func reloadDhikrWidgets() { ["NajwaDhikrWidget", "NajwaLockWidget"].forEach(WidgetCenter.shared.reloadTimelines) }

/// The moments at which another dhikr shows. Two hours of minutes at most: iOS renews the list many times a day.
enum DhikrClock {
    static func moments(from now: Date, _ plan: DhikrPlan, zone: TimeZone = .current) -> [Date] {
        let step = Double(max(plan.minutes, 1) * 60), first = DhikrDeck.change(after: now, plan, zone)
        let count = min(120, max(Int(12 * 3600 / step), 1))
        return [now] + (0..<count).map { first.addingTimeInterval(Double($0) * step) }
    }
}

struct DhikrEntry: TimelineEntry {
    let date: Date, prefs: Preferences, dhikr: Dhikr
    var spot = Spot()
    /// How far it was counted; nil when it is not counted.
    var said: DhikrSaid?
    /// The person is excused from the prayer: a touch leads to no adhkar after it.
    var excused = false
    /// What this size shows at each moment: the day's own, each whole, none back before half of the others were seen.
    /// Each dhikr is measured once and each day walked once: a widget has little memory and little time.
    /// `size`: the whole widget, as iOS gives it. `state`: the records, needed only when the widget counts.
    static func list(_ dates: [Date], prefs p: Preferences, family: WidgetFamily, size: CGSize? = nil, spot: Spot = Spot(), state: WorshipState? = nil) -> [DhikrEntry] {
        DigitStyle.refresh(p)
        var p = p
        if [.accessoryInline, .accessoryRectangular, .accessoryCircular].contains(family) { p.dhikr = p.dhikrForAll }
        let zone = p.city.timeZone, held = state.flatMap { _ in DhikrHold.now(dates.first ?? Date()) }
        let room = size.map { DhikrShape.inside($0, family) }
        var known: [String: Bool] = [:], walks: [String: DhikrWalk] = [:]
        func fits(_ d: Dhikr) -> Bool {
            if let k = known[d.text] { return k }
            let k = DhikrFace.fits(d, family, plan: p.dhikr, size: room); known[d.text] = k; return k
        }
        let excused = p.dhikr.aroundPrayer && p.prayerLog && WorshipFile.load().log.excusedNow(WorshipDay.today(dates.first ?? Date(), p))
        return dates.map { date in
            let moment = DhikrDeck.moment(date, p, excused: excused), skip = DhikrSkip.today(p, date)
            var d: Dhikr
            if let moment, let now = DhikrPrayer.at(date, moment, p.dhikr, skip: skip, fits: fits) { d = now } else {
                let day = CivilDate(date, in: zone), key = "\(day.epochDay)" + (moment?.hour?.rawValue ?? "")
                let walk = walks[key] ?? DhikrWalk(p.dhikr, day: day, moment: moment?.hour, fits: fits)
                walks[key] = walk
                d = walk.at(DhikrDeck.step(date, p.dhikr, zone) + skip)
            }
            if let held, date < held.until, let h = CountDhikrIntent.dhikr(held.text, p, moment), fits(h) { d = h }
            return DhikrEntry(date: date, prefs: p, dhikr: d, spot: spot, said: state.flatMap { DhikrSaid.of(d, $0, p, date, moment: moment) }, excused: excused)
        }
    }
}
