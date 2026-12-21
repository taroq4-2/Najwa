import SwiftUI
import CoreLocation
import NajwaCore

/// The page behind a tool: a quiet prayer sky and glass cards.
struct ToolPage<Content: View>: View {
    @EnvironmentObject private var model: AppModel
    let title: String
    /// Its own settings, a tap away.
    var settings: SettingsPage?
    @ViewBuilder let content: Content
    var body: some View {
        ScrollView {
            VStack(spacing: 16) { content }
                .padding(.horizontal, 18).padding(.bottom, 30)
                .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background { BrandBackground() }
        .navigationTitle(T(title))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let settings {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { model.tab = .settings; model.settingsPath = [settings] } label: { Image(systemName: "gearshape") }.accessibilityLabel(T(settings.key))
                }
            }
        }
    }
}

// MARK: Prayer log

struct LogView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var offset = 0
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let day = model.day.adding(days: -offset)
        let log = model.worship.log
        ScrollViewReader { proxy in ToolPage(title: "log_title", settings: .companion) {
            HStack {
                Button { offset = min(offset + 1, 399) } label: { Image(systemName: "chevron.backward").foregroundStyle(Ui.mint) }.buttonStyle(.glass).accessibilityLabel(T("action_back_ios"))
                Spacer()
                // Away from today, its title leads back to it.
                Button { withAnimation(still ? nil : .snappy) { offset = 0 } } label: { VStack(spacing: 1) {
                    Text(offset == 0 ? T("log_today") : NajwaFormat.weekdayDate(day.utcStart.addingTimeInterval(43_200), zone: TimeZone(identifier: "UTC")!, digits: model.prefs.digits)).font(.headline)
                    Text(log.isExcused(day) ? T("excuse_day_ios") : T("day_of_five", model.number(log.prayedCount(day)), model.number(5))).font(.caption).foregroundStyle(Ui.secondary)
                    if offset > 0 { Label(T("log_today"), systemImage: "arrow.uturn.forward").font(.caption2.weight(.semibold)).foregroundStyle(Ui.mint) }
                } }.buttonStyle(.plain).disabled(offset == 0)
                Spacer()
                Button { offset = max(offset - 1, 0) } label: { Image(systemName: "chevron.forward").foregroundStyle(Ui.mint) }.buttonStyle(.glass).disabled(offset == 0).accessibilityLabel(T("setup.next"))
            }.id("day")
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
                            Button { model.record { s == .rawatib ? $0.log.setAllRawatib(day, !on) : $0.log.setSunnah(day, s, !on) }; Haptic.tap(model.prefs.haptics) } label: {
                                Label { Text(T("log_sunnah_" + s.rawValue.lowercased())) } icon: { Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Ui.mint : Ui.secondary) }
                                    .font(.subheadline.weight(on ? .semibold : .regular)).frame(maxWidth: .infinity, alignment: .leading).padding(11)
                                    .background(on ? Madar.green.opacity(0.18) : Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                    // The twelve rak'at one by one, their reminders and their virtue.
                    Button { model.homePath.append(.rawatib) } label: {
                        Label { Text(T("r20_left_today", max(Ratiba.dayRakahs - log.rawatibRakahs(day), 0), Ratiba.dayRakahs)).font(.subheadline.weight(.semibold)) } icon: { Image(systemName: "house") }
                            .frame(maxWidth: .infinity, alignment: .leading).frame(minHeight: 44)
                    }.buttonStyle(.plain).foregroundStyle(Ui.mint).accessibilityIdentifier("log.rawatib")
                }
            }
            GlassCard {
                Toggle(isOn: Binding(get: { model.worship.fasted(day) }, set: { on in model.record { $0.setFasted(day, on) }; Haptic.tap(model.prefs.haptics) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "fast_log_ios").font(.headline)
                        Text(T("fast_log_count_ios", model.number(model.worship.fastedInMonth(day, offset: model.prefs.hijriOffset)))).font(.caption).foregroundStyle(Ui.secondary)
                    }
                }
            }
            excuse(day)
            insight(log)
            HStack(spacing: 10) {
                stat("log_streak", model.number(log.streak(model.day)), "flame.fill", Madar.coral)
                stat("log_best_ios", model.number(log.bestStreak(model.day)), "trophy.fill", Ui.amber)
                stat("log_last_days", model.number(log.total(model.day, 7)) + "/" + model.number(log.expected(model.day, 7)), "calendar", Ui.mint)
                stat("log_status_jamaah", model.number(log.jamaah(model.day, 30)), "person.2.fill", Color(hex: 0xC89A4E))
            }
            heatMap(proxy)
            GlassCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "log_qada_title").font(.headline)
                        Text(t: "log_qada_help").font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Spacer()
                    Button { model.record { $0.changeQada(-1, model.day) } } label: { Image(systemName: "minus").foregroundStyle(Ui.mint).frame(width: 22, height: 26) }.buttonStyle(.glass).accessibilityLabel(T("log_qada_made_up_ios"))
                    Text(model.number(log.qada)).font(.title3.weight(.semibold).monospacedDigit()).frame(minWidth: 40)
                    Button { model.record { $0.changeQada(1, model.day) } } label: { Image(systemName: "plus").foregroundStyle(Ui.mint).frame(width: 22, height: 26) }.buttonStyle(.glass).accessibilityLabel(T("log_qada_add_ios"))
                }
                // The daily plan, where the prayers are made up.
                Stepper(value: Binding(get: { model.worship.qadaPerDay }, set: { v in model.record { $0.qadaPerDay = v } }), in: 0...20) {
                    LabeledContent(T("qada_plan_title"), value: model.worship.qadaPerDay == 0 ? T("settings_off") : T("next_left", model.number(model.worship.qadaLeft(model.day))))
                }.font(.subheadline)
            }
            if offset == 0 {
                let w = WeekSummary.build(model.worship, model.day)
                let text = T("weekly_text", model.number(w.prayed), model.number(log.expected(model.day, 7)), T("quran_pages", model.number(w.pages)), model.number(w.adhkarDays), model.number(w.khatmaPercent))
                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Text(t: "weekly_title").font(.headline); Spacer(); ShareLink(item: text) { Image(systemName: "square.and.arrow.up").foregroundStyle(Ui.mint).frame(width: 44, height: 44).contentShape(Rectangle()) }.padding(.trailing, -12).padding(.vertical, -10).accessibilityLabel(T("share_link_ios")) }
                        Text(text).font(.subheadline).foregroundStyle(Ui.secondary)
                    }
                }
            }
            Text(t: "log_privacy_ios").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
        } }
    }
    /// A lawful excuse: today from its start to its end, an earlier day by itself. Only counted, never judged.
    private func excuse(_ day: CivilDate) -> some View {
        let today = model.day, log = model.worship.log
        return GlassCard {
            VStack(alignment: .leading, spacing: 8) {
                Toggle(isOn: Binding(get: { offset == 0 ? log.excusedNow(today) : log.isExcused(day) }, set: { on in
                    model.record { s in
                        if offset > 0 { s.log.setExcused(day, on, today: today) } else if on { s.log.startExcuse(today) } else { s.log.endExcuse(today) }
                    }
                    Haptic.tap(model.prefs.haptics)
                })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: offset == 0 ? "excuse_title_ios" : "excuse_that_day_ios").font(.headline)
                        Text(t: offset == 0 ? "excuse_help_ios" : "excuse_that_day_help_ios").font(.caption).foregroundStyle(Ui.secondary)
                    }
                }
                if offset == 0, let raw = log.excusedSince, let since = CivilDate(iso: raw) {
                    Text(T("excuse_since_ios", NajwaFormat.weekdayDate(since.utcStart.addingTimeInterval(43_200), zone: TimeZone(identifier: "UTC")!, digits: model.prefs.digits))).font(.caption.weight(.semibold)).foregroundStyle(Ui.mint)
                }
            }
        }
    }
    /// The prayer that needs care, the Fajr run, and each prayer over a month.
    private func insight(_ log: PrayerLog) -> some View {
        let today = model.day, fajr = log.prayerStreak(.fajr, today), best = log.bestStreak(today)
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                if let w = log.weakest(today) { Label(T("log_insight_weakest", w.name, log.prayerDays(w, today, 14)), systemImage: "heart").font(.subheadline) }
                if fajr > 1 { Label(T("log_insight_fajr", fajr), systemImage: "sun.haze").font(.subheadline) }
                Text(t: "log_by_prayer").font(.headline)
                ForEach(Prayer.daily, id: \.self) { p in
                    let n = log.prayerDays(p, today, 30)
                    HStack(spacing: 10) {
                        Text(p.title).font(.footnote).frame(width: 66, alignment: .leading).lineLimit(1).minimumScaleFactor(0.7)
                        StageBar(value: Double(n) / 30, color: Madar.green, height: 7, dot: false)
                        Text(model.number(n)).font(.footnote.monospacedDigit()).frame(width: 26, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
                HStack(spacing: 8) {
                    ForEach([7, 30, 40, 100], id: \.self) { n in
                        Label(model.number(n), systemImage: best >= n ? "seal.fill" : "seal").font(.footnote.weight(.semibold)).foregroundStyle(best >= n ? Ui.amber : Ui.secondary).frame(maxWidth: .infinity)
                    }
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(T("log_best", best))
            }
        }
    }
    private func row(_ p: Prayer, _ day: CivilDate) -> some View {
        let status = model.worship.log.status(day, p)
        let t = model.calculator.calculate(day, model.prefs).time(p), future = (t ?? .distantPast) > model.now
        return VStack(alignment: .leading, spacing: 9) {
            HStack {
                Text(t.map { model.prefs.prayerName(PrayerEvent(prayer: p, time: $0)) } ?? p.name).font(.headline)
                Spacer()
                if let t { Text(model.time(t)).font(.subheadline).foregroundStyle(Ui.secondary) }
            }
            let chips = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
            chips {
                ForEach(PrayerStatus.allCases, id: \.self) { s in
                    let on = status == s
                    Button {
                        model.setPrayer(p, on ? nil : s, on: day)
                        Haptic.tap(model.prefs.haptics)
                    } label: {
                        Text(T("log_status_" + s.rawValue.lowercased())).font(.caption.weight(on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                            .foregroundStyle(on ? Madar.night : .primary).padding(.horizontal, 6)
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(on ? AnyShapeStyle(s.color.gradient) : AnyShapeStyle(Color.primary.opacity(0.07)), in: Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            .disabled(future).opacity(future ? 0.4 : 1)
            if status == .missed, !model.worship.isOwed(day, p) {
                Button {
                    model.record { $0.oweMissed(day, p, today: model.day) }
                    Haptic.tap(model.prefs.haptics)
                } label: { Label(T("log_missed_add_qada"), systemImage: "plus.circle").font(.caption.weight(.semibold)) }.buttonStyle(.glass)
            }
        }
    }
    private func stat(_ key: String, _ value: String, _ symbol: String, _ color: Color) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol).foregroundStyle(color)
            Text(value).font(.title3.weight(.bold))
            Text(t: key).font(.caption2).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, minHeight: 92).padding(8)
        .glassEffect(.regular, in: .rect(cornerRadius: 20, style: .continuous))
    }
    /// Seven weeks, one square a day.
    private func heatMap(_ proxy: ScrollViewProxy) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(t: "log_map_title_ios").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                    ForEach((0..<49).reversed(), id: \.self) { i in
                        let d = model.day.adding(days: -i), n = model.worship.log.prayedCount(d), off = n < 5 && model.worship.log.isExcused(d)
                        Button { withAnimation(still ? nil : .snappy) { offset = i; proxy.scrollTo("day", anchor: .top) } } label: { RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(off ? SettingsPage.silence.color.opacity(0.22) : n == 0 ? Color.primary.opacity(0.07) : Madar.green.opacity(0.18 + Double(n) * 0.16))
                            .frame(height: 26)
                            .overlay { if n == 5 { Image(systemName: "checkmark").font(.system(size: 10, weight: .bold)).foregroundStyle(.white) } else { Text(model.number(d.day)).font(.system(size: 10)).foregroundStyle(Ui.secondary) } }
                            .overlay { if i == offset { RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Madar.green, lineWidth: 2) } } }
                        .buttonStyle(.plain).accessibilityLabel("\(model.number(d.day)) · " + (off ? T("excuse_day_ios") : T("day_of_five", model.number(n), model.number(5))))
                    }
                }
                if model.worship.log.excusedSince != nil || !model.worship.log.excused.isEmpty {
                    HStack(spacing: 6) { RoundedRectangle(cornerRadius: 4).fill(SettingsPage.silence.color.opacity(0.35)).frame(width: 14, height: 14); Text(t: "excuse_day_ios") }.font(.caption).foregroundStyle(Ui.secondary)
                }
                Text(t: "log_map_help").font(.caption).foregroundStyle(Ui.secondary)
            }
        }
    }
}

// MARK: Tasbeeh

struct TasbeehView: View {
    @EnvironmentObject private var model: AppModel
    @State private var note: String?
    @State private var confirm = false
    var body: some View {
        let t = model.worship.tasbeeh
        ToolPage(title: "tasbeeh_title", settings: .adhkar) {
            Picker(T("tasbeeh_title"), selection: Binding(get: { t.sequence }, set: { v in model.record { $0.tasbeeh.sequence = v; $0.tasbeeh.count = 0; $0.tasbeeh.step = 0 } })) {
                Text(t: "tasbeeh_short").tag(false)
                Text(t: "tasbeeh_after_prayer").tag(true)
            }.pickerStyle(.segmented)
            Button {
                let d = model.day
                let next = model.summary.next, prayer = next.kind == .afterPrayer ? next.prayer : nil
                let result = model.record { $0.tapTasbeeh(d, after: prayer) }
                let now = model.worship.tasbeeh
                if result == .counted {
                    // With no target, the ring turns every 33: a firmer pulse there.
                    if now.currentTarget == 0 && now.count % 33 == 0 { Haptic.step(model.prefs.tasbeehHaptics) } else { Haptic.tap(model.prefs.tasbeehHaptics) }
                    note = nil
                } else if result == .round && t.sequence {
                    Haptic.step(model.prefs.tasbeehHaptics); note = nil
                } else {
                    Haptic.done(model.prefs.tasbeehHaptics)
                    note = result == .sequence ? T("tasbeeh_sequence_done") : t.sequence ? nil : T("tasbeeh_round_done", model.number(model.worship.tasbeeh.rounds))
                }
            } label: {
                ZStack {
                    Ring(value: t.currentTarget > 0 ? Double(t.count) / Double(t.currentTarget) : Double(t.count % 33) / 33, color: Madar.green, width: 16)
                    VStack(spacing: 10) {
                        Text(Adhkar.tasbeeh.indices.contains(t.currentPhrase) ? Adhkar.tasbeeh[t.currentPhrase] : "")
                            .font(DhikrFont.font(model.prefs.arabicFont, 25)).multilineTextAlignment(.center).padding(.horizontal, 30).minimumScaleFactor(0.5)
                        Text(model.number(t.count)).font(.system(size: 76, weight: .semibold, design: .rounded)).contentTransition(.numericText(value: Double(t.count)))
                        Text(T("tasbeeh_of", t.currentTarget > 0 ? model.number(t.currentTarget) : "∞")).foregroundStyle(Ui.secondary)
                    }
                }
                .frame(maxWidth: 300, maxHeight: 300).aspectRatio(1, contentMode: .fit).padding(10)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .glassEffect(.regular.interactive(), in: .circle)
                .animation(.snappy, value: t.count)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Adhkar.tasbeeh.indices.contains(t.currentPhrase) ? Adhkar.tasbeeh[t.currentPhrase] : T("tasbeeh_title"))
            .accessibilityValue(model.number(t.count) + " " + T("tasbeeh_of", t.currentTarget > 0 ? model.number(t.currentTarget) : "∞"))
            .accessibilityIdentifier("tasbeeh.counter")
            if let note { Text(note).font(.subheadline.weight(.medium)).foregroundStyle(Ui.mint).transition(.opacity) }
            if note == T("tasbeeh_sequence_done"), model.summary.next.kind != .done { NextStepCard(step: model.summary.next) }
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
                            Button { guard !on else { return }; model.record { $0.tasbeeh.phrase = i; $0.tasbeeh.count = 0; $0.tasbeeh.last = nil } } label: {
                                Text(Adhkar.tasbeeh[i]).font(.subheadline.weight(on ? .semibold : .regular)).foregroundStyle(on ? .white : .primary).lineLimit(1).padding(.horizontal, 14).padding(.vertical, 9)
                                    .background(on ? AnyShapeStyle(Ui.solid) : AnyShapeStyle(Color.primary.opacity(0.07)), in: Capsule())
                            }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }.padding(.horizontal, 2)
                }
                Picker(T("tasbeeh_title"), selection: Binding(get: { t.target }, set: { v in model.record { $0.tasbeeh.target = v; $0.tasbeeh.count = 0; $0.tasbeeh.last = nil } })) {
                    ForEach(Array(Set([33, 99, 100, 0, t.target])).sorted { ($0 == 0 ? Int.max : $0) < ($1 == 0 ? Int.max : $1) }, id: \.self) { Text($0 == 0 ? "∞" : model.number($0)).tag($0) }
                }.pickerStyle(.segmented)
            }
            HStack {
                Button { model.record { $0.undoTasbeeh(model.day) } } label: { Label(T("undo"), systemImage: "arrow.uturn.backward").foregroundStyle(Ui.mint) }.buttonStyle(.glass).disabled(t.count == 0 && t.last == nil)
                Button { model.record { $0.tasbeeh.count = 0; $0.tasbeeh.step = 0; $0.tasbeeh.last = nil } } label: { Label(T("tasbeeh_reset"), systemImage: "arrow.counterclockwise").foregroundStyle(Ui.mint) }.buttonStyle(.glass)
            }
            let week = (0..<7).reduce(0) { $0 + (t.days[model.day.adding(days: -$1).description] ?? 0) }
            Text(T("tasbeeh_stats", model.number(t.days[model.day.description] ?? 0), model.number(week), model.number(t.total))).font(.footnote).foregroundStyle(Ui.secondary)
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    if !t.sequence { Stepper(value: Binding(get: { max(t.target, 1) }, set: { v in model.record { $0.tasbeeh.target = v; $0.tasbeeh.count = 0; $0.tasbeeh.last = nil } }), in: 1...10_000) { LabeledContent { Text(t.target == 0 ? "∞" : model.number(t.target)).foregroundStyle(Ui.secondary) } label: { Text(t: "tasbeeh_target_ios") } } }
                    Toggle(isOn: $model.prefs.adhkarAwake) { VStack(alignment: .leading, spacing: 2) { Text(t: "tasbeeh_keep_awake"); Text(t: "tasbeeh_keep_awake_help").font(.caption).foregroundStyle(Ui.secondary) } }
                    Button(T("tasbeeh_reset_all"), role: .destructive) { confirm = true }
                }
            }
            .onAppear { UIApplication.shared.isIdleTimerDisabled = model.prefs.adhkarAwake }
            .onChange(of: model.prefs.adhkarAwake) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .confirmationDialog(T("tasbeeh_reset_all"), isPresented: $confirm, titleVisibility: .visible) {
                Button(T("tasbeeh_reset_all"), role: .destructive) { model.record { $0.tasbeeh.count = 0; $0.tasbeeh.step = 0; $0.tasbeeh.total = 0; $0.tasbeeh.rounds = 0; $0.tasbeeh.days = [:]; $0.tasbeeh.last = nil } }
            } message: { Text(t: "tasbeeh_reset_all_confirm") }
        }
    }
}

// MARK: Qibla

struct QiblaView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var location = LocationModel()
    @State private var wasAligned = false
    /// The heading counted on past north, so the dial never spins the long way round.
    @State private var smooth = 0.0
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let lat = location.location?.coordinate.latitude ?? model.prefs.city.latitude
        let lon = location.location?.coordinate.longitude ?? model.prefs.city.longitude
        let bearing = Qibla.bearing(latitude: lat, longitude: lon)
        let heading = smooth
        let turn = (((bearing - heading + 540).truncatingRemainder(dividingBy: 360)) + 360).truncatingRemainder(dividingBy: 360) - 180
        let aligned = location.heading != nil && abs(turn) < 4
        ToolPage(title: "qibla_title") {
            // Said first, where it is seen: without the location the qibla is reckoned from the city's centre.
            if location.servicesOff || location.denied {
                GlassCard(tint: Ui.amber) {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(location.servicesOff ? T("qibla_services_off_ios") : T("qibla_denied_ios", model.prefs.city.name), systemImage: "location.slash.fill").font(.subheadline).foregroundStyle(Ui.amber)
                        Button(T("settings_fix")) { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }.buttonStyle(.glass).accessibilityIdentifier("qibla.fix")
                    }
                }
            }
            QiblaDial(heading: heading, bearing: bearing, aligned: aligned)
            .frame(maxWidth: 310, maxHeight: 310).aspectRatio(1, contentMode: .fit).padding(.vertical, 10)
            .animation(still ? nil : .interactiveSpring(response: 0.35), value: heading)
            .accessibilityElement(children: .ignore).accessibilityLabel(T("qibla_degrees", Int(bearing.rounded())))
            // Which way to turn, said as it changes.
            .accessibilityValue(location.heading == nil ? "" : aligned ? T("qibla_aligned") : T(turn > 0 ? "qibla_turn_right" : "qibla_turn_left", Int(abs(turn).rounded())))
            .accessibilityAddTraits(.updatesFrequently)
            .timerDigits()
            if location.heading == nil {
                Text(location.hasCompass ? T("qibla_calibrate") : T("qibla_no_compass", Int(bearing.rounded()))).font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
            } else {
                Text(aligned ? T("qibla_aligned") : T(turn > 0 ? "qibla_turn_right" : "qibla_turn_left", Int(abs(turn).rounded()))).font(.title3.weight(.semibold)).foregroundStyle(aligned ? Ui.mint : .primary)
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Label(T("qibla_degrees", Int(bearing.rounded())), systemImage: "safari")
                    Label(T("qibla_distance_ios", model.number(Int(Qibla.distanceKm(latitude: lat, longitude: lon).rounded()))), systemImage: "point.topleft.down.to.point.bottomright.curvepath")
                    Label(location.location.map { T("qibla_here_accuracy_ios", model.number(max(Int($0.horizontalAccuracy.rounded()), 1))) } ?? model.prefs.city.name, systemImage: location.location == nil ? "mappin" : "location.fill")
                    if location.heading != nil && location.accuracy > 25 { Label(T("qibla_interference"), systemImage: "exclamationmark.triangle").foregroundStyle(Ui.amber) }
                }.font(.subheadline)
            }
            Button { location.locate() } label: {
                if location.busy { ProgressView() } else { Label(T("qibla_use_location"), systemImage: "location") }
            }.prominent()
            if location.failed { Text(t: "locate_unavailable").font(.footnote).foregroundStyle(Ui.amber) }
            if location.heading != nil && location.magnetic { Text(t: "qibla_magnetic_ios").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center) }
            if Qibla.distanceKm(latitude: lat, longitude: lon) < 250 && location.location == nil { Text(t: "qibla_near_ios").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center) }
            Text(t: "qibla_location_note").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
        }
        .onAppear {
            location.startCompass()
            location.checkAccess()
            // Asked once, on opening: near Makkah the qibla needs where you really are, not the city's centre.
            if location.undetermined { location.locate() }
        }
        .onDisappear { location.stopCompass() }
        .onReceive(NotificationCenter.default.publisher(for: UIDevice.orientationDidChangeNotification)) { _ in
            // Said before the screen itself has turned.
            Task { location.orient(); try? await Task.sleep(for: .milliseconds(600)); location.orient() }
        }
        .onChange(of: location.heading) { _, h in
            guard let h else { return }
            smooth += ((h - smooth).truncatingRemainder(dividingBy: 360) + 540).truncatingRemainder(dividingBy: 360) - 180
        }
        .onChange(of: aligned) { _, now in
            if now && !wasAligned { Haptic.done(model.prefs.haptics) }
            wasAligned = now
        }
    }
}

/// The dial and its needle, both worked out from the same moving heading so neither runs ahead of the other.
struct QiblaDial: View, Animatable {
    var heading: Double
    let bearing: Double
    let aligned: Bool
    var animatableData: Double { get { heading } set { heading = newValue } }
    var body: some View {
        let heading = heading, bearing = bearing
        ZStack {
            Circle().fill(.clear).glassEffect(.regular, in: .circle)
            Canvas { ctx, size in
                let cx = size.width / 2, cy = size.height / 2, r = size.width / 2 - 16
                func at(_ degrees: Double, _ d: CGFloat) -> CGPoint {
                    let a = (degrees - heading - 90) * Double.pi / 180
                    return CGPoint(x: cx + CGFloat(cos(a)) * d, y: cy + CGFloat(sin(a)) * d)
                }
                for i in stride(from: 0, to: 360, by: 6) {
                    let long = i % 30 == 0
                    var p = Path()
                    p.move(to: at(Double(i), r))
                    p.addLine(to: at(Double(i), r - (long ? 14 : 7)))
                    ctx.stroke(p, with: .color(.primary.opacity(long ? 0.5 : 0.2)), lineWidth: long ? 2 : 1)
                }
                for (i, key) in ["compass_n", "compass_e", "compass_s", "compass_w"].enumerated() {
                    // A letter the Kaaba would cover steps inside, and aside when the needle runs through it.
                    let letter = Double(i) * 90
                    let apart = (letter - bearing + 900).truncatingRemainder(dividingBy: 360) - 180
                    let near = abs(apart) < 20
                    var aside = 0.0
                    if abs(apart) < 10 { aside = apart < 0 ? -14 : 14 }
                    ctx.draw(Text(t: key).font(.headline).foregroundStyle(i == 0 ? Madar.deepAccent(.soon) : Ui.secondary), at: at(letter + aside, near ? r - 74 : r - 34))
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
            NajwaMark().fill(Ui.mint).frame(width: 22, height: 26)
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
    @State private var data: Timetable?
    @State private var image: UIImage?
    @State private var pdf: URL?
    var body: some View {
        let today = CivilDate(model.now, in: model.prefs.city.timeZone)
        ToolPage(title: "timetable_title") {
            HStack {
                Button { month -= 1 } label: { Image(systemName: "chevron.backward").foregroundStyle(Ui.mint) }.buttonStyle(.glass).accessibilityLabel(T("action_back_ios"))
                Spacer()
                VStack(spacing: 1) {
                    Text(data?.title ?? "").font(.headline)
                    Text(model.prefs.city.name + " · " + T("method." + model.prefs.method.rawValue)).font(.caption).foregroundStyle(Ui.secondary)
                }
                Spacer()
                Button { month += 1 } label: { Image(systemName: "chevron.forward").foregroundStyle(Ui.mint) }.buttonStyle(.glass).accessibilityLabel(T("setup.next"))
            }
            if let data { GlassCard(padding: 10) { TimetableGrid(data: data, today: today, size: 12) } }
            HStack(spacing: 10) {
                if let image { ShareImage(image: image) { Label(T("timetable_share"), systemImage: "square.and.arrow.up") }.prominent() }
                if let pdf { ShareLink(item: pdf) { Label(T("timetable_print"), systemImage: "printer") }.buttonStyle(.glass) }
            }
            Label { Text(t: "timetable_fast_note_ios") } icon: { Image(systemName: "moon.fill").foregroundStyle(Ui.amber) }.font(.footnote).foregroundStyle(Ui.secondary)
            Text(t: "timetable_note").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
        }
        .task(id: TimetableKey(month: month, prefs: model.prefs, day: today)) { build(today) }
    }
    private struct TimetableKey: Equatable { let month: Int, prefs: Preferences, day: CivilDate }

    private func build(_ today: CivilDate) {
        let p = model.prefs, total = today.year * 12 + today.month - 1 + month
        let first = CivilDate(year: total / 12, month: total % 12 + 1, day: 1), next = CivilDate(year: (total + 1) / 12, month: (total + 1) % 12 + 1, day: 1)
        let utc = TimeZone(identifier: "UTC")!
        let clock = DateFormatter()
        clock.calendar = Calendar(identifier: .gregorian); clock.locale = Locale(identifier: "en_US_POSIX"); clock.timeZone = p.city.timeZone; clock.dateFormat = p.hour24 ? "HH:mm" : "h:mm"
        let name = DateFormatter()
        name.calendar = Calendar(identifier: .gregorian); name.timeZone = utc; name.setLocalizedDateFormatFromTemplate("EEE")
        let title = DateFormatter()
        title.calendar = Calendar(identifier: .gregorian); title.timeZone = utc; title.setLocalizedDateFormatFromTemplate("MMMMy")
        let rows = (0..<(next.epochDay - first.epochDay)).map { i -> Timetable.Row in
            let d = first.adding(days: i), day = model.calculator.calculate(d, p), h = Hijri.components(d, offset: p.hijriOffset)
            return Timetable.Row(date: d, weekday: name.string(from: d.utcStart.addingTimeInterval(43_200)), hijri: h.day.map { NajwaFormat.render(String($0), p.digits) } ?? "",
                                 times: Prayer.allCases.map { q in day.time(q).map { NajwaFormat.render(clock.string(from: $0), p.digits) } ?? "—" },
                                 fast: [.arafah, .tasua, .ashura, .whiteDays].contains(fastingReason(d, p)) ? fastingReason(d, p) : nil)
        }
        let t = Timetable(title: NajwaFormat.render(title.string(from: first.utcStart.addingTimeInterval(43_200)), p.digits), city: p.city.name, rows: rows)
        data = t
        let poster = TimetablePoster(data: t, method: T("method." + p.method.rawValue)).environment(\.layoutDirection, Locale.current.language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight)
        let r = ImageRenderer(content: poster)
        r.scale = 2
        image = r.uiImage
        let url = URL.temporaryDirectory.appending(path: "Najwa-\(first.year)-\(first.month).pdf")
        r.render { size, draw in
            var box = CGRect(origin: .zero, size: size)
            guard let ctx = CGContext(url as CFURL, mediaBox: &box, nil) else { return }
            ctx.beginPDFPage(nil); draw(ctx); ctx.endPDFPage(); ctx.closePDF()
        }
        pdf = url
    }
}

struct Timetable {
    struct Row { let date: CivilDate, weekday: String, hijri: String, times: [String]; var fast: FastReason? = nil }
    let title: String, city: String, rows: [Row]
}

struct TimetableGrid: View {
    let data: Timetable
    let today: CivilDate?
    let size: CGFloat
    var body: some View {
        Grid(horizontalSpacing: 3, verticalSpacing: size * 0.5) {
            GridRow {
                Text(t: "timetable_day").gridCellColumns(2)
                Text(t: "timetable_hijri_ios")
                ForEach(Prayer.allCases, id: \.self) { Text($0.title).lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity) }
            }.font(.system(size: size * 0.85, weight: .semibold)).foregroundStyle(Ui.mint)
            ForEach(data.rows, id: \.date) { r in
                GridRow {
                    Text(r.weekday).lineLimit(1).minimumScaleFactor(0.5)
                    Text(NajwaFormat.render(String(r.date.day), DigitStyle.current)).fontWeight(r.date == today ? .bold : .medium)
                    // The days the Sunnah marks for fasting: a small crescent by the Hijri date.
                    HStack(spacing: 1) { Text(r.hijri); if r.fast != nil { Image(systemName: "moon.fill").font(.system(size: size * 0.6)).foregroundStyle(Ui.amber) } }
                        .foregroundStyle(Ui.secondary).accessibilityLabel(r.hijri + (r.fast != nil ? " · " + T("timetable_fast_day_ios") : ""))
                    ForEach(Array(r.times.enumerated()), id: \.offset) { _, t in Text(t).lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: .infinity) }
                }
                .font(.system(size: size).monospacedDigit())
                .foregroundStyle(r.date == today ? AnyShapeStyle(Ui.mint) : r.date.isoWeekday == 5 ? AnyShapeStyle(Ui.amber) : AnyShapeStyle(.primary))
            }
        }
    }
}

/// The month on one sheet, to share or print.
struct TimetablePoster: View {
    let data: Timetable, method: String
    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                NajwaMark().fill(Color(hex: 0x126D53)).frame(width: 30, height: 36)
                VStack(alignment: .leading, spacing: 2) { Text(data.title).font(.system(size: 24, weight: .bold)); Text(data.city + " · " + method).font(.system(size: 13)).foregroundStyle(Color(hex: 0x58756A)) }
                Spacer()
            }
            TimetableGrid(data: data, today: nil, size: 13)
            Text(t: "timetable_footer").font(.system(size: 11)).foregroundStyle(Color(hex: 0x58756A))
        }
        .foregroundStyle(Color(hex: 0x19352E)).padding(34).frame(width: 720).background(Color(hex: 0xFBFAF4)).environment(\.colorScheme, .light)
    }
}

// MARK: Hasanat

struct HasanatView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let s = model.summary
        ToolPage(title: "day_hasanat_title", settings: .companion) {
            ZStack {
                Ring(value: s.progress, color: Color(hex: 0xD9A24A), width: 18)
                VStack(spacing: 4) {
                    Text(model.number(s.hasanat)).font(.system(size: 46, weight: .bold, design: .rounded)).minimumScaleFactor(0.5).lineLimit(1).contentTransition(.numericText(value: Double(s.hasanat)))
                    if s.target > s.hasanat { Text(T("widget_hasanat_left", model.number(s.target - s.hasanat))).font(.footnote).foregroundStyle(Ui.secondary) }
                }.padding(30)
            }
            .frame(width: 230, height: 230).padding(18)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .glassEffect(.regular, in: .circle)
            GlassCard {
                VStack(spacing: 14) {
                    Button { model.open(.reading) } label: { bar("day_src_quran", s.sources.quran, s.hasanat, "book.fill", Color(hex: 0x2F8F6F)) }.buttonStyle(.plain)
                    Button { model.open(.adhkar) } label: { bar("day_src_adhkar", s.sources.adhkar, s.hasanat, "circle.dotted.circle", Color(hex: 0x8A6BD1)) }.buttonStyle(.plain)
                    Button { model.homePath = [.log] } label: { bar("day_src_prayers", s.sources.prayers, s.hasanat, "figure.stand", Color(hex: 0x2F7BD6)) }.buttonStyle(.plain)
                }
            }
            GlassCard(tint: Madar.gold) { Text(t: "reward_disclaimer").font(.footnote).foregroundStyle(Ui.text) }
            SectionTitle(key: "evidence_title")
            if s.virtues.qualified.isEmpty { Text(t: "evidence_none").font(.subheadline).foregroundStyle(Ui.secondary).frame(maxWidth: .infinity, alignment: .leading) }
            ForEach(s.virtues.qualified) { q in
                GlassCard(radius: 20, padding: 14) {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: q.rule.has(.protection) ? "shield.fill" : q.rule.has(.expiation) ? "sparkles" : "star.fill").foregroundStyle(Madar.green)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(T("virtue_" + q.rule.id.replacingOccurrences(of: ".", with: "_"))).font(.subheadline.weight(.semibold))
                            Text(NajwaFormat.render(q.rule.evidence.map { "\($0.collection) \($0.reference)" }.joined(separator: " · "), model.prefs.digits)).font(.caption).foregroundStyle(Ui.secondary)
                        }
                        Spacer(minLength: 0)
                        if q.times > 1 && !q.rule.perUnit { Text("×" + model.number(q.times)).font(.caption.weight(.semibold)).foregroundStyle(Ui.secondary) }
                    }
                }
            }
            Text(t: "companion_review_help").font(.footnote).foregroundStyle(Ui.secondary)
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
