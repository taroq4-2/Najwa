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

    /// A list as the iPhone app carries it, packed to a quarter of its size (scripts/pack_data.swift), or plain as Android has it.
    private func list(_ folder: String, _ name: String) -> String? {
        let url = root.appendingPathComponent(folder).appendingPathComponent(name + ".tsv")
        return Packed.text(url)
    }

    static let arabCountries: [CatalogCountry] = [
        ("SA", "السعودية"), ("AE", "الإمارات"), ("BH", "البحرين"), ("KW", "الكويت"), ("OM", "عُمان"), ("QA", "قطر"),
        ("JO", "الأردن"), ("PS", "فلسطين"), ("LB", "لبنان"), ("SY", "سوريا"), ("IQ", "العراق"), ("YE", "اليمن"),
        ("EG", "مصر"), ("SD", "السودان"), ("LY", "ليبيا"), ("TN", "تونس"), ("DZ", "الجزائر"), ("MA", "المغرب"),
        ("MR", "موريتانيا"), ("SO", "الصومال"), ("DJ", "جيبوتي"), ("KM", "جزر القمر"),
    ].map { CatalogCountry(code: $0.0, arabicName: $0.1) }

    public func countries() -> [CatalogCountry] {
        let world = (try? FileManager.default.contentsOfDirectory(atPath: root.appendingPathComponent("cities-world").path)) ?? []
        let codes = Set(world.compactMap { $0.split(separator: ".").first.map(String.init) }).filter { $0.count == 2 }.sorted()
        return Self.arabCountries + codes.map { CatalogCountry(code: $0, arabicName: nil) }
    }

    /// Up to `limit` places in `country` matching `term` (name, alternate names or region).
    public func search(_ country: CatalogCountry, term: String, limit: Int = 100) -> [CatalogPlace] {
        let folder = country.arabicName != nil ? "cities" : "cities-world"
        let key = NajwaFormat.searchKey(term)
        var result: [CatalogPlace] = []
        func take(_ line: String) {
            let f = line.split(separator: "\t", maxSplits: 6, omittingEmptySubsequences: false)
            guard f.count == 7, let lat = Double(f[3]), let lon = Double(f[4]) else { return }
            result.append(CatalogPlace.row(f, lat, lon, arab: country.arabicName != nil))
        }
        if key.isEmpty {
            list(folder, country.code)?.enumerateLines { line, stop in take(line); if result.count >= limit { stop = true } }
        } else {
            CityKeys.of(root.path + "/" + folder + "/" + country.code) { list(folder, country.code) }?.lines(holding: key) { take($0); return result.count < limit }
        }
        return result
    }
    /// Lets go of the list kept for searching, once the city is chosen.
    public static func forget() { CityKeys.forget() }

    /// The catalog country that most likely contains `city` (by stored code, then zone).
    public func country(for city: City, in countries: [CatalogCountry]) -> CatalogCountry {
        if let code = city.countryCode, let match = countries.first(where: { $0.code == code }) { return match }
        let zones = list("cities-world", "zones") ?? ""
        let code = zones.split(separator: "\n").first { $0.hasPrefix(city.zone + "\t") }.map { String($0.split(separator: "\t").last ?? "") }
        return countries.first { $0.code == code } ?? Self.arabCountries[0]
    }

    /// The main city of the phone's time zone, before any location is known: Cairo for Africa/Cairo.
    public func guess(zone: String) -> City? {
        let zones = list("cities-world", "zones") ?? ""
        guard let code = zones.split(separator: "\n").first(where: { $0.hasPrefix(zone + "\u{09}") }).map({ String($0.split(separator: "\u{09}").last ?? "").trimmingCharacters(in: .whitespaces) }),
              let country = countries().first(where: { $0.code == code }) else { return nil }
        let folder = country.arabicName != nil ? "cities" : "cities-world"
        guard let text = list(folder, code) else { return nil }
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
        let zones = list("cities-world", "zones") ?? ""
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
        guard let text = list(folder, country.code) else { return nil }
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

/// One country's list with its names ready to be searched. Making them plain is the slow part of a search (up to 81,000 places), so it is done
/// once for the country being searched, and not again at each letter typed. One country is kept, no more.
final class CityKeys: @unchecked Sendable {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var kept: (id: String, keys: CityKeys)?
    static func of(_ id: String, _ text: () -> String?) -> CityKeys? {
        // Letters typed meanwhile wait for the same list instead of making their own.
        lock.lock(); defer { lock.unlock() }
        if let k = kept, k.id == id { return k.keys }
        kept = nil
        guard let k = text().flatMap(CityKeys.init) else { return nil }
        kept = (id, k)
        return k
    }
    /// Away from the page: a list still being made is waited for.
    static func forget() { DispatchQueue.global(qos: .utility).async { lock.lock(); kept = nil; lock.unlock() } }

    static let block = 100
    private let lines: [Substring], keys: [UInt8]
    /// Where the key of each line begins, and the end of the last.
    private let starts: [Int]
    init?(_ text: String) {
        lines = text.split(separator: "\n")
        // Some hundred lines at a time: line by line is slow, and the whole list at once slower still. A line's end keeps each apart.
        let lines = lines, size = Self.block, count = (lines.count + size - 1) / size, lock = NSLock()
        var made = [[UInt8]](repeating: [], count: count)
        DispatchQueue.concurrentPerform(iterations: count) { n in
            var plain = ""
            for l in lines[(n * size)..<min((n + 1) * size, lines.count)] {
                let f = l.split(separator: "\t", maxSplits: 6, omittingEmptySubsequences: false)
                if f.count == 7 { plain += f[1]; plain += "|"; plain += f[2]; plain += "|"; plain += f[6] }
                plain += "\n"
            }
            let bytes = Array(NajwaFormat.searchKey(plain + "|").utf8.dropLast())
            lock.lock(); made[n] = bytes; lock.unlock()
        }
        keys = Array(made.joined())
        var at = [0]
        at.reserveCapacity(lines.count + 1)
        for i in keys.indices where keys[i] == 10 { at.append(i + 1) }
        starts = at
        guard at.count == lines.count + 1 else { return nil }
    }
    /// The lines whose names hold `key`, in their order, until `body` says no more.
    func lines(holding key: String, _ body: (String) -> Bool) {
        let want = Array(key.utf8)
        guard !want.isEmpty else { return }
        keys.withUnsafeBytes { all in
            var line = 0
            while line < lines.count, let hit = memmem(all.baseAddress! + starts[line], all.count - starts[line], want, want.count) {
                let at = UnsafeRawPointer(hit) - all.baseAddress!
                while line + 1 < starts.count, starts[line + 1] <= at { line += 1 }
                guard line < lines.count else { return }
                // Whole characters, as they are read.
                if String(decoding: all[starts[line]..<(starts[line + 1] - 1)], as: UTF8.self).contains(key), !body(String(lines[line])) { return }
                line += 1
            }
        }
    }
}

extension String {
    /// The same letters in it. For texts already made plain (`Mushaf.searchKey`): letters and spaces alone, where `contains` says the same, slowly.
    func holds(_ letters: String) -> Bool {
        var a = self, b = letters
        return a.withUTF8 { x in b.withUTF8 { y in !x.isEmpty && !y.isEmpty && memmem(x.baseAddress!, x.count, y.baseAddress!, y.count) != nil } }
    }
}
