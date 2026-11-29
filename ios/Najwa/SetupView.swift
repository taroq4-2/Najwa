import SwiftUI
import NajwaCore

/// First run in four short steps: place → features → permissions → ready.
struct SetupView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var location = LocationModel()
    @State private var step = 0
    @State private var showCity = false
    @State private var adhan = true
    @State private var iqama = true
    @State private var friday = true
    @State private var timer = true

    var body: some View {
        ZStack {
            SkyBackground(sky: [.fajr, .sunrise, .dhuhr, .maghrib][step])
            VStack(spacing: 18) {
                HStack(spacing: 6) {
                    ForEach(0..<4, id: \.self) { i in
                        Capsule().fill(i <= step ? Madar.green : Color.primary.opacity(0.15)).frame(height: 5)
                    }
                }.padding(.top, 14)
                ScrollView {
                    VStack(spacing: 18) {
                        switch step {
                        case 0: place
                        case 1: features
                        case 2: permissions
                        default: ready
                        }
                    }
                    .frame(maxWidth: 560).frame(maxWidth: .infinity)
                    .transition(.blurReplace)
                }
                .scrollBounceBehavior(.basedOnSize)
                .scrollClipDisabled()
                HStack(spacing: 12) {
                    if step > 0 { Button { withAnimation { step -= 1 } } label: { Image(systemName: "chevron.backward").frame(width: 28, height: 34) }.buttonStyle(.glass).buttonBorderShape(.circle) }
                    Button { next() } label: { Text(step == 3 ? T("setup.start") : T("setup.next")).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8) }.buttonStyle(.glassProminent)
                }
                .frame(maxWidth: 560)
            }
            .padding(.horizontal, 22).padding(.bottom, 12)
        }
        .animation(.smooth, value: step)
        .sheet(isPresented: $showCity) { CityPickerView() }
        .task { await model.refreshPermission() }
        .onChange(of: location.location) { _, l in
            guard let l, let catalog = model.catalog else { return }
            Task {
                let found = await Task.detached { catalog.nearest(latitude: l.coordinate.latitude, longitude: l.coordinate.longitude, zone: TimeZone.current.identifier) }.value
                if let found { model.prefs.city = found; if let m = NajwaCore.Method.suggested(found.countryCode) { model.prefs.method = m } }
            }
        }
    }

    private func next() {
        guard step == 3 else { withAnimation { step += 1 }; return }
        model.prefs.adhanNotifications = adhan
        model.prefs.iqamaNotifications = iqama
        model.prefs.fridayReminder = friday
        model.prefs.timerAdhan = timer
        model.prefs.timerIqama = timer
        withAnimation { model.setupDone = true }
    }

    private var place: some View {
        Group {
            VStack(spacing: 10) {
                NajwaMark().fill(Madar.green.gradient).frame(width: 58, height: 68).padding(22).glassEffect(.regular, in: .circle)
                Text("setup.welcome").font(.largeTitle.weight(.bold))
                Text("setup.tagline").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }.padding(.vertical, 10)
            GlassCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        IconBadge(symbol: "mappin.and.ellipse")
                        VStack(alignment: .leading) {
                            Text(model.prefs.city.name).font(.title3.weight(.semibold))
                            Text(model.prefs.city.zone).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("setup.change") { showCity = true }.buttonStyle(.glass)
                    }
                    Button { location.locate() } label: { if location.busy { ProgressView() } else { Label(T("locate_my_location"), systemImage: "location") } }.font(.subheadline)
                    if location.denied { Text(t: "locate_denied").font(.footnote).foregroundStyle(.orange) }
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
                    feature("person.3.fill", Color(hex: 0xC8893A), T("alerts.iqama"), T("alerts.iqama_help"), $iqama)
                    feature("calendar", Color(hex: 0x2F7BD6), T("alerts.friday"), T("alerts.friday_help"), $friday)
                    feature("timer", Color(hex: 0xE08A2B), T("timer_title"), T("timer_setup_help"), $timer)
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
                    VStack(alignment: .leading, spacing: 2) { Text("setup.notifications").font(.headline); Text(t: "setup_notifications_help_ios").font(.caption).foregroundStyle(.secondary) }
                    Spacer()
                    if model.notificationsAllowed { Label("setup.granted", systemImage: "checkmark.circle.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Madar.green) }
                    else { Button("setup.allow") { Task { _ = await model.requestNotifications() } }.buttonStyle(.glassProminent) }
                }
            }
            if timer {
                GlassCard { HStack(spacing: 14) { IconBadge(symbol: "timer", color: Color(hex: 0xE08A2B)); Text(t: "setup_timer_note").font(.subheadline) } }
            }
            GlassCard { HStack(spacing: 14) { IconBadge(symbol: "moon.fill", color: Color(hex: 0x6A5BD0)); Text(t: "setup_silence_note_ios").font(.subheadline) } }
        }
    }

    private var ready: some View {
        Group {
            heading("setup_done_title", "setup_done_help_ios")
            IslandPreview(look: model.prefs.timerLook).opacity(timer ? 1 : 0.35)
            GlassCard { Label(T("setup_widget_tip"), systemImage: "square.grid.2x2").font(.subheadline) }
        }
    }

    private func heading(_ title: String, _ help: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t: title).font(.largeTitle.weight(.bold))
            Text(t: help).font(.subheadline).foregroundStyle(.secondary)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
    }
    private func feature(_ symbol: String, _ color: Color, _ title: String, _ help: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            HStack(spacing: 12) {
                IconBadge(symbol: symbol, color: color)
                VStack(alignment: .leading, spacing: 2) { Text(title).font(.body.weight(.semibold)); Text(help).font(.caption).foregroundStyle(.secondary) }
            }
        }
    }
}
