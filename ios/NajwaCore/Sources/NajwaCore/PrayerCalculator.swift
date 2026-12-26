import Foundation

/// Swift port of org.najwa.core.PrayerCalculator. Keep both in lock-step:
/// GoldenTests compares this output with times exported from the Kotlin core.
public struct PrayerCalculator: Sendable {
    public init() {}

    private func rad(_ v: Double) -> Double { v * .pi / 180 }
    private func deg(_ v: Double) -> Double { v * 180 / .pi }
    private func norm(_ v: Double) -> Double { (v.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360) }
    /// Java's Math.round / roundToLong: floor(x + 0.5).
    private func javaRound(_ v: Double) -> Int { Int((v + 0.5).rounded(.down)) }

    private struct Sun { let equation: Double; let declination: Double }
    private func sun(_ jd: Double) -> Sun {
        let t = (jd - 2451545.0) / 36525.0
        let l = norm(280.46646 + t * (36000.76983 + 0.0003032 * t))
        let m = norm(357.52911 + t * (35999.05029 - 0.0001537 * t))
        let e = 0.016708634 - t * (0.000042037 + 0.0000001267 * t)
        let c = sin(rad(m)) * (1.914602 - t * (0.004817 + 0.000014 * t)) + sin(rad(2 * m)) * (0.019993 - 0.000101 * t) + sin(rad(3 * m)) * 0.000289
        let omega = 125.04 - 1934.136 * t
        let lambda = l + c - 0.00569 - 0.00478 * sin(rad(omega))
        let epsilon = 23.0 + (26.0 + (21.448 - t * (46.815 + t * (0.00059 - t * 0.001813))) / 60.0) / 60.0 + 0.00256 * cos(rad(omega))
        let decl = asin(sin(rad(epsilon)) * sin(rad(lambda)))
        let y = pow(tan(rad(epsilon) / 2), 2)
        let eq = 4 * deg(y * sin(2 * rad(l)) - 2 * e * sin(rad(m)) + 4 * e * y * sin(rad(m)) * cos(2 * rad(l)) - 0.5 * y * y * sin(4 * rad(l)) - 1.25 * e * e * sin(2 * rad(m)))
        return Sun(equation: eq, declination: decl)
    }

    private func hourAngle(_ latitude: Double, _ decl: Double, _ elevation: Double) -> Double? {
        let x = (sin(rad(elevation)) - sin(rad(latitude)) * sin(decl)) / (cos(rad(latitude)) * cos(decl))
        return x.isFinite && (-1...1).contains(x) ? deg(acos(x)) : nil
    }
    private func julian(_ date: CivilDate) -> Double { Double(date.epochDay) + 2440587.5 }

    private func transit(_ date: CivilDate, _ city: City) -> Double {
        var n = 720.0 - 4 * city.longitude
        for _ in 0..<3 { n = 720.0 - 4 * city.longitude - sun(julian(date) + n / 1440).equation }
        return n
    }

    private func crossing(_ date: CivilDate, _ city: City, morning: Bool, _ elevation: (Double) -> Double) -> Double? {
        var n = transit(date, city) + (morning ? -360 : 360)
        for _ in 0..<4 {
            let s = sun(julian(date) + n / 1440)
            guard let h = hourAngle(city.latitude, s.declination, elevation(s.declination)) else { return nil }
            n = 720.0 - 4 * city.longitude - s.equation + (morning ? -4 : 4) * h
        }
        return n
    }

    private struct SolarDay { let noon: Double; let rise: Double?; let set: Double? }
    private func solar(_ date: CivilDate, _ city: City, _ horizon: Double) -> SolarDay {
        SolarDay(noon: transit(date, city), rise: crossing(date, city, morning: true) { _ in horizon }, set: crossing(date, city, morning: false) { _ in horizon })
    }
    /// Standard refraction plus the dip of the horizon seen from `elevation` metres.
    private func horizon(_ elevation: Int) -> Double { -0.833 - 0.0347 * sqrt(Double(max(elevation, 0))) }

    /// Moonsighting Committee seasonal twilight, minutes before sunrise / after sunset.
    private func seasonal(_ latitude: Double, _ date: CivilDate, morning: Bool) -> Double {
        let l = abs(latitude) / 55.0
        let v = morning ? [75 + 28.65 * l, 75 + 19.44 * l, 75 + 32.74 * l, 75 + 48.10 * l]
                        : [75 + 25.60 * l, 75 + 2.050 * l, 75 - 9.21 * l, 75 + 6.14 * l]
        let (a, b, c, d) = (v[0], v[1], v[2], v[3])
        let first = CivilDate(year: date.year, month: 1, day: 1)
        let days = CivilDate(year: date.year + 1, month: 1, day: 1).epochDay - first.epochDay
        let dayOfYear = date.epochDay - first.epochDay + 1
        var dyy = latitude >= 0 ? dayOfYear - 1 + 10 : dayOfYear - 1 - (days == 366 ? 173 : 172)
        if dyy >= days { dyy -= days }
        if dyy < 0 { dyy += days }
        let x = Double(dyy)
        if dyy < 91 { return a + (b - a) / 91.0 * x }
        if dyy < 137 { return b + (c - b) / 46.0 * (x - 91) }
        if dyy < 183 { return c + (d - c) / 46.0 * (x - 137) }
        if dyy < 229 { return d + (c - d) / 46.0 * (x - 183) }
        if dyy < 275 { return c + (b - c) / 46.0 * (x - 229) }
        return b + (a - b) / 91.0 * (x - 275)
    }

    private func portion(_ rule: HighLatitude, _ angle: Double) -> Double {
        switch rule { case .middle: 0.5; case .seventh: 1.0 / 7; case .angle: angle / 60 }
    }

    public func calculate(_ date: CivilDate, _ prefs: Preferences) -> PrayerDay {
        let day = exact(date, prefs)
        guard prefs.polarEstimate, day.events.isEmpty, abs(prefs.city.latitude) > 48, day.warning != "unavailable_in_zone", day.warning != "hijri_out_of_range" else { return day }
        // The nearest latitude, half a degree at a time, where the day has all its times.
        var p = prefs, l = abs(prefs.city.latitude)
        while l > 48 {
            l = max(l - 0.5, 48)
            p.city.latitude = prefs.city.latitude < 0 ? -l : l
            let near = exact(date, p)
            if near.complete { return PrayerDay(date: date, events: near.events, warning: "polar_estimate") }
        }
        return day
    }
    /// The Kotlin core's calculation, line for line.
    private func exact(_ date: CivilDate, _ prefs: Preferences) -> PrayerDay {
        let city = prefs.city
        let zone = city.timeZone
        // Longitude-based calculations use a UTC date. Across the date line the transit can
        // fall on the next local date; align the solar anchor while keeping `date` civil.
        var solarDate = date
        for _ in 0..<3 {
            let noon = solarDate.utcStart.addingTimeInterval(TimeInterval(javaRound(transit(solarDate, city) * 60)))
            let local = CivilDate(noon, in: zone)
            if local != date { solarDate = solarDate.adding(days: date.epochDay - local.epochDay) }
        }
        let base = solarDate.utcStart
        func instant(_ minutes: Double) -> Date { base.addingTimeInterval(TimeInterval(javaRound(minutes * 60 / 60) * 60)) }
        let horizon = horizon(prefs.elevation)
        let s = solar(solarDate, city, horizon)
        if CivilDate(instant(s.noon), in: zone) != date {
            return PrayerDay(date: date, events: [], warning: "unavailable_in_zone")
        }
        guard let rise = s.rise, let set = s.set else { return PrayerDay(date: date, events: [], warning: "no_sunrise_or_sunset") }
        guard let prevSet = solar(solarDate.adding(days: -1), city, horizon).set, let nextRise = solar(solarDate.adding(days: 1), city, horizon).rise else {
            return PrayerDay(date: date, events: [], warning: "night_length_unknown")
        }
        let fajrAngle = prefs.method == .custom ? prefs.customFajr : prefs.method.fajrAngle
        let ishaAngle = prefs.method == .custom ? prefs.customIsha : prefs.method.ishaAngle
        let useSeasonal = prefs.method.seasonal && abs(city.latitude) < 55
        let fajrLimit = useSeasonal ? rise - seasonal(city.latitude, solarDate, morning: true)
            : rise - (rise + 1440 - prevSet) * portion(prefs.highLatitude, fajrAngle)
        let fajr = max(crossing(solarDate, city, morning: true) { _ in -fajrAngle } ?? fajrLimit, fajrLimit)
        // A fixed interval after Maghrib can pass the next Fajr in a short northern night, which no Isha may. There, and
        // only there, the person's own rule for such nights applies, as it already does to the methods with an angle.
        func interval(_ minutes: Double) -> Double {
            let next = solarDate.adding(days: 1), night = nextRise + 1440 - set
            let limit = nextRise + 1440 - night * portion(prefs.highLatitude, fajrAngle)
            let nextFajr = max(crossing(next, city, morning: true) { _ in -fajrAngle }.map { $0 + 1440 } ?? limit, limit)
            return set + minutes < nextFajr ? set + minutes : set + night * portion(prefs.highLatitude, fajrAngle)
        }
        let isha: Double
        if prefs.method == .ummAlQura {
            guard let month = Hijri.month(date, offset: prefs.hijriOffset) else { return PrayerDay(date: date, events: [], warning: "hijri_out_of_range") }
            isha = interval(month == 9 ? 120 : 90)
        } else if prefs.method.ishaInterval > 0 {
            isha = interval(Double(prefs.method.ishaInterval))
        } else {
            let limit = useSeasonal ? set + seasonal(city.latitude, solarDate, morning: false)
                : set + (nextRise + 1440 - set) * portion(prefs.highLatitude, ishaAngle)
            isha = min(crossing(solarDate, city, morning: false) { _ in -ishaAngle } ?? limit, limit)
        }
        let latitude = rad(city.latitude)
        guard let asr = crossing(solarDate, city, morning: false, { decl in
            self.deg(atan(1.0 / ((prefs.hanafi ? 2 : 1) + tan(abs(latitude - decl)))))
        }) else { return PrayerDay(date: date, events: [], warning: "asr_unavailable") }
        // Authority corrections (e.g. Diyanet) and the person's own minute offsets.
        func adjusted(_ prayer: Prayer, _ minutes: Double) -> Double {
            minutes + Double(prefs.method.adjustments[prayer] ?? 0) + Double(prefs.offset(prayer))
        }
        let angle = prefs.method.maghribAngle
        let maghrib = angle > 0 ? max(crossing(solarDate, city, morning: false) { _ in -angle } ?? set, set) : set
        let raw: [(Prayer, Double)] = [(.fajr, fajr), (.sunrise, rise), (.dhuhr, s.noon), (.asr, asr), (.maghrib, maghrib), (.isha, isha)]
        let events = raw.map { PrayerEvent(prayer: $0.0, time: instant(adjusted($0.0, $0.1))) }
        for i in 1..<events.count where events[i - 1].time >= events[i].time {
            return PrayerDay(date: date, events: [], warning: "overlapping_times")
        }
        return PrayerDay(date: date, events: events, warning: nil)
    }

    /// Yesterday, today and the next two days in the city's zone (Kotlin `around`).
    public func around(_ now: Date, _ prefs: Preferences) -> [PrayerDay] {
        let today = CivilDate(now, in: prefs.city.timeZone)
        return (-1...2).map { calculate(today.adding(days: $0), prefs) }
    }
}
