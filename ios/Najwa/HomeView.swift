import SwiftUI
import NajwaCore

// MARK: Building blocks

/// A Liquid Glass card.
struct GlassCard<Content: View>: View {
    var radius: CGFloat = 26
    var padding: CGFloat = 18
    var tint: Color?
    var interactive = false
    @ViewBuilder let content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(tint.map { (interactive ? Glass.regular.interactive() : Glass.regular).tint($0.opacity(0.22)) } ?? (interactive ? Glass.regular.interactive() : Glass.regular),
                         in: .rect(cornerRadius: radius, style: .continuous))
    }
}

struct SectionTitle: View {
    let key: String
    var body: some View { Text(t: key).font(.title3.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader) }
}

struct IconBadge: View {
    let symbol: String
    var color: Color = Madar.green
    var size: CGFloat = 34
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.46, weight: .semibold)).foregroundStyle(.white)
            .frame(width: size, height: size).background(color.gradient, in: RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
    }
}

// MARK: Home

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.horizontalSizeClass) private var width
    @State private var showCity = false
    @Namespace private var glass

    var body: some View {
        NavigationStack(path: $model.homePath) {
            let days = model.calculator.around(model.now, model.prefs)
            let civil = CivilDate(model.now, in: model.prefs.city.timeZone)
            let today = days.first { $0.date == civil }
            let countdown = prayerCountdown(days.flatMap(\.events), now: model.now, prefs: model.prefs, includePrayer: true)
            let sky = Sky.at(model.now, day: today)
            ScrollView {
                VStack(spacing: 18) {
                    if let countdown, let today, today.complete {
                        PrayerScene(countdown: countdown, sky: sky, civil: civil)
                        Arcade(day: model.calculator.calculate(model.day, model.prefs), countdown: countdown)
                            .padding(.horizontal, 14).padding(.top, -78)
                            .frame(maxWidth: 720)
                    }
                    VStack(spacing: 18) {
                        if countdown == nil || today?.complete != true {
                            GlassCard { Label { Text("home.unavailable") } icon: { Image(systemName: "sun.haze") } }.padding(.top, 60)
                        }
                        if civil.isoWeekday == 5 { kahf }
                        if Hijri.isRamadan(civil, model.prefs), model.prefs.ramadanMode, let maghrib = today?.time(.maghrib), maghrib > model.now { iftar(maghrib) }
                        if model.prefs.companion { MyDayCard() }
                        tools
                        if model.prefs.showExtraTimes, let today, let extra = extraTimes(today, days.first { $0.date == civil.adding(days: 1) }) { extras(extra) }
                        if model.prefs.dailyDua { dua(civil) }
                    }
                    .padding(.horizontal, 18).padding(.bottom, 30)
                    .frame(maxWidth: 720)
                }
                .frame(maxWidth: .infinity)
            }
            .ignoresSafeArea(edges: .top)
            .scrollEdgeEffectHidden(true, for: .top)
            .background { SkyBackground(sky: sky) }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showCity = true } label: {
                        HStack(spacing: 5) { Image(systemName: "mappin.and.ellipse"); Text(model.prefs.city.name).lineLimit(1) }.font(.subheadline.weight(.medium)).foregroundStyle(.white).padding(.horizontal, 4)
                    }
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 1) {
                        Text(NajwaFormat.hijri(model.now, zone: model.prefs.city.timeZone, offset: model.prefs.hijriOffset, digits: model.prefs.digits)).font(.caption.weight(.semibold))
                        Text(NajwaFormat.weekdayDate(model.now, zone: model.prefs.city.timeZone, digits: model.prefs.digits)).font(.caption2).opacity(0.85)
                    }
                    .foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    NavigationLink(value: HomeRoute.qibla) { Image(systemName: "location.north.line").foregroundStyle(.white) }.accessibilityLabel(T("qibla_title"))
                    NavigationLink(value: HomeRoute.log) { Image(systemName: "checklist").foregroundStyle(.white) }.accessibilityLabel(T("log_title"))
                }
            }
            .toolbarTitleDisplayMode(.inline)
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .log: LogView()
                case .tasbeeh: TasbeehView()
                case .qibla: QiblaView()
                case .timetable: TimetableView()
                case .hasanat: HasanatView()
                }
            }
            .sheet(isPresented: $showCity) { CityPickerView() }
        }
    }

    private var kahf: some View {
        Button { model.openPage = 293; model.tab = .mushaf } label: {
            GlassCard(tint: Madar.gold, interactive: true) {
                HStack(spacing: 12) {
                    IconBadge(symbol: "book.pages", color: Madar.gold)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "kahf_card_title").font(.headline)
                        Text(t: "kahf_card_text").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward").foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func iftar(_ maghrib: Date) -> some View {
        GlassCard(tint: Madar.coral) {
            HStack {
                IconBadge(symbol: "moon.stars", color: Madar.coral)
                Text(t: "ramadan_kareem").font(.headline)
                Spacer()
                Text(timerInterval: model.now...maghrib, countsDown: true).font(.headline.monospacedDigit()).timerDigits().frame(maxWidth: 90)
            }
        }
    }

    private var tools: some View {
        GlassEffectContainer(spacing: 12) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: width == .regular ? 4 : 2), spacing: 12) {
                tool("qibla_title", "location.north.line", Madar.green, .qibla)
                tool("log_title", "checklist", Color(hex: 0x2F7BD6), .log)
                tool("tasbeeh_title", "circle.dotted.circle", Color(hex: 0x8A6BD1), .tasbeeh)
                tool("timetable_title", "calendar", Color(hex: 0xC8833A), .timetable)
            }
        }
    }
    private func tool(_ key: String, _ symbol: String, _ color: Color, _ route: HomeRoute) -> some View {
        NavigationLink(value: route) {
            HStack(spacing: 10) {
                IconBadge(symbol: symbol, color: color, size: 32)
                Text(t: key).font(.subheadline.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
            .padding(13)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func extras(_ e: ExtraTimes) -> some View {
        GlassCard {
            HStack {
                ForEach([("extra_duha", e.duha, "sun.max"), ("extra_midnight", e.midnight, "moon"), ("extra_last_third", e.lastThird, "sparkles")], id: \.0) { item in
                    VStack(spacing: 4) {
                        Image(systemName: item.2).foregroundStyle(Madar.green)
                        Text(t: item.0).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                        Text(model.time(item.1)).font(.footnote.weight(.semibold))
                    }.frame(maxWidth: .infinity)
                }
            }
        }
    }

    private func dua(_ civil: CivilDate) -> some View {
        let d = Adhkar.duaOfDay(civil)
        return GlassCard {
            VStack(spacing: 10) {
                Text(t: "dua_title").font(.caption.weight(.semibold)).foregroundStyle(Madar.green)
                Text(d.text).font(.custom("GeezaPro", size: 22)).multilineTextAlignment(.center).lineSpacing(8)
                    .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity)
                Text(NajwaFormat.render(d.source, model.prefs.digits)).font(.caption2).foregroundStyle(.secondary)
            }
        }
        .contextMenu { ShareLink(item: d.text + "\n" + d.source) }
    }
}

/// The scene at the top of home: the sky of this moment, the moon or sun that completes itself as the prayer nears,
/// the countdown, and a mosque skyline that fills with light.
struct PrayerScene: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.horizontalSizeClass) private var width
    let countdown: Countdown
    let sky: Sky
    let civil: CivilDate
    @State private var breathe = false

    var body: some View {
        let c = countdown, stage = c.stage(at: model.now), progress = c.progress(at: model.now)
        let light = Madar.accent(stage)
        let jumuah = c.prayer == .dhuhr && model.prefs.isJumuah(PrayerEvent(prayer: .dhuhr, time: c.phase == .adhan ? c.target : model.now))
        ZStack(alignment: .bottom) {
            SkyCanvas(sky: sky)
            SkylineView(sky: sky, fraction: progress, light: light).frame(height: 214)
            LinearGradient(colors: [.clear, sky.ground.opacity(0.9)], startPoint: .top, endPoint: .bottom).frame(height: 120)
            VStack(spacing: 0) {
                CelestialBody(sky: sky, progress: progress, size: 68)
                    .scaleEffect(breathe ? 1.03 : 0.98)
                    .padding(.bottom, 30)
                Text(stage.heading).font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.85))
                Text(jumuah ? T("prayer_jumuah") : c.prayer.name).font(.system(size: 44, weight: .heavy)).foregroundStyle(.white)
                SceneClock(remaining: c.target.timeIntervalSince(model.now), light: light, digits: model.prefs.digits).padding(.top, 2)
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        if c.phase == .adhan {
                            chip("bell.fill", T("label_adhan_ios"), model.time(c.target))
                            if let i = c.upcomingIqama { chip("person.3.fill", T("label.iqama"), model.time(i)) }
                        } else { chip(c.phase == .iqama ? "person.3.fill" : "moon.stars.fill", "", c.detail(model.prefs)) }
                    }
                }
                .padding(.top, 6)
            }
            .shadow(color: .black.opacity(0.25), radius: 6, y: 2)
            .padding(.bottom, 204)
            .accessibilityElement(children: .combine)
        }
        // Room for the date: under the tab bar on iPad, and for the taller Nastaliq of Urdu.
        .frame(height: 652 + (width == .regular ? 46 : 0) + (Locale.current.language.languageCode?.identifier == "ur" ? 28 : 0))
        .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 38, bottomTrailingRadius: 38, style: .continuous))
        .onAppear { if !reduceMotion { withAnimation(.easeInOut(duration: 3.6).repeatForever(autoreverses: true)) { breathe = true } } }
    }
    private func chip(_ symbol: String, _ label: String, _ value: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.caption2)
            if !label.isEmpty { Text(label).font(.caption) }
            Text(value).font(.subheadline.weight(.semibold))
        }
        .foregroundStyle(.white).padding(.horizontal, 13).padding(.vertical, 8)
        .glassEffect(.clear, in: .capsule)
    }
}

/// The five prayers as an arcade of mihrabs, each with the sky of its own time; tap one to record it.
struct Arcade: View {
    @EnvironmentObject private var model: AppModel
    let day: PrayerDay
    let countdown: Countdown
    var body: some View {
        HStack(alignment: .bottom, spacing: 7) {
            ForEach(day.prayers, id: \.prayer) { event in
                let mark = model.worship.log.status(day.date, event.prayer)
                let active = event.prayer == countdown.prayer
                // After midnight the marks are still yesterday's, but the arch that leads is the coming Fajr.
                let coming = active && countdown.phase == .adhan && countdown.target > event.time
                Menu {
                    if model.prefs.prayerLog, !coming {
                        Section(event.prayer.name) {
                            ForEach(PrayerStatus.allCases, id: \.self) { s in
                                Button { model.setPrayer(event.prayer, s); Haptic.done(model.prefs.haptics && s.prayed) } label: {
                                    Label(T("log_status_" + s.rawValue.lowercased()), systemImage: s.symbol)
                                }
                            }
                            if mark != nil { Button(role: .destructive) { model.setPrayer(event.prayer, nil) } label: { Label(T("log_clear"), systemImage: "eraser") } }
                        }
                    }
                } label: {
                    ArchTile(prayer: event.prayer, name: model.prefs.isJumuah(event) ? T("prayer_jumuah") : event.prayer.name, time: model.time(coming ? countdown.target : event.time),
                             active: active, passed: event.time <= model.now && !active, status: coming ? nil : mark)
                        .frame(maxWidth: .infinity).frame(height: active ? 152 : 132)
                }
                .buttonStyle(.plain)
            }
        }
        .animation(.snappy, value: countdown.prayer)
    }
}

extension PrayerStatus {
    var symbol: String {
        switch self { case .jamaah: "person.2.circle.fill"; case .onTime: "checkmark.circle.fill"; case .late: "clock.badge.checkmark.fill"; case .missed: "minus.circle" }
    }
    var color: Color {
        switch self { case .jamaah: Color(hex: 0xC89A4E); case .onTime: Madar.green; case .late: Color(hex: 0x5AA9D6); case .missed: Color(hex: 0xD9744A) }
    }
}

/// "My day": the next step, hasanat and the day's tiles.
struct MyDayCard: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let s = model.summary
        VStack(spacing: 12) {
            SectionTitle(key: "day_title")
            NextStepCard(step: s.next)
            Button { model.homePath.append(.hasanat) } label: {
                GlassCard(tint: Madar.gold, interactive: true) {
                    HStack(spacing: 16) {
                        ZStack {
                            Ring(value: s.progress, color: Color(hex: 0xD9A24A), width: 9)
                            Image(systemName: "sparkles").font(.title3).foregroundStyle(Color(hex: 0xC8893A))
                        }.frame(width: 74, height: 74)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t: "day_hasanat_title").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            Text(model.number(s.hasanat)).font(.system(size: 30, weight: .bold, design: .rounded)).contentTransition(.numericText(value: Double(s.hasanat)))
                            if s.target > s.hasanat {
                                Text(T("day_goal_remaining", model.number(s.target - s.hasanat), model.number(s.target))).font(.caption).foregroundStyle(.secondary)
                            } else { Text(t: "day_goal_reached").font(.caption).foregroundStyle(Madar.green) }
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").foregroundStyle(.tertiary)
                    }
                }
            }
            .buttonStyle(.plain)
            HStack(spacing: 10) {
                let morning = s.adhkarNow == .morning
                let left = morning ? s.morningLeft : s.eveningLeft
                tile(morning ? "adhkar_morning" : "adhkar_evening", left == 0 ? T("day_routine_done_mark") : T("next_left", model.number(left)), morning ? "sun.max.fill" : "moon.fill", Color(hex: 0x8A6BD1)) {
                    model.adhkarCategory = s.adhkarNow; model.tab = .adhkar
                }
                tile("day_wird_title", T("day_of_five", model.number(s.pages), model.number(s.goal)), "book.fill", Color(hex: 0x2F8F6F)) { model.tab = .mushaf }
                tile("day_prayers_title", T("day_of_five", model.number(s.prayed), model.number(5)), "checkmark.seal.fill", Color(hex: 0x2F7BD6)) { model.homePath.append(.log) }
            }
        }
    }
    private func tile(_ key: String, _ value: String, _ symbol: String, _ color: Color, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol).foregroundStyle(color).font(.headline)
                Text(t: key).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                Text(value).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.65)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(13)
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// The one act of worship that fits this moment.
struct NextStepCard: View {
    @EnvironmentObject private var model: AppModel
    let step: NextStep
    var body: some View {
        GlassCard(tint: Madar.green) {
            HStack(spacing: 14) {
                IconBadge(symbol: symbol, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t: "next_title").font(.caption.weight(.semibold)).foregroundStyle(Madar.green)
                    Text(title).font(.headline)
                    if step.left > 0 { Text(T("next_left", model.number(step.left))).font(.caption).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 4)
                if let action {
                    Button(action: action) { Text(t: step.kind == .prayer ? "action_prayed" : "next_open").font(.subheadline.weight(.semibold)) }
                        .buttonStyle(.glassProminent)
                }
            }
        }
    }
    private var title: String {
        switch step.kind {
        case .prayer: T("next_prayer", step.prayer?.name ?? "")
        case .afterPrayer: T("next_after_prayer", step.prayer?.name ?? "")
        case .morning: T("adhkar_morning")
        case .evening: T("adhkar_evening")
        case .sleep: T("sleep_adhkar_title")
        case .wird: T("day_wird_title")
        case .qada: T("next_qada")
        case .logPrayers: T("next_log_prayers")
        case .done: T("next_done")
        }
    }
    private var symbol: String {
        switch step.kind {
        case .prayer: "figure.stand"
        case .afterPrayer: "circle.dotted.circle"
        case .morning: "sun.max.fill"
        case .evening, .sleep: "moon.fill"
        case .wird: "book.fill"
        case .qada, .logPrayers: "checklist"
        case .done: "checkmark.seal.fill"
        }
    }
    private var action: (() -> Void)? {
        switch step.kind {
        case .prayer: { if let p = step.prayer { model.setPrayer(p, .onTime); Haptic.done(model.prefs.haptics) } }
        case .afterPrayer: { model.adhkarCategory = .after; model.tab = .adhkar }
        case .morning: { model.adhkarCategory = .morning; model.tab = .adhkar }
        case .evening: { model.adhkarCategory = .evening; model.tab = .adhkar }
        case .sleep: { model.adhkarCategory = .sleep; model.tab = .adhkar }
        case .wird: { model.openPage = min(model.worship.quran.page + 1, 604); model.tab = .mushaf }
        case .qada, .logPrayers: { model.homePath.append(.log) }
        case .done: nil
        }
    }
}
