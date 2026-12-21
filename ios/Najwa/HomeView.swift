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
            .accessibilityHidden(true)
    }
}

/// A quiet tinted badge, as beside the day's times.
struct SoftBadge: View {
    let symbol: String
    var color: Color = Ui.mint
    var size: CGFloat = 38
    var body: some View {
        Image(systemName: symbol).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(color)
            .frame(width: size, height: size).background(color.opacity(0.13), in: RoundedRectangle(cornerRadius: size * 0.36, style: .continuous))
            .accessibilityHidden(true)
    }
}

// MARK: Home

struct HomeView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showCity = false
    @State private var showDays = false
    @State private var showLayout = false
    @State private var wide = false
    /// What home shows, in the person's order.
    private var shown: [HomeBlock] { model.prefs.simpleMode ? [.times, .tools] : model.prefs.homeBlocks.filter { !model.prefs.homeHidden.contains($0) } }

    var body: some View {
        NavigationStack(path: $model.homePath) {
            let days = model.days
            let civil = CivilDate(model.now, in: model.prefs.city.timeZone)
            let today = days.first { $0.date == civil }
            let countdown = model.countdown
            ScrollView {
                VStack(spacing: 16) {
                    header(civil)
                    if let kind = model.travel { TravelCard(kind: kind) { showCity = true } }
                    // Alerts are wanted but iPhone does not allow them: said where it matters, with the way to fix it.
                    if model.setupDone, model.prefs.adhanNotifications || model.prefs.iqamaNotifications, !model.notificationsAllowed {
                        Button { Task { _ = await model.requestNotifications() } } label: {
                            GlassCard(tint: Madar.coral, interactive: true) {
                                Label { Text(t: "status_needs_ios").font(.subheadline.weight(.semibold)) } icon: { Image(systemName: "bell.slash.fill").foregroundStyle(Madar.coral) }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }.buttonStyle(.plain)
                    }
                    if wide && !model.prefs.simpleMode {
                        // The prayer and its times on one side, the rest of the day on the other.
                        HStack(alignment: .top, spacing: 20) {
                            VStack(spacing: 16) {
                                next(countdown, today)
                                ForEach(shown.filter { [.times, .extras, .second].contains($0) }, id: \.self) { block($0, civil, today, days, countdown) }
                            }.frame(maxWidth: .infinity)
                            VStack(spacing: 16) {
                                ForEach(shown.filter { ![.times, .extras, .second].contains($0) }, id: \.self) { block($0, civil, today, days, countdown) }
                            }.frame(maxWidth: .infinity)
                        }
                    } else {
                        next(countdown, today)
                        ForEach(shown, id: \.self) { block($0, civil, today, days, countdown) }
                    }
                    Text([model.prefs.city.name, T("method." + model.prefs.method.rawValue), model.prefs.mosque.map { T("home_mosque", $0.name) }].compactMap { $0 }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).padding(.top, 4)
                }
                .padding(.horizontal, 18).padding(.bottom, 30)
                .frame(maxWidth: wide && !model.prefs.simpleMode ? 1120 : 720).frame(maxWidth: .infinity)
            }
            .onGeometryChange(for: Bool.self) { $0.size.width >= 900 } action: { wide = $0 }
            .background { BrandBackground() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: HomeRoute.self) { route in
                switch route {
                case .log: LogView()
                case .tasbeeh: TasbeehView()
                case .qibla: QiblaView()
                case .timetable: TimetableView()
                case .hasanat: HasanatView()
                case .silence: SilenceView().readableForm()
                case .timer: TimerSettingsView().readableForm()
                case .manasik: ManasikView()
                case .rite(let id): if let step = Manasik.Step(id: id) { RiteView(step: step) }
                case .ihramRules: IhramRulesView()
                case .rawatib: RawatibView()
                case .zakat: ZakatView()
                }
            }
            .sheet(isPresented: $showCity) { CityPickerView() }
            .sheet(isPresented: $showDays) { UpcomingDaysView() }
            .sheet(isPresented: $showLayout) {
                NavigationStack {
                    HomeLayoutView().toolbar { ToolbarItem(placement: .confirmationAction) { Button(T("mushaf_done")) { showLayout = false } } }
                }
                .presentationDetents([.large])
            }
        }
    }
    @ViewBuilder private func next(_ countdown: Countdown?, _ today: PrayerDay?) -> some View {
        if let countdown { HeroCard(countdown: countdown) }
        else { GlassCard { Label { Text(today?.warning.map(issue) ?? T("en_home_next_unavailable")) } icon: { Image(systemName: "sun.haze") } } }
    }
    @ViewBuilder private func block(_ b: HomeBlock, _ civil: CivilDate, _ today: PrayerDay?, _ days: [PrayerDay], _ countdown: Countdown?) -> some View {
        switch b {
        case .tools:
            QuickTools()
        case .manasik: if Manasik.visible(model.prefs) { ManasikCard() }
        case .ramadan: if model.prefs.ramadanMode, let today { RamadanCard(civil: civil, today: today, tomorrow: days.first { $0.date == civil.adding(days: 1) }) }
        // Friday as the worship day counts it, the day the pages are recorded for.
        case .kahf: if model.day.isoWeekday == 5 { kahf }
        case .day: if model.prefs.companion && model.prefs.companionSummary { MyDayCard() }
        case .times: if let today { times(today, countdown) }
        case .extras: if model.prefs.showExtraTimes, let today, let extra = extraTimes(today, days.first { $0.date == civil.adding(days: 1) }) { extras(extra) }
        case .second: if let second = model.prefs.secondCity { SecondCityCard(city: second) }
        case .dua: if model.prefs.dailyDua { dua(civil) }
        case .rawatib: if model.prefs.prayerLog { RawatibCard() }
        }
    }
    private func issue(_ code: String) -> String {
        switch code {
        case "unavailable_in_zone": T("issue_zone_date")
        case "no_sunrise_or_sunset": T("issue_no_sun")
        case "night_length_unknown": T("issue_night_length")
        case "hijri_out_of_range": T("issue_hijri_range")
        case "asr_unavailable": T("issue_asr")
        case "overlapping_times": T("issue_order")
        default: T("en_home_next_unavailable")
        }
    }

    private func header(_ civil: CivilDate) -> some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                NajwaMark().fill(Ui.mint).frame(width: 21, height: 25).frame(width: 46, height: 46)
                    .glassEffect(.regular.tint(Madar.green.opacity(0.18)), in: .rect(cornerRadius: 16, style: .continuous)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("app.name").font(.system(.title, weight: .bold)).foregroundStyle(Ui.text).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
                    Text(t: model.prefs.companion ? "brand_line" : "en_home_tagline").font(.caption2).foregroundStyle(Ui.secondary).lineLimit(3).minimumScaleFactor(0.75)
                }
                Spacer(minLength: 4)
                // Arrange home, right from home.
                Button { showLayout = true } label: {
                    Image(systemName: "square.grid.2x2").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(width: 44, height: 44)
                        .glassEffect(.regular.interactive(), in: .circle)
                }
                .buttonStyle(.plain).accessibilityLabel(T("q19_home_customize")).accessibilityIdentifier("home.customize")
                Button { showCity = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "mappin.and.ellipse").foregroundStyle(Ui.mint)
                        Text(model.prefs.city.name).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(Ui.text).frame(maxWidth: 130)
                        Image(systemName: "chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(Ui.secondary)
                    }
                    .font(.subheadline).padding(.horizontal, 14).padding(.vertical, 11)
                    // The city is read at a glance: its whole name, up to a limit, and the tagline gives way.
                    .fixedSize()
                    .glassEffect(.regular.interactive(), in: .capsule)
                }
                .buttonStyle(.plain)
            }
            HStack {
                Text(NajwaFormat.hijri(model.now, zone: model.prefs.city.timeZone, offset: model.prefs.hijriOffset, digits: model.prefs.digits)).font(.footnote.weight(.bold)).foregroundStyle(Ui.mint)
                Spacer()
                Text(NajwaFormat.weekdayDate(model.now, zone: model.prefs.city.timeZone, digits: model.prefs.digits)).font(.caption).foregroundStyle(Ui.secondary)
            }
        }
        .padding(.top, 10)
    }

    private var kahf: some View {
        let done = Set(293...304).intersection(model.worship.readPages(model.day)), read = done.count == 12
        let next = (293...304).first { !done.contains($0) } ?? 293
        return Button { model.openPage = next; model.tab = .mushaf } label: {
            GlassCard(tint: Madar.gold, interactive: true) {
                HStack(spacing: 12) {
                    IconBadge(symbol: read ? "checkmark" : "book.pages", color: Color(hex: 0xC8893A))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "kahf_card_title").font(.headline)
                        Text(read ? T("kahf_card_done") : done.isEmpty ? T("kahf_card_text") : T("day_of_five", model.number(done.count), model.number(12)) + " · " + T("mushaf_resume", model.number(next))).font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.forward").foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func times(_ day: PrayerDay, _ countdown: Countdown?) -> some View {
        VStack(spacing: 10) {
            HStack {
                Text(t: "en_home_today_times").font(.title3.weight(.bold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { showDays = true } label: { Text(t: "en_home_upcoming_days").font(.footnote.weight(.medium)).foregroundStyle(Ui.mint) }.buttonStyle(.glass)
            }
            VStack(spacing: 0) {
                ForEach(day.events, id: \.prayer) { e in
                    TimeRow(event: e, day: day, countdown: countdown)
                    if e.prayer != day.events.last?.prayer { Divider().padding(.horizontal, 16) }
                }
            }
            .padding(.vertical, 4)
            .glassEffect(.regular, in: .rect(cornerRadius: 26, style: .continuous))
        }
    }

    private func extras(_ e: ExtraTimes) -> some View {
        GlassCard {
            VStack(spacing: 12) {
                ForEach([("extra_duha", e.duha, "sun.max"), ("extra_midnight", e.midnight, "moon"), ("extra_last_third", e.lastThird, "sparkles")], id: \.0) { item in
                    HStack {
                        Label { Text(t: item.0).foregroundStyle(Ui.secondary) } icon: { Image(systemName: item.2).foregroundStyle(Ui.mint) }
                        Spacer()
                        Text(model.time(item.1)).fontWeight(.semibold).monospacedDigit()
                    }.font(.subheadline)
                }
            }
        }
    }

    private func dua(_ civil: CivilDate) -> some View {
        let d = Adhkar.duaOfDay(civil)
        return GlassCard {
            VStack(spacing: 12) {
                HStack {
                    Text(t: "dua_title").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint)
                    Spacer()
                    ShareLink(item: d.text + "\n" + d.source) { Image(systemName: "square.and.arrow.up").foregroundStyle(Ui.mint) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("share_link_ios"))
                }
                Text(d.text).font(DhikrFont.font(model.prefs.arabicFont, 22 * model.prefs.adhkarScale)).multilineTextAlignment(.center).lineSpacing(8 * model.prefs.adhkarScale * model.prefs.adhkarSpacing)
                    .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity)
                Text(NajwaFormat.render(d.source, model.prefs.digits)).font(.caption2).foregroundStyle(Ui.secondary)
            }
        }
    }
}

/// The card of the next prayer.
struct HeroCard: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    let countdown: Countdown
    var body: some View {
        let c = countdown, stage = c.stage(at: model.now), light = scheme == .light, palette = WidgetPalette(light: light), accent = palette.accent(stage)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Circle().fill(accent).frame(width: 7, height: 7).phaseAnimator(still ? [1.0] : [1.0, 0.45]) { v, o in v.opacity(o) } animation: { _ in .easeInOut(duration: 1.2) }
                Text(t: c.phase == .iqama ? "system_to_iqama" : c.phase == .prayer ? "widget_prayer_now" : "en_home_next_prayer").font(.footnote).foregroundStyle(accent)
            }
            Text(model.prefs.prayerName(c)).font(.system(size: 38, weight: .bold)).foregroundStyle(palette.text).padding(.top, 6).contentTransition(.opacity).accessibilityAddTraits(.isHeader)
            Text(c.detail(model.prefs) + " · " + model.prefs.city.name).font(.footnote).foregroundStyle(palette.secondary).lineLimit(2).minimumScaleFactor(0.8)
            clock(accent).padding(.top, 14)
            Text(t: c.phase == .iqama ? "system_to_iqama" : c.phase == .prayer ? "widget_prayer_ends" : "system_to_adhan").font(.caption).foregroundStyle(palette.secondary).padding(.top, 8)
            if c.start != nil { StageBar(value: c.progress(at: model.now), color: accent, track: light ? Color(hex: 0xC9E0D4) : Color(hex: 0x416157)).padding(.top, 10).animation(.smooth, value: model.now) }
            Rectangle().fill(accent.opacity(0.16)).frame(height: 1).padding(.top, 18)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 10) { links(palette, accent) }
                VStack(alignment: .leading, spacing: 8) { links(palette, accent) }
            }
            .padding(.top, 12)
        }
        .padding(.horizontal, 22).padding(.vertical, 20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background { HeroSurface(stage: stage, light: light).clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous)) }
        .glassEffect(.clear, in: .rect(cornerRadius: 32, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(LinearGradient(colors: [accent.opacity(0.55), accent.opacity(0.10), accent.opacity(0.28)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1) }
        .shadow(color: light ? Madar.green.opacity(0.18) : .black.opacity(0.30), radius: 18, y: 10)
        .animation(.smooth, value: stage)
    }
    private func clock(_ accent: Color) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { tick in
        let s = max(Int(countdown.target.timeIntervalSince(model.clock(tick.date)).rounded(.up)), 0)
        Text(NajwaFormat.render(String(format: "%02d:%02d:%02d", s / 3600, s / 60 % 60, s % 60), model.prefs.digits))
            .font(.system(size: 54, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(accent)
            .lineLimit(1).minimumScaleFactor(0.4)
            .contentTransition(.numericText(countsDown: true)).animation(.snappy, value: s)
            .environment(\.layoutDirection, .leftToRight)
            .frame(maxWidth: .infinity)
            .accessibilityLabel(T("en_home_countdown_spoken", NajwaFormat.spoken(s)))
        }
    }
    @ViewBuilder private func links(_ palette: WidgetPalette, _ accent: Color) -> some View {
        let on = model.prefs.timerAdhan || model.prefs.timerIqama
        link("timer", on ? T("timer_title") : T("timer_title") + " · " + T("settings_off"), on, .timer, palette, accent)
        link("moon.fill", SilenceNote.until(model.now).map { T("silent_until_ios", model.time($0)) } ?? T("notify.silence_action"), model.prefs.silenceButton, .silence, palette, accent)
    }
    private func link(_ symbol: String, _ text: String, _ on: Bool, _ route: HomeRoute, _ palette: WidgetPalette, _ accent: Color) -> some View {
        Button { if route != .silence || !model.offerSilence() { model.homePath.append(route) } } label: {
            HStack(spacing: 7) {
                Image(systemName: symbol).foregroundStyle(on ? accent : palette.secondary)
                Text(text).foregroundStyle(on ? palette.text : palette.secondary).lineLimit(1).minimumScaleFactor(0.75)
            }
            .font(.caption.weight(.medium)).padding(.horizontal, 12).padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .glassEffect(.clear.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
    }
}

/// Five quick tools under the countdown.
struct QuickTools: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        GlassEffectContainer(spacing: 14) {
            HStack(alignment: .top, spacing: 8) {
                tool("qibla_title", "location.north.line.fill", .qibla)
                tool("log_title", "checkmark", .log)
                tool("tasbeeh_title", "circle.dotted.circle", .tasbeeh)
                tool("timetable_title", "calendar", .timetable)
                tool("z22_title", "banknote", .zakat)
            }
        }
    }
    private func tool(_ key: String, _ symbol: String, _ route: HomeRoute) -> some View {
        Button { model.homePath.append(route) } label: {
            VStack(spacing: 8) {
                Image(systemName: symbol).font(.system(size: 22, weight: .medium)).foregroundStyle(Ui.mint).frame(width: 60, height: 60)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22, style: .continuous))
                Text(t: key).font(.caption).foregroundStyle(Ui.text).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

/// One of today's times, with its iqama and the mark of what was prayed.
struct TimeRow: View {
    @EnvironmentObject private var model: AppModel
    let event: PrayerEvent
    let day: PrayerDay
    let countdown: Countdown?
    var body: some View {
        let p = event.prayer, stage = countdown?.stage(at: model.now) ?? .adhan
        let running = countdown.map { $0.prayer == p && (($0.phase != .adhan && event.time <= model.now) || abs($0.target.timeIntervalSince(event.time)) < 60) } ?? false
        let passed = event.time <= model.now && !running, accent = Madar.deepAccent(stage), large = model.prefs.largeDisplay || model.prefs.simpleMode
        HStack(spacing: 12) {
            SoftBadge(symbol: p == .sunrise ? "sunrise.fill" : running ? "circle.fill" : symbol(p), color: running ? accent : passed ? Ui.secondary : Ui.mint)
            VStack(alignment: .leading, spacing: 2) {
                Text(model.prefs.prayerName(event)).font(large ? .title3 : .body).fontWeight(running ? .bold : .regular).foregroundStyle(running ? accent : passed ? Ui.secondary : Ui.text)
                if model.prefs.showIqamaCountdown && p.isPrayer && !model.prefs.isJumuah(event) {
                    Text(T("en_home_iqama_row", model.time(event.time.addingTimeInterval(Double(model.prefs.iqama(event)) * 60)))).font(.caption).foregroundStyle(Ui.secondary)
                }
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text(model.time(event.time)).font(large ? .title2 : .body).fontWeight(.bold).monospacedDigit().foregroundStyle(running ? accent : passed ? Ui.secondary : Ui.text)
                if running { Text(t: countdown?.phase == .iqama ? "en_home_iqama_soon" : countdown?.phase == .prayer ? "widget_prayer_now" : "en_home_next").font(.caption2.weight(.medium)).foregroundStyle(accent) }
            }
            // The mark keeps its place before its time, so the hours stay in one column.
            if model.prefs.prayerLog { if p.isPrayer && event.time <= model.now { mark } else { Color.clear.frame(width: 36, height: 36).accessibilityHidden(true) } }
        }
        .padding(.horizontal, 16).padding(.vertical, 11)
        .background { if running { RoundedRectangle(cornerRadius: 20, style: .continuous).fill(accent.opacity(0.10)).padding(.horizontal, 5) } }
        .accessibilityElement(children: .combine)
    }
    private func symbol(_ p: Prayer) -> String {
        switch p { case .fajr: "sun.haze.fill"; case .sunrise: "sunrise.fill"; case .dhuhr: "sun.max.fill"; case .asr: "sun.min.fill"; case .maghrib: "sunset.fill"; case .isha: "moon.stars.fill" }
    }
    /// A tap records the prayer; holding offers how it was prayed.
    private var mark: some View {
        let p = event.prayer, status = model.worship.log.status(day.date, p)
        return Menu {
            Section(T("log_how", p.name)) {
                ForEach(PrayerStatus.allCases, id: \.self) { s in
                    Button { model.setPrayer(p, s, on: day.date) } label: { Label(T("log_status_" + s.rawValue.lowercased()), systemImage: s.symbol) }
                }
                if status != nil { Button(role: .destructive) { model.setPrayer(p, nil, on: day.date) } label: { Label(T("log_clear"), systemImage: "eraser") } }
            }
        } label: {
            Image(systemName: status?.symbol ?? "circle").font(.system(size: 27)).foregroundStyle(status?.color ?? Ui.secondary.opacity(0.7)).contentTransition(.symbolEffect(.replace)).frame(width: 36, height: 36)
        } primaryAction: {
            model.setPrayer(p, status?.prayed == true ? nil : .onTime, on: day.date)
            Haptic.done(model.prefs.haptics && status?.prayed != true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(T("log_mark", p.name)).accessibilityValue(T("log_status_" + (status?.rawValue.lowercased() ?? "none"))).accessibilityAddTraits(status?.prayed == true ? .isSelected : [])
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

/// Suhoor until Fajr, iftar until Maghrib.
struct RamadanCard: View {
    @EnvironmentObject private var model: AppModel
    let civil: CivilDate
    let today: PrayerDay
    let tomorrow: PrayerDay?
    var body: some View {
        if let (target, iftar) = moment {
            GlassCard(tint: Madar.gold) {
                HStack(spacing: 14) {
                    IconBadge(symbol: iftar ? "sunset.fill" : "moon.stars.fill", color: Color(hex: 0xC8893A))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "ramadan_kareem").font(.headline)
                        Text(T(iftar ? "ramadan_iftar" : "ramadan_suhoor", model.time(target))).font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Spacer()
                    Text(timerInterval: model.now...max(target, model.now), countsDown: true).font(.title3.weight(.bold).monospacedDigit()).foregroundStyle(Ui.amber).timerDigits().multilineTextAlignment(.trailing).frame(maxWidth: 110, alignment: .trailing)
                }
            }
        }
    }
    private var moment: (Date, Bool)? {
        guard let fajr = today.time(.fajr), let maghrib = today.time(.maghrib) else { return nil }
        if Hijri.isRamadan(civil, model.prefs) {
            if model.now < fajr { return (fajr, false) }
            if model.now < maghrib { return (maghrib, true) }
        }
        // The night before a fasting day.
        if model.now >= maghrib, Hijri.isRamadan(civil.adding(days: 1), model.prefs), let next = tomorrow?.time(.fajr) { return (next, false) }
        return nil
    }
}

/// The phone is in another time zone than the chosen city.
struct TravelCard: View {
    @EnvironmentObject private var model: AppModel
    let kind: Preferences.Travel
    let choose: () -> Void
    var body: some View {
        GlassCard(tint: Madar.sky) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(kind == .home ? T("travel_home_title", model.prefs.homeCity?.name ?? "") : T("travel_title"), systemImage: "airplane").font(.headline)
                    Spacer()
                    Button { model.prefs.travelSeen = TimeZone.current.identifier; if kind == .home { model.prefs.homeCity = nil } } label: { Image(systemName: "xmark").font(.footnote.weight(.bold)) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("common_close"))
                }
                Text(kind == .home ? T("travel_home_text") : T("travel_text", model.prefs.city.name, TimeZone.current.identifier)).font(.subheadline)
                if kind == .away { Text(t: "travel_rukhsa").font(.caption).foregroundStyle(Ui.secondary) }
                // The second city, when the phone's clock is already in it (Makkah on Umrah, say): one tap.
                let now = Date()
                if kind == .away, let s = model.prefs.secondCity, s.timeZone.secondsFromGMT(for: now) == TimeZone.current.secondsFromGMT(for: now) {
                    Button { model.chooseCity(s) } label: { Text(s.name).frame(maxWidth: .infinity) }.prominent()
                    Button { choose() } label: { Text(t: "second_city_choose").frame(maxWidth: .infinity) }.buttonStyle(.glass)
                } else {
                    Button {
                        if kind == .home, let home = model.prefs.homeCity { model.prefs.city = home; model.prefs.homeCity = nil; model.prefs.travelSeen = nil }
                        else { choose() }
                    } label: { Text(kind == .home ? (model.prefs.homeCity?.name ?? "") : T("second_city_choose")).frame(maxWidth: .infinity) }.prominent()
                }
            }
        }
    }
}

/// Another city's clock and next prayer.
struct SecondCityCard: View {
    @EnvironmentObject private var model: AppModel
    let city: City
    var body: some View {
        var p = model.prefs
        p.city = city
        p.offsets = [:]
        p.elevation = 0
        p.showIqamaCountdown = false
        let c = prayerCountdown(PrayerCalculator().around(model.now, p).flatMap(\.events), now: model.now, prefs: p)
        return GlassCard {
            HStack(spacing: 14) {
                SoftBadge(symbol: "globe.europe.africa.fill", size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(city.name).font(.headline)
                    if let c { Text(T("second_city_next", p.prayerName(c), NajwaFormat.time(c.target, p))).font(.caption).foregroundStyle(Ui.secondary) }
                }
                Spacer()
                Text(NajwaFormat.time(model.now, p)).font(.title3.weight(.semibold).monospacedDigit())
            }
        }
    }
}

/// The coming seven days.
struct UpcomingDaysView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var days: [PrayerDay] = []
    var body: some View {
        NavigationStack {
            List {
                ForEach(days, id: \.date) { d in
                    Section {
                        ForEach(d.events, id: \.prayer) { e in LabeledContent(model.prefs.prayerName(e), value: model.time(e.time)) }
                    } header: {
                        Text(NajwaFormat.weekdayDate(d.date.utcStart.addingTimeInterval(43_200), zone: TimeZone(identifier: "UTC")!, digits: model.prefs.digits) + " · " +
                             NajwaFormat.hijri(d.date.utcStart.addingTimeInterval(43_200), zone: TimeZone(identifier: "UTC")!, offset: model.prefs.hijriOffset, digits: model.prefs.digits))
                    }
                }
            }
            .navigationTitle(T("en_home_upcoming_days")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
            .onAppear {
                let first = CivilDate(model.now, in: model.prefs.city.timeZone)
                days = (1...7).map { model.calculator.calculate(first.adding(days: $0), model.prefs) }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: My day

/// "My day": what now, the hasanat and the goal, and the day's tiles.
struct MyDayCard: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let s = model.summary
        VStack(alignment: .leading, spacing: 14) {
            Text(t: "day_title").font(.headline).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
            NextStepCard(step: s.next)
            reward(s)
            HStack(spacing: 8) {
                let morning = s.adhkarNow == .morning, left = morning ? s.morningLeft : s.eveningLeft
                tile("day_prayers_title", T("day_of_five", model.number(s.prayed), model.number(5)), "checkmark.seal") { model.homePath.append(.log) }
                tile("day_wird_title", T("day_of_five", model.number(s.pages), model.number(s.goal)), "book") { model.tab = .mushaf }
                if s.next.kind == .morning || s.next.kind == .evening {
                    tile("day_adhkar_today", model.number(s.adhkarItems), "circle.dotted.circle") { model.adhkarCategory = s.adhkarNow; model.tab = .adhkar }
                } else {
                    tile(morning ? "adhkar_morning" : "adhkar_evening", left == 0 ? T("day_routine_done_mark") : T("next_left", model.number(left)), left == 0 ? "checkmark.shield" : morning ? "sun.max" : "moon") { model.adhkarCategory = s.adhkarNow; model.tab = .adhkar }
                }
            }
            if !s.virtues.qualified.isEmpty {
                Button { model.homePath.append(.hasanat) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "sparkles").foregroundStyle(Ui.secondary)
                        Text(T("day_forgiveness_line", s.virtues.expiationActions)).font(.footnote).foregroundStyle(Ui.text)
                        Spacer(minLength: 4)
                        Text(t: "day_details").font(.footnote.weight(.bold)).foregroundStyle(Ui.mint)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 11)
                    .background(Color.primary.opacity(0.04), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }.buttonStyle(.plain)
            }
        }
        .padding(16)
        .glassEffect(.regular, in: .rect(cornerRadius: 30, style: .continuous))
    }
    private func reward(_ s: DaySummary) -> some View {
        let other = s.personal.flatMap { $0.kind == .hasanat ? nil : $0 }
        let value = other?.value ?? s.hasanat, target = other?.target ?? s.target
        let unit = other?.kind == .pages ? "day_unit_pages" : other?.kind == .adhkar ? "day_unit_adhkar" : "day_unit_hasanat"
        return Button { model.homePath.append(.hasanat) } label: {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(t: s.personal == nil ? "day_hasanat_title" : "day_goal_title").font(.footnote.weight(.bold)).foregroundStyle(Ui.goldInk)
                    Spacer()
                    Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(Ui.goldInk.opacity(0.6))
                }
                Text(T(unit, model.number(value))).font(.title2.weight(.bold)).foregroundStyle(Ui.text).contentTransition(.numericText(value: Double(value)))
                StageBar(value: target > 0 ? Double(value) / Double(target) : 1, color: Ui.goldInk, track: Ui.track, height: 8, dot: false)
                Text(target > value ? T("day_goal_remaining", model.number(target - value), model.number(target)) : T("day_goal_reached")).font(.caption).foregroundStyle(Ui.secondary)
                if s.hasanat > 0 { Text(T("day_sources", model.number(s.sources.quran), model.number(s.sources.adhkar), model.number(s.sources.prayers))).font(.caption).foregroundStyle(Ui.text) }
                Text(t: "day_reward_note").font(.caption2).foregroundStyle(Ui.secondary)
            }
            .padding(15).frame(maxWidth: .infinity, alignment: .leading)
            .background(Ui.goldTint.opacity(0.85), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.plain).multilineTextAlignment(.leading)
    }
    private func tile(_ key: String, _ value: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 7) {
                Image(systemName: symbol).foregroundStyle(Ui.mint).font(.body.weight(.semibold)).accessibilityHidden(true)
                Text(t: key).font(.caption2).foregroundStyle(Ui.secondary).lineLimit(1).minimumScaleFactor(0.7)
                Text(value).font(.subheadline.weight(.bold)).foregroundStyle(Ui.text).lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(Color.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// The one act of worship that fits this moment.
struct NextStepCard: View {
    @EnvironmentObject private var model: AppModel
    let step: NextStep
    var body: some View {
        HStack(spacing: 12) {
            SoftBadge(symbol: step.symbol, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(t: "next_title").font(.caption.weight(.semibold)).foregroundStyle(Ui.mint)
                Text(step.title(model.prefs, on: model.day)).font(.headline).foregroundStyle(Ui.text)
                if step.left > 0 { Text(T("next_left", model.number(step.left))).font(.caption).foregroundStyle(Ui.secondary) }
                // The prayer due now: a tap records it, holding chooses how.
                if step.kind == .prayer { Text(t: "next_prayer_detail").font(.caption).foregroundStyle(Ui.secondary).lineLimit(2) }
            }
            Spacer(minLength: 4)
            if step.kind == .prayer, let p = step.prayer, let action {
                // A tap records it on time; holding chooses in congregation or late.
                Menu {
                    ForEach(PrayerStatus.allCases, id: \.self) { s in Button(T("log_status_" + s.rawValue.lowercased())) { model.setPrayer(p, s); Haptic.done(model.prefs.haptics) } }
                } label: { Text(t: "action_prayed").font(.subheadline.weight(.semibold)) } primaryAction: { action() }
                .prominent()
            } else if let action {
                Button(action: action) { Text(t: "next_open").font(.subheadline.weight(.semibold)) }.prominent()
            }
        }
        .padding(13)
        .background(Ui.selected.opacity(0.75), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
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
