import ActivityKit
import SwiftUI
import NajwaCore

/// First run in five short steps: place → iqama at the mosque → features → permissions → ready.
struct SetupView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var location = LocationModel()
    @State private var step = 0
    @State private var showCity = false
    @State private var adhan = true
    // The iqama alert is offered, not on by default: the adhan and the timers already say a lot each day.
    @State private var iqama = false
    @State private var adhkar = false
    @State private var rawatib = false
    @State private var restore = false
    @State private var friday = true
    @State private var timer = true
    @State private var plan = 0

    var body: some View {
        ZStack {
            BrandBackground()
            VStack(spacing: 18) {
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { i in
                        Capsule().fill(i <= step ? Madar.green : Color.primary.opacity(0.15)).frame(height: 5)
                    }
                }.padding(.top, 14).background { Ui.bg.padding(.horizontal, -22).padding(.bottom, -6).ignoresSafeArea() }.zIndex(1)
                ScrollView {
                    VStack(spacing: 18) {
                        switch step {
                        case 0: place
                        case 1: SetupIqamaStep(iqama: $iqama)
                        case 2: features
                        case 3: permissions
                        default: ready
                        }
                    }
                    .frame(maxWidth: 560).frame(maxWidth: .infinity)
                    .transition(.blurReplace)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollClipDisabled()
                HStack(spacing: 12) {
                    if step > 0 { Button { withAnimation { step -= 1 } } label: { Image(systemName: "chevron.backward").frame(width: 28, height: 34) }.accessibilityLabel(T("action_back_ios")).buttonStyle(.glass).buttonBorderShape(.circle) }
                    Button { next() } label: { Text(step == 4 ? T("setup.start") : T("setup.next")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8) }.prominent()
                }
                .frame(maxWidth: 560).frame(maxWidth: .infinity).padding(.top, 6)
                // What scrolls under the buttons fades into the page.
                .background {
                    VStack(spacing: 0) {
                        LinearGradient(colors: [Ui.bg.opacity(0), Ui.bg], startPoint: .top, endPoint: .bottom).frame(height: 24)
                        Ui.bg
                    }.padding(.top, -24).padding(.horizontal, -22).ignoresSafeArea()
                }
            }
            .padding(.horizontal, 22).padding(.bottom, 12)
        }
        .animation(.smooth, value: step)
        .sheet(isPresented: $showCity) { CityPickerView() }
        .task {
            await model.refreshPermission()
            // A first guess from the phone's own time zone, instead of a city far away.
            if step == 0, model.prefs.city == .jeddah, TimeZone.current.identifier != City.jeddah.zone, let catalog = model.catalog {
                let zone = TimeZone.current.identifier
                if let guess = await Task.detached(operation: { catalog.guess(zone: zone) }).value { model.chooseCity(guess) }
            }
        }
        .sheet(isPresented: $restore, onDismiss: {
            // What a restored file chose is what this setup now shows.
            adhan = model.prefs.adhanNotifications; iqama = model.prefs.iqamaNotifications; friday = model.prefs.fridayReminder; rawatib = model.prefs.rawatibReminder
            timer = model.prefs.timerAdhan || model.prefs.timerIqama; adhkar = model.prefs.adhkarReminders
        }) { NavigationStack { BackupView() } }
        .onChange(of: location.location) { _, l in
            guard let l, let catalog = model.catalog else { return }
            Task {
                let found = await Task.detached { catalog.nearest(latitude: l.coordinate.latitude, longitude: l.coordinate.longitude, zone: TimeZone.current.identifier) }.value
                if let found { model.chooseCity(found) } else { location.failed = true }
            }
        }
    }

    private func next() {
        // Leaving the alerts' step: iPhone asks now, right after the explanation.
        if step == 3, adhan || iqama || friday || adhkar || rawatib, !model.notificationsAllowed {
            Task { _ = await model.requestNotifications(); withAnimation { step += 1 } }
            return
        }
        guard step == 4 else { withAnimation { step += 1 }; return }
        model.prefs.adhanNotifications = adhan
        model.prefs.iqamaNotifications = iqama
        model.prefs.fridayReminder = friday
        model.prefs.timerAdhan = timer
        model.prefs.timerIqama = timer
        model.prefs.adhkarReminders = adhkar
        model.prefs.rawatibReminder = model.prefs.rawatibReminder || rawatib
        if plan > 0 { model.record { $0.setPlan(days: plan, from: model.day) } }
        withAnimation { model.setupDone = true }
    }

    private var place: some View {
        Group {
            VStack(spacing: 10) {
                NajwaMark().fill(Madar.green.gradient).frame(width: 58, height: 68).padding(22).glassEffect(.regular, in: .circle)
                Text("setup.welcome").font(.largeTitle.weight(.bold))
                Text("setup.tagline").font(.subheadline).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
            }.padding(.vertical, 10)
            GlassCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        IconBadge(symbol: "mappin.and.ellipse")
                        VStack(alignment: .leading) {
                            Text(model.prefs.city.name).font(.title3.weight(.semibold))
                            Text(model.prefs.city.countryCode.flatMap { Locale.current.localizedString(forRegionCode: $0) } ?? model.prefs.city.zone).font(.caption).foregroundStyle(Ui.secondary)
                        }
                        Spacer()
                        Button("setup.change") { showCity = true }.buttonStyle(.glass)
                    }
                    Button { location.locate() } label: { if location.busy { ProgressView() } else { Label(T("locate_my_location"), systemImage: "location") } }.font(.subheadline)
                    if location.denied { FixNote(key: "locate_denied") }
                    if location.failed { Text(t: "locate_failed").font(.footnote).foregroundStyle(Ui.amber) }
                    // Coming from Najwa on Android, or another iPhone: everything at once.
                    Button { restore = true } label: { Label(T("backup_restore"), systemImage: "arrow.down.doc") }.font(.subheadline)
                    Text(t: "backup_android_ios").font(.caption).foregroundStyle(Ui.secondary)
                    Divider()
                    LabeledContent("settings.method") { Picker("settings.method", selection: $model.prefs.method) { ForEach(NajwaCore.Method.allCases, id: \.self) { Text(T("method." + $0.rawValue)).tag($0) } }.labelsHidden() }
                    LabeledContent("settings.asr") { Picker("settings.asr", selection: $model.prefs.hanafi) { Text("asr.standard").tag(false); Text("asr.hanafi").tag(true) }.labelsHidden() }
                }
            }
        }
    }

    private var features: some View {
        Group {
            heading("setup.features_title", "setup.features_help")
            GlassCard {
                VStack(spacing: 16) {
                    feature("bell.fill", Color(hex: 0xD9534A), T("alerts.adhan"), T("alerts.adhan_help"), $adhan)
                    feature("calendar", Color(hex: 0x2F7BD6), T("alerts.friday"), T("alerts.friday_help"), $friday)
                    feature("timer", Color(hex: 0xE08A2B), T("timer_title"), T("timer_setup_help"), $timer)
                    feature("sun.horizon.fill", Color(hex: 0xC8893A), T("adhkar_reminders"), T("adhkar_reminders_help"), $adhkar)
                    feature("house.fill", Color(hex: 0x2E8B6E), T("r20_title"), T("r20_setup_help"), $rawatib)
                }
            }
        }
    }

    private var permissions: some View {
        Group {
            heading("setup.permissions_title", "setup.permissions_help")
            GlassCard {
                HStack(spacing: 14) {
                    IconBadge(symbol: "bell.badge.fill", color: Color(hex: 0xD9534A))
                    VStack(alignment: .leading, spacing: 2) { Text("setup.notifications").font(.headline); Text(t: "setup_notifications_help_ios").font(.caption).foregroundStyle(Ui.secondary) }
                    Spacer()
                    if model.notificationsAllowed { Label("setup.granted", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint) }
                    else { Button("setup.allow") { Task { _ = await model.requestNotifications() } }.prominent() }
                }
            }
            if timer {
                GlassCard { HStack(spacing: 14) { IconBadge(symbol: "timer", color: Color(hex: 0xE08A2B)); Text(t: "setup_timer_note").font(.subheadline) } }
            }
            SetupSilenceCard()
        }
    }

    private var ready: some View {
        Group {
            heading("setup_done_title", "setup_done_help_ios")
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    summaryRow(true, model.prefs.city.name + " · " + T("method." + model.prefs.method.rawValue))
                    if adhan { summaryRow(model.notificationsAllowed, T("alerts.adhan")) }
                    if iqama { summaryRow(model.notificationsAllowed, T("alerts.iqama")) }
                    if friday { summaryRow(model.notificationsAllowed, T("alerts.friday")) }
                    if timer { summaryRow(ActivityAuthorizationInfo().areActivitiesEnabled, T("timer_title")) }
                    if adhkar { summaryRow(model.notificationsAllowed, T("adhkar_reminders")) }
                    if rawatib { summaryRow(model.notificationsAllowed, T("r20_title")) }
                    summaryRow(true, T("s20_iqama_title") + ": " + Prayer.daily.map { p in model.prefs.iqamaClock[p].map { String(format: "%02d:%02d", $0 / 60, $0 % 60) } ?? model.number(model.prefs.iqama(p)) }.joined(separator: " · "))
                    if !model.notificationsAllowed, adhan || iqama || friday || adhkar || rawatib { Text(t: "setup_permissions_pending").font(.caption).foregroundStyle(Ui.secondary) }
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t: "mushaf_plan_title").font(.headline)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach([0, 30, 60], id: \.self) { d in
                                let on = plan == d
                                Button { plan = d } label: { Text(d == 0 ? T("settings_off") : T("mushaf_plan_\(d)")).font(.subheadline.weight(on ? .semibold : .regular)).foregroundStyle(on ? .white : .primary).padding(.horizontal, 14).padding(.vertical, 9).background(on ? AnyShapeStyle(Color(hex: AccentStyle.current.light)) : AnyShapeStyle(Color.primary.opacity(0.07)), in: Capsule()) }
                                    .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                    }
                }
            }
            IslandPreview(look: model.prefs.timerLook).opacity(timer ? 1 : 0.35)
            GlassCard { Label(T("setup_widget_tip"), systemImage: "square.grid.2x2").font(.subheadline) }
        }
    }

    private func summaryRow(_ ok: Bool, _ text: String) -> some View {
        Label { HStack { Text(text).font(.subheadline); if !ok { Spacer(minLength: 4); Text(t: "setup_needs_permission").font(.caption).foregroundStyle(Ui.amber) } } } icon: { Image(systemName: ok ? "checkmark.circle.fill" : "exclamationmark.circle").foregroundStyle(ok ? Ui.mint : Ui.amber) }
    }
    private func heading(_ title: String, _ help: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t: title).font(.largeTitle.weight(.bold))
            Text(t: help).font(.subheadline).foregroundStyle(Ui.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
    }
    private func feature(_ symbol: String, _ color: Color, _ title: String, _ help: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            HStack(spacing: 12) {
                IconBadge(symbol: symbol, color: color)
                VStack(alignment: .leading, spacing: 2) { Text(title).font(.body.weight(.semibold)); Text(help).font(.caption).foregroundStyle(Ui.secondary) }
            }
        }
    }
}


/// The phone's silence at prayer, set up from the very start: one tap to add it, one to try it.
/// Once it works, linking it to every adhan is one more tap here; the steps by hand stay on its settings page.
private struct SetupSilenceCard: View {
    private var iOS27: Bool { if #available(iOS 27, *) { true } else { false } }
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var ready = PrayerSilence.ready
    var body: some View {
        GlassCard(tint: Color(hex: 0x6A5BD0)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    IconBadge(symbol: ready ? "moon.zzz.fill" : "moon.fill", color: Color(hex: 0x6A5BD0))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "silence_phone_ios").font(.headline)
                        Text(t: ready ? "setup_silence_ready_ios" : "setup_silence_help_ios").font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Spacer(minLength: 0)
                    if ready { Image(systemName: "checkmark.seal.fill").font(.title2).foregroundStyle(Ui.mint).accessibilityLabel(T("silence_step_done_ios")) }
                }
                if !ready {
                    if PrayerSilence.canAdd {
                        AddSilenceButton()
                        if !PrayerSilence.usesLink { Text(t: "silence_file_help_ios").font(.caption2).foregroundStyle(Ui.secondary) }
                    }
                    Button { PrayerSilence.run(model.prefs, minutes: 1) } label: {
                        Label("silence.test", systemImage: "play.circle").frame(maxWidth: .infinity).padding(.vertical, 4)
                    }.buttonStyle(.glass).accessibilityIdentifier("setup.silence.test")
                    if PrayerSilence.adhanFile == nil || !iOS27 { Text(t: "setup_silence_later_ios").font(.caption2).foregroundStyle(Ui.secondary) }
                } else if !PrayerSilence.automationSeen, PrayerSilence.adhanFile != nil, #available(iOS 27, *) {
                    // Then, still from the start, linked to every adhan in one tap.
                    LinkAdhanButton()
                    Text(t: "silence_adhan_file_help_ios").font(.caption2).foregroundStyle(Ui.secondary)
                }
            }
        }
        // Back from Shortcuts: the trial may have just worked.
        .onChange(of: phase) { _, p in if p == .active { ready = PrayerSilence.ready } }
        .onChange(of: model.notice) { _, _ in ready = PrayerSilence.ready }
    }
}
