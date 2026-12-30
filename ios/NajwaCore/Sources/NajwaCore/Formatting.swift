import Foundation

public enum NajwaFormat {
    /// Prayer time in the city's zone; Latin digits as on Android, 12/24-hour per settings.
    public static func time(_ date: Date, _ prefs: Preferences, locale: Locale = .current) -> String {
        let f = DateFormatter()
        f.timeZone = prefs.city.timeZone
        let arabic = locale.language.languageCode?.identifier == "ar"
        f.calendar = Calendar(identifier: .gregorian)
        // A plain identifier keeps the phone's own 12/24-hour switch from overriding Najwa's.
        // The language's words with Western digits: the chosen digits are applied after, the same with 12 or 24 hours.
        var latin = Locale.Components(locale: arabic ? Locale(identifier: "ar") : locale)
        latin.numberingSystem = "latn"
        f.locale = prefs.hour24 ? Locale(identifier: "en_US_POSIX") : Locale(components: latin)
        f.dateFormat = prefs.hour24 ? "HH:mm" : "h:mm a"
        return render(f.string(from: date), prefs.digits, locale: locale)
    }

    /// Whether digits are written in Arabic-Indic: as chosen, or by the app language when automatic.
    public static func arabicDigits(_ digits: Digits, locale: Locale = .current) -> Bool {
        digits == .arabic || (digits == .auto && locale.language.languageCode?.identifier == "ar")
    }
    private static let counted = try? NSRegularExpression(pattern: "([0-9\u{0660}-\u{0669}]+(?:[,\u{066C}][0-9\u{0660}-\u{0669}]{3})*) (دقيقة|دقائق|صفحات|صفحة|أيام|يومًا|يوم|مرات|مرة|ثوانٍ|ثوان|ثانية|نتائج|نتيجة|أذكار|ذكرًا|دروس|درسًا|pages|minutes|days|results|times|seconds|lessons)(?![\\p{L}\\p{M}])")
    /// A counted word that agrees with its number: 5 دقائق, 20 دقيقة, 1 page.
    public static func agree(_ text: String) -> String {
        guard let counted else { return text }
        var out = text
        for m in counted.matches(in: text, range: NSRange(text.startIndex..., in: text)).reversed() {
            guard let number = Range(m.range(at: 1), in: out), let word = Range(m.range(at: 2), in: out),
                  let n = Int(render(String(out[number]), .latin, locale: Locale(identifier: "ar")).filter(\.isNumber)) else { continue }
            let few = (3...10).contains(n % 100), new: String
            switch String(out[word]) {
            case "دقيقة", "دقائق": new = few ? "دقائق" : "دقيقة"
            case "صفحات", "صفحة": new = few ? "صفحات" : "صفحة"
            case "أيام", "يومًا", "يوم": new = few ? "أيام" : n % 100 < 3 ? "يوم" : "يومًا"
            case "مرة", "مرات": new = few ? "مرات" : "مرة"
            case "ثانية", "ثوانٍ", "ثوان": new = few ? "ثوانٍ" : "ثانية"
            case "نتيجة", "نتائج": new = few ? "نتائج" : "نتيجة"
            case "ذكرًا", "أذكار": new = few ? "أذكار" : n % 100 < 3 ? "ذكر" : "ذكرًا"
            case "درسًا", "دروس": new = few ? "دروس" : n % 100 < 3 ? "درس" : "درسًا"
            case let w: new = n == 1 ? String(w.dropLast()) : w
            }
            // One minute is «دقيقة واحدة» and two «دقيقتين», never «1 دقيقة».
            let alone: [String: (String, String)] = ["دقيقة": ("دقيقة واحدة", "دقيقتين"), "دقائق": ("دقيقة واحدة", "دقيقتين"),
                                                     "ثانية": ("ثانية واحدة", "ثانيتين"), "ثوانٍ": ("ثانية واحدة", "ثانيتين"),
                                                     "درسًا": ("درس واحد", "درسان"), "دروس": ("درس واحد", "درسان"),
                                                     "مرة": ("مرة واحدة", "مرتين"), "مرات": ("مرة واحدة", "مرتين")]
            if (1...2).contains(n), let words = alone[String(out[word])], let whole = Range(m.range, in: out) {
                out.replaceSubrange(whole, with: n == 1 ? words.0 : words.1)
                continue
            }
            out.replaceSubrange(word, with: new)
        }
        return out
    }
    /// Rewrites every digit in the chosen style.
    public static func render(_ text: String, _ digits: Digits, locale: Locale = .current) -> String {
        // Any script's digits first become 0–9 (Bengali times too), then the chosen ones.
        func western(_ only: ClosedRange<UInt32> = 0x80...0x10FFFF) -> String {
            String(String.UnicodeScalarView(text.unicodeScalars.map { s in
                guard only.contains(s.value), s.properties.numericType == .decimal, let v = s.properties.numericValue, (0...9).contains(v) else { return s }
                return UnicodeScalar(UInt8(48 + Int(v)))
            }))
        }
        if arabicDigits(digits, locale: locale) { return keepingLatinNames(western()) }
        let language = locale.language.languageCode?.identifier
        if digits == .latin || language == "ar" { return western() }
        // Counts and times come as 0–9 in Bengali and Urdu: the digits in their own sentences join them, and a quoted Arabic number stays.
        return language == "bn" ? western(0x09E6...0x09EF) : language == "ur" ? western(0x06F0...0x06F9) : text
    }
    private static let latinName = try? NSRegularExpression(pattern: "\\b(?:iOS|iPadOS|macOS|watchOS|iPhone|iPad|Android|AES|SHA|Apache|MIT|SIL|OFL|GPL|BY|MP|M|v)[ -]?[0-9][0-9.\\-]*")
    /// Arabic-Indic digits everywhere except inside Latin names: "iOS 26", "AES-256", "Android 16" stay as they are.
    static func keepingLatinNames(_ text: String) -> String {
        guard let latinName, text.unicodeScalars.contains(where: { ("A"..."z").contains($0) }) else { return Mushaf.arabicText(text) }
        var out = "", last = text.startIndex
        for m in latinName.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let r = Range(m.range, in: text) else { continue }
            out += Mushaf.arabicText(String(text[last..<r.lowerBound])) + text[r]
            last = r.upperBound
        }
        return out + Mushaf.arabicText(String(text[last...]))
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
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = zone
        f.locale = latinDigits(locale)
        f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return render(f.string(from: date), digits, locale: locale)
    }

    /// The language's words with Western digits; the chosen digits are put in after.
    static func latinDigits(_ locale: Locale) -> Locale {
        var c = Locale.Components(locale: locale)
        c.numberingSystem = "latn"
        return Locale(components: c)
    }
    /// A duration in words, for VoiceOver.
    public static func spoken(_ seconds: Int) -> String {
        let f = DateComponentsFormatter()
        f.unitsStyle = .full
        f.allowedUnits = [.hour, .minute, .second]
        return f.string(from: TimeInterval(seconds)) ?? ""
    }

    /// Umm al-Qura Hijri date, e.g. "٧ جمادى الآخرة ١٤٤٨ هـ".
    /// "Friday, 3 January · 5:12 am", in the city's time unless another zone is asked for.
    public static func dayAndTime(_ date: Date, _ prefs: Preferences, zone: TimeZone? = nil, locale: Locale = .current) -> String {
        var p = prefs
        if let zone { p.city.zone = zone.identifier }
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = p.city.timeZone
        f.locale = latinDigits(locale)
        f.setLocalizedDateFormatFromTemplate("EEEEdMMMM")
        return render(f.string(from: date), prefs.digits, locale: locale) + " · " + time(date, p, locale: locale)
    }
    /// The same hour so many days on: a day of the clocks' change has not 24 hours.
    public static func hijriDay(_ date: Date, zone: TimeZone, offset: Int) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        return calendar.date(byAdding: .day, value: offset, to: date) ?? date
    }
    public static func hijri(_ date: Date, zone: TimeZone, offset: Int = 0, digits: Digits = .auto, locale: Locale = .current) -> String {
        var calendar = Calendar(identifier: .islamicUmmAlQura)
        calendar.timeZone = zone
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = zone
        f.locale = latinDigits(locale)
        // The system's Bengali writes "era" in place of "Hijri".
        if locale.language.languageCode?.identifier == "bn" { f.eraSymbols = f.eraSymbols.map { _ in "হিজরি" } }
        f.setLocalizedDateFormatFromTemplate("dMMMMyG")
        let text = f.string(from: hijriDay(date, zone: zone, offset: offset))
        return render(text, digits, locale: locale)
    }

    /// Arabic and Persian digits → ASCII, Arabic decimal separators → ".".
    public static func normalizedNumber(_ value: String) -> String {
        String(value.trimmingCharacters(in: .whitespaces).map { c -> Character in
            if let v = c.unicodeScalars.first?.value {
                if (0x0660...0x0669).contains(v) { return Character(UnicodeScalar(v - 0x0660 + 48)!) }
                if (0x06F0...0x06F9).contains(v) { return Character(UnicodeScalar(v - 0x06F0 + 48)!) }
                if (0x09E6...0x09EF).contains(v) { return Character(UnicodeScalar(v - 0x09E6 + 48)!) }
                if (0x0966...0x096F).contains(v) { return Character(UnicodeScalar(v - 0x0966 + 48)!) }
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
