import SwiftUI
import NajwaCore

// Names, symbols and destinations that the app and its widgets share.

extension AdhkarCategory {
    var titleKey: String {
        switch self {
        case .morning: "adhkar_morning"
        case .evening: "adhkar_evening"
        case .after: "adhkar_after_prayer"
        case .sleep: "adhkar_sleep"
        case .waking: "adhkar_waking"
        case .mosque: "adhkar_mosque"
        case .adhan: "q19_adhan"
        case .ruqyah: "q19_ruqyah"
        }
    }
    var symbol: String {
        switch self {
        case .morning: "sun.max.fill"
        case .evening: "moon.fill"
        case .after: "circle.dotted.circle.fill"
        case .sleep: "bed.double.fill"
        case .waking: "sunrise.fill"
        case .mosque: "building.columns.fill"
        case .adhan: "bell.fill"
        case .ruqyah: "shield.fill"
        }
    }
}

extension NextStep {
    func title(_ p: Preferences, on day: CivilDate) -> String {
        // Friday's noon prayer is Jumu'ah.
        let name = prayer.map { q in PrayerCalculator().calculate(day, p).events.first { $0.prayer == q }.map { p.prayerName($0) } ?? q.name } ?? ""
        return switch kind {
        case .prayer: T("next_prayer", name)
        case .afterPrayer: T("next_after_prayer", name)
        case .morning: T("adhkar_morning")
        case .evening: T("adhkar_evening")
        case .sleep: T("sleep_adhkar_title")
        case .wird: T("day_wird_title")
        case .qada: T("next_qada")
        case .logPrayers: T("next_log_prayers")
        case .done: T("next_done")
        }
    }
    var symbol: String {
        switch kind {
        case .prayer: "figure.stand"
        case .afterPrayer: "circle.dotted.circle"
        case .morning: "sun.max.fill"
        case .evening, .sleep: "moon.fill"
        case .wird: "book.fill"
        case .qada, .logPrayers: "checklist"
        case .done: "checkmark.seal.fill"
        }
    }
    /// Where a tap leads, as Najwa's own links name it.
    func path(_ s: WorshipState) -> String {
        switch kind {
        case .prayer, .qada, .logPrayers: "log"
        case .afterPrayer: "adhkar/after"
        case .morning: "adhkar/morning"
        case .evening: "adhkar/evening"
        case .sleep: "adhkar/sleep"
        case .wird: "page/\(min(s.quran.page + 1, Mushaf.pages))"
        case .done: "home"
        }
    }
}
