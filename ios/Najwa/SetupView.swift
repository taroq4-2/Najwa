import ActivityKit
import SwiftUI
import NajwaCore

/// First run in five short steps: place → iqama at the mosque → features → permissions → ready.
struct SetupView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var location = LocationModel()
    // Kept as they are chosen: the app may be closed on the way to Shortcuts and back.
    @AppStorage("najwa.setup.step") private var step = 0
    @State private var showCity = false
    /// The person looked at the city: located, chosen or restored. Until then it is only a guess.
    @AppStorage("najwa.setup.city") private var cityKnown = false
    @AppStorage("najwa.setup.adhan") private var adhan = true
    // The iqama alert is offered, not on by default: the adhan and the timers already say a lot each day.
    @AppStorage("najwa.setup.iqama") private var iqama = false
    @AppStorage("najwa.setup.adhkar") private var adhkar = false
    @AppStorage("najwa.setup.rawatib") private var rawatib = false
    @State private var restore = false
    /// The settings before the restore page opened: closed without a file, nothing chosen here changes.
    @State private var before: Preferences?
    @AppStorage("najwa.setup.friday") private var friday = true
    @AppStorage("najwa.setup.timer") private var timer = true
    @AppStorage("najwa.setup.plan") private var plan = 0

    var body: some View {
        ZStack {
            BrandBackground()
            VStack(spacing: 18) {
                HStack(spacing: 6) {
                    ForEach(0..<5, id: \.self) { i in
                        Capsule().fill(i <= step ? Madar.green : Color.primary.opacity(0.15)).frame(height: 5)
                    }
                }.padding(.top, 14).padding(.bottom, 2).zIndex(1)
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
                    .padding(.horizontal, 22)
                    .frame(maxWidth: 604).frame(maxWidth: .infinity)
                    .transition(.blurReplace)
                }
                .scrollBounceBehavior(.basedOnSize)
                // As wide as the screen, so the cards' shadows are whole.
                .padding(.horizontal, -22)
                HStack(spacing: 12) {
                    if step > 0 { Button { withAnimation { step -= 1 } } label: { Image(systemName: "chevron.backward").frame(width: 28, height: 34) }.accessibilityLabel(T("action_back_ios")).buttonStyle(.glass).buttonBorderShape(.circle) }
                    Button { next() } label: { Text(step == 4 ? T("setup.start") : T("setup.next")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8) }.prominent()
                }
                .frame(maxWidth: 560).frame(maxWidth: .infinity).padding(.top, 6)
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
            guard model.prefs != before else { return }
            cityKnown = true
            // What a restored file chose is what this setup now shows.
            adhan = model.prefs.adhanNotifications; iqama = model.prefs.iqamaNotifications; friday = model.prefs.fridayReminder; rawatib = model.prefs.rawatibReminder
            timer = model.prefs.timerAdhan || model.prefs.timerIqama; adhkar = model.prefs.adhkarReminders
        }) { NavigationStack { BackupView().readableForm() } }
        .onChange(of: location.location) { _, l in
            guard let l, let catalog = model.catalog else { return }
            Task {
                let found = await Task.detached { catalog.nearest(latitude: l.coordinate.latitude, longitude: l.coordinate.longitude, zone: TimeZone.current.identifier) }.value
                if let found { model.chooseCity(found); cityKnown = true } else { location.failed = true }
            }
        }
    }

    private func next() {
        // Leaving the alerts' step: iPhone asks now, right after the explanation.
        if step == 3, adhan || iqama || friday || adhkar || rawatib, !model.notificationsAllowed {
            // Asked once only: after a refusal the way on must not lead out to Settings.
            Task { if await NotificationScheduler.undecided() { _ = await model.requestNotifications() }; withAnimation { step += 1 } }
            return
        }
        guard step == 4 else { withAnimation { step += 1 }; return }
        model.prefs.adhanNotifications = adhan
        model.prefs.iqamaNotifications = iqama
        model.prefs.fridayReminder = friday
        // One of the two alone, from a restored file, stays as it was.
        if timer != (model.prefs.timerAdhan || model.prefs.timerIqama) { model.prefs.timerAdhan = timer; model.prefs.timerIqama = timer }
        model.prefs.adhkarReminders = adhkar
        model.prefs.rawatibReminder = rawatib
        if plan > 0 { model.record { $0.setPlan(days: plan, from: model.day) } }
        withAnimation { model.setupDone = true }
        for k in ["step", "city", "adhan", "iqama", "adhkar", "rawatib", "friday", "timer", "plan"] { UserDefaults.standard.removeObject(forKey: "najwa.setup." + k) }
    }

    private var place: some View {
        Group {
            VStack(spacing: 10) {
                NajwaMark().fill(Madar.green.gradient).frame(width: 58, height: 68).padding(22).glassEffect(.regular, in: .circle)
                Text("setup.welcome").font(.largeTitle.weight(.bold))
                Text("setup.tagline").font(.subheadline).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
                // iPhone shows the app's language row only to whoever has more than one language.
                if Locale.preferredLanguages.count > 1, let url = URL(string: UIApplication.openSettingsURLString) {
                    Button { UIApplication.shared.open(url) } label: { Label(NSLocalizedString("settings.language", comment: "") + ": " + (Locale.current.localizedString(forLanguageCode: Bundle.main.preferredLocalizations.first ?? "ar") ?? ""), systemImage: "globe") }
                        .font(.footnote).buttonStyle(.glass).accessibilityIdentifier("setup.language")
                }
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
                        Button("setup.change") { showCity = true; cityKnown = true }.buttonStyle(.glass)
                    }
                    if !cityKnown { Label(T("setup_city_guess_ios", model.prefs.city.name), systemImage: "questionmark.circle").font(.footnote).foregroundStyle(Ui.amber).accessibilityIdentifier("setup.guess") }
                    Button { location.locate() } label: { if location.busy { ProgressView() } else { Label(T("locate_my_location"), systemImage: "location") } }.font(.subheadline)
                    if location.denied { if location.servicesOff { Text(t: "locate_services_off_ios").font(.footnote).foregroundStyle(Ui.amber) } else { FixNote(key: "locate_denied") } }
                    if location.failed { Text(t: "locate_failed").font(.footnote).foregroundStyle(Ui.amber) }
                    // Coming from Najwa on Android, or another iPhone: everything at once.
                    Button { before = model.prefs; restore = true } label: { Label(T("backup_restore"), systemImage: "arrow.down.doc") }.font(.subheadline)
                    Text(t: "backup_android_ios").font(.caption).foregroundStyle(Ui.secondary)
                    Divider()
                    // Already right for most countries: said, and opened by whoever wants another.
                    DisclosureGroup {
                    LabeledContent("settings.method") { Picker("settings.method", selection: Binding(get: { model.prefs.method }, set: { model.prefs.method = $0; SettingsStore.defaults.set(true, forKey: "najwa.setup.method") })) { ForEach(NajwaCore.Method.allCases, id: \.self) { Text(T("method." + $0.rawValue)).tag($0) } }.labelsHidden() }
                    LabeledContent("settings.asr") { Picker("settings.asr", selection: $model.prefs.hanafi) { Text("asr.standard").tag(false); Text("asr.hanafi").tag(true) }.labelsHidden() }
                    } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t: "setup_advanced_ios").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                            Text(T("method." + model.prefs.method.rawValue) + " · " + NSLocalizedString(model.prefs.hanafi ? "asr.hanafi" : "asr.standard", comment: "")).font(.caption).foregroundStyle(Ui.secondary)
                        }
                    }.accessibilityIdentifier("setup.advanced")
                }
            }
            GlassCard {
                Toggle(isOn: $model.prefs.simpleMode) { VStack(alignment: .leading, spacing: 2) { Text(t: "simple_mode_ios").font(.subheadline.weight(.semibold)); Text(t: "simple_mode_help_ios").font(.caption).foregroundStyle(Ui.secondary) } }
            }
            // The usual choices as they are, straight to iPhone's permission.
            Button { withAnimation { step = 3 } } label: { Label(T("setup_quick_ios"), systemImage: "bolt.fill").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.glass).accessibilityIdentifier("setup.quick")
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
            SetupSilenceCard(adhan: $adhan)
        }
    }

    private var ready: some View {
        Group {
            heading("setup_done_title", "setup_done_help_ios")
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    // The city decides every time: one touch corrects it here, before the start.
                    Button { showCity = true; cityKnown = true } label: {
                        HStack {
                            summaryRow(true, model.prefs.city.name + " · " + T("method." + model.prefs.method.rawValue), sure: cityKnown)
                            Spacer(minLength: 4)
                            Text("setup.change").font(.subheadline).foregroundStyle(Ui.mint)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("setup.ready.city")
                    if !cityKnown { Text(T("setup_city_guess_ios", model.prefs.city.name)).font(.caption).foregroundStyle(Ui.amber) }
                    if adhan { summaryRow(model.notificationsAllowed, T("alerts.adhan")) }
                    if iqama { summaryRow(model.notificationsAllowed, T("alerts.iqama")) }
                    if friday { summaryRow(model.notificationsAllowed, T("alerts.friday")) }
                    if timer { summaryRow(ActivityAuthorizationInfo().areActivitiesEnabled, T("timer_title")) }
                    if adhkar { summaryRow(model.notificationsAllowed, T("adhkar_reminders")) }
                    if rawatib { summaryRow(model.notificationsAllowed, T("r20_title")) }
                    summaryRow(true, T("s20_iqama_title") + ": " + Prayer.daily.map { p in model.prefs.iqamaClock[p].map { model.clock(minutes: $0) } ?? model.number(model.prefs.iqama(p)) }.joined(separator: " · "))
                    if !model.notificationsAllowed, adhan || iqama || friday || adhkar || rawatib { Text(t: "setup_permissions_pending").font(.caption).foregroundStyle(Ui.secondary) }
                }
            }
            // A khatma plan that came with a restored copy goes on as it was.
            if model.worship.quran.planEnd == nil { GlassCard {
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
            } }
            IslandPreview(look: model.prefs.timerLook).opacity(timer ? 1 : 0.35)
            GlassCard { Label(T("setup_widget_tip"), systemImage: "square.grid.2x2").font(.subheadline) }
        }
    }

    private func summaryRow(_ ok: Bool, _ text: String, sure: Bool = true) -> some View {
        Label { HStack { Text(text).font(.subheadline); if !ok { Spacer(minLength: 4); Text(t: "setup_needs_permission").font(.caption).foregroundStyle(Ui.amber) } } } icon: { Image(systemName: !sure ? "questionmark.circle" : ok ? "checkmark.circle.fill" : "exclamationmark.circle").foregroundStyle(ok && sure ? Ui.mint : Ui.amber) }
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
    @Binding var adhan: Bool
    @State private var ready = PrayerSilence.ready
    var body: some View {
        GlassCard(tint: Color(hex: 0x6A5BD0)) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    IconBadge(symbol: ready ? "moon.zzz.fill" : "moon.fill", color: Color(hex: 0x6A5BD0))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "silence_phone_ios").font(.headline)
                        Text(t: ready ? (PrayerSilence.automationSeen ? "setup_silence_ready_ios" : "setup_silence_link_ios") : PrayerSilence.linkedByHand ? "setup_silence_help_ios" : "setup_silence_onetap_ios").font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Spacer(minLength: 0)
                    if ready, PrayerSilence.automationSeen { Image(systemName: "checkmark.seal.fill").font(.title2).foregroundStyle(Ui.mint).accessibilityLabel(T("silence_step_done_ios")) }
                }
                // The silence starts with the adhan's alert.
                if !adhan {
                    Text(T("silence_needs_adhan_ios", Prayer.daily.map(\.name).joined(separator: T("list_separator_ios")))).font(.caption).foregroundStyle(Ui.amber)
                    Button { adhan = true } label: { Label(T("silence_turn_on_adhan_ios"), systemImage: "bell.badge.fill") }.buttonStyle(.glass)
                }
                if !ready, !PrayerSilence.automationSeen, PrayerSilence.adhanFile != nil, #available(iOS 27, *) {
                    // iOS 27: the whole thing in one button; the trial waits on the silence page.
                    OneTapSilenceButton()
                    Text(t: "silence_one_tap_setup_ios").font(.caption2).foregroundStyle(Ui.secondary)
                } else if !ready {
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
                } else if !PrayerSilence.automationSeen {
                    Text(t: "setup_silence_later_ios").font(.caption2).foregroundStyle(Ui.secondary)
                }
            }
        }
        // Back from Shortcuts: the trial may have just worked.
        .onChange(of: phase) { _, p in if p == .active { ready = PrayerSilence.ready } }
        .onChange(of: model.notice) { _, _ in ready = PrayerSilence.ready }
    }
}
