import Foundation

extension Dhikr {
    /// What to do rather than words to say: shown in the reader's own language. The key of its translation.
    public var guide: String? {
        if text.hasPrefix("يقول مثل ما يقول المؤذن") { return "guide_answer_adhan_ios" }
        if text.hasPrefix("ثم يدعو لنفسه بما شاء") { return "guide_ask_after_adhan_ios" }
        return nil
    }
    /// When it is said, for readers of the other languages: the key of its translation.
    public var occasionKey: String? {
        let when = [("بعد الأذان", "occasion_after_adhan_ios"), ("الذهاب إلى المسجد", "occasion_to_mosque_ios"), ("عند دخول المسجد", "occasion_enter_mosque_ios"),
                    ("عند الخروج من المسجد", "occasion_leave_mosque_ios"), ("على موضع الألم", "occasion_hand_pain_ios"), ("عند المريض", "occasion_at_sick_ios"),
                    ("يجمع كفّيه وينفث", "occasion_sleep_three_ios"), ("لمن استيقظ من الليل", "occasion_woke_night_ios")]
        return when.first { source.contains($0.0) }?.1
    }
    /// When or how it is said, without the books it comes from: shown even to those who hide the sources.
    public var occasion: String? {
        let books = ["البخاري", "مسلم", "داود", "الترمذي", "النسائي", "ماجه", "أحمد", "حبان", "الحاكم", "حصن المسلم"]
        let parts = source.components(separatedBy: " · ").filter { part in !books.contains { part.contains($0) } && !part.contains(where: \.isNumber) && part != "صحيح" }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}
