import ActivityKit
import AppIntents
import PhotosUI
import SwiftUI
import WidgetKit
import NajwaCore

enum SettingsPage: String, CaseIterable, Identifiable, Hashable {
    case times, iqama, timer, silence, alerts, sounds, reminders, reading, khatma, adhkar, companion, appearance, homeLayout, widgets, lockScreen, dhikr, connections, mosques, data, language, share, contact, privacy, about
    var id: String { rawValue }
    var key: String {
        switch self {
        case .iqama: "iqama_page_ios"; case .sounds: "sounds_page_ios"; case .adhkar: "adhkar_settings_ios"; case .homeLayout: "home_layout_ios"
        case .times: "settings.times"; case .alerts: "settings.alerts"; case .timer: "timer_title"; case .silence: "silence_phone_ios"; case .mosques: "mosque_title"
        case .reminders: "sunnah_title"; case .companion: "companion_title"; case .khatma: "mushaf_plan_title"; case .reading: "quran_settings_ios"; case .appearance: "settings.appearance"
        case .widgets: "widgets_title_ios"; case .lockScreen: "studio_title"; case .dhikr: "dhikr_title"; case .connections: "connections_title"; case .data: "data_title"; case .language: "settings.language"; case .share: "share_app_title"
        case .contact: "contact_title_ios"; case .privacy: "privacy_title_page"; case .about: "about_title_page"
        }
    }
    var symbol: String {
        switch self {
        case .iqama: "person.3.fill"; case .sounds: "speaker.wave.2.fill"; case .adhkar: "circle.dotted.circle.fill"; case .homeLayout: "rectangle.3.group.fill"
        case .times: "mappin.and.ellipse"; case .alerts: "bell.badge.fill"; case .timer: "timer"; case .silence: "moon.fill"; case .mosques: "building.columns.fill"
        case .reminders: "sparkles"; case .companion: "chart.pie.fill"; case .khatma: "target"; case .reading: "book.fill"; case .appearance: "paintbrush.fill"
        case .widgets: "square.grid.2x2.fill"; case .lockScreen: "lock.iphone"; case .dhikr: "arrow.trianglehead.2.clockwise"; case .connections: "link"; case .data: "externaldrive.fill"; case .language: "globe"; case .share: "qrcode"
        case .contact: "envelope.fill"; case .privacy: "hand.raised.fill"; case .about: "info.circle.fill"
        }
    }
    var color: Color {
        switch self {
        case .times, .khatma, .about: Madar.green
        case .iqama: Color(hex: 0xC8893A); case .sounds: Color(hex: 0xB0506A); case .adhkar: Color(hex: 0x7C6BD6); case .homeLayout: Color(hex: 0x4F7FB8)
        case .alerts: Color(hex: 0xD9534A); case .timer: Color(hex: 0xE08A2B); case .silence: Color(hex: 0x6A5BD0); case .mosques: Color(hex: 0x2F9C7A)
        case .reminders: Color(hex: 0xC8893A); case .companion: Color(hex: 0x2F7BD6); case .reading: Color(hex: 0x8A6BD1); case .appearance: Color(hex: 0x3A9BD6)
        case .widgets: Color(hex: 0x2F8F8F); case .lockScreen: Color(hex: 0x4F7FB8); case .dhikr: Color(hex: 0x7C6BD6); case .connections: Color(hex: 0x4E6A8A); case .language: Color(hex: 0x3C8D6A); case .share: Color(hex: 0xB0698A)
        case .contact: Color(hex: 0x2F7BD6); default: Color(hex: 0x7A7F87)
        }
    }
    private static let englishTexts = Bundle.main.path(forResource: "en", ofType: "lproj").flatMap { Bundle(path: $0) }
    static func english(_ key: String) -> String { englishTexts?.localizedString(forKey: key, value: "", table: nil) ?? "" }
    /// The words asked for, without "how do I" and "the": "كيف أوقف صوت الأذان" looks for the sound and the adhan.
    static func terms(_ query: String) -> [String] {
        let skip = Set(["كيف", "حساب", "اعرف", "اريد", "ابغى", "وين", "اين", "في", "من", "على", "الى", "عن", "ما", "هل", "اوقف", "ايقاف", "اطفي", "اطفئ", "تشغيل", "شغل", "تغيير", "غير", "اغير", "تعديل", "ضبط",
                        "لا", "لم", "مو", "مش", "ليش", "لماذا", "ليه", "يعمل", "يشتغل", "الجوال", "جوالي", "الهاتف", "هاتفي", "التلفون", "phone", "why", "not", "doesn", "won", "t", "work", "it",
                        "how", "do", "i", "to", "the", "a", "my", "turn", "off", "on", "change", "set", "stop", "is", "where", "of", "for"].map(NajwaFormat.searchKey))
        let all = query.split(whereSeparator: { $0.isWhitespace || $0.isPunctuation }).map { NajwaFormat.searchKey(String($0)) }, told = all.filter { !skip.contains($0) }
        return (told.isEmpty ? all : told)
            .map { w in ["وال", "بال", "ال"].first { w.hasPrefix($0) && w.count >= $0.count + 3 }.map { String(w.dropFirst($0.count)) } ?? w }.filter { $0.count >= 2 }
    }
    /// The word itself, or a verb without its first letter: "يصمت" finds "صمت".
    static func found(_ term: String, in text: String) -> Bool {
        text.contains(term) || term.count >= 4 && "يتنا".contains(term.first!) && text.contains(term.dropFirst())
    }
    var haystack: String { NajwaFormat.searchKey(([key] + words).flatMap { [T($0), Self.english($0)] }.joined(separator: " ") + " " + synonyms) }
    /// The setting inside the page that holds the words, to say why the page was found.
    func hit(_ terms: [String]) -> String? {
        guard !terms.isEmpty else { return nil }
        let title = NajwaFormat.searchKey(T(key))
        guard !terms.allSatisfy({ Self.found($0, in: title) }) else { return nil }
        return words.first { w in let k = NajwaFormat.searchKey(T(w) + " " + Self.english(w)); return terms.allSatisfy { Self.found($0, in: k) } }.map { T($0) }
    }
    /// Names that appear nowhere on the page itself. Never shown, only searched.
    var synonyms: String {
        switch self {
        case .timer: "فجر استيقاظ الجزيرة الديناميكية شاشة القفل نشاط مباشر عداد عد تنازلي منبه Dynamic Island Live Activity countdown lock screen StandBy alarm"
        case .alerts: "يؤذن يأذن لا يصل يوصل إشعارات اشعار اختبار تجربة جرس notifications test banner"
        case .times: "موقع مدينة توقيت صيفي حنفي تعديل الدقائق location GPS DST hanafi adjust"
        case .iqama: "ساعة ثابتة وقت ثابت وقت الإقامة مسجد fixed clock congregation"
        case .sounds: "مؤذن نغمة صوت muezzin ringtone audio"
        case .silence: "عدم الإزعاج تركيز صامت أتمتة تحكم تلقائي كتم رنين اختصار do not disturb focus mute automation shortcut"
        case .widgets: "ودجت ويدجت شفافية خلفية wallpaper transparent glass home screen"
        case .lockScreen: "شاشة القفل ودجت ويدجت تصميم خط تخصيص lock screen widget design font customize"
        case .dhikr: "ذكر عشوائي أدعية دعاء ودجت ويدجت شاشة القفل random dhikr dua lock screen widget"
        case .reading: "ليلي مظلم خط حجم تفسير حفظ مراجعة night dark font memorize"
        case .appearance: "تكبير الخط الأرقام العربية ليلي داكن مبسط كبار السن لون أرقام dark mode simple elderly color"
        case .adhkar: "ورد خط مسبحة سبحة dhikr beads font"
        case .data: "نسخة احتياطية حذف مسح نقل استعادة مجلد يومي icloud delete erase export import transfer daily"
        case .companion: "سجل قضاء حسنات هدف tracker streak"
        case .reminders: "سحور تراويح كهف صيام نوم قيام ramadan fasting kahf night"
        case .khatma: "ختمة ورد صفحات plan pages"
        case .mosques: "مساجد مسجد mosques"
        case .share: "مشاركة التطبيق share"
        case .connections: "سيري ساعة سيارة siri watch carplay"
        default: ""
        }
    }
    /// Words a search may use, besides the title.
    var words: [String] {
        switch self {
        case .times: ["settings.city", "settings.method", "settings.fajr_angle", "settings.isha_angle", "settings.high_latitude", "settings.asr", "offsets_title", "hijri_title", "elevation_title", "second_city_title", "extra_times_show"]
        case .alerts: ["alerts.adhan", "alerts.iqama", "alerts.friday", "pre_adhan_title", "alerts_status_title", "hide_details_ios", "time_sensitive_ios", "alert_picture_ios", "setup.notifications", "status_needs_ios"]
        case .iqama: ["alerts.iqama_times", "alerts.prayer_window", "jumuah_title", "mosque_title"]
        case .sounds: ["sound_title", "section_adhan", "fajr_adhan_title", "sound_custom_ios", "iqama_sound_ios"]
        case .adhkar: ["adhkar_title", "arabic_font_ios", "line_spacing_ios", "adhkar_autonext_ios", "tasbeeh_title", "haptics_ios", "tasbeeh_keep_awake"]
        case .homeLayout: ["man_title_ios", "en_home_today_times", "day_title", "dua_title", "extra_times_show"]
        case .silence: ["silence_prayers_ios", "silence_now_ios", "silence.button", "silence.shortcut_name", "silence_setup_ios", "silence.test", "silence_notify_title_ios", "settings.silence", "notify.silence_action", "silence_dnd_ios"]
        case .timer: ["alarm_title", "wake_alarm_ios", "timer_before_adhan", "timer_before_iqama"]
        case .reminders: ["ramadan_title", "last_ten_ios", "fasting_suhoor_ios", "fitr_reminder_ios", "memo_reminder_ios", "circle_reminder_ios", "suhoor_title", "kahf_reminder", "adhkar_reminders", "qiyam_reminder", "sleep_reminder_title", "weekly_setting_title", "wird_reminder_title", "fasting_reminders", "sunrise_reminder", "duha_reminder", "taraweeh_title", "after_prayer_card_title", "log_check_setting", "quiz_reminder_title"]
        case .companion: ["goal_title", "log_setting", "companion_focus", "day_hasanat_title", "qada_plan_title", "dua_setting", "haptics_ios"]
        case .appearance: ["simple_mode_ios", "accent_ios", "appearance.theme", "digits_title", "large_display_title", "appearance.hour24"]
        case .data: ["backup_title", "backup_restore_title", "backup_protect", "backup_android_ios", "backup_restore", "search_data_words_ios"]
        case .reading: ["tajweed_title", "mushaf_view", "mushaf_auto_title", "reading_colors_title", "mushaf_text_size", "mushaf_memorize", "line_spacing_ios", "read_dwell_ios"]
        case .widgets: ["widget_transparency_label", "widget_glass_header", "widget_day_settings"]
        case .khatma: ["day_wird_title"]
        case .connections: ["link_siri_title", "link_shortcuts_title", "link_focus_title", "link_control_title", "link_watch_title"]
        default: []
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var health = HealthModel()
    @State private var query = ""
    @Environment(\.scenePhase) private var phase
    @Environment(\.dynamicTypeSize) private var type

    /// What is used most. The rest is one step further, on the page it belongs to: sounds in the alerts, mosques in the iqama,
    /// the home order in the appearance, privacy, sharing and contact in About. The search finds every page.
    private static let groups: [(String, [SettingsPage])] = [
        ("group_prayer_ios", [.times, .iqama, .alerts, .timer, .reminders]),
        ("group_quran_ios", [.reading, .khatma, .adhkar, .companion]),
        ("group_look_ios", [.appearance, .widgets, .lockScreen, .dhikr, .connections, .language]),
        ("settings_group_more", [.data, .about]),
    ]

    private static let tools: [(String, String, HomeRoute, String)] = [
        ("qibla_title", "location.north.line.fill", .qibla, "قبلة بوصلة كعبة compass kaaba"),
        ("z22_title", "banknote.fill", .zakat, "زكاة حول نصاب ذهب hawl nisab gold"),
        ("log_title", "checklist", .log, "سجل صلاة قضاء صيام عذر log missed fasting"),
        ("tasbeeh_title", "hand.tap", .tasbeeh, "تسبيح سبحة ذكر dhikr counter"),
        ("timetable_title", "calendar", .timetable, "امساكية تقويم مواقيت calendar"),
        ("r20_title", "house.fill", .rawatib, "سنن رواتب نوافل sunnah"),
        ("man_title_ios", "figure.walk", .manasik, "حج عمرة مناسك طواف سعي hajj umrah tawaf"),
        ("day_hasanat_title", "sparkles", .hasanat, "حسنات اجر ثواب reward"),
    ]
    var body: some View {
        NavigationStack(path: $model.settingsPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if query.isEmpty {
                        HealthCard(health: health)
                        GlassEffectContainer(spacing: 10) {
                            let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
                            row {
                                quick("alerts.adhan", "bell.fill", model.prefs.adhanNotifications) { model.prefs.adhanNotifications.toggle(); ask(model.prefs.adhanNotifications) }
                                quick("alerts.iqama", "person.3.fill", model.prefs.iqamaNotifications) { model.prefs.iqamaNotifications.toggle(); ask(model.prefs.iqamaNotifications) }
                                quick("timer_title", "timer", model.prefs.timerAdhan || model.prefs.timerIqama) {
                                    let on = !(model.prefs.timerAdhan || model.prefs.timerIqama)
                                    model.prefs.timerAdhan = on; model.prefs.timerIqama = on
                                }
                            }
                        }
                        silenceCard
                        ForEach(Self.groups, id: \.0) { g in
                            Text(t: g.0).font(.title3.weight(.bold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader).padding(.top, 8)
                            rows(g.1)
                        }
                        Text(verbatim: T("brand_version", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") + (Locale.current.language.languageCode?.identifier == "ar" ? " · اللهم ارحم أبي" : ""))
                            .font(.footnote).foregroundStyle(Ui.secondary).frame(maxWidth: .infinity).padding(.top, 10)
                    } else {
                        let wanted = NajwaFormat.searchKey(query)
                        let terms = SettingsPage.terms(query)
                        let found = SettingsPage.allCases.filter { p in
                            if !terms.isEmpty, terms.allSatisfy({ t in SettingsPage.found(t, in: p.haystack) }) { return true }
                            // In the language shown, in English, or in other words people use for it.
                            return NajwaFormat.searchKey(p.synonyms).contains(wanted) || ([p.key] + p.words).contains { NajwaFormat.searchKey(T($0)).contains(wanted) || NajwaFormat.searchKey(SettingsPage.english($0)).contains(wanted) }
                        }
                        let tools = Self.tools.filter { k, _, _, other in NajwaFormat.searchKey(T(k)).contains(wanted) || NajwaFormat.searchKey(SettingsPage.english(k)).contains(wanted) || NajwaFormat.searchKey(other).contains(wanted) || !terms.isEmpty && terms.allSatisfy { t in SettingsPage.found(t, in: NajwaFormat.searchKey(T(k) + " " + SettingsPage.english(k) + " " + other)) } }
                        let quiz = QuizSearchRow.matches(wanted, terms), learn = LearnSearchRow.matches(wanted, terms)
                        if found.isEmpty && tools.isEmpty && !quiz && !learn { ContentUnavailableView(T("settings_search_none"), systemImage: "magnifyingglass") }
                        if !found.isEmpty { rows(found, terms) }
                        // A tool of the home page, opened from here.
                        ForEach(tools, id: \.0) { k, symbol, route, _ in
                            Button { query = ""; model.tab = .home; model.homePath = [route] } label: {
                                HStack(spacing: 14) {
                                    IconBadge(symbol: symbol, size: 34)
                                    Text(t: k).font(.body.weight(.medium)).foregroundStyle(Ui.text)
                                    Spacer(minLength: 4)
                                    chevron
                                }.padding(.horizontal, 14).padding(.vertical, 12).contentShape(Rectangle())
                                .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22, style: .continuous))
                            }.buttonStyle(.plain).accessibilityIdentifier("tool." + k)
                        }
                        if learn { LearnSearchRow { query = ""; model.open(.learn) } }
                        if quiz { QuizSearchRow { query = ""; model.open(.quiz) } }
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 30)
                .frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .background { BrandBackground() }
            .navigationTitle("tab.settings")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: T("settings_search"))
            .navigationDestination(for: SettingsPage.self) { SettingsPageView(page: $0) }
            .task(id: model.notificationsAllowed) { await model.refreshPermission(); await health.check(model.prefs) }
            .onChange(of: model.prefs) { _, p in Task { await health.check(p) } }
            // Back from iPhone's settings, where an issue may have been put right.
            .onChange(of: phase) { _, s in if s == .active { Task { await health.check(model.prefs) } } }
        }
    }
    /// Turning an alert on asks for the permission it needs.
    private func ask(_ on: Bool) { if on && !model.notificationsAllowed { Task { _ = await model.requestNotifications() } } }

    private func quick(_ key: String, _ symbol: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { action() }; Haptic.tap(model.prefs.haptics) } label: {
            VStack(spacing: 7) {
                Image(systemName: symbol).font(.title3).foregroundStyle(on ? Ui.mint : Ui.secondary).symbolEffect(.bounce, value: on)
                Text(t: key).font(.footnote.weight(.semibold)).foregroundStyle(Ui.text).lineLimit(1).minimumScaleFactor(0.6)
                Text(t: on ? "settings_on" : "settings_off").font(.caption2).foregroundStyle(Ui.secondary)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 14).padding(.horizontal, 6)
            .glassEffect(on ? .regular.tint(Madar.green.opacity(0.22)).interactive() : .regular.interactive(), in: .rect(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
    /// The phone's silence at prayer: its state in plain words, and one tap to its page.
    private var silenceCard: some View {
        let until = SilenceNote.until(model.now)
        return NavigationLink(value: SettingsPage.silence) {
            HStack(spacing: 14) {
                IconBadge(symbol: until != nil ? "moon.zzz.fill" : "moon.fill", color: SettingsPage.silence.color, size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(t: "silence_phone_ios").font(.headline).foregroundStyle(Ui.text)
                    Text(summary(.silence) ?? "").font(.footnote).foregroundStyle(Ui.secondary)
                }
                Spacer(minLength: 4)
                if PrayerSilence.ready || PrayerSilence.automationSeen { chevron } else {
                    Text(t: "silence_set_up_ios").font(.footnote.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 14).padding(.vertical, 8).background(SettingsPage.silence.color, in: Capsule())
                }
            }
            .multilineTextAlignment(.leading).padding(16).frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular.tint(SettingsPage.silence.color.opacity(0.14)).interactive(), in: .rect(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.plain).accessibilityIdentifier("page.silence")
    }
    private var chevron: some View { Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true) }

    private func rows(_ pages: [SettingsPage], _ terms: [String] = []) -> some View {
        VStack(spacing: 0) {
            ForEach(pages) { p in
                if p != pages.first { Divider().padding(.leading, 62) }
                if p == .language {
                    Button { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } } label: { row(p, terms) }.buttonStyle(.plain).accessibilityIdentifier("page." + p.rawValue)
                } else { NavigationLink(value: p) { row(p, terms) }.buttonStyle(.plain).accessibilityIdentifier("page." + p.rawValue) }
            }
        }
        .padding(.vertical, 4)
        .glassEffect(.regular, in: .rect(cornerRadius: 26, style: .continuous))
    }
    private func row(_ p: SettingsPage, _ terms: [String] = []) -> some View {
        HStack(spacing: 14) {
            IconBadge(symbol: p.symbol, color: p.color, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                Text(t: p.key).font(.body.weight(.medium)).foregroundStyle(Ui.text)
                if let hit = p.hit(terms) { Label(hit, systemImage: "arrow.turn.down.right").font(.caption).foregroundStyle(Ui.mint).flipsForRightToLeftLayoutDirection(true) }
                else if let s = summary(p)?.nonEmpty { Text(s).font(.caption).foregroundStyle(Ui.secondary).lineLimit(type.isAccessibilitySize ? nil : 1) }
            }
            Spacer(minLength: 4)
            // The language is chosen in iPhone's Settings: its arrow says it leaves Najwa.
            if p == .language { Image(systemName: "arrow.up.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true) } else { chevron }
        }
        .multilineTextAlignment(.leading).padding(.horizontal, 14).padding(.vertical, 11).frame(minHeight: 56).contentShape(Rectangle())
    }
    private func summary(_ p: SettingsPage) -> String? {
        let m = model.prefs
        switch p {
        case .times: return m.city.name + " · " + T("method." + m.method.rawValue)
        case .alerts: return [m.adhanNotifications ? T("system_adhan") : nil, m.iqamaNotifications ? T("system_iqama") : nil, m.fridayReminder ? T("prayer_jumuah") : nil].compactMap { $0 }.joined(separator: " · ").nonEmpty ?? T("settings_off")
        case .iqama: return Prayer.daily.map { p in m.iqamaClock[p].map { model.clock(minutes: $0) } ?? model.number(m.iqama(p)) }.joined(separator: " · ")
        case .sounds: return SoundName.text(m.adhanSound, m)
        case .reading: return T(m.mushafFlow ? "mushaf_reflow" : "mushaf_view_page") + (m.tajweed ? " · " + T("tajweed_title") : "")
        case .adhkar: return T(m.adhkarList ? "adhkar_view_list" : "adhkar_view_cards")
        case .widgets: return T("widget_transparency_display", 100 - m.widgetOpacity)
        case .lockScreen: return m.lockDesigns.isEmpty ? T("studio_row_ios") : T("studio_mine_count_ios", model.number(m.lockDesigns.count))
        case .dhikr: return T("dhikr_row_ios", model.number(min(m.dhikr.perDay, DhikrDeck.pool(m.dhikr).count)))
        case .homeLayout: return model.number(HomeBlock.allCases.filter { b in switch b { case .day: m.companion && m.companionSummary; case .extras: m.showExtraTimes; case .dua: m.dailyDua; default: !m.homeHidden.contains(b) } }.count) + " / " + model.number(HomeBlock.allCases.count)
        case .reminders: return T(m.anyReminder ? "settings_on" : "settings_off")
        case .timer: return m.timerAdhan || m.timerIqama ? T("timer_summary", model.number(m.timerAdhan ? m.timerAdhanLead : m.timerIqamaLead)) : m.wakeAlarm ? T("wake_alarm_ios") : m.alarmAdhan || m.alarmIqama ? T("alarm_title") : T("settings_off")
        case .silence:
            if let until = SilenceNote.until(model.now) { return T("silent_until_ios", model.time(until)) }
            if let paused = model.pausedText { return paused }
            if model.silenceRests { return T("excuse_day_ios") }
            return T(PrayerSilence.automationSeen || PrayerSilence.ready && PrayerSilence.lastAutomation == 0 ? "silence_card_ready_ios" : "silence_card_setup_ios")
        case .connections: return T("connections_row_ios")
        case .data: return T("data_row_ios")
        case .about: return T("about_row_ios")
        case .mosques: return m.mosque?.name
        case .companion: return T(m.companion ? "settings_on" : "settings_off")
        case .khatma: return T("mushaf_plan_pages", model.number(model.worship.goal(model.day)))
        case .appearance: return T(m.theme == .system ? "theme.system" : m.theme == .dark ? "theme.dark" : "theme.light")
        case .language: return Locale.current.localizedString(forLanguageCode: Locale.current.language.languageCode?.identifier ?? "")
        default: return nil
        }
    }
}

/// What iPhone does not allow, and the button that leads to its switch.
struct FixNote: View {
    let key: String
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t: key).font(.footnote).foregroundStyle(Ui.amber)
            Button(T("settings_fix")) { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }.buttonStyle(.glass).font(.footnote)
        }
    }
}

/// A link to a settings page from any stack.
struct PageLink<Label: View>: View {
    let page: SettingsPage
    let label: Label
    init(_ page: SettingsPage, @ViewBuilder label: () -> Label) { self.page = page; self.label = label() }
    var body: some View { NavigationLink { SettingsPageView(page: page) } label: { label }.accessibilityIdentifier("page." + page.rawValue) }
}

/// The page behind a settings tile, from wherever it is opened.
struct SettingsPageView: View {
    let page: SettingsPage
    var body: some View {
        // A title too long for the large bar would be cut off: it moves into the bar, whole.
        let mode: NavigationBarItem.TitleDisplayMode = T(page.key).count > 20 ? .inline : .automatic
        if page == .share { content.navigationBarTitleDisplayMode(mode) } else { content.readableForm().navigationBarTitleDisplayMode(mode) }
    }
    @ViewBuilder private var content: some View {
        switch page {
        case .times: CalculationView()
        case .alerts: AlertsView()
        case .timer: TimerSettingsView()
        case .silence: SilenceView()
        case .mosques: MosquesView()
        case .reminders: RemindersView()
        case .companion: CompanionView()
        case .khatma: PlanForm().navigationTitle(T("mushaf_plan_title"))
        case .reading: ReadingStyleSheet().navigationTitle(T("quran_settings_ios"))
        case .iqama: IqamaView()
        case .sounds: SoundsView()
        case .adhkar: AdhkarSettingsView()
        case .homeLayout: HomeLayoutView()
        case .appearance: AppearanceView()
        case .widgets: WidgetsView()
        case .lockScreen: LockStudioView().onAppear { Discover.shared.meet(.studio) }
        case .dhikr: DhikrPlanView().onAppear { Discover.shared.meet(.dhikr) }
        case .connections: ConnectionsView()
        case .data: BackupView()
        case .share: QRSheet(title: T("share_app_title"), text: T("share_app_text") + "\n" + NajwaLinks.share, url: NajwaLinks.share, note: T("share_app_summary"))
        case .contact: ContactView()
        case .privacy: InfoView(kind: .privacy)
        case .about: InfoView(kind: .about)
        case .language: EmptyView()
        }
    }
}

/// On a wide screen a form keeps to a readable column, its background and its scrolling still edge to edge.
private struct ReadableForm: ViewModifier {
    @State private var margin: CGFloat = 0
    func body(content: Content) -> some View {
        content.scrollContentBackground(.hidden).background(BrandBackground())
            .contentMargins(.horizontal, margin > 0 ? margin : nil, for: .scrollContent)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { margin = max(($0 - 720) / 2, 0) }
    }
}
extension View { func readableForm() -> some View { modifier(ReadableForm()) } }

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
                if demo == false {
                    if PrayerTimers.allowed { Text(t: "timer_failed_ios").font(.footnote).foregroundStyle(Ui.amber) } else { FixNote(key: "timer_off_system") }
                }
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
                Toggle(T("timer_sound_ios"), isOn: p.timerAlert)
            } footer: { Text(t: model.prefs.timerContinuous ? "timer_continuous_help" : "timer_separate_help") }
            Section(T("timer_prayers")) { PrayerChips(selection: p.timerPrayers) }
            Section {
                Toggle(isOn: alarm(p.alarmAdhan)) { Label(T("alarm_at_adhan"), systemImage: "alarm") }
                Toggle(isOn: alarm(p.alarmIqama)) { Label(T("alarm_at_iqama"), systemImage: "alarm.waves.left.and.right") }
                if model.prefs.alarmAdhan || model.prefs.alarmIqama { PrayerChips(selection: p.alarmPrayers) }
                if alarmDenied || model.prefs.alarmAdhan || model.prefs.alarmIqama { AlarmNote() }
            } header: { Text(t: "alarm_title") } footer: { Text(t: "alarm_help") }
            Section {
                Toggle(isOn: alarm(p.wakeAlarm)) { Label(T("wake_alarm_ios"), systemImage: "sunrise") }.accessibilityIdentifier("timer.wake")
                if model.prefs.wakeAlarm {
                    Picker(T("wake_before_ios"), selection: p.wakeBefore) { Text(Prayer.fajr.title).tag(Prayer.fajr); Text(Prayer.sunrise.title).tag(Prayer.sunrise) }
                    Stepper(value: p.wakeMinutes, in: 0...180, step: 5) { LabeledContent(T("wake_lead_ios"), value: T("minutes_ios", model.number(model.prefs.wakeMinutes))) }
                    AlarmNote()
                    if let at = wakeMoments(from: model.now, prefs: model.prefs).first { LabeledContent(T("wake_next_ios"), value: model.time(at)) }
                }
            } footer: { Text(t: "wake_help_ios") }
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
                Text(T("minutes_ios", model.number(value.wrappedValue))).font(.headline).foregroundStyle(Ui.mint).contentTransition(.numericText())
            }
            Slider(value: Binding(get: { Double(value.wrappedValue) }, set: { value.wrappedValue = Int($0.rounded()) }), in: Double(range.lowerBound)...Double(range.upperBound), step: 1)
            HStack(spacing: 8) {
                ForEach([3, 5, 10, 15], id: \.self) { n in
                    let on = value.wrappedValue == n
                    Button { value.wrappedValue = n } label: {
                        Text(model.number(n)).font(.subheadline.weight(on ? .semibold : .regular)).foregroundStyle(on ? .white : .primary).frame(maxWidth: .infinity, minHeight: 36)
                            .background(on ? AnyShapeStyle(Ui.solid) : AnyShapeStyle(Color.primary.opacity(0.07)), in: Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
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
/// Draws what is laid out for a full screen's width at that width, then makes it smaller to fit the row.
struct TrueWidth<Content: View>: View {
    let width: CGFloat
    @ViewBuilder let content: Content
    @State private var room: CGFloat = 0
    @State private var tall: CGFloat = 170
    var body: some View {
        let k = room > 0 ? min(1, room / width) : 1
        Color.clear.frame(height: tall * k).frame(maxWidth: .infinity)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room = $0 }
            .overlay(alignment: .top) {
                content.frame(width: max(width, room)).fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { tall = $0 }
                    .scaleEffect(k, anchor: .top)
            }
    }
}

struct IslandPreview: View {
    @EnvironmentObject private var model: AppModel
    let look: TimerLook
    var body: some View {
        let now = model.now
        let m = TimerModel(attributes: .init(prayer: "ASR", city: model.prefs.city.name, key: "preview", kind: .adhan, continuous: true, look: look, arabicDigits: NajwaFormat.arabicDigits(model.prefs.digits), accent: model.prefs.accent, hidden: model.prefs.hideDetails),
                           state: .init(adhan: now.addingTimeInterval(287), iqama: now.addingTimeInterval(1187), end: now.addingTimeInterval(2000), from: now.addingTimeInterval(-13)), stale: false)
        VStack(spacing: 14) {
            HStack(spacing: 0) {
                TimerCompact(model: m)
                Spacer().frame(width: 106)
                Text(NajwaFormat.render("4:47", model.prefs.digits)).font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit()).foregroundStyle(m.accent)
            }
            .padding(.horizontal, 12).frame(height: 37)
            .background(.black, in: Capsule())
            TrueWidth(width: 372) { TimerExpandedView(model: m).clipShape(RoundedRectangle(cornerRadius: 40, style: .continuous)) }
            TimerLockScreenView(model: m).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .frame(maxWidth: .infinity)
        .environment(\.colorScheme, .dark)
    }
}

struct PrayerChips: View {
    @Binding var selection: Set<Prayer>
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 6))
        row {
            ForEach(Prayer.daily, id: \.self) { p in
                let on = selection.contains(p)
                Button { selection.formSymmetricDifference([p]) } label: {
                    Text(p.title).font(.footnote.weight(on ? .semibold : .regular)).lineLimit(1).minimumScaleFactor(0.7).foregroundStyle(on ? .white : .primary).padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(on ? AnyShapeStyle(Color(hex: AccentStyle.current.light)) : AnyShapeStyle(Color.primary.opacity(0.07)), in: Capsule())
                }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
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
    @State private var askOffsets = false
    var body: some View {
        Form {
            Section("settings.city") {
                Button { showCity = true } label: { LabeledContent(model.prefs.city.name, value: model.prefs.city.zone) }.foregroundStyle(.primary)
                Button { location.locate() } label: { if location.busy { ProgressView() } else { Label(T("locate_my_location"), systemImage: "location") } }
                if location.servicesOff { Text(t: "locate_services_off_ios").font(.footnote).foregroundStyle(Ui.amber) } else if location.denied { FixNote(key: "locate_denied") }
                if location.failed { Text(t: "locate_unavailable").font(.footnote).foregroundStyle(Ui.amber) }
            }
            Section {
                Button { showSecond = true } label: { LabeledContent(T("second_city_title"), value: model.prefs.secondCity?.name ?? T("second_city_none")) }.foregroundStyle(.primary)
                if model.prefs.secondCity != nil { Button(T("second_city_remove"), role: .destructive) { model.prefs.secondCity = nil } }
            } footer: { Text(t: "second_city_help") }
            Section("settings.method") {
                Picker("settings.method", selection: $model.prefs.method) {
                    ForEach(NajwaCore.Method.allCases, id: \.self) { Text(T("method." + $0.rawValue)).tag($0) }
                }
                if let s = NajwaCore.Method.suggested(model.prefs.city.countryCode), s != model.prefs.method {
                    Button { model.prefs.method = s } label: { Label(T("method_suggested_ios", T("method." + s.rawValue)), systemImage: "wand.and.sparkles") }
                }
                if model.prefs.method == .custom {
                    Stepper(value: $model.prefs.customFajr, in: 1...30, step: 0.5) { LabeledContent("settings.fajr_angle", value: NajwaFormat.render("\(model.prefs.customFajr)°", model.prefs.digits)) }
                    Stepper(value: $model.prefs.customIsha, in: 1...30, step: 0.5) { LabeledContent("settings.isha_angle", value: NajwaFormat.render("\(model.prefs.customIsha)°", model.prefs.digits)) }
                }
                if model.prefs.method == .ummAlQura { Text(t: "method_note_interval").font(.footnote).foregroundStyle(Ui.secondary) }
                if model.prefs.method == .qatar { Text(t: "method_note_ninety_ios").font(.footnote).foregroundStyle(Ui.secondary) }
                if [.moonsighting, .dubai, .turkey, .singapore, .indonesia, .morocco, .tunisia, .malaysia].contains(model.prefs.method) {
                    Text(t: "method_note_adjusted").font(.footnote).foregroundStyle(Ui.secondary)
                    // The person's own minutes would be added on top of the method's.
                    if !model.prefs.offsets.isEmpty { Text(t: "offsets_over_ios").font(.footnote).foregroundStyle(Ui.amber); Button(T("offsets_reset")) { askOffsets = true } }
                }
                Picker("settings.asr", selection: $model.prefs.hanafi) { Text("asr.standard").tag(false); Text("asr.hanafi").tag(true) }
                Picker("settings.high_latitude", selection: $model.prefs.highLatitude) {
                    ForEach(HighLatitude.allCases, id: \.self) { Text(T("high." + $0.rawValue)).tag($0) }
                }
                // Only where the sun may stay up or down for days.
                if abs(model.prefs.city.latitude) > 60 || model.prefs.polarEstimate {
                    Toggle(isOn: $model.prefs.polarEstimate) { VStack(alignment: .leading, spacing: 2) { Text(t: "polar_title_ios"); Text(t: "polar_help_ios").font(.caption).foregroundStyle(Ui.secondary) } }
                }
            }
            Section {
                ForEach([Prayer.fajr, .sunrise, .dhuhr, .asr, .maghrib, .isha], id: \.self) { q in
                    Stepper(value: Binding(get: { model.prefs.offset(q) }, set: { model.prefs.offsets[q] = $0 == 0 ? nil : $0 }), in: -30...30) {
                        LabeledContent { Text(verbatim: signed(model.prefs.offset(q))) } label: { Text(q.title) }
                    }
                }
                if !model.prefs.offsets.isEmpty { Button(T("offsets_reset"), role: .destructive) { askOffsets = true } }
            } header: { Text(t: "offsets_title") } footer: { Text(t: "offsets_help") }
            Section {
                Stepper(value: $model.prefs.hijriOffset, in: -2...2) { LabeledContent(T("hijri_title"), value: signed(model.prefs.hijriOffset)) }
                Text(NajwaFormat.hijri(model.now, zone: model.prefs.city.timeZone, offset: model.prefs.hijriOffset, digits: model.prefs.digits)).font(.footnote).foregroundStyle(Ui.secondary)
                Text(t: "hijri_help").font(.footnote).foregroundStyle(Ui.secondary)
                Stepper(value: $model.prefs.elevation, in: 0...6000, step: 50) { LabeledContent(T("elevation_title"), value: model.prefs.elevation == 0 ? T("elevation_sea") : T("elevation_meters", model.prefs.elevation)) }
                Picker(T("elevation_title"), selection: $model.prefs.elevation) { ForEach([0, 250, 500, 1000, 1500, 2000], id: \.self) { Text($0 == 0 ? T("elevation_sea") : model.number($0)).tag($0) } }.pickerStyle(.segmented).labelsHidden()
                Text(t: "elevation_help").font(.footnote).foregroundStyle(Ui.secondary)
                Toggle(T("extra_times_show"), isOn: $model.prefs.showExtraTimes)
            }
        }
        .navigationTitle("settings.times")
        .confirmationDialog(T("offsets_reset"), isPresented: $askOffsets, titleVisibility: .visible) {
            Button(T("offsets_reset"), role: .destructive) { model.prefs.offsets = [:] }
        } message: { Text(Prayer.allCases.filter { model.prefs.offset($0) != 0 }.map { $0.name + " " + signed(model.prefs.offset($0)) }.joined(separator: " · ")) }
        .onChange(of: model.arrivals) { _, _ in showCity = false; showSecond = false }
        .sheet(isPresented: $showCity) { CityPickerView() }
        .sheet(isPresented: $showSecond) { CityPickerView(second: true) }
        .onChange(of: location.location) { _, l in
            guard let l, let catalog = model.catalog else { return }
            Task {
                let found = await Task.detached { catalog.nearest(latitude: l.coordinate.latitude, longitude: l.coordinate.longitude, zone: TimeZone.current.identifier) }.value
                if let found { model.chooseCity(found) }
            }
        }
    }
}

// MARK: Alerts

struct AlertsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var trial: String?
    var body: some View {
        Form {
            Section {
                AlertPreview()
                Toggle(T("alert_picture_ios"), isOn: $model.prefs.alertPicture)
            } header: { Text(t: "widget_preview_ios") } footer: { Text(t: "alert_card_help_ios") }
            Section {
                Toggle("alerts.adhan", isOn: $model.prefs.adhanNotifications)
                if model.prefs.adhanNotifications { PrayerChips(selection: $model.prefs.adhanPrayers) }
                PageLink(.sounds) { LabeledContent(T("sounds_page_ios"), value: SoundName.text(model.prefs.adhanSound, model.prefs)) }
                if model.prefs.adhanNotifications {
                    if model.prefs.adhanMuted(model.now) {
                        LabeledContent { Button(T("adhan_unmute_ios")) { model.prefs.adhanMutedUntil = 0 } } label: { Text(T("adhan_muted_ios", model.time(Date(timeIntervalSince1970: model.prefs.adhanMutedUntil)))).font(.footnote).foregroundStyle(Ui.amber) }
                    } else {
                        Menu {
                            Button(T("adhan_mute_next_ios")) { model.muteNext() }
                            Button(T("adhan_mute_day_ios")) { model.prefs.adhanMutedUntil = Date().timeIntervalSince1970 + 86_400 }
                        } label: { Label(T("adhan_mute_ios"), systemImage: "bell.zzz") }.accessibilityIdentifier("alerts.mute")
                    }
                }
            } header: { Text(t: "system_adhan") } footer: { Text(t: "row_hint_ios") }
            Section {
                Toggle(T("pre_adhan_title"), isOn: $model.prefs.preAdhanReminder)
                if model.prefs.preAdhanReminder {
                    Picker(T("timer_lead"), selection: $model.prefs.preAdhanMinutes) { ForEach(Array(Set([5, 10, 15, 20, 30, model.prefs.preAdhanMinutes])).sorted(), id: \.self) { Text(T("minutes_ios", model.number($0))).tag($0) } }
                }
            } footer: { Text(t: "pre_adhan_subtitle") }
            Section {
                Toggle("alerts.iqama", isOn: $model.prefs.iqamaNotifications)
                if model.prefs.iqamaNotifications { PrayerChips(selection: $model.prefs.iqamaPrayers) }
                PageLink(.iqama) { Text(t: "iqama_page_ios") }
            } header: { Text(t: "system_iqama") }
            Section {
                Toggle("alerts.friday", isOn: $model.prefs.fridayReminder)
                if model.prefs.fridayReminder {
                    Picker("alerts.friday_lead", selection: $model.prefs.fridayLeadMinutes) { ForEach(Array(Set([5, 15, 30, 45, 60, model.prefs.fridayLeadMinutes])).sorted(), id: \.self) { Text(T("minutes_ios", model.number($0))).tag($0) } }
                }
            } header: { Text(t: "prayer_jumuah") }
            Section {
                Toggle(isOn: $model.prefs.timeSensitive) { VStack(alignment: .leading, spacing: 2) { Text(t: "time_sensitive_ios"); Text(t: "time_sensitive_help_ios").font(.caption).foregroundStyle(Ui.secondary) } }
                Toggle(isOn: $model.prefs.hideDetails) { VStack(alignment: .leading, spacing: 2) { Text(t: "hide_details_ios"); Text(t: "hide_details_help_ios").font(.caption).foregroundStyle(Ui.secondary) } }
            } header: { Text(t: "lock_privacy_ios") }
            AlertStatusSection()
            Section {
                Button {
                    Task {
                        let prayer = await NotificationScheduler.trial(model.prefs)
                        // The timer of the same prayer as the alerts.
                        if let prayer, model.prefs.timerAdhan || model.prefs.timerIqama { _ = await PrayerTimers.demo(model.prefs, minutes: 0.5, prayer: prayer) }
                        trial = prayer != nil ? T("trial_scheduled_ios") : T("status_needs_ios")
                    }
                } label: { Label(T("trial_start"), systemImage: "play.circle.fill") }
                if let trial { Text(trial).font(.footnote).foregroundStyle(Ui.secondary) }
            } header: { Text(t: "trial_title") } footer: { Text(t: "trial_description_ios") }
            Section {} footer: { Text("alerts.footer") }
        }
        .navigationTitle("settings.alerts")
        .animation(.snappy, value: model.prefs)
        .onChange(of: model.prefs.adhanNotifications || model.prefs.iqamaNotifications || model.prefs.fridayReminder || model.prefs.preAdhanReminder) { _, on in
            if on && !model.notificationsAllowed { Task { _ = await model.requestNotifications() } }
        }
    }
}

/// The prayer alert as it arrives, and as it opens.
struct AlertPreview: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let p = model.prefs, e = model.days.flatMap(\.events).first { $0.prayer.isPrayer && $0.time > model.now } ?? PrayerEvent(prayer: .asr, time: model.now.addingTimeInterval(600))
        let card = AlertCardModel(prayer: e.prayer, adhan: e.time, prefs: p)
        let left: String = p.isJumuah(e) ? "" : T("alert_iqama_left_ios", model.number(p.iqama(e))) + " · "
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 9, style: .continuous).fill(p.accent.deepGradient).frame(width: 38, height: 38)
                    .overlay { NajwaMark().fill(p.accent.bright).frame(width: 14, height: 17) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(T("alert_adhan_title_ios", p.hideDetails ? T("intent_prayer") : card.name)).font(.subheadline.weight(.semibold))
                    if p.hideDetails { Text(t: "system_private_alert").font(.footnote) } else {
                        Text(momentsLine(card.adhan, card.iqama, p)).font(.footnote.weight(.semibold))
                        Text(left + p.city.name + " · " + card.hijri).font(.caption).foregroundStyle(Ui.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 4)
                if p.alertPicture && !p.hideDetails { Image(uiImage: AlertArt.image(e.prayer, iqama: false, accent: p.accent, side: 120)).resizable().frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous)) }
            }
            .padding(12)
            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            if !p.hideDetails { AlertCard(model: card, now: model.now).clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)) }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// When each iqama is, how long each prayer takes, and Friday.
struct IqamaView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let day = model.days.first { $0.date == CivilDate(model.now, in: model.prefs.city.timeZone) }
        Form {
            Section { Text(t: "iqama_intro_ios").font(.subheadline).foregroundStyle(Ui.secondary) }
            Section {
                ForEach(Prayer.daily, id: \.self) { p in
                    Stepper(value: Binding(get: { model.prefs.iqama(p) }, set: { model.prefs.iqamaMinutes[p] = $0; model.prefs.activeMosque = nil }), in: 1...120) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack { Text(p.title); Spacer(); Text(T("minutes_ios", model.number(model.prefs.iqama(p)))).foregroundStyle(Ui.mint).contentTransition(.numericText()) }
                            if let t = day?.time(p) { Text(T("system_adhan") + " " + model.time(t) + " · " + T("system_iqama") + " " + model.time(t.addingTimeInterval(Double(minutes(p, t)) * 60))).font(.caption).foregroundStyle(Ui.secondary) }
                        }
                    }
                    .disabled(model.prefs.iqamaClock[p] != nil)
                }
                PageLink(.mosques) { LabeledContent(T("mosque_title"), value: model.prefs.mosque?.name ?? "") }
                Button(T("defaults_ios")) { var d = model.prefs; d.iqamaMinutes = defaultIqamaMinutes; d.iqamaClock = [:]; d.activeMosque = nil; model.prefs = d }
            } header: { Text("alerts.iqama_times") } footer: { Text("alerts.iqama_footer") }
            Section {
                ForEach(Prayer.daily, id: \.self) { p in
                    Toggle(p.title, isOn: Binding(get: { model.prefs.iqamaClock[p] != nil }, set: { on in
                        var d = model.prefs
                        d.iqamaClock[p] = on ? suggested(p, day?.time(p)) : nil
                        d.activeMosque = nil
                        model.prefs = d
                    }))
                    if model.prefs.iqamaClock[p] != nil {
                        DatePicker(T("system_iqama"), selection: clock(p), displayedComponents: .hourAndMinute).environment(\.timeZone, model.prefs.city.timeZone)
                        if let t = day?.time(p), model.prefs.clockIqama(PrayerEvent(prayer: p, time: t)) == nil { Text(t: "iqama_clock_far_ios").font(.footnote).foregroundStyle(Ui.amber) }
                    }
                }
            } header: { Text(t: "iqama_clock_title_ios") } footer: { Text(t: "iqama_clock_help_ios") }
            Section {
                Toggle("appearance.iqama_countdown", isOn: $model.prefs.showIqamaCountdown)
            }
            Section {
                ForEach(Prayer.daily, id: \.self) { p in
                    // From today's own iqama, which a fixed hour may set.
                    let fixed = model.days.first { $0.date == model.day }?.events.first { $0.prayer == p }.flatMap { model.prefs.clockIqama($0) }
                    let least = (fixed ?? model.prefs.iqama(p)) + silenceAfterIqamaMinutes
                    Stepper(value: Binding(get: { max(model.prefs.prayerWindow(p), least) }, set: { model.prefs.prayerMinutes[p] = max($0, least) }), in: 5...120, step: 5) {
                        LabeledContent { Text(T("minutes_ios", model.number(max(model.prefs.prayerWindow(p), least)))) } label: { Text(p.title) }
                    }
                }
            } header: { Text("alerts.prayer_window") } footer: { Text("alerts.prayer_window_footer") }
            Section {
                Toggle(T("jumuah_title"), isOn: $model.prefs.jumuah)
                if model.prefs.jumuah {
                    Stepper(value: $model.prefs.fridaySilenceMinutes, in: 5...120, step: 5) { LabeledContent(T("prayer_jumuah"), value: T("minutes_ios", model.number(model.prefs.fridaySilenceMinutes))) }
                }
            } header: { Text(t: "prayer_jumuah") }
        }
        .navigationTitle(T("iqama_page_ios"))
    }
    /// Today's minutes; on Friday still those of an ordinary noon prayer.
    private func minutes(_ p: Prayer, _ adhan: Date) -> Int { model.prefs.clockIqama(PrayerEvent(prayer: p, time: adhan)) ?? model.prefs.iqama(p) }
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = model.prefs.city.timeZone; return c }
    /// The iqama of today, at the next five minutes.
    private func suggested(_ p: Prayer, _ adhan: Date?) -> Int {
        guard let adhan else { return 720 }
        let t = calendar.dateComponents([.hour, .minute], from: adhan.addingTimeInterval(Double(model.prefs.iqama(p)) * 60))
        return (((t.hour ?? 0) * 60 + (t.minute ?? 0) + 4) / 5 * 5) % 1440
    }
    private func clock(_ p: Prayer) -> Binding<Date> {
        Binding(get: {
            let m = model.prefs.iqamaClock[p] ?? 720
            return calendar.date(bySettingHour: m / 60, minute: m % 60, second: 0, of: model.now) ?? model.now
        }, set: { d in
            let t = calendar.dateComponents([.hour, .minute], from: d)
            model.prefs.iqamaClock[p] = (t.hour ?? 0) * 60 + (t.minute ?? 0)
        })
    }
}

enum SoundName {
    static func text(_ s: AdhanSound, _ p: Preferences) -> String {
        switch s {
        case .adhan1: T("sound_adhan_1"); case .adhan2: T("sound_adhan_2"); case .system: T("sound_system_ios"); case .none: T("sound_none_ios")
        case .custom: p.customSoundName.isEmpty ? T("sound_custom_ios") : p.customSoundName
        }
    }
}

/// The adhan for every prayer, the person's own file, and the iqama.
struct SoundsView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var preview = AdhanPreview()
    @State private var importing = false
    @State private var problem: String?
    @State private var busy = false
    private var choices: [AdhanSound] { [.adhan1, .adhan2] + (AdhanFiles.hasCustom ? [.custom] : []) + [.system, .none] }
    var body: some View {
        Form {
            Section {
                row(T("sound_all_ios"), $model.prefs.adhanSound)
            } header: { Text(t: "section_adhan") } footer: { Text(t: "sound_help_ios") }
            Section {
                ForEach(Prayer.daily, id: \.self) { p in
                    HStack {
                        Picker(p.name, selection: Binding<AdhanSound?>(get: { model.prefs.soundFor[p.rawValue] ?? (p == .fajr && model.prefs.fajrOwnSound ? model.prefs.fajrSound : nil) }, set: { v in
                            if p == .fajr { model.prefs.fajrOwnSound = false }
                            model.prefs.soundFor[p.rawValue] = v
                        })) {
                            Text(t: "sound_same_ios").tag(AdhanSound?.none)
                            ForEach(choices, id: \.self) { Text(SoundName.text($0, model.prefs)).tag(AdhanSound?.some($0)) }
                        }
                        play(model.prefs.sound(p))
                    }
                }
            } header: { Text(t: "sound_each_ios") }
            Section {
                Button { importing = true } label: { if busy { ProgressView() } else { Label(T(AdhanFiles.hasCustom ? "sound_change_ios" : "sound_import_ios"), systemImage: "square.and.arrow.down") } }.disabled(busy)
                if AdhanFiles.hasCustom {
                    HStack { Label(SoundName.text(.custom, model.prefs), systemImage: "waveform"); Spacer(); play(.custom) }
                    Button(T("sound_remove_ios"), role: .destructive) { remove() }
                }
                if let problem { Text(problem).font(.footnote).foregroundStyle(Ui.amber) }
            } header: { Text(t: "sound_custom_ios") } footer: { Text(t: "sound_custom_help_ios") }
            Section { row(T("iqama_sound_ios"), $model.prefs.iqamaSound) } header: { Text(t: "system_iqama") }
            Section { PageLink(.timer) { Label(T("alarm_title"), systemImage: "alarm") } } footer: { Text(t: "alarm_help") }
        }
        .navigationTitle(T("sounds_page_ios"))
        .onDisappear { preview.stop() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.audio]) { r in
            guard case .success(let url) = r else { return }
            preview.stop()
            busy = true
            Task {
                let result = await Task.detached { Result { try AdhanFiles.importFile(url) } }.value
                busy = false
                switch result {
                case .success:
                    problem = nil
                    model.prefs.customSoundName = String(url.deletingPathExtension().lastPathComponent.prefix(40))
                    model.prefs.adhanSound = .custom
                case .failure(let e): problem = T(e as? AdhanFiles.Failure == .tooBig ? "sound_too_big_ios" : "sound_unreadable_ios")
                }
            }
        }
    }
    private func row(_ title: String, _ value: Binding<AdhanSound>) -> some View {
        HStack {
            Picker(title, selection: value) { ForEach(choices, id: \.self) { Text(SoundName.text($0, model.prefs)).tag($0) } }
            play(value.wrappedValue)
        }
    }
    @ViewBuilder private func play(_ s: AdhanSound) -> some View {
        if [.adhan1, .adhan2, .custom].contains(s) {
            Button { preview.toggle(s) } label: { Image(systemName: preview.playing == s ? "stop.circle.fill" : "play.circle.fill").font(.title3) }.buttonStyle(.borderless).accessibilityLabel(T("sound_play_ios"))
        }
    }
    private func remove() {
        preview.stop()
        AdhanFiles.removeCustom()
        model.prefs = AdhanFiles.heal(model.prefs)
    }
}

/// Adhkar and tasbeeh: how they look and how they behave, with a live sample.
struct AdhkarSettingsView: View {
    @State private var again: AdhkarCategory?
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let palette = ReadingPalette.resolve(model.prefs, scheme)
        Form {
            Section {
                DhikrFont.text(Adhkar.morning.dropFirst().first?.text ?? Adhkar.kursi, model.prefs.arabicFont, 24 * model.prefs.adhkarScale)
                    .lineSpacing(11 * model.prefs.adhkarScale * model.prefs.adhkarSpacing).multilineTextAlignment(.center)
                    .foregroundStyle(model.prefs.adhkarColors ? Color(palette.ink) : .primary)
                    .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity, maxHeight: 210).padding(.vertical, 8)
                    .listRowBackground(model.prefs.adhkarColors ? Color(palette.page) : nil)
            } header: { Text(t: "widget_preview_ios") }
            Section {
                Picker(T("arabic_font_ios"), selection: $model.prefs.arabicFont) {
                    ForEach(ArabicFont.allCases, id: \.self) { f in Text(T("font_" + f.rawValue.lowercased())).tag(f) }
                }
                VStack(alignment: .leading) {
                    LabeledContent(T("mushaf_text_size"), value: NajwaFormat.render("\(Int((model.prefs.adhkarScale * 100).rounded()))%", model.prefs.digits))
                    HStack { Image(systemName: "textformat.size.smaller"); Slider(value: $model.prefs.adhkarScale, in: 0.7...2.2, step: 0.05).accessibilityIdentifier("adhkar.size"); Image(systemName: "textformat.size.larger") }
                }
                VStack(alignment: .leading) {
                    Text(t: "line_spacing_ios")
                    HStack { Image(systemName: "arrow.down.and.line.horizontal.and.arrow.up"); Slider(value: $model.prefs.adhkarSpacing, in: 0.3...2.4, step: 0.1); Image(systemName: "arrow.up.and.line.horizontal.and.arrow.down") }
                }
                Toggle(isOn: $model.prefs.adhkarColors) { VStack(alignment: .leading, spacing: 2) { Text(t: "adhkar_colors_ios"); Text(t: "adhkar_colors_help_ios").font(.caption).foregroundStyle(Ui.secondary) } }
                if model.prefs.adhkarColors { PageLink(.reading) { Text(t: "quran_settings_ios") } }
            } header: { Text(t: "font_header_ios") }
            Section {
                Picker(T("mushaf_view"), selection: $model.prefs.adhkarList) {
                    Text(t: "adhkar_view_cards").tag(false)
                    Text(t: "adhkar_view_list").tag(true)
                }.pickerStyle(.segmented)
                Toggle(T("adhkar_autonext_ios"), isOn: $model.prefs.adhkarAutoNext)
                Toggle(T("adhkar_source_ios"), isOn: $model.prefs.adhkarSource)
                Toggle(isOn: $model.prefs.companionFocus) { VStack(alignment: .leading, spacing: 2) { Text(t: "companion_focus"); Text(t: "companion_focus_help").font(.caption).foregroundStyle(Ui.secondary) } }
                Toggle(T("haptics_ios"), isOn: $model.prefs.haptics)
                Toggle(T("tasbeeh_title") + " · " + T("tasbeeh_haptics"), isOn: $model.prefs.tasbeehHaptics)
                Toggle(T("tasbeeh_keep_awake"), isOn: $model.prefs.adhkarAwake)
            } header: { Text(t: "adhkar_behaviour_ios") }
            Section {
                ForEach(AdhkarCategory.allCases) { c in
                    HStack {
                        Label(T(c.titleKey), systemImage: c.symbol)
                        Spacer()
                        Button(T("restart_confirm")) { again = c }.font(.footnote).buttonStyle(.bordered).disabled(model.worship.done(c, model.day) == 0)
                    }
                }
            } header: { Text(t: "adhkar_title") } footer: { Text(t: "restart_confirm_text") }
            .confirmationDialog(T("restart_confirm"), isPresented: Binding(get: { again != nil }, set: { if !$0 { again = nil } }), titleVisibility: .visible, presenting: again) { c in
                Button(T("restart_confirm")) { let d = model.day; model.record { $0.restart(c, d) } }
            } message: { c in Text(T(c.titleKey) + " · " + T("restart_confirm_text")) }
            Section { PageLink(.reminders) { Text(t: "adhkar_reminders") } }
        }
        .navigationTitle(T("adhkar_settings_ios"))
    }
}

/// What home shows, and in which order.
struct HomeLayoutView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        List {
            if model.prefs.simpleMode { Section { Label(T("home_layout_simple_ios"), systemImage: "info.circle").font(.subheadline).foregroundStyle(Ui.amber) } }
            Section {
                ForEach(model.prefs.homeBlocks, id: \.self) { b in
                    HStack {
                        Image(systemName: symbol(b)).foregroundStyle(Ui.mint).frame(width: 28)
                        Toggle(isOn: shown(b)) { VStack(alignment: .leading, spacing: 2) { Text(t: key(b)); if let h = waits(b) { Text(t: h).font(.caption).foregroundStyle(Ui.amber) } else if let h = help(b) { Text(t: h).font(.caption).foregroundStyle(Ui.secondary) } } }
                    }
                }
                .onMove { from, to in var o = model.prefs.homeBlocks; o.move(fromOffsets: from, toOffset: to); model.prefs.homeOrder = o }
            } footer: { Text(t: "q19_home_customize_help") }
            if !Manasik.approved {
                Section { Toggle(isOn: $model.prefs.manasikTrial) { VStack(alignment: .leading, spacing: 2) { Text(t: "man_trial_ios"); Text(t: "man_trial_help_ios").font(.caption).foregroundStyle(Ui.secondary) } } }
            }
            Section { Button(T("home_layout_reset_ios")) { var p = model.prefs; p.homeOrder = HomeBlock.allCases; p.homeHidden = []; p.companion = true; p.companionSummary = true; p.dailyDua = true; model.prefs = p } }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle(T("home_layout_ios"))
    }
    /// Parts with a setting of their own follow it.
    private func shown(_ b: HomeBlock) -> Binding<Bool> {
        switch b {
        case .day: Binding(get: { model.prefs.companion && model.prefs.companionSummary }, set: { on in if on { model.prefs.companion = true }; model.prefs.companionSummary = on })
        case .extras: $model.prefs.showExtraTimes
        case .dua: $model.prefs.dailyDua
        default: Binding(get: { !model.prefs.homeHidden.contains(b) }, set: { on in if on { model.prefs.homeHidden.remove(b) } else { model.prefs.homeHidden.insert(b) } })
        }
    }
    private func key(_ b: HomeBlock) -> String {
        switch b { case .tools: "home_tools_ios"; case .manasik: "man_title_ios"; case .ramadan: "ramadan_title"; case .kahf: "kahf_card_title"; case .day: "day_title"; case .times: "en_home_today_times"; case .extras: "extra_times_title"; case .second: "second_city_title"; case .dua: "dua_title"; case .rawatib: "r20_title"; case .quiz: "quiz_daily_title_ios" }
    }
    /// Turned on, yet nothing to show until something else is set: said here, instead of an empty place on home.
    private func waits(_ b: HomeBlock) -> String? {
        guard shown(b).wrappedValue else { return nil }
        return switch b {
        case .second where model.prefs.secondCity == nil: "home_wait_second_ios"
        case .ramadan where !model.prefs.ramadanMode: "home_wait_ramadan_ios"
        case .rawatib where !model.prefs.prayerLog: "home_wait_log_ios"
        default: nil
        }
    }
    private func help(_ b: HomeBlock) -> String? { switch b { case .day: "companion_summary_help"; case .ramadan: "ramadan_mode_help"; case .second: "second_city_help"; default: nil } }
    private func symbol(_ b: HomeBlock) -> String {
        switch b { case .tools: "square.grid.2x2"; case .manasik: "figure.walk"; case .ramadan: "moon.stars"; case .kahf: "book.pages"; case .day: "checklist"; case .times: "clock"; case .extras: "sparkles"; case .second: "globe"; case .dua: "text.quote"; case .rawatib: "house.fill"; case .quiz: "trophy" }
    }
}

extension String { var nonEmpty: String? { isEmpty ? nil : self } }

// MARK: Silence

/// The phone's silence at prayer, in three steps a first-time user can follow: add the shortcut, make it start
/// with every adhan, try it. Each step shows a check once Najwa has seen it work, so nobody wonders whether it is set.
struct SilenceView: View {
    @EnvironmentObject private var model: AppModel
    @State private var trial: String?
    var body: some View {
        let ready = PrayerSilence.ready, auto = PrayerSilence.automationSeen, rests = model.silenceRests && auto, paused = model.prefs.silencePaused(model.now) || rests
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: paused ? "pause.circle.fill" : auto ? "checkmark.seal.fill" : ready ? "moon.zzz.fill" : "moon.fill").font(.title).foregroundStyle(.white).frame(width: 58, height: 58)
                        .background(LinearGradient(colors: auto && !paused ? [Color(hex: 0x3EB28C), Color(hex: 0x126D53)] : [Color(hex: 0x8F7BE8), Color(hex: 0x4B3DA6)], startPoint: .top, endPoint: .bottom), in: Circle())
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        let stale = PrayerSilence.automationStale
                        Text(SilenceNote.until(model.now).map { T("silent_until_ios", model.time($0)) } ?? (paused ? model.pausedText : nil) ?? T(rests ? "silence_rests_excused_ios" : auto ? "silence_auto_on_ios" : stale ? (PrayerSilence.otherLanguage ? "silence_language_ios" : PrayerSilence.missed ? "silence_missed_ios" : "silence_stale_ios") : ready ? "silence_ready_ios" : "silence_setup_ios")).font(.headline)
                        Text(t: rests ? "silence_rests_excused_help_ios" : paused ? "silence_pause_help_ios" : auto ? "silence_auto_on_help_ios" : stale ? (PrayerSilence.otherLanguage ? "silence_language_help_ios" : PrayerSilence.linkedByHand ? "silence_missed_manual_ios" : PrayerSilence.missed ? "silence_missed_help_ios" : "silence_stale_help_ios") : ready ? "silence_ready_short_ios" : "silence_setup_help_ios").font(.footnote).foregroundStyle(Ui.secondary)
                        // When it last silenced by itself, for whoever wonders whether it still does.
                        if PrayerSilence.lastAutomation > 0 {
                            let last = Date(timeIntervalSince1970: PrayerSilence.lastAutomation)
                            Text(T("silence_last_ios", last.formatted(.relative(presentation: .named)))).font(.caption).foregroundStyle(Ui.secondary)
                        }
                    }
                }
                .padding(.vertical, 6)
                // Silent now: ended early, or a little longer.
                if let until = SilenceNote.until(model.now) {
                    Button { PrayerSilence.end(model.prefs) } label: { Label(T("silence_end_now_ios"), systemImage: "speaker.wave.2.fill") }
                    Button { PrayerSilence.run(model.prefs, minutes: max(Int((until.timeIntervalSince(Date()) / 60).rounded(.up)), 0) + 10) } label: { Label(T("silence_ten_more_ios"), systemImage: "plus.circle") }
                }
            }
            // Set up already: silencing now is what the page is mostly opened for.
            if ready || auto { silenceNow }
            // The Silence button and the automation both answer the adhan alert: a prayer without one is never silenced.
            let unheard = Prayer.daily.filter { model.prefs.silencePrayers.contains($0) && !(model.prefs.adhanNotifications && model.prefs.adhanPrayers.contains($0)) }
            if !unheard.isEmpty {
                Section {
                    Label(T("silence_needs_adhan_ios", unheard.map(\.name).joined(separator: T("list_separator_ios"))), systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline).foregroundStyle(Ui.amber)
                    Button {
                        model.prefs.adhanNotifications = true
                        model.prefs.adhanPrayers.formUnion(unheard)
                    } label: { Label(T("silence_turn_on_adhan_ios"), systemImage: "bell.badge.fill") }
                }
            }
            // iOS 27: one shortcut, added in one tap, starts with every adhan and runs by name for "Silence now".
            if #available(iOS 27, *), PrayerSilence.adhanFile != nil {
                SilenceOneTap()
            } else {
                Section {
                    // 1 · The shortcut, in one tap.
                    SilenceStage(1, T("silence_stage1_ios"), done: ready) {
                        if !ready, PrayerSilence.canAdd {
                            AddSilenceButton()
                            Text(t: PrayerSilence.usesLink ? "silence_first2_ios" : "silence_file_help_ios").font(.footnote).foregroundStyle(Ui.secondary)
                        }
                        Button { PrayerSilence.run(model.prefs, minutes: 1) } label: { Label("silence.test", systemImage: "play.circle").frame(maxWidth: .infinity).padding(.vertical, 4) }.buttonStyle(.glass)
                    }
                    // 2 · With every adhan, by itself.
                    SilenceStage(2, T("silence_stage2_ios"), done: auto) {
                        if !auto, #available(iOS 27, *) { SilenceLinkAdhan() }
                        NavigationLink { SilenceAutoView() } label: { two(auto ? "silence_notify_title_ios" : "silence_more_ways_ios", "silence_by_itself_help_ios") }
                    }
                    // 3 · Seen working, in a minute and a half.
                    SilenceStage(3, T("silence_stage3_ios"), done: false) {
                        Button {
                            Task {
                                let prayer = await NotificationScheduler.trial(model.prefs)
                                if let prayer, model.prefs.timerAdhan || model.prefs.timerIqama { _ = await PrayerTimers.demo(model.prefs, minutes: 0.5, prayer: prayer) }
                                trial = prayer != nil ? T("silence_trial_sent_ios") : T("status_needs_ios")
                            }
                        } label: { Label(T("trial_start"), systemImage: "bell.and.waves.left.and.right").frame(maxWidth: .infinity).padding(.vertical, 4) }.buttonStyle(.glass)
                        if let trial { Text(trial).font(.footnote).foregroundStyle(Ui.secondary) }
                    }
                } header: { Text(t: "silence_steps_ios") }
                .listRowSeparator(.hidden)
            }
            if !ready && !PrayerSilence.canAdd { SilenceByHand() }
            Section {
                PrayerChips(selection: $model.prefs.silencePrayers)
                let today = model.days.first { $0.date == CivilDate(model.now, in: model.prefs.city.timeZone) }
                ForEach((today?.prayers ?? []).filter { model.prefs.silencePrayers.contains($0.prayer) }, id: \.prayer) { e in
                    LabeledContent(model.prefs.prayerName(e), value: model.time(e.time) + " – " + model.time(e.time.addingTimeInterval(Double(model.prefs.silence(e)) * 60)))
                }
                PageLink(.iqama) { Text("alerts.prayer_window") }
                if model.prefs.ramadanMode, model.prefs.silencePrayers.contains(.isha) {
                    Toggle(isOn: $model.prefs.taraweehSilence) { two("silence_taraweeh_ios", "silence_taraweeh_help_ios") }
                    if model.prefs.taraweehSilence {
                        Stepper(value: $model.prefs.taraweehSilenceMinutes, in: 30...240, step: 10) { LabeledContent(T("silence_taraweeh_length_ios"), value: T("minutes_ios", model.number(model.prefs.taraweehSilenceMinutes))) }
                    }
                }
            } header: { Text(t: "silence_prayers_ios") } footer: { Text(t: "silence_follows_adhan_ios") }
            Section {
                if model.prefs.silencePaused(model.now) {
                    let end = Date(timeIntervalSince1970: model.prefs.silencePausedUntil)
                    LabeledContent(T("silence_paused_ios"), value: NajwaFormat.weekdayDate(end, zone: model.prefs.city.timeZone, digits: model.prefs.digits) + " · " + model.time(end))
                    Button { model.prefs.silencePausedUntil = 0 } label: { Label(T("silence_resume_ios"), systemImage: "play.fill") }
                } else {
                    Menu {
                        ForEach([1, 3, 7, 30], id: \.self) { d in Button(T("silence_pause_days_ios", model.number(d))) { model.prefs.silencePausedUntil = Date().timeIntervalSince1970 + Double(d) * 86_400 } }
                    } label: { Label(T("silence_pause_ios"), systemImage: "pause.circle") }
                }
                if model.prefs.prayerLog { Toggle(isOn: $model.prefs.silenceRestsExcused) { two("silence_rests_excused_ios", "silence_rests_excused_help_ios") }.accessibilityIdentifier("silence.excused") }
            } footer: { Text(t: "silence_pause_help_ios") }
            Section {
                Toggle(isOn: $model.prefs.silenceButton) { two("silence_by_button_ios", "silence_by_button_help_ios") }
            } header: { Text(t: "silence_when_ios") } footer: { Text(t: "silence_when_help_ios") }
            if !(ready || auto) { silenceNow }
            Section { NavigationLink { SilenceMoreView() } label: { two("silence_more_ios", "silence_more_help_ios") } }
        }
        .navigationTitle(T("silence_phone_ios"))
        // Opened from the home page too: a title too long for the large bar moves into the bar, whole.
        .navigationBarTitleDisplayMode(T("silence_phone_ios").count > 20 ? .inline : .automatic)
    }
    private var silenceNow: some View {
        Section {
            HStack(spacing: 8) { ForEach([15, 30, 60], id: \.self) { m in Button(T("minutes_ios", model.number(m))) { PrayerSilence.run(model.prefs, minutes: m) }.buttonStyle(.bordered).frame(maxWidth: .infinity) } }
        } header: { Text(t: "silence_now_ios") } footer: { Text(T("silence_now_help_ios", model.prefs.silenceShortcutName) + " " + T("silence_allow_ios")) }
    }
    private func two(_ title: String, _ help: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(t: title); Text(t: help).font(.caption).foregroundStyle(Ui.secondary) }
    }
}

/// The one button: Shortcuts receives Najwa's adhan automation, the silence inside it. From then on "Silence now" and
/// the alert's Silence button run this same shortcut by name.
@available(iOS 27, *)
struct OneTapSilenceButton: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        if let file = PrayerSilence.adhanFile {
            ShareLink(item: file) {
                Label { Text(t: "silence_one_tap_ios") } icon: { Image(systemName: "moon.zzz.fill").foregroundStyle(.white) }
                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
            }
            .prominent().accessibilityIdentifier("silence.onetap")
            .simultaneousGesture(TapGesture().onEnded { SettingsStore.defaults.set(Date().timeIntervalSince1970, forKey: PrayerSilence.offeredNameKey) })
        }
    }
}

/// The whole setup in one button: Najwa hands Shortcuts its adhan automation (trigger and silence together), the
/// person taps "Add Shortcut", and a trial adhan shows it working, seen by Najwa itself rather than taken on trust.
@available(iOS 27, *)
private struct SilenceOneTap: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var phase
    @State private var trialAt: Double?
    @State private var outcome = Outcome.none
    enum Outcome { case none, waiting, works, failed, noAlerts }
    var body: some View {
        let working = PrayerSilence.automationSeen
        Section {
            // Shown again when a trial fails: the automation may have been deleted, or its switch left off.
            if !working || outcome == .failed || PrayerSilence.lost, PrayerSilence.adhanFile != nil {
                OneTapSilenceButton()
                VStack(alignment: .leading, spacing: 6) {
                    SilenceStep(1, T("silence_hint1_ios"))
                    SilenceStep(2, T("silence_hint2_ios"))
                    SilenceStep(3, T("silence_hint3_ios"))
                    SilenceStep(4, T("silence_hint4_ios"))
                    // iPhone adds the automation switched off: its switch is one tap away.
                    Link(destination: URL(string: "shortcuts://")!) { Label(T("silence_open_automation_ios"), systemImage: "switch.2") }.buttonStyle(.borderless)
                        .font(.subheadline.weight(.semibold)).padding(.top, 2)
                }
            }
            Button { trial() } label: {
                Label(T(working ? "silence_try_again_ios" : "silence_try_ios"), systemImage: "bell.and.waves.left.and.right").frame(maxWidth: .infinity).padding(.vertical, 4)
            }
            .buttonStyle(.glass).disabled(outcome == .waiting).accessibilityIdentifier("silence.try")
            switch outcome {
            case .none: EmptyView()
            case .waiting: Label { Text(t: "silence_waiting_ios") } icon: { ProgressView() }.font(.footnote).foregroundStyle(Ui.secondary)
            case .works: Label(T("silence_works_ios"), systemImage: "checkmark.seal.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).accessibilityIdentifier("silence.works")
            case .failed:
                VStack(alignment: .leading, spacing: 8) {
                    Label(T("silence_failed_ios"), systemImage: "exclamationmark.triangle.fill").font(.footnote).foregroundStyle(Ui.amber)
                    Link(destination: URL(string: "shortcuts://")!) { Label(T("silence_open_shortcuts"), systemImage: "square.2.layers.3d") }.buttonStyle(.borderless).font(.footnote)
                }
            case .noAlerts: Label(T("status_needs_ios"), systemImage: "bell.slash.fill").font(.footnote).foregroundStyle(Ui.amber)
            }
        } header: { Text(t: working ? "silence_works_header_ios" : "silence_one_tap_header_ios") } footer: { Text(t: "silence_one_tap_help_ios") }
        .listRowSeparator(.hidden)
        // The trial adhan answered by the automation: Najwa's own step writes the time it ran.
        .task(id: trialAt) {
            guard let at = trialAt else { return }
            while !Task.isCancelled, Date().timeIntervalSince1970 - at < 100 {
                if PrayerSilence.lastAutomation >= at { outcome = .works; return }
                try? await Task.sleep(for: .seconds(2))
            }
            if !Task.isCancelled { outcome = PrayerSilence.lastAutomation >= at ? .works : .failed }
        }
        .onChange(of: phase) { _, p in
            guard p == .active, let at = trialAt, outcome == .waiting || outcome == .failed else { return }
            if PrayerSilence.lastAutomation >= at { outcome = .works }
        }
    }
    private func trial() {
        Task {
            let at = Date().timeIntervalSince1970
            let prayer = await NotificationScheduler.trial(model.prefs)
            guard prayer != nil else { outcome = .noAlerts; return }
            if model.prefs.timerAdhan || model.prefs.timerIqama { _ = await PrayerTimers.demo(model.prefs, minutes: 0.5, prayer: prayer!) }
            outcome = .waiting
            if PrayerSilence.missed { SettingsStore.defaults.set(at, forKey: PrayerSilence.missedAtKey) }
            SettingsStore.defaults.set(at, forKey: PrayerSilence.trialAtKey)
            trialAt = at
        }
    }
}

/// One step of the silence setup: its number, or a check once it works, and what it needs.
private struct SilenceStage<Content: View>: View {
    @EnvironmentObject private var model: AppModel
    let number: Int, title: String, done: Bool
    let content: Content
    init(_ number: Int, _ title: String, done: Bool, @ViewBuilder content: () -> Content) { self.number = number; self.title = title; self.done = done; self.content = content() }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(done ? Madar.green : Ui.solid)
                    if done { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(.white) } else { Text(model.number(number)).font(.caption.bold()).foregroundStyle(.white) }
                }
                .frame(width: 26, height: 26).accessibilityHidden(true)
                Text(title).font(.headline).foregroundStyle(done ? Ui.secondary : Ui.text)
                Spacer(minLength: 0)
                if done { Text(t: "silence_step_done_ios").font(.caption.weight(.semibold)).foregroundStyle(Ui.mint) }
            }
            .accessibilityElement(children: .combine)
            content
        }
        .padding(.vertical, 4)
    }
}

/// The silence that starts by itself: with the adhan alert, or at a time of day.
struct SilenceAutoView: View {
    @EnvironmentObject private var model: AppModel
    @State private var copied = false
    var body: some View {
        Form {
            if !PrayerSilence.ready { Section { Label(T("silence_auto_first_ios"), systemImage: "exclamationmark.circle").font(.subheadline).foregroundStyle(Ui.amber) } }
            if #available(iOS 27, *) {
                Section {
                    SilenceStep(1, T("silence_notify1_ios"))
                    SilenceStep(2, T("silence_notify2_ios", NotificationScheduler.adhanWords))
                    SilenceStep(3, T("silence_notify3_ios"))
                    SilenceStep(4, T("silence_notify4_ios", model.prefs.silenceShortcutName))
                    Button {
                        UIPasteboard.general.string = NotificationScheduler.adhanWords
                        copied = true
                        if let url = URL(string: "shortcuts://") { UIApplication.shared.open(url) }
                    } label: { Label(T("silence_notify_copy_ios"), systemImage: copied ? "checkmark" : "doc.on.doc").font(.headline) }
                } header: { Text(t: "silence_notify_title_ios") } footer: { Text(t: "silence_notify_help_ios") }
            }
            Section {
                ForEach(1...3, id: \.self) { i in SilenceStep(i, i == 3 ? T("silence_every3_ios", model.prefs.silenceShortcutName) : T("silence_every\(i)_ios")) }
                Link(destination: URL(string: "shortcuts://")!) { Label(T("silence_open_shortcuts"), systemImage: "square.2.layers.3d") }
            } header: { Text(t: "silence_by_time_ios") } footer: { Text(t: "silence_auto_footer") }
        }
        .readableForm()
        .navigationTitle(T("silence_notify_title_ios"))
    }
}

/// What most people never need: the shortcut's name, and making it by hand.
struct SilenceMoreView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage(PrayerSilence.portableKey, store: SettingsStore.defaults) private var portable = false
    var body: some View {
        Form {
            Section { LabeledContent("silence.shortcut_name") { TextField("silence.shortcut_name", text: $model.prefs.silenceShortcutName).multilineTextAlignment(.trailing) } }
            // The automation made by hand, or by time of day: for those who want it their own way.
            if #available(iOS 27, *), PrayerSilence.adhanFile != nil {
                Section { NavigationLink { SilenceAutoView() } label: { Text(t: "silence_notify_title_ios") } } footer: { Text(t: "silence_by_itself_help_ios") }
            }
            if PrayerSilence.ready, PrayerSilence.canAdd { Section { AddSilenceButton(plain: true) } }
            Section {
                DisclosureGroup {
                    SilenceStep(1, T("silence_arrive1_ios"))
                    SilenceStep(2, T("silence_arrive2_ios"))
                    SilenceStep(3, T("silence_arrive3_ios", model.prefs.silenceShortcutName))
                } label: { Label(T("silence_arrive_ios"), systemImage: "mappin.and.ellipse") }.accessibilityIdentifier("silence.arrive")
            } footer: { Text(t: portable ? "silence_arrive_portable_ios" : "silence_arrive_help_ios") }
            SilenceByHand()
            Section {
                ForEach(1...3, id: \.self) { i in SilenceStep(i, T("silence_portable\(i)_ios", model.prefs.silenceShortcutName)) }
                // It never runs Najwa's own step, so Najwa cannot check it: its word is taken.
                Toggle(T("silence_portable_use_ios"), isOn: $portable)
                Button { PrayerSilence.run(model.prefs, minutes: 1) } label: { Label("silence.test", systemImage: "play.circle") }
            } header: { Text(t: "silence_portable_title_ios") } footer: { Text(t: "silence_portable_help_ios") }
        }
        .readableForm()
        .navigationTitle(T("silence_more_ios"))
    }
}

/// The shortcut made by hand, step by step.
private struct SilenceByHand: View {
    @EnvironmentObject private var model: AppModel
    @State private var copied = false
    var body: some View {
        Section {
            ForEach(1...4, id: \.self) { i in SilenceStep(i, T("silence_quick\(i)_ios")) }
            Button {
                UIPasteboard.general.string = model.prefs.silenceShortcutName
                copied = true
                if let url = URL(string: "shortcuts://create-shortcut") { UIApplication.shared.open(url) }
            } label: { Label(T("silence_open_new_ios"), systemImage: copied ? "checkmark" : "doc.on.doc").font(.headline) }
            Button { PrayerSilence.run(model.prefs, minutes: 1) } label: { Label("silence.test", systemImage: "play.circle") }
        } header: { Text(t: "silence_by_hand_ios") } footer: { Text(t: "silence_quick_help_ios") }
    }
}

private struct SilenceStep: View {
    @EnvironmentObject private var model: AppModel
    let number: Int
    let text: String
    init(_ number: Int, _ text: String) { self.number = number; self.text = text }
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(model.number(number)).font(.caption.bold()).foregroundStyle(.white).frame(width: 22, height: 22).background(Ui.solid, in: Circle())
            Text(text).font(.subheadline)
        }
    }
}

// MARK: Reminders, companion, appearance

struct RemindersView: View {
    @EnvironmentObject private var model: AppModel
    private var p: Binding<Preferences> { $model.prefs }
    var body: some View {
        Form {
            Section {
                item("ramadan_mode", "ramadan_mode_help", p.ramadanMode)
                if model.prefs.ramadanMode {
                    item("suhoor_title", "suhoor_help", p.suhoorReminder)
                    if model.prefs.suhoorReminder { lead(p.suhoorMinutes, [30, 45, 60, 90]) }
                    item("taraweeh_title", "taraweeh_help", p.taraweehReminder)
                    if model.prefs.taraweehReminder { lead(p.taraweehMinutes, [0, 15, 20, 30, 45], "silence_taraweeh_length_ios") }
                    if !model.prefs.qiyamReminder { item("last_ten_ios", "last_ten_help_ios", p.lastTenQiyam) }
                }
            } header: { Text(t: "ramadan_title") } footer: { Text(T("ramadan_help") + "\n" + T("ramadan_confirm_ios") + "\n" + T("suhoor_note_ios")) }
            // The same reminders, each under the worship it belongs to.
            Section(T("reminders_prayer_ios")) {
                item("sunrise_reminder", "sunrise_reminder_help", p.sunriseReminder)
                if model.prefs.sunriseReminder { lead(p.sunriseLeadMinutes, [10, 15, 20, 30]) }
                item("duha_reminder", "duha_reminder_help", p.duhaReminder)
                item("r20_reminders_switch", "r20_reminders_switch_help", p.rawatibReminder)
                item("qiyam_reminder", "qiyam_reminder_help", p.qiyamReminder)
                item("sleep_reminder_title", "sleep_reminder_help", p.sleepReminder)
                if model.prefs.sleepReminder { lead(p.sleepReminderMinutes, [60, 90, 120, 180], "silence_taraweeh_length_ios") }
            }
            Section(T("reminders_fast_ios")) {
                item("fasting_reminders", "fasting_reminders_help", p.fastingReminders)
                if model.prefs.fastingReminders {
                    item("fasting_suhoor_ios", "fasting_suhoor_help_ios", p.fastingSuhoor)
                    if model.prefs.fastingSuhoor { lead(p.suhoorMinutes, [30, 45, 60, 90]) }
                    Text(t: "fast_confirm").font(.footnote).foregroundStyle(Ui.secondary)
                }
                item("fitr_reminder_ios", "fitr_reminder_help_ios", p.fitrReminder)
            }
            Section(T("reminders_quran_ios")) {
                item("adhkar_reminders", "adhkar_reminders_help", p.adhkarReminders)
                item("kahf_reminder", "kahf_reminder_help", p.kahfReminder)
                item("wird_reminder_title", nil, p.wirdReminder)
                if model.prefs.wirdReminder {
                    Picker(T("wird_reminder_after", ""), selection: p.wirdReminderAfter) { ForEach([Prayer.fajr, .asr, .isha], id: \.self) { Text($0.title).tag($0) } }
                }
                item("memo_reminder_ios", "memo_reminder_help_ios", p.memoReminder)
                if model.prefs.memoReminder { after(p.memoReminderAfter) }
                if UserDefaults.standard.bool(forKey: TahfizKeys.enabled) {
                    item("circle_reminder_ios", "circle_reminder_help_ios", p.circleReminder)
                    if model.prefs.circleReminder { after(p.circleReminderAfter) }
                }
            }
            Section(T("tab_quiz")) {
                item("quiz_reminder_title", "quiz_reminder_help", p.quizReminder)
                if model.prefs.quizReminder { QuizReminderTime() }
            }
            Section {
                if model.prefs.prayerLog {
                    item("after_prayer_card_title", nil, p.afterPrayerCard)
                    item("log_check_setting", "log_check_setting_help", p.logCheckIn)
                }
                item("weekly_setting_title", "weekly_setting_help", p.weeklySummary)
            } header: { Text(t: "log_title") } footer: { Text(t: "reminders_limit_ios") }
        }
        .navigationTitle(T("sunnah_title"))
        .animation(.snappy, value: model.prefs)
    }
    private func item(_ key: String, _ help: String?, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: Binding(get: { on.wrappedValue }, set: { v in on.wrappedValue = v; if v && !model.notificationsAllowed && key != "ramadan_mode" { Task { _ = await model.requestNotifications() } } })) {
            VStack(alignment: .leading, spacing: 2) {
                Text(t: key)
                if let help, T(help) != help { Text(t: help).font(.caption).foregroundStyle(Ui.secondary) }
            }
        }
    }
    private func after(_ prayer: Binding<Prayer>) -> some View {
        Picker(T("reminder_after_ios"), selection: prayer) { ForEach(Prayer.daily, id: \.self) { Text($0.title).tag($0) } }
    }
    private func lead(_ value: Binding<Int>, _ options: [Int], _ title: String = "timer_lead") -> some View {
        Picker(T(title), selection: value) { ForEach(Array(Set(options + [value.wrappedValue])).sorted(), id: \.self) { Text(T("minutes_ios", model.number($0))).tag($0) } }
    }
}

struct CompanionView: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirm = false
    @State private var confirmAll = false
    private var presets: [Int] { switch model.prefs.goalKind { case .pages: [2, 5, 10, 20]; case .adhkar: [10, 20, 30, 50]; default: [5_000, 10_000, 15_000, 25_000, 50_000] } }
    var body: some View {
        Form {
            Section {
                Toggle(T("companion_enable"), isOn: $model.prefs.companion)
                if model.prefs.companion {
                    Toggle(T("companion_summary"), isOn: $model.prefs.companionSummary)
                    Toggle(T("companion_focus"), isOn: $model.prefs.companionFocus)
                }
                Toggle(T("log_setting"), isOn: $model.prefs.prayerLog)
                Toggle(T("dua_setting"), isOn: $model.prefs.dailyDua)
                // The haptics switch lives on the adhkar page, where they are felt.
                PageLink(.adhkar) { Text(t: "haptics_ios") }
            } footer: { Text(T("companion_enable_help") + "\n" + T("companion_focus_help")) }
            Section {
                Picker(T("goal_kind_ios"), selection: Binding(get: { model.prefs.goalKind }, set: { k in model.prefs.goalKind = k; model.prefs.hasanatGoal = 0; if k != .off { model.prefs.goalValue = k == .pages ? 5 : k == .adhkar ? 20 : 10_000 } })) {
                    Text(t: "goal_auto_ios").tag(GoalKind.off)
                    Text(t: "goal_kind_hasanat").tag(GoalKind.hasanat)
                    Text(t: "goal_kind_pages").tag(GoalKind.pages)
                    Text(t: "goal_kind_adhkar").tag(GoalKind.adhkar)
                }
                if model.prefs.goalKind != .off {
                    Picker(T("goal_amount_ios"), selection: $model.prefs.goalValue) { ForEach(Array(Set(presets + [model.prefs.goalValue])).sorted(), id: \.self) { Text(model.number($0)).tag($0) } }
                    LabeledContent(T("goal_custom")) {
                        TextField(T("goal_custom"), value: $model.prefs.goalValue, format: .number.grouping(.never)).keyboardType(.numberPad).multilineTextAlignment(.trailing).keypadDone()
                            .onChange(of: model.prefs.goalValue) { _, v in model.prefs.goalValue = min(max(v, 1), 1_000_000_000) }
                    }
                }
                Stepper(value: Binding(get: { model.worship.qadaPerDay }, set: { v in model.record { $0.qadaPerDay = v } }), in: 0...20) {
                    LabeledContent(T("qada_plan_title"), value: model.number(model.worship.qadaPerDay))
                }
            } header: { Text(t: "goal_title") } footer: { Text(T("goal_help") + "\n" + T("goal_note")) }
            // The widget's own rows live on the widgets page; one way there instead of a second copy.
            Section { PageLink(.widgets) { Text(t: "widget_day_settings") } }
            Section { Text(t: "reward_disclaimer").font(.footnote); Text(t: "companion_review_help").font(.footnote).foregroundStyle(Ui.secondary) } header: { Text(t: "companion_review_title") }
            Section {
                Button(T("companion_delete"), role: .destructive) { confirm = true }
                Button(T("delete_everything_ios"), role: .destructive) { confirmAll = true }
            }
        }
        .navigationTitle(T("companion_title"))
        .animation(.snappy, value: model.prefs)
        .confirmationDialog(T("companion_delete"), isPresented: $confirm, titleVisibility: .visible) {
            Button(T("companion_delete_confirm"), role: .destructive) { model.record { $0.records = [:]; $0.quran.undo = nil }; WorshipFile.forgetCopies() }
        } message: { Text(t: "companion_delete_help") }
        .confirmationDialog(T("delete_everything_ios"), isPresented: $confirmAll, titleVisibility: .visible) {
            Button(T("companion_delete_confirm"), role: .destructive) { model.eraseWorship() }
        } message: { Text(t: "companion_delete_help_ios") }
    }
}

struct AppearanceView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Form {
            Section {
                HStack(spacing: 0) {
                    ForEach(Accent.allCases, id: \.self) { a in
                        let on = model.prefs.accent == a
                        Button { withAnimation(.snappy) { model.prefs.accent = a } } label: {
                            VStack(spacing: 6) {
                                Circle().fill(LinearGradient(colors: [Color(hex: a.dark), Color(hex: a.fill), Color(hex: a.nightStart)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 40, height: 40)
                                    .overlay { if on { Image(systemName: "checkmark").font(.headline).foregroundStyle(.white) } }
                                Text(T("accent_" + a.rawValue.lowercased())).font(.caption2).foregroundStyle(on ? Ui.text : Ui.secondary).lineLimit(1).minimumScaleFactor(0.7)
                            }.frame(maxWidth: .infinity)
                        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            } header: { Text(t: "accent_ios") } footer: { Text(t: "accent_help_ios") }
            Picker("appearance.theme", selection: $model.prefs.theme) {
                Text("theme.system").tag(ThemeChoice.system); Text("theme.light").tag(ThemeChoice.light); Text("theme.dark").tag(ThemeChoice.dark)
            }.pickerStyle(.inline)
            Section {
                Toggle(isOn: $model.prefs.simpleMode) { VStack(alignment: .leading, spacing: 2) { Text(t: "simple_mode_ios"); Text(t: "simple_mode_help_ios").font(.caption).foregroundStyle(Ui.secondary) } }
                Toggle(isOn: $model.prefs.largeDisplay) { VStack(alignment: .leading, spacing: 2) { Text(t: "large_display"); Text(t: "large_display_help").font(.caption).foregroundStyle(Ui.secondary) } }
                Toggle("appearance.hour24", isOn: $model.prefs.hour24)
                Picker(T("digits_title"), selection: $model.prefs.digits) {
                    Text(t: "digits_auto").tag(Digits.auto); Text(verbatim: "١٢٣").tag(Digits.arabic); Text(verbatim: "123").tag(Digits.latin)
                }
            }
            Section { PageLink(.homeLayout) { Text(t: "home_layout_ios") }; PageLink(.widgets) { Text(t: "widgets_title_ios") }; PageLink(.timer) { Text(t: "timer_title") } }
        }
        .navigationTitle("settings.appearance")
    }
}

struct WidgetsView: View {
    @EnvironmentObject private var model: AppModel
    @State private var picked: PhotosPickerItem?
    @State private var known = Wallpaper.exists
    @State private var wallpaper = 0
    @State private var opacity = 85.0
    @State private var failed = false
    var body: some View {
        Form {
            Section {
                Picker("appearance.widget_theme", selection: $model.prefs.widgetTheme) {
                    Text("theme.auto").tag(WidgetTheme.auto); Text("theme.dark").tag(WidgetTheme.dark); Text("theme.light").tag(WidgetTheme.light)
                }.pickerStyle(.segmented)
                VStack(alignment: .leading, spacing: 8) {
                    Text(T("widget_transparency_display", 100 - Int(opacity))).contentTransition(.numericText())
                    Slider(value: Binding(get: { 100 - opacity }, set: { opacity = 100 - $0 }), in: 0...100, step: 5) { Text(t: "widget_transparency_label") } onEditingChanged: { editing in
                        if !editing { model.prefs.widgetOpacity = Int(opacity) }
                    }
                    .accessibilityIdentifier("widget.transparency").accessibilityValue(T("widget_transparency_value", 100 - Int(opacity)))
                }
            } header: { Text("appearance.widget") } footer: { Text(t: "widget_transparency_help_ios") }
            if UIDevice.current.userInterfaceIdiom == .phone { Section {
                Toggle(T("widget_glass_title"), isOn: $model.prefs.widgetGlass).disabled(!known)
                PhotosPicker(selection: $picked, matching: .images, photoLibrary: .shared()) { Label(T(known ? "widget_glass_change" : "widget_glass_choose"), systemImage: "photo.on.rectangle") }
                if known { Button(T("widget_glass_remove"), role: .destructive) { Wallpaper.remove(); known = false; model.prefs.widgetGlass = false } }
                if failed { Text(t: "backup_save_failed").font(.footnote).foregroundStyle(Ui.amber) }
            } header: { Text(t: "widget_glass_header") } footer: { Text(t: "widget_glass_help") } }
            Section {
                Picker(T("widget_preview_ios"), selection: $wallpaper) { ForEach(0..<3, id: \.self) { Text(t: "widget_preview_\($0)").tag($0) } }.pickerStyle(.segmented)
                WidgetShowcase(prefs: shown, state: model.worship, mushaf: model.mushaf, date: model.demo ? model.now : Date(), wallpaper: wallpaper)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous)).listRowInsets(EdgeInsets(top: 10, leading: 8, bottom: 10, trailing: 8))
            } header: { Text(t: "widget_preview_ios") }
            Section {
                Toggle(T("widget_day_goal"), isOn: $model.prefs.widgetReward)
                Toggle(T("widget_day_adhkar"), isOn: $model.prefs.widgetAdhkar)
                Toggle(T("widget_day_forgiveness"), isOn: $model.prefs.widgetExpiation)
            } header: { Text(t: "widget_day_settings") } footer: { Text(t: "widget_day_settings_help_ios") }
            Section {
                NavigationLink(value: SettingsPage.lockScreen) { Label(T("studio_title"), systemImage: SettingsPage.lockScreen.symbol) }
                NavigationLink(value: SettingsPage.dhikr) { Label(T("dhikr_title"), systemImage: SettingsPage.dhikr.symbol) }
            } header: { Text(t: "widgets_lock_header_ios") } footer: { Text(t: "widgets_lock_help_ios") }
            Section { ForEach(1...3, id: \.self) { i in Label(T("widget_step\(i)"), systemImage: ["hand.tap", "plus.circle", "lock.display"][i - 1]) } } header: { Text(t: "widgets_add_ios") }
        }
        .navigationTitle(T("widgets_title_ios"))
        .onAppear { opacity = Double(model.prefs.widgetOpacity) }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                let data = try? await item.loadTransferable(type: Data.self)
                let ok = await Task.detached { data.map(Wallpaper.save) ?? false }.value
                failed = !ok
                if ok { known = true; model.prefs.widgetGlass = true; WidgetCenter.shared.reloadAllTimelines() }
                picked = nil
            }
        }
    }
    private var shown: Preferences { var p = model.prefs; p.widgetOpacity = Int(opacity); return p }
}

/// Siri, Shortcuts, Focus, Control Center, Apple Watch and StandBy.
struct ConnectionsView: View {
    var body: some View {
        Form {
            ForEach([("link_siri", "waveform.circle.fill"), ("link_shortcuts", "square.2.layers.3d.fill"), ("link_focus", "moon.circle.fill"), ("link_control", "switch.2"),
                     ("link_action", "button.programmable"), ("link_watch", "applewatch"), ("link_standby", "platter.filled.bottom.iphone")], id: \.0) { item in
                Section {
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: item.1).font(.title2).foregroundStyle(Ui.mint).frame(width: 34)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(T(item.0 + "_title")).font(.headline)
                            Text(T(item.0 + "_text")).font(.subheadline).foregroundStyle(Ui.secondary)
                        }
                    }
                    if item.0 == "link_shortcuts" { ShortcutsLink().shortcutsLinkStyle(.automaticOutline).frame(maxWidth: .infinity, alignment: .leading) }
                    if item.0 == "link_siri" { SiriTipView(intent: NextPrayerIntent()) }
                }
            }
        }
        .navigationTitle(T("connections_title"))
    }
}

// MARK: Data, privacy, about

/// What this version brought.
enum NajwaLinks {
    /// Najwa's picture in a chat; opened on an iPhone it goes on to the App Store.
    static let share = "https://taroq4-2.github.io/Najwa/app.html"
}

struct WhatsNewView: View {
    var body: some View {
        Form { NewFeatureRows(); Section { Text(t: "whats_new_body_ios") } }.readableForm().navigationTitle(T("whats_new_title")).navigationBarTitleDisplayMode(.inline)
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
                Section { NavigationLink(T("contact_title_ios")) { ContactView().readableForm() } }
            } else {
                Section { AboutHero() }.listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                Section(T("about_principles_title_ios")) {
                    ForEach(AboutHero.principles, id: \.0) { item in
                        HStack(alignment: .top, spacing: 14) {
                            IconBadge(symbol: item.1, color: item.2, size: 40)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(t: "about_\(item.0)_title_ios").font(.headline)
                                Text(t: "about_\(item.0)_ios").font(.subheadline).foregroundStyle(Ui.secondary)
                            }
                        }
                        .padding(.vertical, 4).accessibilityElement(children: .combine)
                    }
                    Link(destination: URL(string: "https://github.com/taroq4-2/Najwa")!) { Label(T("about_source_code_ios"), systemImage: "chevron.left.forwardslash.chevron.right") }
                }
                Section {
                    PageLink(.privacy) { Label(T("privacy_title_page"), systemImage: SettingsPage.privacy.symbol) }
                    PageLink(.contact) { Label(T("contact_title_ios"), systemImage: SettingsPage.contact.symbol) }
                    PageLink(.share) { Label(T("share_app_title"), systemImage: SettingsPage.share.symbol) }
                }
                Section(T("about_what_title")) { Text(t: "about_what_ios") }
                Section(T("about_sources_title")) {
                    Text(t: "about_sources_ios")
                    NavigationLink { SourcesView().readableForm() } label: { Label(T("sources_title"), systemImage: "books.vertical") }.accessibilityIdentifier("about.sources")
                }
                Section(T("about_features_title")) { Text(t: "about_features_ios") }
                Section(T("about_note_title")) { Text(t: "about_note_ios") }
                Section {
                    Link(T("settings.website"), destination: URL(string: "https://taroq4-2.github.io/Najwa/")!)
                    Link("os73.com", destination: URL(string: "https://os73.com/")!)
                    NavigationLink(T("whats_new_title")) { WhatsNewView() }
                    Text(verbatim: NSLocalizedString("about_made_by", comment: "")).font(.footnote).foregroundStyle(Ui.secondary)
                }
            }
        }
        .navigationTitle(T(kind == .privacy ? "privacy_title_page" : "about_title_page"))
    }
}

/// The top of About: the mark, the name, what Najwa is for, and its version.
struct AboutHero: View {
    /// What Najwa stands for, each with its mark and colour.
    static let principles: [(String, String, Color)] = [
        ("p1", "building.columns.fill", Color(hex: 0x2F9C7A)),
        ("p2", "slider.horizontal.3", Color(hex: 0x4F7FB8)),
        ("p3", "hand.thumbsup.fill", Color(hex: 0xC8893A)),
        ("p4", "chevron.left.forwardslash.chevron.right", Color(hex: 0x7C6BD6)),
        ("p5", "lock.shield.fill", Color(hex: 0xB0506A)),
    ]
    var body: some View {
        VStack(spacing: 10) {
            NajwaMark().fill(LinearGradient(colors: [Madar.mint, Madar.green], startPoint: .top, endPoint: .bottom))
                .frame(width: 54, height: 64).padding(26)
                .glassEffect(.regular.tint(Madar.green.opacity(0.18)), in: .circle)
                .accessibilityHidden(true)
            Text(t: "system_brand").font(.largeTitle.weight(.bold))
            Text(t: "about_hero_tagline_ios").font(.subheadline).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
            Text(verbatim: T("about_version_ios", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") + " · " + T("about_open_source_ios"))
                .font(.caption.weight(.semibold)).foregroundStyle(Ui.mint)
                .padding(.horizontal, 12).padding(.vertical, 6).background(Madar.green.opacity(0.12), in: Capsule())
        }
        .frame(maxWidth: .infinity).padding(.vertical, 18)
    }
}

// MARK: City picker

struct CityPickerView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    /// Chooses the second city instead of the main one.
    var second = false
    @StateObject private var location = LocationModel()
    @State private var countries: [CatalogCountry] = []
    @State private var country: CatalogCountry?
    @State private var query = ""
    @State private var results: [CatalogPlace] = []
    @State private var choosing = false
    @State private var manual = false

    var body: some View {
        NavigationStack {
            List {
                if !second {
                    Section {
                        Button { location.locate() } label: { if location.busy { ProgressView() } else { Label(T("locate_button"), systemImage: "location.fill") } }
                        if location.denied { if location.servicesOff { Text(t: "locate_services_off_ios").font(.footnote).foregroundStyle(Ui.amber) } else { FixNote(key: "locate_denied") } }
                        if location.failed { Text(t: "locate_unavailable").font(.footnote).foregroundStyle(Ui.amber) }
                    }
                }
                let last = model.prefs.recentCities.filter { $0 != model.prefs.city }.prefix(3)
                if !second, query.isEmpty, !last.isEmpty {
                    Section(T("city_recent_ios")) {
                        ForEach(Array(last), id: \.self) { c in Button { choose(c) } label: { Label(c.name, systemImage: "clock.arrow.circlepath") }.foregroundStyle(.primary) }
                    }
                }
                if let country {
                    Section { Button { choosing = true } label: { LabeledContent { HStack { Text(country.displayName()); Image(systemName: "chevron.up.chevron.down").font(.caption) } } label: { Text("city.country") } }.foregroundStyle(.primary) }
                    Section {
                        ForEach(results) { place in
                            Button { choose(place.city(in: country)) } label: {
                                HStack {
                                    Text(place.label)
                                    Spacer()
                                    if (second ? model.prefs.secondCity : model.prefs.city)?.catalogId == place.id { Image(systemName: "checkmark").foregroundStyle(Ui.mint) }
                                }
                            }.foregroundStyle(.primary)
                        }
                    } footer: { if results.isEmpty { Text("city.none") } else if results.count >= 100 { Text(t: "city_search_limit") } }
                    Section { Button { manual = true } label: { Label(T("city_manual_ios"), systemImage: "mappin.and.ellipse") } }
                }
            }
            .searchable(text: $query, prompt: Text("city.search"))
            .onChange(of: query) { _, _ in search() }
            .onDisappear { CityCatalog.forget() }
            .navigationTitle(second ? Text(t: "second_city_title") : Text("city.title")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
            .sheet(isPresented: $choosing) { CountryPicker(countries: countries) { country = $0; query = ""; search() } }
            .sheet(isPresented: $manual) { ManualCityView { choose($0) } }
            .task {
                guard let catalog = model.catalog else { return }
                countries = await Task.detached { catalog.countries() }.value.map { ($0, $0.displayName()) }.sorted { $0.1.localizedStandardCompare($1.1) == .orderedAscending }.map(\.0)
                country = catalog.country(for: (second ? model.prefs.secondCity : nil) ?? model.prefs.city, in: countries)
                search()
            }
            .onChange(of: location.location) { _, l in
                guard let l, let catalog = model.catalog else { return }
                Task {
                    let found = await Task.detached { catalog.nearest(latitude: l.coordinate.latitude, longitude: l.coordinate.longitude, zone: TimeZone.current.identifier) }.value
                    if let found { choose(found) } else { location.failed = true }
                }
            }
        }
    }
    private func choose(_ city: City) {
        guard city.isValid else { return }
        if second { model.prefs.secondCity = city } else { model.chooseCity(city) }
        dismiss()
    }
    private func search() {
        guard let catalog = model.catalog, let country else { return }
        let term = query, code = country.code
        Task {
            let found = await Task.detached { catalog.search(country, term: term) }.value
            if term == query && code == self.country?.code { results = found }
        }
    }
}

struct CountryPicker: View {
    @Environment(\.dismiss) private var dismiss
    let countries: [CatalogCountry]
    let pick: (CatalogCountry) -> Void
    @State private var query = ""
    var body: some View {
        NavigationStack {
            List(countries.filter { query.isEmpty || NajwaFormat.searchKey($0.displayName()).contains(NajwaFormat.searchKey(query)) }) { c in
                Button(c.displayName()) { pick(c); dismiss() }.foregroundStyle(.primary)
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: T("city_search_country"))
            .navigationTitle(T("city_choose_country")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
        }
    }
}

/// A place entered by hand.
struct ManualCityView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var latitude = ""
    @State private var longitude = ""
    @State private var zone = TimeZone.current.identifier
    let done: (City) -> Void
    private var city: City? {
        guard let a = Double(NajwaFormat.normalizedNumber(latitude)), let b = Double(NajwaFormat.normalizedNumber(longitude)), !name.trimmingCharacters(in: .whitespaces).isEmpty else { return nil }
        let c = City(name: name.trimmingCharacters(in: .whitespaces), latitude: a, longitude: b, zone: zone)
        return c.isValid ? c : nil
    }
    var body: some View {
        NavigationStack {
            Form {
                TextField(T("city_name_ios"), text: $name)
                TextField(T("city_latitude_ios"), text: $latitude).keyboardType(.numbersAndPunctuation)
                TextField(T("city_longitude_ios"), text: $longitude).keyboardType(.numbersAndPunctuation)
                Picker(T("city_zone_ios"), selection: $zone) { ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text(verbatim: $0).tag($0) } }.pickerStyle(.navigationLink)
                Button(T("action_save")) { if let city { dismiss(); done(city) } }.disabled(city == nil)
            }
            .navigationTitle(T("city_manual_ios")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("action_cancel")) { dismiss() } } }
        }
    }
}


/// Adds the silence shortcut: the shared link opens Shortcuts at once; the copy inside Najwa goes through the share sheet,
/// where «Shortcuts» takes it. Either way the shortcut's first step is Najwa's own.
struct AddSilenceButton: View {
    var plain = false
    var body: some View {
        if PrayerSilence.usesLink, let link = PrayerSilence.link {
            if plain { Link(destination: link) { Label(T("silence_add_ios"), systemImage: "plus.circle") } }
            else { Link(destination: link) { label }.prominent().accessibilityIdentifier("silence.add") }
        } else if let file = PrayerSilence.file {
            if plain { ShareLink(item: file) { Label(T("silence_add_ios"), systemImage: "plus.circle") } }
            else { ShareLink(item: file) { label }.prominent().accessibilityIdentifier("silence.add") }
        }
    }
    private var label: some View {
        Label { Text(t: "silence_add_ios") } icon: { Image(systemName: "plus.circle.fill").foregroundStyle(.white) }
            .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
    }
}


/// Step 2 in place: one tap copies the adhan's words and opens Shortcuts, where four short steps link the silence
/// to every adhan alert. iOS lets no app make that automation itself; this is as near to one tap as it allows.
/// One tap: Shortcuts opens the adhan automation, trigger and all; "Add Shortcut" sets it, and iPhone asks only that
/// it be switched on once in Automation.
@available(iOS 27, *)
struct LinkAdhanButton: View {
    var body: some View {
        if let file = PrayerSilence.adhanFile {
            ShareLink(item: file) {
                Label { Text(t: "silence_link_adhan_ios") } icon: { Image(systemName: "bell.badge.waveform.fill").foregroundStyle(.white) }
                    .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }.prominent().accessibilityIdentifier("silence.link")
        }
    }
}

@available(iOS 27, *)
struct SilenceLinkAdhan: View {
    @EnvironmentObject private var model: AppModel
    @State private var opened = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if PrayerSilence.adhanFile != nil {
                LinkAdhanButton().simultaneousGesture(TapGesture().onEnded { opened = true })
                Text(t: "silence_adhan_file_help_ios").font(.footnote).foregroundStyle(Ui.secondary)
                DisclosureGroup(T("silence_adhan_by_hand_ios")) { steps }.font(.footnote)
            } else {
                Button {
                    UIPasteboard.general.string = NotificationScheduler.adhanWords
                    opened = true
                    if let url = URL(string: "shortcuts://") { UIApplication.shared.open(url) }
                } label: {
                    Label { Text(t: "silence_link_adhan_ios") } icon: { Image(systemName: "bell.badge.waveform.fill").foregroundStyle(.white) }
                        .font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }.prominent().accessibilityIdentifier("silence.link")
                steps
            }
            if opened, PrayerSilence.adhanFile == nil { Label(T("silence_link_back_ios"), systemImage: "checkmark.circle.fill").font(.footnote).foregroundStyle(Ui.mint) }
        }
    }
    /// Setting it by hand, for a system that does not bring the trigger along.
    private var steps: some View {
        VStack(alignment: .leading, spacing: 6) {
            row(1, T("silence_notify1_ios"))
            row(2, T("silence_notify2_ios", NotificationScheduler.adhanWords))
            row(3, T("silence_notify3_ios"))
            row(4, T("silence_notify4_ios", model.prefs.silenceShortcutName))
        }
    }
    private func row(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(NajwaFormat.number(n, model.prefs)).font(.caption.weight(.bold)).foregroundStyle(.white)
                .frame(width: 20, height: 20).background(Circle().fill(Ui.solid))
            Text(text).font(.footnote).fixedSize(horizontal: false, vertical: true)
        }
    }
}
