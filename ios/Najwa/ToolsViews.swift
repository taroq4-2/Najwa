import SwiftUI
import CoreLocation
import NajwaCore

/// The page behind a tool: a quiet prayer sky and glass cards.
struct ToolPage<Content: View>: View {
    @EnvironmentObject private var model: AppModel
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        let civil = CivilDate(model.now, in: model.prefs.city.timeZone)
        ScrollView {
            VStack(spacing: 16) { content }
                .padding(.horizontal, 18).padding(.bottom, 30)
                .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background { SkyBackground(sky: Sky.at(model.now, day: model.calculator.calculate(civil, model.prefs))) }
        .navigationTitle(T(title))
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: Prayer log

struct LogView: View {
    @EnvironmentObject private var model: AppModel
    @State private var offset = 0
    var body: some View {
        let day = model.day.adding(days: -offset)
        let log = model.worship.log
        ToolPage(title: "log_title") {
            HStack {
                Button { offset = min(offset + 1, 60) } label: { Image(systemName: "chevron.backward") }.buttonStyle(.glass)
                Spacer()
                VStack(spacing: 1) {
                    Text(offset == 0 ? T("log_today") : NajwaFormat.weekdayDate(day.utcStart.addingTimeInterval(43_200), zone: TimeZone(identifier: "UTC")!, digits: model.prefs.digits)).font(.headline)
                    Text(T("day_of_five", model.number(log.prayedCount(day)), model.number(5))).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { offset = max(offset - 1, 0) } label: { Image(systemName: "chevron.forward") }.buttonStyle(.glass).disabled(offset == 0)
            }
            GlassCard {
                VStack(spacing: 14) {
                    ForEach(Prayer.daily, id: \.self) { p in
                        row(p, day)
                        if p != .isha { Divider() }
                    }
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text(t: "log_sunnah_title_ios").font(.headline)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(SunnahPrayer.allCases, id: \.self) { s in
                            let on = log.sunnah[day.description]?.contains(s) == true
                            Button { model.record { $0.log.setSunnah(day, s, !on) }; Haptic.tap(model.prefs.haptics) } label: {
                                Label(T("log_sunnah_" + s.rawValue.lowercased()), systemImage: on ? "checkmark.circle.fill" : "circle")
                                    .font(.subheadline).frame(maxWidth: .infinity, alignment: .leading).padding(11)
                                    .background(on ? Madar.green.opacity(0.18) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            HStack(spacing: 10) {
                stat("log_streak", model.number(log.streak(model.day)), "flame.fill", Madar.coral)
                stat("log_last_days", model.number(log.total(model.day, 7)) + "/" + model.number(35), "calendar", Madar.green)
                stat("log_status_jamaah", model.number(log.jamaah(model.day, 30)), "person.2.fill", Color(hex: 0xC89A4E))
            }
            heatMap
            GlassCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "log_qada_title").font(.headline)
                        Text(t: "log_qada_help").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button { model.record { $0.changeQada(-1, model.day) } } label: { Image(systemName: "minus") }.buttonStyle(.glass)
                    Text(model.number(log.qada)).font(.title3.weight(.semibold).monospacedDigit()).frame(minWidth: 40)
                    Button { model.record { $0.changeQada(1, model.day) } } label: { Image(systemName: "plus") }.buttonStyle(.glass)
                }
            }
            Text(t: "log_privacy").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }
    private func row(_ p: Prayer, _ day: CivilDate) -> some View {
        let status = model.worship.log.status(day, p)
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(p.title).font(.headline)
                Spacer()
                if let t = model.calculator.calculate(day, model.prefs).time(p) { Text(model.time(t)).font(.subheadline).foregroundStyle(.secondary) }
            }
            HStack(spacing: 6) {
                ForEach(PrayerStatus.allCases, id: \.self) { s in
                    let on = status == s
                    Button {
                        model.record { $0.setPrayer(day, p, on ? nil : s) }
                        Haptic.tap(model.prefs.haptics)
                    } label: {
                        Text(T("log_status_" + s.rawValue.lowercased())).font(.caption.weight(on ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(on ? .white : .primary)
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                            .background(on ? AnyShapeStyle(s.color.gradient) : AnyShapeStyle(Color.primary.opacity(0.06)), in: Capsule())
                    }.buttonStyle(.plain)
                }
            }
        }
    }
    private func stat(_ key: String, _ value: String, _ symbol: String, _ color: Color) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(value).font(.title3.weight(.bold))
            Text(t: key).font(.caption2).foregroundStyle(.secondary).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 92).padding(8)
        .glassEffect(.regular, in: .rect(cornerRadius: 20, style: .continuous))
    }
    /// Seven weeks, one square a day.
    private var heatMap: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(t: "log_map_title").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach((0..<49).reversed(), id: \.self) { i in
                        let n = model.worship.log.prayedCount(model.day.adding(days: -i))
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(n == 0 ? Color.primary.opacity(0.07) : Madar.green.opacity(0.18 + Double(n) * 0.16))
                            .frame(height: 26)
                            .overlay { if n == 5 { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white) } }
                    }
                }
            }
        }
    }
}

// MARK: Tasbeeh

struct TasbeehView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let t = model.worship.tasbeeh
        ToolPage(title: "tasbeeh_title") {
            Picker("", selection: Binding(get: { t.sequence }, set: { v in model.record { $0.tasbeeh.sequence = v; $0.tasbeeh.count = 0; $0.tasbeeh.step = 0 } })) {
                Text(t: "tasbeeh_short").tag(false)
                Text(t: "tasbeeh_after_prayer").tag(true)
            }.pickerStyle(.segmented)
            Button {
                let d = model.day
                let result = model.record { $0.tapTasbeeh(d) }
                if result == .counted { Haptic.tap(model.prefs.haptics) } else { Haptic.done(model.prefs.haptics) }
            } label: {
                ZStack {
                    Ring(value: t.currentTarget > 0 ? Double(t.count) / Double(t.currentTarget) : 0, color: Madar.green, width: 16)
                    VStack(spacing: 10) {
                        Text(Adhkar.tasbeeh.indices.contains(t.currentPhrase) ? Adhkar.tasbeeh[t.currentPhrase] : "")
                            .font(.custom("GeezaPro", size: 25)).multilineTextAlignment(.center).padding(.horizontal, 30).minimumScaleFactor(0.5)
                        Text(model.number(t.count)).font(.system(size: 76, weight: .semibold, design: .rounded)).contentTransition(.numericText(value: Double(t.count)))
                        Text(T("tasbeeh_of", t.currentTarget > 0 ? model.number(t.currentTarget) : "∞")).foregroundStyle(.secondary)
                    }
                }
                .frame(width: 300, height: 300).padding(10)
                .glassEffect(.regular.interactive(), in: .circle)
                .animation(.snappy, value: t.count)
            }
            .buttonStyle(.plain)
            if t.sequence {
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { i in
                        Capsule().fill(i < t.step ? Madar.green : i == t.step ? Madar.green.opacity(0.5) : Color.primary.opacity(0.1)).frame(height: 6)
                    }
                }.padding(.horizontal, 60)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(Adhkar.tasbeeh.indices, id: \.self) { i in
                            let on = t.phrase == i
                            Button { model.record { $0.tasbeeh.phrase = i; $0.tasbeeh.count = 0 } } label: {
                                Text(Adhkar.tasbeeh[i]).font(.subheadline).lineLimit(1).padding(.horizontal, 14).padding(.vertical, 9)
                                    .background(on ? Madar.green.opacity(0.22) : Color.primary.opacity(0.06), in: Capsule())
                            }.buttonStyle(.plain)
                        }
                    }.padding(.horizontal, 2)
                }
                Picker("", selection: Binding(get: { t.target }, set: { v in model.record { $0.tasbeeh.target = v; $0.tasbeeh.count = 0 } })) {
                    ForEach([33, 99, 100, 0], id: \.self) { Text($0 == 0 ? "∞" : model.number($0)).tag($0) }
                }.pickerStyle(.segmented)
            }
            HStack {
                Button { model.record { $0.undoTasbeeh(model.day) } } label: { Label(T("undo"), systemImage: "arrow.uturn.backward") }.buttonStyle(.glass).disabled(t.count == 0)
                Button { model.record { $0.tasbeeh.count = 0; $0.tasbeeh.step = 0 } } label: { Label(T("tasbeeh_reset"), systemImage: "arrow.counterclockwise") }.buttonStyle(.glass)
            }
            let week = (0..<7).reduce(0) { $0 + (t.days[model.day.adding(days: -$1).description] ?? 0) }
            Text(T("tasbeeh_stats", model.number(t.days[model.day.description] ?? 0), model.number(week), model.number(t.total))).font(.footnote).foregroundStyle(.secondary)
        }
    }
}

// MARK: Qibla

struct QiblaView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var location = LocationModel()
    @State private var wasAligned = false
    var body: some View {
        let lat = location.location?.coordinate.latitude ?? model.prefs.city.latitude
        let lon = location.location?.coordinate.longitude ?? model.prefs.city.longitude
        let bearing = Qibla.bearing(latitude: lat, longitude: lon)
        let heading = location.heading ?? 0
        let turn = ((bearing - heading + 540).truncatingRemainder(dividingBy: 360)) - 180
        let aligned = location.heading != nil && abs(turn) < 4
        ToolPage(title: "qibla_title") {
            ZStack {
                Circle().fill(.clear).glassEffect(.regular, in: .circle)
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2), r = size.width / 2 - 16
                    for i in stride(from: 0, to: 360, by: 6) {
                        let a = Angle.degrees(Double(i) - heading - 90).radians, long = i % 30 == 0
                        var p = Path()
                        p.move(to: CGPoint(x: c.x + CGFloat(cos(a)) * r, y: c.y + CGFloat(sin(a)) * r))
                        p.addLine(to: CGPoint(x: c.x + CGFloat(cos(a)) * (r - (long ? 14 : 7)), y: c.y + CGFloat(sin(a)) * (r - (long ? 14 : 7))))
                        ctx.stroke(p, with: .color(.primary.opacity(long ? 0.5 : 0.2)), lineWidth: long ? 2 : 1)
                    }
                    for (i, key) in ["compass_n", "compass_e", "compass_s", "compass_w"].enumerated() {
                        let a = Angle.degrees(Double(i) * 90 - heading - 90).radians
                        ctx.draw(Text(t: key).font(.headline).foregroundStyle(i == 0 ? Madar.coral : .secondary), at: CGPoint(x: c.x + CGFloat(cos(a)) * (r - 34), y: c.y + CGFloat(sin(a)) * (r - 34)))
                    }
                }
                VStack(spacing: 0) {
                    ZStack {
                        Circle().fill((aligned ? Madar.green : Color(hex: 0xC89A4E)).gradient).frame(width: 54, height: 54).shadow(color: (aligned ? Madar.green : Madar.gold).opacity(0.5), radius: aligned ? 18 : 6)
                        KaabaIcon().frame(width: 26, height: 26)
                    }
                    Capsule().fill((aligned ? Madar.green : Color(hex: 0xC89A4E)).opacity(0.7)).frame(width: 4, height: 62)
                    Spacer()
                }
                .padding(.vertical, 26)
                .rotationEffect(.degrees(bearing - heading))
                NajwaMark().fill(Madar.green).frame(width: 22, height: 26)
            }
            .frame(width: 310, height: 310).padding(.vertical, 10)
            .animation(.interactiveSpring(response: 0.35), value: heading)
            .timerDigits()
            if location.heading == nil {
                Text(location.hasCompass ? T("qibla_calibrate") : T("qibla_no_compass", Int(bearing.rounded()))).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
            } else {
                Text(aligned ? T("qibla_aligned") : T(turn > 0 ? "qibla_turn_right" : "qibla_turn_left", Int(abs(turn).rounded()))).font(.title3.weight(.semibold)).foregroundStyle(aligned ? Madar.green : .primary)
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Label(T("qibla_degrees", Int(bearing.rounded())), systemImage: "safari")
                    Label(T("qibla_distance_ios", model.number(Int(Qibla.distanceKm(latitude: lat, longitude: lon).rounded()))), systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    Label(location.location == nil ? model.prefs.city.name : T("qibla_here"), systemImage: "mappin")
                    if location.heading != nil && location.accuracy > 25 { Label(T("qibla_interference"), systemImage: "exclamationmark.triangle").foregroundStyle(.orange) }
                }.font(.subheadline)
            }
            Button { location.locate() } label: {
                if location.busy { ProgressView() } else { Label(T("qibla_use_location"), systemImage: "location") }
            }.buttonStyle(.glassProminent)
            if location.denied { Text(t: "locate_denied").font(.footnote).foregroundStyle(.orange) }
            Text(t: "qibla_location_note").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .onAppear { location.startCompass() }
        .onDisappear { location.stopCompass() }
        .onChange(of: aligned) { _, now in
            if now && !wasAligned { Haptic.done(model.prefs.haptics) }
            wasAligned = now
        }
    }
}

struct KaabaIcon: View {
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0x141414))
            VStack { Rectangle().fill(Color(hex: 0xE3B75C)).frame(height: 4).padding(.top, 6); Spacer() }
        }
    }
}

// MARK: Month timetable

struct TimetableView: View {
    @EnvironmentObject private var model: AppModel
    @State private var month = 0
    var body: some View {
        let today = CivilDate(model.now, in: model.prefs.city.timeZone)
        let total = today.year * 12 + today.month - 1 + month
        let first = CivilDate(year: total / 12, month: total % 12 + 1, day: 1)
        let next = CivilDate(year: (total + 1) / 12, month: (total + 1) % 12 + 1, day: 1)
        let days = (0..<(next.epochDay - first.epochDay)).map { model.calculator.calculate(first.adding(days: $0), model.prefs) }
        ToolPage(title: "timetable_title") {
            HStack {
                Button { month -= 1 } label: { Image(systemName: "chevron.backward") }.buttonStyle(.glass)
                Spacer()
                Text(monthTitle(first)).font(.headline)
                Spacer()
                Button { month += 1 } label: { Image(systemName: "chevron.forward") }.buttonStyle(.glass)
            }
            GlassCard(padding: 10) {
                Grid(horizontalSpacing: 4, verticalSpacing: 7) {
                    GridRow {
                        Text(t: "timetable_day")
                        ForEach([Prayer.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha], id: \.self) { Text($0.title).lineLimit(1).minimumScaleFactor(0.6) }
                    }.font(.caption2.weight(.semibold)).foregroundStyle(Madar.green)
                    ForEach(days, id: \.date) { d in
                        GridRow {
                            Text(model.number(d.date.day)).fontWeight(d.date == today ? .bold : .regular)
                            ForEach([Prayer.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha], id: \.self) { p in
                                Text(d.time(p).map { short($0) } ?? "—").lineLimit(1).minimumScaleFactor(0.6).frame(maxWidth: .infinity)
                            }
                        }
                        .font(.system(size: 12).monospacedDigit())
                        .foregroundStyle(d.date == today ? AnyShapeStyle(Madar.green) : d.date.isoWeekday == 5 ? AnyShapeStyle(Color(hex: 0xC8893A)) : AnyShapeStyle(.primary))
                    }
                }
            }
            ShareLink(item: text(days, first)) { Label(T("timetable_share"), systemImage: "square.and.arrow.up") }.buttonStyle(.glassProminent)
            Text(t: "timetable_note").font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }
    private func short(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = model.prefs.city.timeZone
        f.dateFormat = model.prefs.hour24 ? "HH:mm" : "h:mm"
        return NajwaFormat.render(f.string(from: d), model.prefs.digits)
    }
    private func monthTitle(_ d: CivilDate) -> String {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.setLocalizedDateFormatFromTemplate("MMMMy")
        return NajwaFormat.render(f.string(from: d.utcStart), model.prefs.digits) + " · " + model.prefs.city.name
    }
    private func text(_ days: [PrayerDay], _ first: CivilDate) -> String {
        ([monthTitle(first)] + days.map { d in "\(d.date)  " + d.events.map { short($0.time) }.joined(separator: "  ") }).joined(separator: "\n")
    }
}

// MARK: Hasanat

struct HasanatView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let s = model.summary
        ToolPage(title: "day_hasanat_title") {
            ZStack {
                Ring(value: s.progress, color: Color(hex: 0xD9A24A), width: 18)
                VStack(spacing: 4) {
                    Text(model.number(s.hasanat)).font(.system(size: 46, weight: .bold, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1).contentTransition(.numericText(value: Double(s.hasanat)))
                    if s.target > s.hasanat { Text(T("widget_hasanat_left", model.number(s.target - s.hasanat))).font(.footnote).foregroundStyle(.secondary) }
                }.padding(30)
            }
            .frame(width: 230, height: 230).padding(18)
            .glassEffect(.regular, in: .circle)
            GlassCard {
                VStack(spacing: 14) {
                    bar("day_src_quran", s.sources.quran, s.hasanat, "book.fill", Color(hex: 0x2F8F6F))
                    bar("day_src_adhkar", s.sources.adhkar, s.hasanat, "circle.dotted.circle", Color(hex: 0x8A6BD1))
                    bar("day_src_prayers", s.sources.prayers, s.hasanat, "figure.stand", Color(hex: 0x2F7BD6))
                }
            }
            GlassCard(tint: Madar.gold) { Text(t: "reward_disclaimer").font(.footnote).foregroundStyle(.secondary) }
            SectionTitle(key: "evidence_title")
            if s.virtues.qualified.isEmpty { Text(t: "evidence_none").font(.subheadline).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
            ForEach(s.virtues.qualified) { q in
                GlassCard(radius: 20, padding: 14) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: q.rule.has(.protection) ? "shield.fill" : q.rule.has(.expiation) ? "sparkles" : "star.fill").foregroundStyle(Madar.green)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(T("virtue_" + q.rule.id.replacingOccurrences(of: ".", with: "_"))).font(.subheadline.weight(.semibold))
                            Text(NajwaFormat.render(q.rule.evidence.map { "\($0.collection) \($0.reference)" }.joined(separator: " · "), model.prefs.digits)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        if q.times > 1 && !q.rule.perUnit { Text("×" + model.number(q.times)).font(.caption.weight(.semibold)).foregroundStyle(.secondary) }
                    }
                }
            }
            Text(t: "companion_review_help").font(.footnote).foregroundStyle(.secondary)
        }
    }
    private func bar(_ key: String, _ value: Int, _ total: Int, _ symbol: String, _ color: Color) -> some View {
        HStack(spacing: 12) {
            IconBadge(symbol: symbol, color: color, size: 30)
            VStack(alignment: .leading, spacing: 5) {
                HStack { Text(t: key).font(.subheadline); Spacer(); Text(model.number(value)).font(.subheadline.weight(.semibold)) }
                ProgressView(value: total > 0 ? Double(value) / Double(total) : 0).tint(color)
            }
        }
    }
}
