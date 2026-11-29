import Foundation

public enum NajwaFormat {
    /// Prayer time in the city's zone; Latin digits as on Android, 12/24-hour per settings.
    public static func time(_ date: Date, _ prefs: Preferences, locale: Locale = .current) -> String {
        let f = DateFormatter()
        f.timeZone = prefs.city.timeZone
        let arabic = locale.language.languageCode?.identifier == "ar"
        f.locale = arabic ? Locale(identifier: "ar@numbers=latn") : locale
        f.dateFormat = prefs.hour24 ? "HH:mm" : "h:mm a"
        return render(f.string(from: date), prefs.digits)
    }

    /// Rewrites digits in the chosen style; `.auto` leaves the text as the language wrote it.
    public static func render(_ text: String, _ digits: Digits) -> String {
        switch digits {
        case .auto: return text
        case .arabic: return Mushaf.arabicText(text)
        case .latin: return String(String.UnicodeScalarView(text.unicodeScalars.map { s in
            if (0x0660...0x0669).contains(s.value) { return UnicodeScalar(s.value - 0x0660 + 48)! }
            if (0x06F0...0x06F9).contains(s.value) { return UnicodeScalar(s.value - 0x06F0 + 48)! }
            return s
        }))
        }
    }

    /// A count in the worship pages: grouped, in the chosen digits (Arabic-Indic by default in Arabic).
    public static func number(_ value: Int, _ prefs: Preferences, locale: Locale = .current) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        let arabic = prefs.digits == .arabic || (prefs.digits == .auto && locale.language.languageCode?.identifier == "ar")
        f.locale = Locale(identifier: arabic ? "ar_SA@numbers=arab" : "en_US")
        if arabic { f.groupingSeparator = "\u{066C}" }
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }

    public static func weekdayDate(_ date: Date, zone: TimeZone, locale: Locale = .current) -> String {
        let f = DateFormatter()
        f.timeZone = zone
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return f.string(from: date)
    }

    /// Umm al-Qura Hijri date, e.g. "٧ جمادى الآخرة ١٤٤٨ هـ".
    public static func hijri(_ date: Date, zone: TimeZone, offset: Int = 0, locale: Locale = .current) -> String {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = zone
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = zone
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate("dMMMMyG")
        let text = f.string(from: date.addingTimeInterval(TimeInterval(offset) * 86_400))
        return locale.language.languageCode?.identifier == "ar" ? Mushaf.arabicText(text) : text
    }

    /// Arabic and Persian digits → ASCII, Arabic decimal separators → ".".
    public static func normalizedNumber(_ value: String) -> String {
        String(value.trimmingCharacters(in: .whitespaces).map { c -> Character in
            if let v = c.unicodeScalars.first?.value {
                if (0x0660...0x0669).contains(v) { return Character(UnicodeScalar(v - 0x0660 + 48)!) }
                if (0x06F0...0x06F9).contains(v) { return Character(UnicodeScalar(v - 0x06F0 + 48)!) }
            }
            if c == "٫" || c == "," { return "." }
            if c == "−" { return "-" }
            return c
        })
    }

    /// Search key: strip diacritics/tatweel, unify ى/ي and ة/ه, lowercase (Kotlin citySearchKey).
    public static func searchKey(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespaces)
            .applyingTransform(.stripDiacritics, reverse: false)?
            .replacingOccurrences(of: "ـ", with: "")
            .replacingOccurrences(of: "ى", with: "ي")
            .replacingOccurrences(of: "ة", with: "ه")
            .lowercased() ?? value.lowercased()
    }
}
