import Foundation

public enum NajwaFormat {
    /// Prayer time in the city's zone; Latin digits as on Android, 12/24-hour per settings.
    public static func time(_ date: Date, _ prefs: Preferences, locale: Locale = .current) -> String {
        let f = DateFormatter()
        f.timeZone = prefs.city.timeZone
        let arabic = locale.language.languageCode?.identifier == "ar"
        f.locale = arabic ? Locale(identifier: "ar@numbers=latn") : locale
        f.dateFormat = prefs.hour24 ? "HH:mm" : "h:mm a"
        return render(f.string(from: date), prefs.digits, locale: locale)
    }

    /// Whether digits are written in Arabic-Indic: as chosen, or by the app language when automatic.
    public static func arabicDigits(_ digits: Digits, locale: Locale = .current) -> Bool {
        digits == .arabic || (digits == .auto && locale.language.languageCode?.identifier == "ar")
    }
    /// Rewrites every digit in the chosen style.
    public static func render(_ text: String, _ digits: Digits, locale: Locale = .current) -> String {
        if arabicDigits(digits, locale: locale) { return Mushaf.arabicText(text) }
        guard digits == .latin || locale.language.languageCode?.identifier == "ar" else { return text }
        return String(String.UnicodeScalarView(text.unicodeScalars.map { s in
            if (0x0660...0x0669).contains(s.value) { return UnicodeScalar(s.value - 0x0660 + 48)! }
            if (0x06F0...0x06F9).contains(s.value) { return UnicodeScalar(s.value - 0x06F0 + 48)! }
            return s
        }))
    }
    /// A locale whose timers and numbers use those digits.
    public static func digitLocale(_ digits: Digits, locale: Locale = .current) -> Locale {
        Locale(identifier: arabicDigits(digits, locale: locale) ? "ar_SA@numbers=arab" : "en_US")
    }

    /// A count in the worship pages: grouped, in the chosen digits (Arabic-Indic by default in Arabic).
    public static func number(_ value: Int, _ prefs: Preferences, locale: Locale = .current) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        let arabic = arabicDigits(prefs.digits, locale: locale)
        f.locale = Locale(identifier: arabic ? "ar_SA@numbers=arab" : "en_US")
        if arabic { f.groupingSeparator = "\u{066C}" }
        return f.string(from: NSNumber(value: value)) ?? String(value)
    }

    public static func weekdayDate(_ date: Date, zone: TimeZone, digits: Digits = .auto, locale: Locale = .current) -> String {
        let f = DateFormatter()
        f.timeZone = zone
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return render(f.string(from: date), digits, locale: locale)
    }

    /// Umm al-Qura Hijri date, e.g. "٧ جمادى الآخرة ١٤٤٨ هـ".
    public static func hijri(_ date: Date, zone: TimeZone, offset: Int = 0, digits: Digits = .auto, locale: Locale = .current) -> String {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = zone
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = zone
        f.locale = locale
        f.setLocalizedDateFormatFromTemplate("dMMMMyG")
        let text = f.string(from: date.addingTimeInterval(TimeInterval(offset) * 86_400))
        return render(text, digits, locale: locale)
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
