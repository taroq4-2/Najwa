import Foundation

public struct CatalogCountry: Hashable, Identifiable, Sendable {
    public let code: String
    public let arabicName: String?
    public var id: String { code }
    public func displayName(locale: Locale = .current) -> String {
        if locale.language.languageCode?.identifier == "ar", let arabicName { return arabicName }
        return locale.localizedString(forRegionCode: code) ?? code
    }
}

public struct CatalogPlace: Hashable, Identifiable, Sendable {
    public let id: String, name: String, latitude: Double, longitude: Double, zone: String, region: String
    /// The catalog's own spelling, when the shown name is another of its names.
    var original: String?
    public var label: String { [name, original, region.isEmpty || region == name ? nil : region].compactMap { $0 }.joined(separator: " · ") }
    /// A catalog row in the script the person reads: the files name some Arab cities in Latin letters only, and others in Arabic only.
    static func row(_ f: [Substring], _ lat: Double, _ lon: Double, arab: Bool, arabic: Bool = City.readsArabic) -> CatalogPlace {
        let own = String(f[1])
        func has(_ s: String, _ r: ClosedRange<UInt32>) -> Bool { s.unicodeScalars.contains { r.contains($0.value) } }
        func isArabic(_ s: String) -> Bool { has(s, 0x0621...0x064A) }
        var shown: String?
        if arab, isArabic(own) != arabic {
            let others = f[2].split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }
            // Not the Persian, Urdu or Kurdish spellings, which use letters of their own.
            shown = others.first { arabic ? isArabic($0) && !has($0, 0x0671...0x06D5) && $0.split(separator: " ").count <= 3 : has($0, 0x41...0x7A) && !isArabic($0) }
        }
        return CatalogPlace(id: String(f[0]), name: shown ?? own, latitude: lat, longitude: lon, zone: String(f[5]), region: String(f[6]), original: shown == nil ? nil : own)
    }
    public func city(in country: CatalogCountry) -> City {
        City(name: name, latitude: latitude, longitude: longitude, zone: CityCatalog.catalogZone(country.code, zone),
             countryCode: country.code, catalogId: id)
    }
}

/// Reads the same TSV city files as the Android app (shared from app/src/main/assets):
/// `cities/` (Arab countries, Arabic names) and `cities-world/` (other countries).
/// Row: id \t name \t search terms \t lat \t lon \t zone \t region.
public struct CityCatalog: Sendable {
    public let root: URL
    public init(root: URL) { self.root = root }
    public init?(bundle: Bundle = .main) {
        guard let url = bundle.resourceURL else { return nil }
        self.root = url
    }

    static let arabCountries: [CatalogCountry] = [
        ("SA", "السعودية"), ("AE", "الإمارات"), ("BH", "البحرين"), ("KW", "الكويت"), ("OM", "عُمان"), ("QA", "قطر"),
        ("JO", "الأردن"), ("PS", "فلسطين"), ("LB", "لبنان"), ("SY", "سوريا"), ("IQ", "العراق"), ("YE", "اليمن"),
        ("EG", "مصر"), ("SD", "السودان"), ("LY", "ليبيا"), ("TN", "تونس"), ("DZ", "الجزائر"), ("MA", "المغرب"),
        ("MR", "موريتانيا"), ("SO", "الصومال"), ("DJ", "جيبوتي"), ("KM", "جزر القمر"),
    ].map { CatalogCountry(code: $0.0, arabicName: $0.1) }

    public func countries() -> [CatalogCountry] {
        let world = (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("cities-world").path)) ?? []
        let codes = world.filter { $0.hasSuffix(".tsv") }.map { String($0.dropLast(4)) }.filter { $0.count == 2 }.sorted()
        return Self.arabCountries + codes.map { CatalogCountry(code: $0, arabicName: nil) }
    }

    /// Up to `limit` places in `country` matching `term` (name, alternate names or region).
    public func search(_ country: CatalogCountry, term: String, limit: Int = 100) -> [CatalogPlace] {
        let folder = country.arabicName != nil ? "cities" : "cities-world"
        let url = root.appendingPathComponent(folder).appendingPathComponent("\(country.code).tsv")
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        let key = NajwaFormat.searchKey(term)
        var result: [CatalogPlace] = []
        text.enumerateLines { line, stop in
            let f = line.split(separator: "\t", maxSplits: 6, omittingEmptySubsequences: false)
            guard f.count == 7, let lat = Double(f[3]), let lon = Double(f[4]) else { return }
            if !key.isEmpty && !NajwaFormat.searchKey("\(f[1])|\(f[2])|\(f[6])").contains(key) { return }
            result.append(CatalogPlace.row(f, lat, lon, arab: country.arabicName != nil))
            if result.count >= limit { stop = true }
        }
        return result
    }

    /// The catalog country that most likely contains `city` (by stored code, then zone).
    public func country(for city: City, in countries: [CatalogCountry]) -> CatalogCountry {
        if let code = city.countryCode, let match = countries.first(where: { $0.code == code }) { return match }
        let zones = (try? String(contentsOf: root.appendingPathComponent("cities-world/zones.tsv"), encoding: .utf8)) ?? ""
        let code = zones.split(separator: "\n").first { $0.hasPrefix(city.zone + "\t") }.map { String($0.split(separator: "\t").last ?? "") }
        return countries.first { $0.code == code } ?? Self.arabCountries[0]
    }

    /// The main city of the phone's time zone, before any location is known: Cairo for Africa/Cairo.
    public func guess(zone: String) -> City? {
        let zones = (try? String(contentsOf: root.appendingPathComponent("cities-world/zones.tsv"), encoding: .utf8)) ?? ""
        guard let code = zones.split(separator: "\n").first(where: { $0.hasPrefix(zone + "\u{09}") }).map({ String($0.split(separator: "\u{09}").last ?? "").trimmingCharacters(in: .whitespaces) }),
              let country = countries().first(where: { $0.code == code }) else { return nil }
        let folder = country.arabicName != nil ? "cities" : "cities-world"
        guard let text = try? String(contentsOf: root.appendingPathComponent(folder).appendingPathComponent("\(code).tsv"), encoding: .utf8) else { return nil }
        // The files list the largest places first.
        var found: CatalogPlace?
        text.enumerateLines { line, stop in
            let f = line.split(separator: "\u{09}", maxSplits: 6, omittingEmptySubsequences: false)
            guard f.count == 7, let lat = Double(f[3]), let lon = Double(f[4]) else { return }
            if String(f[5]) == zone || Self.catalogZone(code, String(f[5])) == zone || found == nil {
                let p = CatalogPlace.row(f, lat, lon, arab: country.arabicName != nil)
                let exact = String(f[5]) == zone || Self.catalogZone(code, String(f[5])) == zone
                if found == nil || exact { found = p }
                if exact { stop = true }
            }
        }
        return found?.city(in: country)
    }

    /// The catalog place nearest to a location, in the country its time zone belongs to.
    public func nearest(latitude: Double, longitude: Double, zone: String) -> City? {
        let all = countries()
        let zones = (try? String(contentsOf: root.appendingPathComponent("cities-world/zones.tsv"), encoding: .utf8)) ?? ""
        let code = zones.split(separator: "\n").first { $0.hasPrefix(zone + "\u{09}") }.map { String($0.split(separator: "\u{09}").last ?? "").trimmingCharacters(in: .whitespaces) }
        if let code, let c = all.first(where: { $0.code == code }), let (d, city) = closest(c, latitude, longitude), d <= 0.3 { return city }
        // The phone's zone did not say: the nearest place anywhere.
        if let best = all.compactMap({ closest($0, latitude, longitude) }).min(by: { $0.0 < $1.0 }), best.0 <= 0.3 { return best.1 }
        // Open sea or desert: the point itself, in the phone's own time.
        guard TimeZone(identifier: zone) != nil else { return nil }
        return City(name: "", latitude: (latitude * 100).rounded() / 100, longitude: (longitude * 100).rounded() / 100, zone: zone)
    }
    private func closest(_ country: CatalogCountry, _ latitude: Double, _ longitude: Double) -> (Double, City)? {
        let folder = country.arabicName != nil ? "cities" : "cities-world"
        guard let text = try? String(contentsOf: root.appendingPathComponent(folder).appendingPathComponent("\(country.code).tsv"), encoding: .utf8) else { return nil }
        var best: (Double, CatalogPlace)?
        let scale = cos(latitude * .pi / 180)
        text.enumerateLines { line, _ in
            let f = line.split(separator: "\u{09}", maxSplits: 6, omittingEmptySubsequences: false)
            guard f.count == 7, let lat = Double(f[3]), let lon = Double(f[4]) else { return }
            let d = (lat - latitude) * (lat - latitude) + (lon - longitude) * scale * (lon - longitude) * scale
            if best == nil || d < best!.0 {
                best = (d, CatalogPlace.row(f, lat, lon, arab: country.arabicName != nil))
            }
        }
        guard let (d, place) = best else { return nil }
        return (d, place.city(in: country))
    }

    /// IANA lists one national civil zone for these countries.
    static func catalogZone(_ code: String, _ source: String) -> String {
        switch code { case "DZ": "Africa/Algiers"; case "SD": "Africa/Khartoum"; case "AE": "Asia/Dubai"; default: source }
    }
}
