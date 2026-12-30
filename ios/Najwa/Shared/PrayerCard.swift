import SwiftUI
import UIKit
import NajwaCore

// What the prayer timer and the prayer alert share: Najwa's seal and the one bar that changes with the stage, each stage in
// its own colour of the identity: jade until the adhan, coral at the adhan, gold until the iqama, sky during the prayer.

extension Accent {
    /// The wait, the numerals and the mark on dark surfaces.
    var bright: Color { Color(hex: dark) }
    var deepGradient: LinearGradient { LinearGradient(colors: [Color(hex: nightStart), Color(hex: nightMid), Color(hex: nightEnd)], startPoint: .topLeading, endPoint: .bottomTrailing) }
}

/// Najwa's seal: the logo on a jade disc, the time running around it.
struct Seal: View {
    let accent: Accent
    var size: CGFloat = 40
    var color: Color
    /// The time that runs around the seal; none for a still one.
    var range: ClosedRange<Date>?
    var body: some View {
        ZStack {
            if let range {
                if RunningBar.live {
                    ProgressView(timerInterval: range, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                        .progressViewStyle(.circular).tint(color)
                        // Clockwise from the top in every language, as the app's own rings.
                        .environment(\.layoutDirection, .leftToRight)
                } else {
                    let total = range.upperBound.timeIntervalSince(range.lowerBound)
                    Ring(value: total > 0 ? Date().timeIntervalSince(range.lowerBound) / total : 0, color: color, width: size * 0.07)
                }
            }
            ZStack {
                Circle().fill(LinearGradient(colors: [Color(hex: accent.fill), Color(hex: accent.nightStart)], startPoint: .top, endPoint: .bottom))
                Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
                NajwaMark().fill(LinearGradient(colors: [.white, Color(hex: accent.dark)], startPoint: .top, endPoint: .bottom)).frame(width: size * 0.32, height: size * 0.38)
            }
            .padding(range == nil ? 0 : size * 0.13)
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// One part of the prayer's time, ending at its moment.
struct TrackStep: Identifiable {
    let id: Int
    let label: String
    let time: String
    let range: ClosedRange<Date>
    let color: Color
}

/// One bar for the stage of now, in that stage's own colour, and the prayer's moments under it.
struct PrayerBar: View {
    let steps: [TrackStep]
    /// The stage of now.
    let current: Int
    let color: Color
    var labels = true
    var size: CGFloat = 11
    /// In an activity iOS draws the view rarely: the next stage's bar lies ready over this one and fills in its own colour.
    var ahead = false
    var body: some View {
        let now = steps.first { $0.id == current } ?? steps.last
        VStack(spacing: 5) {
            ZStack {
                if let now {
                    // The wait for the adhan empties, so nothing of it is left when the next stage starts to fill in its own colour.
                    RunningBar(range: now.range, color: color, height: 6, drains: now.id == 0).scaleEffect(x: 1, y: RunningBar.live ? 1.5 : 1)
                    if ahead, let next = steps.first(where: { $0.id > now.id }) {
                        RunningBar(range: next.range, color: next.color, height: 6).scaleEffect(x: 1, y: 1.5).accessibilityHidden(true)
                    }
                }
            }
            .id(current)
            if labels {
                HStack(spacing: 4) {
                    ForEach(steps) { s in
                        HStack(spacing: 3) {
                            Circle().fill(s.color.opacity(s.id < (now?.id ?? 0) ? 0.45 : 1)).frame(width: 5, height: 5)
                            Text(s.label).foregroundStyle(.white.opacity(0.72))
                            Text(s.time).fontWeight(.semibold).foregroundStyle(s.id == now?.id ? color : .white)
                        }
                        .frame(maxWidth: .infinity, alignment: s.id == steps.first?.id ? .leading : s.id == steps.last?.id ? .trailing : .center)
                    }
                }
                .font(.system(size: size)).lineLimit(1).minimumScaleFactor(0.75)
                // The island is short of height: the moments keep their size.
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The numerals of a countdown: ivory above, the stage's colour below.
func timerInk(_ color: Color) -> LinearGradient { LinearGradient(colors: [.white, color], startPoint: .top, endPoint: .bottom) }

// MARK: The alert's card

/// What the opened alert needs to draw the prayer as the person set it, carried in the alert itself: the card never
/// depends on reading the app's settings (which a phone may not share with it).
struct CardFacts: Codable {
    var city: City, method: String, hanafi: Bool, highLatitude: String, elevation: Int, offsets: [Prayer: Int]
    var iqama: Int, window: Int, jumuah: Bool, accent: String, digits: String, hour24: Bool, hijri: Int
    var customFajr: Double?, customIsha: Double?, polar: Bool?
    init(_ p: Preferences, _ e: PrayerEvent) {
        city = p.city; method = p.method.rawValue; hanafi = p.hanafi; highLatitude = p.highLatitude.rawValue; elevation = p.elevation; offsets = p.offsets
        iqama = p.iqama(e); window = p.window(e); jumuah = p.jumuah; accent = p.accent.rawValue; digits = p.digits.rawValue; hour24 = p.hour24; hijri = p.hijriOffset
        customFajr = p.customFajr; customIsha = p.customIsha; polar = p.polarEstimate
    }
    func apply(_ p: inout Preferences, _ prayer: Prayer) {
        p.city = city; p.hanafi = hanafi; p.elevation = elevation; p.offsets = offsets; p.jumuah = jumuah; p.hour24 = hour24; p.hijriOffset = hijri
        if let m = NajwaCore.Method(rawValue: method) { p.method = m }
        if let h = HighLatitude(rawValue: highLatitude) { p.highLatitude = h }
        if let a = Accent(rawValue: accent) { p.accent = a }
        if let d = Digits(rawValue: digits) { p.digits = d }
        if let customFajr { p.customFajr = customFajr }
        p.polarEstimate = polar ?? false
        if let customIsha { p.customIsha = customIsha }
        // The minutes carried are those of this very prayer: a fixed hour must not be reckoned over them.
        p.activeMosque = nil; p.iqamaClock[prayer] = nil
        p.iqamaMinutes[prayer] = iqama; p.prayerMinutes[prayer] = window; p.fridaySilenceMinutes = window
    }
    var text: String? { (try? JSONEncoder().encode(self)).flatMap { String(data: $0, encoding: .utf8) } }
    static func read(_ s: Any?) -> CardFacts? { (s as? String).flatMap { try? JSONDecoder().decode(CardFacts.self, from: Data($0.utf8)) } }
}

struct AlertCardModel {
    enum Phase { case toAdhan, toIqama, praying, passed }
    let prayer: Prayer
    let adhan: Date
    let prefs: Preferences
    var iqama: Date { adhan.addingTimeInterval(Double(prefs.iqama(PrayerEvent(prayer: prayer, time: adhan))) * 60) }
    var end: Date { max(iqama, adhan.addingTimeInterval(Double(prefs.window(PrayerEvent(prayer: prayer, time: adhan))) * 60)) }
    var name: String { prefs.prayerName(PrayerEvent(prayer: prayer, time: adhan)) }
    func phase(_ now: Date) -> Phase { now < adhan ? .toAdhan : now < iqama ? .toIqama : now < end ? .praying : .passed }
    func label(_ now: Date) -> String {
        switch phase(now) { case .toAdhan: T("timer_to_adhan"); case .toIqama: T("timer_to_iqama"); case .praying: T(prefs.isJumuah(PrayerEvent(prayer: prayer, time: adhan)) ? "stage.jumuah" : "timer_praying"); case .passed: T("system_adhan") }
    }
    func color(_ now: Date) -> Color { switch phase(now) { case .toAdhan, .passed: [.gold, .sky].contains(prefs.accent) ? Madar.mint : prefs.accent.bright; case .toIqama: Madar.gold; case .praying: Madar.sky } }
    func step(_ now: Date) -> Int { switch phase(now) { case .toAdhan: 0; case .toIqama: 1; case .praying, .passed: 2 } }
    func range(_ now: Date) -> ClosedRange<Date>? {
        switch phase(now) { case .toAdhan: min(now, adhan)...adhan; case .toIqama: adhan...iqama; case .praying: iqama...end; case .passed: nil }
    }
    var steps: [TrackStep] {
        let t = { NajwaFormat.time($0, prefs) }
        var s = [TrackStep(id: 0, label: T("system_adhan"), time: t(adhan), range: adhan.addingTimeInterval(-600)...adhan, color: prefs.accent.bright)]
        if iqama > adhan { s.append(TrackStep(id: 1, label: T("system_iqama"), time: t(iqama), range: adhan...iqama, color: Madar.gold)) }
        if end > iqama { s.append(TrackStep(id: 2, label: T("timer_end_ios"), time: t(end), range: iqama...end, color: Madar.sky)) }
        return s
    }
    var hijri: String { NajwaFormat.hijri(adhan, zone: prefs.city.timeZone, offset: prefs.hijriOffset, digits: prefs.digits) }
    var cells: [PrayerCellModel] {
        guard let day = PrayerCalculator().around(adhan, prefs).first(where: { d in d.events.contains { $0.prayer == prayer && abs($0.time.timeIntervalSince(adhan)) < 1 } }) else { return [] }
        return day.prayers.map { e in PrayerCellModel(prayer: e.prayer, name: prefs.prayerName(e), time: NajwaFormat.time(e.time, prefs), active: e.prayer == prayer, passed: e.time < adhan, status: nil, future: true) }
    }
}

/// The prayer alert, opened: the time to the iqama running, its track, and the day's times.
struct AlertCard: View {
    let model: AlertCardModel
    var now = Date()
    /// In an opened alert iOS gives the room, and the card covers all of it.
    var fills = false
    var body: some View {
        let accent = model.prefs.accent, color = model.color(now), cells = model.cells
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 11) {
                Seal(accent: accent, size: 46, color: color)
                VStack(alignment: .leading, spacing: 1) {
                    Text(model.label(now)).font(.footnote.weight(.semibold)).foregroundStyle(color).lineLimit(1)
                    Text(model.name).font(.system(size: 30, weight: .bold)).foregroundStyle(Madar.ivory).lineLimit(1).minimumScaleFactor(0.6)
                }
                Spacer(minLength: 6)
                if let r = model.range(now) {
                    Text(timerInterval: r, countsDown: true)
                        .font(.system(size: 42, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(timerInk(color))
                        .contentTransition(.numericText(countsDown: true)).multilineTextAlignment(.trailing).lineLimit(1).minimumScaleFactor(0.5)
                        .timerDigits()
                } else {
                    Text(NajwaFormat.time(model.adhan, model.prefs)).font(.system(size: 30, weight: .bold, design: .rounded)).foregroundStyle(timerInk(color)).lineLimit(1)
                }
            }
            PrayerBar(steps: model.steps, current: model.step(now), color: color, size: 12.5)
            if !cells.isEmpty {
                HStack(spacing: 2) { ForEach(cells) { PrayerCell(cell: $0, stage: .adhan, size: 13) } }
                    .frame(height: 56).padding(5)
                    .background { RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(0.07)) }
            }
            HStack(spacing: 5) {
                Image(systemName: "mappin.and.ellipse").foregroundStyle(color)
                Text(model.prefs.city.name)
                Spacer(minLength: 6)
                Image(systemName: "calendar").foregroundStyle(color)
                Text(model.hijri)
            }
            .font(.footnote).foregroundStyle(.white.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(18)
        .frame(maxWidth: .infinity, maxHeight: fills ? .infinity : nil)
        .background { HeroSurface(stage: .adhan, light: false, accent: accent) }
        .environment(\.najwaPalette, WidgetPalette(light: false))
        .environment(\.colorScheme, .dark)
    }
}

// MARK: The alert's picture

/// A small picture for each prayer, in the identity: jade for the adhan, gold for the iqama.
enum AlertArt {
    static func symbol(_ p: Prayer) -> String {
        switch p { case .fajr: "sun.horizon.fill"; case .dhuhr: "sun.max.fill"; case .asr: "sun.min.fill"; case .maghrib: "sunset.fill"; case .isha: "moon.stars.fill"; default: "sunrise.fill" }
    }
    static func image(_ prayer: Prayer, iqama: Bool, accent: Accent, side: CGFloat = 300) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1; format.opaque = true
        let top = iqama ? UIColor(Color(hex: 0xF3D39B)) : UIColor(Color(hex: accent.fill))
        let end = iqama ? UIColor(Color(hex: 0x9A6A20)) : UIColor(Color(hex: accent.nightEnd))
        let ink = iqama ? UIColor(Color(hex: 0x2A1D08)) : UIColor(Color(hex: 0xF6F4EC))
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { c in
            let g = c.cgContext, space = CGColorSpaceCreateDeviceRGB()
            if let grad = CGGradient(colorsSpace: space, colors: [top.cgColor, end.cgColor] as CFArray, locations: [0, 1]) { g.drawLinearGradient(grad, start: .zero, end: CGPoint(x: side, y: side), options: []) }
            // The orbits.
            for (r, a) in [(side * 0.92, 0.10), (side * 0.70, 0.14), (side * 0.48, 0.20)] {
                g.setFillColor(UIColor.white.withAlphaComponent(a * 0.35).cgColor); g.setStrokeColor(UIColor.white.withAlphaComponent(a).cgColor); g.setLineWidth(side * 0.008)
                let circle = CGRect(x: side - r, y: -r, width: r * 2, height: r * 2)
                g.fillEllipse(in: circle); g.strokeEllipse(in: circle)
            }
            let config = UIImage.SymbolConfiguration(pointSize: side * 0.40, weight: .semibold)
            if let s = UIImage(systemName: symbol(prayer), withConfiguration: config)?.withTintColor(ink, renderingMode: .alwaysOriginal) {
                let k = min(side * 0.56 / s.size.width, side * 0.50 / s.size.height), w = s.size.width * k, h = s.size.height * k
                s.draw(in: CGRect(x: (side - w) / 2, y: (side - h) / 2 - side * 0.03, width: w, height: h))
            }
            // The logo, small, in its corner.
            g.addPath(NajwaMark().path(in: CGRect(x: side * 0.07, y: side * 0.74, width: side * 0.16, height: side * 0.19)).cgPath)
            g.setFillColor(ink.withAlphaComponent(0.9).cgColor); g.fillPath()
        }
    }
    /// A file of its own for one alert: iOS takes it away when the alert is added.
    static func file(_ prayer: Prayer, iqama: Bool, accent: Accent) -> URL? {
        let dir = URL.cachesDirectory.appending(path: "alert-art"), name = "\(prayer.rawValue)-\(iqama ? "i" : "a")-\(accent.rawValue)-1.png", base = dir.appending(path: name)
        if !FileManager.default.fileExists(atPath: base.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            guard let png = image(prayer, iqama: iqama, accent: accent).pngData(), (try? png.write(to: base, options: .atomic)) != nil else { return nil }
        }
        let copy = URL.temporaryDirectory.appending(path: UUID().uuidString + ".png")
        return (try? FileManager.default.copyItem(at: base, to: copy)) != nil ? copy : nil
    }
}
