import SwiftUI
import WidgetKit
import NajwaCore

/// Where a touch on a dhikr leads: to that very dhikr in Najwa.
enum DhikrWay {
    static func url(_ d: Dhikr) -> URL? { URL(string: "najwa://dhikr/" + d.key) }
    /// The adhkar of a prayer, in their time, open on their own page, to be counted there.
    static func url(_ d: Dhikr, at date: Date, _ p: Preferences, excused: Bool = false) -> URL? {
        let page = DhikrMoment.link(date, p, excused: excused)
        return page == "dhikr" ? url(d) : URL(string: "najwa://" + page)
    }
    /// A design that shows one dhikr whole and alone leads to it; nil for any other, never a dhikr that is not the one seen.
    static func url(_ design: LockDesign, _ data: LockData, _ family: WidgetFamily) -> URL? {
        let slot: LockSlot? = switch family {
        case .accessoryRectangular: design.rect == .words ? design.slot(0) : nil
        case .accessoryInline: design.inline.filter { $0 != .none }.count == 1 ? design.inline.first { $0 != .none } : nil
        default: nil
        }
        let shown: Dhikr? = switch slot { case .dhikr: data.dhikr; case .text: data.prefs.hideDetails ? nil : Adhkar.entry(data.text); default: nil }
        guard let shown, DhikrFace.fits(shown, family), family != .accessoryInline || LockSacred.width(shown.text) <= 34 else { return nil }
        return slot == .dhikr ? url(shown, at: data.date, data.prefs, excused: data.excused) : url(shown)
    }
}

extension LockDesign {
    /// Short enough to be read there whole.
    static func holds(_ d: Dhikr) -> Bool { d.guide == nil && d.text.unicodeScalars.count <= 200 && DhikrFace.fits(d, .accessoryRectangular) }
    /// One dhikr by itself under the clock, as «calm» shows them, and the next prayer over it: the dhikr is not said twice.
    static func of(_ d: Dhikr, name: String) -> LockDesign {
        var l = ready.first { $0.id == "calm" } ?? LockDesign()
        l.id = UUID().uuidString; l.name = name; l.text = d.text
        l.rect = .words; l.slots = [.text, .none, .none, .none]
        l.inline = [.prayer, .adhan]
        return l.sanitized()
    }
    func isOf(_ d: Dhikr) -> Bool { rect == .words && slot(0) == .text && d.isSame(text) }
}
