import SwiftUI
import WidgetKit
import NajwaCore

// Ties the Lock Screen's widgets to the prayer: what they say of the phone's silence, how a design turns to the prayer in its
// time, when each is drawn again, and the page a touch opens.

extension SilenceState {
    /// As the silence left it. Read only: the keys are those of `PrayerSilence` and `SilenceNote`, which the widget cannot all reach.
    static func current(_ p: Preferences, _ state: WorshipState, now: Date = Date(), _ d: UserDefaults = SettingsStore.defaults) -> SilenceState {
        let last = d.double(forKey: "najwa.silence.automation")
        return SilenceState(until: SilenceNote.until(now), automatic: automatic(now, d), answered: last > 0 ? Date(timeIntervalSince1970: last) : nil,
                            rests: p.silenceRestsExcused && p.prayerLog && state.log.excusedNow(WorshipDay.today(now, p)))
    }
    /// The same answer as the silence's own page (`PrayerSilence.automationSeen`): it answered in the last three days, in this
    /// language, and missed neither a trial nor an adhan since.
    static func automatic(_ now: Date, _ d: UserDefaults = SettingsStore.defaults) -> Bool {
        let last = d.double(forKey: "najwa.silence.automation"), tried = d.double(forKey: "najwa.silence.tried"), t = now.timeIntervalSince1970
        guard last > 0, t - last < 3 * 86_400, d.double(forKey: "najwa.silence.missed") <= last, !(tried > last && t > tried + 100) else { return false }
        if let said = d.string(forKey: "najwa.silence.automation.lang"), said != Bundle.main.preferredLocalizations.first { return false }
        guard d.bool(forKey: SilenceNote.byAlertKey) else { return true }
        return !(d.array(forKey: "najwa.silence.expected") as? [Double] ?? []).contains { $0 > last + 10 && $0 < t - 180 }
    }
}

extension LockData {
    var fact: SilenceFact { SilenceFact.at(date, prefs, silence) }
    /// The silence in a word and an hour. Nothing is called silent unless the phone was given silence.
    var silenceValue: LockValue {
        func at(_ d: Date) -> String { NajwaFormat.time(d, prefs) }
        switch fact {
        case .on(let end): return LockValue(text: at(end), label: T("lock_silence_on"), symbol: "moon.fill")
        case .due(let end): return LockValue(text: at(end), label: T("lock_silence_due"), symbol: "moon")
        case .next(let e): return LockValue(text: at(e.time), label: T("lock_silence_next"), symbol: "moon")
        case .paused(let end):
            var style = Date.FormatStyle.dateTime.day().month(.abbreviated)
            style.timeZone = prefs.city.timeZone
            return LockValue(text: NajwaFormat.render(end.formatted(style), prefs.digits), label: T("lock_silence_paused"), symbol: "bell")
        case .off: return LockValue(text: T("settings_off"), label: T("en_silent_title"), symbol: "bell")
        }
    }
    /// The design as it stands now: turned to the prayer from its adhan to its end, if it was asked to. A prayer already
    /// recorded is over, and who is excused has none to wait for.
    func facing(_ design: LockDesign) -> LockDesign {
        guard design.turns, !(prefs.prayerLog && entry.state.log.excusedNow(entry.summary.day)) else { return design }
        let silent = if case .on = fact { true } else { false }
        return design.facing(prayer.countdown?.phase, silent: silent)
    }
    /// The settings under which a design is drawn: one that turns to the prayer counts to the iqama even where the other places do not.
    static func prefs(_ p: Preferences, for design: LockDesign) -> Preferences { var p = p; if design.turns { p.showIqamaCountdown = true }; return p }
}

extension DhikrClock {
    /// The plan's own moments, and those of the prayer's adhkar among them.
    static func moments(from now: Date, _ p: Preferences) -> [Date] {
        let own = moments(from: now, p.dhikr, zone: p.city.timeZone)
        return Set(own + DhikrPrayer.moments(from: now, to: own.last ?? now, p)).sorted()
    }
}

// MARK: What a touch opens

extension LockSlot {
    /// The page of what this place shows, as a link names it; nil for the prayer's own, which home holds.
    var page: String? {
        switch self {
        case .none, .prayer, .adhan, .countdown, .iqama, .after, .city, .text: nil
        case .hijri, .weekday, .sunrise, .lastThird: "timetable"
        // «silence» in a link asks to silence now, for the timer's button.
        case .silence: "quiet"
        case .prayed, .streak: "log"
        case .rawatib: "rawatib"
        case .hasanat: "hasanat"
        case .pages: "reading"
        case .adhkar: "adhkar"
        case .tasbeeh: "tasbeeh"
        case .dhikr: "dhikr"
        case .kahf: "surah/18"
        }
    }
}
extension DhikrMoment {
    /// The adhkar of a prayer, in their time, open on their own page, to be counted there.
    static func link(_ date: Date, _ p: Preferences, excused: Bool = false) -> String {
        guard let m = DhikrDeck.moment(date, p, excused: excused), m.from != nil else { return "dhikr" }
        return "adhkar/" + m.category.rawValue
    }
}
extension LockData {
    var excused: Bool { prefs.prayerLog && entry.state.log.excusedNow(entry.summary.day) }
    /// The first thing shown that has a page of its own; home otherwise. What is hidden is not told by the page it opens either.
    func link(_ design: LockDesign, _ family: WidgetFamily) -> URL? {
        let shown: [LockSlot] = switch family {
        case .accessoryCircular: design.round == .mark || design.round == .stack ? Array(design.roundSlots.prefix(1)) : design.roundSlots
        case .accessoryInline: design.inline
        default: Array(design.slots.prefix(design.rect.places))
        }
        let own = shown.first { $0.page != nil && !(prefs.hideDetails && $0.personal) }
        let table = design.rect == .times && family == .accessoryRectangular
        return URL(string: "najwa://" + (own == .dhikr ? DhikrMoment.link(date, prefs, excused: excused) : own?.page ?? (table ? "timetable" : "home")))
    }
}
