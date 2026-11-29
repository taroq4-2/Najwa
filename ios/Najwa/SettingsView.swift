import ActivityKit
import SwiftUI
import UniformTypeIdentifiers
import NajwaCore

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showCity = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Madar.heroGradient).frame(width: 58, height: 58)
                            NajwaMark().fill(Madar.mint).frame(width: 25, height: 30)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("app.name").font(.title3.weight(.bold))
                            Text(status).font(.caption).foregroundStyle(ready ? Madar.green : .orange)
                        }
                    }
                    if !model.notificationsAllowed {
                        Button { Task { _ = await model.requestNotifications() } } label: { Label { Text("settings.allow_notifications") } icon: { Image(systemName: "bell.badge") } }
                    }
                }
                Section {
                    link("settings.times", model.prefs.city.name, "mappin.and.ellipse", Madar.green) { CalculationView() }
                    link("settings.alerts", nil, "bell.badge.fill", Color(hex: 0xD9534A)) { AlertsView() }
                    link("timer_title", timerSummary, "timer", Color(hex: 0xE08A2B)) { TimerSettingsView() }
                    link("settings.silence", nil, "moon.fill", Color(hex: 0x6A5BD0)) { SilenceView() }
                }
                Section {
                    link("sunnah_title", nil, "sparkles", Color(hex: 0x2F9C7A)) { RemindersView() }
                    link("companion_title", nil, "chart.pie.fill", Color(hex: 0xC8893A)) { CompanionView() }
                    link("reading_appearance", nil, "textformat.size", Color(hex: 0x8A6BD1)) { ReadingStyleSheet().navigationTitle(T("reading_appearance")) }
                }
                Section {
                    link("settings.appearance", nil, "paintbrush.fill", Color(hex: 0x2F7BD6)) { AppearanceView() }
                    link("widgets_title_ios", nil, "square.grid.2x2.fill", Color(hex: 0x3A9BD6)) { WidgetsView() }
                    link("connections_title", nil, "link", Color(hex: 0x4E6A8A)) { ConnectionsView() }
                    Button { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } } label: {
                        row("settings.language", nil, "globe", Color(hex: 0x3C8D6A))
                    }.foregroundStyle(.primary)
                }
                Section {
                    link("data_title", nil, "externaldrive.fill", Color(hex: 0x7A7F87)) { BackupView() }
                    link("privacy_title_page", nil, "hand.raised.fill", Color(hex: 0x2F7BD6)) { InfoView(kind: .privacy) }
                    link("about_title_page", nil, "info.circle.fill", Madar.green) { InfoView(kind: .about) }
                } footer: {
                    Text(verbatim: "Najwa \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · اللهم ارحم ابي").frame(maxWidth: .infinity).padding(.top, 12)
                }
            }
            .navigationTitle("tab.settings")
            .task { await model.refreshPermission() }
        }
    }

    private var ready: Bool { model.notificationsAllowed && (model.prefs.adhanNotifications || model.prefs.iqamaNotifications) }
    private var status: String {
        if !model.prefs.adhanNotifications && !model.prefs.iqamaNotifications { return T("status_off_ios") }
        return model.notificationsAllowed ? T("status_ready_ios") : T("status_needs_ios")
    }
    private var timerSummary: String {
        guard model.prefs.timerAdhan || model.prefs.timerIqama else { return T("settings_off") }
        return T("timer_summary", model.number(model.prefs.timerAdhan ? model.prefs.timerAdhanLead : model.prefs.timerIqamaLead))
    }
    private func link<D: View>(_ key: String, _ detail: String?, _ symbol: String, _ color: Color, @ViewBuilder _ destination: @escaping () -> D) -> some View {
        NavigationLink { destination() } label: { row(key, detail, symbol, color) }
    }
    private func row(_ key: String, _ detail: String?, _ symbol: String, _ color: Color) -> some View {
        HStack(spacing: 14) {
            IconBadge(symbol: symbol, color: color, size: 30)
            Text(t: key)
            Spacer()
            if let detail { Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
        }
    }
}

// MARK: Timer

/// The timer, as it appears on the device: Dynamic Island, lock screen, StandBy, Apple Watch and CarPlay.
struct TimerSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var alarmDenied = false
    @State private var demo: Bool?
    private var p: Binding<Preferences> { $model.prefs }

    var body: some View {
        Form {
            Section {
                IslandPreview(look: model.prefs.timerLook).listRowInsets(EdgeInsets(top: 18, leading: 10, bottom: 18, trailing: 10))
                Picker(T("timer_look"), selection: p.timerLook) {
                    Text(t: "timer_look_ring").tag(TimerLook.ring)
                    Text(t: "timer_look_bar").tag(TimerLook.bar)
                    Text(t: "timer_look_minimal").tag(TimerLook.minimal)
                }.pickerStyle(.segmented)
                Button { Task { demo = await PrayerTimers.demo(model.prefs) } } label: { Label(T("timer_try"), systemImage: "play.circle") }
                if demo == false { Text(t: "timer_off_system").font(.footnote).foregroundStyle(.orange) }
            } footer: { Text(t: "timer_help") }
            Section {
                Toggle(isOn: p.timerAdhan) { Label(T("timer_before_adhan"), systemImage: "bell") }
                if model.prefs.timerAdhan { lead(p.timerAdhanLead, 1...30) }
            } footer: { Text(T("timer_before_adhan_help", model.number(model.prefs.timerAdhanLead))) }
            Section {
                Toggle(isOn: p.timerIqama) { Label(T("timer_before_iqama"), systemImage: "person.3") }
                if model.prefs.timerIqama { lead(p.timerIqamaLead, 1...30) }
                if model.prefs.timerAdhan && model.prefs.timerIqama { Toggle(T("timer_continuous"), isOn: p.timerContinuous) }
                Toggle(T("timer_prayer_phase"), isOn: p.timerPrayer)
            } footer: { Text(t: model.prefs.timerContinuous ? "timer_continuous_help" : "timer_separate_help") }
            Section(T("timer_prayers")) { PrayerChips(selection: p.timerPrayers) }
            Section {
                Toggle(isOn: alarm(p.alarmAdhan)) { Label(T("alarm_at_adhan"), systemImage: "alarm") }
                Toggle(isOn: alarm(p.alarmIqama)) { Label(T("alarm_at_iqama"), systemImage: "alarm.waves.left.and.right") }
                if model.prefs.alarmAdhan || model.prefs.alarmIqama { PrayerChips(selection: p.alarmPrayers) }
                if alarmDenied { Text(t: "alarm_denied").font(.footnote).foregroundStyle(.orange) }
            } header: { Text(t: "alarm_title") } footer: { Text(t: "alarm_help") }
            Section { LabeledContent(T("timer_scheduled"), value: model.number(PrayerTimers.scheduled)) } footer: { Text(t: "timer_daily_help") }
        }
        .navigationTitle(T("timer_title"))
        .animation(.snappy, value: model.prefs)
    }
    private func lead(_ value: Binding<Int>, _ range: ClosedRange<Int>) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(t: "timer_lead")
                Spacer()
                Text(T("minutes_ios", model.number(value.wrappedValue))).font(.headline).foregroundStyle(Madar.green).contentTransition(.numericText())
            }
            Slider(value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }), in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
            HStack(spacing: 8) {
                ForEach([3, 5, 10, 15], id: \.self) { n in
                    Button { value.wrappedValue = n } label: { Text(model.number(n)).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered).tint(value.wrappedValue == n ? Madar.green : .secondary)
                }
            }
        }
    }
    /// Turning an alarm on asks for the system's permission first.
    private func alarm(_ value: Binding<Bool>) -> Binding<Bool> {
        Binding(get: { value.wrappedValue }, set: { on in
            guard on else { value.wrappedValue = false; return }
            Task {
                let ok = await PrayerAlarms.request()
                alarmDenied = !ok
                value.wrappedValue = ok
            }
        })
    }
}

/// A picture of the island and the lock-screen timer with the chosen look.
struct IslandPreview: View {
    @EnvironmentObject private var model: AppModel
    let look: TimerLook
    var body: some View {
        let now = model.now
        let m = TimerModel(attributes: .init(prayer: "ASR", city: model.prefs.city.name, key: "preview", kind: .adhan, continuous: true, look: look, arabicDigits: NajwaFormat.arabicDigits(model.prefs.digits), face: model.prefs.face),
                           state: .init(adhan: now.addingTimeInterval(287), iqama: now.addingTimeInterval(1187), end: now.addingTimeInterval(2000), from: now.addingTimeInterval(-13)), stale: false)
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                TimerBead(model: m).frame(width: 24, height: 24)
                if look == .bar { Text(m.attributes.prayerName).font(.caption2.weight(.bold)).foregroundStyle(.white).padding(.leading, 5) }
                Spacer().frame(width: 106)
                Text(NajwaFormat.render("4:47", model.prefs.digits)).font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(m.accent)
            }
            .padding(.horizontal, 12).frame(height: 37)
            .background(.black, in: Capsule())
            TimerExpandedView(model: m).clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous))
            TimerLockScreenView(model: m).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .frame(maxWidth: .infinity)
        .environment(\.colorScheme, .dark)
    }
}

struct PrayerChips: View {
    @Binding var selection: Set<Prayer>
    var body: some View {
        HStack(spacing: 6) {
            ForEach(Prayer.daily, id: \.self) { p in
                let on = selection.contains(p)
                Button { selection.formSymmetricDifference([p]) } label: {
                    Text(p.title).font(.footnote.weight(on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(on ? .white : .primary)
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(on ? AnyShapeStyle(Madar.green.gradient) : AnyShapeStyle(Color.primary.opacity(0.07)), in: Capsule())
                }.buttonStyle(.plain)
            }
        }
    }
}

// MARK: Times

/// A signed number that reads the same in every writing direction.
func signed(_ n: Int) -> String { n == 0 ? NajwaFormat.render("0", DigitStyle.current) : "\u{2066}" + NajwaFormat.render(String(format: "%+d", n), DigitStyle.current) + "\u{2069}" }

struct CalculationView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var location = LocationModel()
    @State private var showCity = false
    @State private var showSecond = false
    var body: some View {
        Form {
            Section("settings.city") {
                Button { showCity = true } label: { LabeledContent(model.prefs.city.name, value: model.prefs.city.zone) }.foregroundStyle(.primary)
                Button { location.locate() } label: { if location.busy { ProgressView() } else { Label(T("locate_my_location"), systemImage: "location") } }
                if location.denied { Text(t: "locate_denied").font(.footnote).foregroundStyle(.orange) }
            }
            Section("settings.method") {
                Picker("settings.method", selection: $model.prefs.method) {
                    ForEach(NajwaCore.Method.allCases, id: \.self) { Text(T("method." + $0.rawValue)).tag($0) }
                }
                if let s = NajwaCore.Method.suggested(model.prefs.city.countryCode), s != model.prefs.method {
                    Button { model.prefs.method = s } label: { Label(T("method_suggested_ios", T("method." + s.rawValue)), systemImage: "wand.and.sparkles") }
                }
                if model.prefs.method == .custom {
                    Stepper(value: $model.prefs.customFajr, in: 1...30, step: 0.5) { LabeledContent("settings.fajr_angle", value: "\(model.prefs.customFajr)°") }
                    Stepper(value: $model.prefs.customIsha, in: 1...30, step: 0.5) { LabeledContent("settings.isha_angle", value: "\(model.prefs.customIsha)°") }
                }
                Picker("settings.asr", selection: $model.prefs.hanafi) { Text("asr.standard").tag(false); Text("asr.hanafi").tag(true) }
                Picker("settings.high_latitude", selection: $model.prefs.highLatitude) {
                    ForEach(HighLatitude.allCases, id: \.self) { Text(T("high." + $0.rawValue)).tag($0) }
                }
            }
            Section {
                ForEach([Prayer.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha], id: \.self) { q in
                    Stepper(value: Binding(get: { model.prefs.offset(q) }, set: { model.prefs.offsets[q] = $0 == 0 ? nil : $0 }), in: -30...30) {
                        LabeledContent { Text(verbatim: signed(model.prefs.offset(q))) } label: { Text(q.title) }
                    }
                }
            } header: { Text(t: "offsets_title") } footer: { Text(t: "offsets_help") }
            Section {
                Stepper(value: $model.prefs.hijriOffset, in: -2...2) { LabeledContent(T("hijri_title"), value: signed(model.prefs.hijriOffset)) }
                Stepper(value: $model.prefs.elevation, in: 0...6000, step: 50) { LabeledContent(T("elevation_title"), value: "\(model.prefs.elevation) m") }
                Toggle(T("extra_times_show"), isOn: $model.prefs.showExtraTimes)
            }
        }
        .navigationTitle("settings.times")
        .sheet(isPresented: $showCity) { CityPickerView() }
        .onChange(of: location.location) { _, l in
            guard let l, let catalog = model.catalog else { return }
            Task {
                let found = await Task.detached { catalog.nearest(latitude: l.coordinate.latitude, longitude: l.coordinate.longitude, zone: TimeZone.current.identifier) }.value
                if let found { model.prefs.city = found }
            }
        }
    }
}

// MARK: Alerts

struct AlertsView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var preview = AdhanPreview()
    var body: some View {
        Form {
            Section {
                Toggle("alerts.adhan", isOn: $model.prefs.adhanNotifications)
                if model.prefs.adhanNotifications { PrayerChips(selection: $model.prefs.adhanPrayers) }
                Toggle("alerts.iqama", isOn: $model.prefs.iqamaNotifications)
                if model.prefs.iqamaNotifications { PrayerChips(selection: $model.prefs.iqamaPrayers) }
                Toggle("alerts.friday", isOn: $model.prefs.fridayReminder)
                if model.prefs.fridayReminder {
                    Picker("alerts.friday_lead", selection: $model.prefs.fridayLeadMinutes) { ForEach([5, 15, 30, 45, 60], id: \.self) { Text(T("minutes_ios", model.number($0))).tag($0) } }
                }
                Toggle(T("pre_adhan_title"), isOn: $model.prefs.preAdhanReminder)
                if model.prefs.preAdhanReminder {
                    Picker(T("timer_lead"), selection: $model.prefs.preAdhanMinutes) { ForEach([5, 10, 15, 20, 30], id: \.self) { Text(T("minutes_ios", model.number($0))).tag($0) } }
                }
            } footer: { Text("alerts.footer") }
            Section {
                sound("section_adhan", $model.prefs.adhanSound)
                sound("fajr_adhan_title", $model.prefs.fajrSound)
            } header: { Text(t: "sound_title") } footer: { Text(t: "sound_help_ios") }
            Section {
                ForEach(Prayer.daily, id: \.self) { prayer in
                    Stepper(value: Binding(get: { model.prefs.iqama(prayer) }, set: { model.prefs.iqamaMinutes[prayer] = $0 }), in: 1...120) {
                        LabeledContent { Text(T("minutes_ios", model.number(model.prefs.iqama(prayer)))) } label: { Text(prayer.title) }
                    }
                }
            } header: { Text("alerts.iqama_times") } footer: { Text("alerts.iqama_footer") }
            Section {
                ForEach(Prayer.daily, id: \.self) { prayer in
                    Stepper(value: Binding(get: { model.prefs.prayerWindow(prayer) }, set: { model.prefs.prayerMinutes[prayer] = max($0, model.prefs.iqama(prayer) + 1) }), in: 5...120, step: 5) {
                        LabeledContent { Text(T("minutes_ios", model.number(model.prefs.prayerWindow(prayer)))) } label: { Text(prayer.title) }
                    }
                }
                Toggle(T("jumuah_title"), isOn: $model.prefs.jumuah)
                if model.prefs.jumuah {
                    Stepper(value: $model.prefs.fridaySilenceMinutes, in: 5...120, step: 5) { LabeledContent(T("prayer_jumuah"), value: T("minutes_ios", model.number(model.prefs.fridaySilenceMinutes))) }
                }
            } header: { Text("alerts.prayer_window") } footer: { Text("alerts.prayer_window_footer") }
        }
        .navigationTitle("settings.alerts")
        .onDisappear { preview.stop() }
    }
    private func sound(_ key: String, _ value: Binding<AdhanSound>) -> some View {
        HStack {
            Picker(T(key), selection: value) {
                Text(t: "sound_adhan_1").tag(AdhanSound.adhan1)
                Text(t: "sound_adhan_2").tag(AdhanSound.adhan2)
                Text(t: "sound_system_ios").tag(AdhanSound.system)
            }
            if value.wrappedValue != .system {
                Button { preview.toggle(value.wrappedValue) } label: { Image(systemName: preview.playing == value.wrappedValue ? "stop.circle.fill" : "play.circle.fill").font(.title3) }.buttonStyle(.borderless)
            }
        }
    }
}

// MARK: Silence

struct SilenceView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Form {
            Section { Text(t: "silence_explain_ios") }
            Section(T("silence_focus_title_ios")) {
                ForEach(1...4, id: \.self) { i in step(i, "silence_focus_step\(i)") }
            }
            Section {
                ForEach(1...4, id: \.self) { i in step(i, "silence_auto_step\(i)") }
                Link(destination: URL(string: "shortcuts://")!) { Label(T("silence_open_shortcuts"), systemImage: "square.2.layers.3d") }
            } header: { Text(t: "silence_auto_title") } footer: { Text(t: "silence_auto_footer") }
            Section {
                Toggle("silence.button", isOn: $model.prefs.silenceButton)
                LabeledContent("silence.shortcut_name") { TextField("silence.shortcut_name", text: $model.prefs.silenceShortcutName).multilineTextAlignment(.trailing) }
                Button("silence.test") { PrayerSilence.run(model.prefs, minutes: 1) }
            } footer: { Text("silence.button_footer") }
        }
        .navigationTitle("settings.silence")
    }
    private func step(_ i: Int, _ key: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(model.number(i)).font(.caption.bold()).foregroundStyle(.white).frame(width: 22, height: 22).background(Madar.green, in: Circle())
            Text(t: key).font(.subheadline)
        }
    }
}

// MARK: Reminders, companion, appearance

struct RemindersView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Form {
            Section(T("ramadan_title")) {
                Toggle(T("ramadan_mode"), isOn: $model.prefs.ramadanMode)
                if model.prefs.ramadanMode {
                    Toggle(T("suhoor_title"), isOn: $model.prefs.suhoorReminder)
                    Toggle(T("taraweeh_title"), isOn: $model.prefs.taraweehReminder)
                }
            }
            Section(T("sunnah_reminders_title")) {
                Toggle(T("adhkar_reminders"), isOn: $model.prefs.adhkarReminders)
                Toggle(T("kahf_reminder"), isOn: $model.prefs.kahfReminder)
                Toggle(T("fasting_reminders"), isOn: $model.prefs.fastingReminders)
                Toggle(T("sunrise_reminder"), isOn: $model.prefs.sunriseReminder)
                Toggle(T("duha_reminder"), isOn: $model.prefs.duhaReminder)
                Toggle(T("qiyam_reminder"), isOn: $model.prefs.qiyamReminder)
                Toggle(T("sleep_reminder_title"), isOn: $model.prefs.sleepReminder)
            }
            Section {
                Toggle(T("wird_reminder_title"), isOn: $model.prefs.wirdReminder)
                if model.prefs.wirdReminder {
                    Picker(T("wird_reminder_after"), selection: $model.prefs.wirdReminderAfter) { ForEach([Prayer.fajr, .asr, .isha], id: \.self) { Text($0.title).tag($0) } }
                }
                Toggle(T("after_prayer_card_title"), isOn: $model.prefs.afterPrayerCard)
            } footer: { Text(t: "reminders_limit_ios") }
        }
        .navigationTitle(T("sunnah_title"))
    }
}

struct CompanionView: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirm = false
    var body: some View {
        Form {
            Section {
                Toggle(T("companion_enable"), isOn: $model.prefs.companion)
                Toggle(T("log_setting"), isOn: $model.prefs.prayerLog)
                Toggle(T("dua_setting"), isOn: $model.prefs.dailyDua)
                Toggle(T("haptics_ios"), isOn: $model.prefs.haptics)
            } footer: { Text(t: "companion_enable_help") }
            Section {
                Picker(T("goal_kind_hasanat"), selection: $model.prefs.hasanatGoal) {
                    Text(t: "goal_auto_ios").tag(0)
                    ForEach([5_000, 10_000, 15_000, 25_000, 50_000], id: \.self) { Text(model.number($0)).tag($0) }
                }
                Stepper(value: Binding(get: { model.worship.qadaPerDay }, set: { v in model.record { $0.qadaPerDay = v } }), in: 0...20) {
                    LabeledContent(T("qada_plan_title"), value: model.number(model.worship.qadaPerDay))
                }
            } header: { Text(t: "goal_title") } footer: { Text(t: "goal_note") }
            Section { Text(t: "reward_disclaimer").font(.footnote); Text(t: "companion_review_help").font(.footnote).foregroundStyle(.secondary) }
            Section { Button(T("companion_delete"), role: .destructive) { confirm = true } }
        }
        .navigationTitle(T("companion_title"))
        .confirmationDialog(T("companion_delete"), isPresented: $confirm, titleVisibility: .visible) {
            Button(T("companion_delete_confirm"), role: .destructive) { model.replaceWorship(WorshipState()) }
        } message: { Text(t: "companion_delete_help_ios") }
    }
}

struct AppearanceView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Form {
            Section { FacePicker(face: $model.prefs.face).listRowInsets(EdgeInsets(top: 14, leading: 12, bottom: 14, trailing: 12)) } header: { Text(t: "face_title") } footer: { Text(t: "face_help") }
            Picker("appearance.theme", selection: $model.prefs.theme) {
                Text("theme.system").tag(ThemeChoice.system); Text("theme.light").tag(ThemeChoice.light); Text("theme.dark").tag(ThemeChoice.dark)
            }.pickerStyle(.inline)
            Section {
                Toggle("appearance.hour24", isOn: $model.prefs.hour24)
                Toggle("appearance.iqama_countdown", isOn: $model.prefs.showIqamaCountdown)
                Picker(T("digits_title"), selection: $model.prefs.digits) {
                    Text(t: "digits_auto").tag(Digits.auto); Text(verbatim: "١٢٣").tag(Digits.arabic); Text(verbatim: "123").tag(Digits.latin)
                }
            }
        }
        .navigationTitle("settings.appearance")
    }
}

/// The two faces, alive at this hour.
struct FacePicker: View {
    @EnvironmentObject private var model: AppModel
    @Binding var face: Face
    var body: some View {
        HStack(spacing: 12) {
            ForEach(Face.allCases, id: \.self) { f in
                let on = face == f
                Button { withAnimation(.snappy) { face = f } } label: {
                    VStack(spacing: 8) {
                        preview(f).frame(height: 190).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(on ? Madar.green : .clear, lineWidth: 3) }
                        Label { Text(t: f == .dunes ? "face_dunes" : "face_astrolabe") } icon: { Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Madar.green : .secondary) }.font(.subheadline.weight(on ? .semibold : .regular))
                    }
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
    @ViewBuilder private func preview(_ f: Face) -> some View {
        let phase = DayLight.phase(model.now, model.days), zone = model.prefs.city.timeZone
        if f == .dunes { DuneScene(phase: phase, horizon: 0.62, amp: 0.045, orb: 17, lift: 0.14) } else {
            AstrolabeSky(phase: phase).overlay {
                let c = prayerCountdown(model.days.flatMap(\.events), now: model.now, prefs: model.prefs)
                Astrolabe(hour: AstrolabeDay.hour(model.now, zone), target: AstrolabeDay.hour(c?.target ?? model.now, zone), day: AstrolabeDay.make(model.now, model.days, zone)).padding(6)
            }
        }
    }
}

struct WidgetsView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Form {
            Section("appearance.widget") {
                Picker("appearance.widget_theme", selection: $model.prefs.widgetTheme) {
                    Text("theme.auto").tag(WidgetTheme.auto); Text("theme.dark").tag(WidgetTheme.dark); Text("theme.light").tag(WidgetTheme.light)
                }.pickerStyle(.segmented)
                WidgetShowcase(prefs: model.prefs, state: model.worship, mushaf: model.mushaf).listRowInsets(EdgeInsets(top: 14, leading: 0, bottom: 14, trailing: 0))
            }
            Section { ForEach(1...3, id: \.self) { i in Label(T("widget_step\(i)"), systemImage: ["hand.tap", "plus.circle", "lock.display"][i - 1]) } } header: { Text(t: "widgets_add_ios") }
        }
        .navigationTitle(T("widgets_title_ios"))
    }
}

/// Siri, Shortcuts, Focus, Control Center, Apple Watch and StandBy.
struct ConnectionsView: View {
    var body: some View {
        Form {
            ForEach([("link_siri", "waveform.circle.fill"), ("link_shortcuts", "square.2.layers.3d.fill"), ("link_focus", "moon.circle.fill"), ("link_control", "switch.2"),
                     ("link_action", "button.programmable"), ("link_watch", "applewatch"), ("link_standby", "platter.filled.bottom.iphone")], id: \.0) { item in
                Section {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: item.1).font(.title2).foregroundStyle(Madar.green).frame(width: 34)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(T(item.0 + "_title")).font(.headline)
                            Text(T(item.0 + "_text")).font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }
        .navigationTitle(T("connections_title"))
    }
}

// MARK: Data, privacy, about

struct BackupFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct BackupView: View {
    @EnvironmentObject private var model: AppModel
    @State private var export = false
    @State private var importing = false
    @State private var message: String?
    private struct Archive: Codable { var version: Int, prefs: Preferences, worship: WorshipState }
    var body: some View {
        Form {
            Section {
                Button { export = true } label: { Label(T("backup_save"), systemImage: "square.and.arrow.up") }
                Button { importing = true } label: { Label(T("backup_restore"), systemImage: "square.and.arrow.down") }
                if let message { Text(message).font(.footnote).foregroundStyle(.secondary) }
            } footer: { Text(t: "backup_help_ios") }
        }
        .navigationTitle(T("data_title"))
        .fileExporter(isPresented: $export, document: BackupFile(data: (try? JSONEncoder().encode(Archive(version: 1, prefs: model.prefs, worship: model.worship))) ?? Data()), contentType: .json, defaultFilename: "Najwa") { r in
            if case .success = r { message = T("backup_saved") }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { r in
            guard case .success(let url) = r, url.startAccessingSecurityScopedResource() else { return }
            defer { url.stopAccessingSecurityScopedResource() }
            guard let data = try? Data(contentsOf: url), let a = try? JSONDecoder().decode(Archive.self, from: data), a.prefs.city.isValid else { message = T("backup_invalid"); return }
            model.prefs = a.prefs
            model.replaceWorship(a.worship)
            message = T("backup_restored")
        }
    }
}

struct InfoView: View {
    enum Kind { case privacy, about }
    let kind: Kind
    var body: some View {
        Form {
            if kind == .privacy {
                ForEach(["short", "stored", "leaves", "permissions", "control"], id: \.self) { k in
                    Section(T("privacy_\(k)_title")) { Text(t: "privacy_\(k)_ios") }
                }
            } else {
                Section(T("about_what_title")) { Text(t: "about_what_ios") }
                Section(T("about_sources_title")) { Text(t: "about_sources_ios") }
                Section(T("about_note_title")) { Text(t: "about_note_ios") }
                Section {
                    Link(T("settings.website"), destination: URL(string: "https://taroq4-2.github.io/Najwa/")!)
                    Link("os73.com", destination: URL(string: "https://os73.com/")!)
                    Link("contact@os73.com", destination: URL(string: "mailto:contact@os73.com")!)
                }
            }
        }
        .navigationTitle(T(kind == .privacy ? "privacy_title_page" : "about_title_page"))
    }
}

// MARK: City picker

struct CityPickerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var countries: [CatalogCountry] = []
    @State private var country: CatalogCountry?
    @State private var query = ""
    @State private var results: [CatalogPlace] = []

    var body: some View {
        NavigationStack {
            List {
                if let country {
                    Section {
                        Picker("city.country", selection: Binding(get: { country }, set: { self.country = $0; search() })) {
                            ForEach(countries) { Text($0.displayName()).tag($0) }
                        }
                    }
                    Section {
                        ForEach(results) { place in
                            Button {
                                model.prefs.city = place.city(in: country)
                                dismiss()
                            } label: {
                                HStack {
                                    Text(place.label)
                                    Spacer()
                                    if model.prefs.city.catalogId == place.id { Image(systemName: "checkmark").foregroundStyle(Madar.green) }
                                }
                            }.foregroundStyle(.primary)
                        }
                    } footer: { if results.isEmpty { Text("city.none") } }
                }
            }
            .searchable(text: $query, prompt: Text("city.search"))
            .onChange(of: query) { _, _ in search() }
            .navigationTitle("city.title")
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") } } }
            .task {
                guard let catalog = model.catalog else { return }
                countries = catalog.countries()
                country = catalog.country(for: model.prefs.city, in: countries)
                search()
            }
        }
    }

    private func search() {
        guard let catalog = model.catalog, let country else { return }
        let term = query
        Task {
            let found = await Task.detached { catalog.search(country, term: term) }.value
            if term == query { results = found }
        }
    }
}
