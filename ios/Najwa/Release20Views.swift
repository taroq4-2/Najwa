import LocalAuthentication
import CryptoKit
import SwiftUI
import NajwaCore

// MARK: The confirmed sunnah prayers

/// Titles and one line of virtue for each, shared with its notification.
enum RatibaText {
    static func title(_ r: Ratiba) -> String {
        switch r {
        case .fajrBefore: "r20_fajr_before"; case .dhuhrBefore: "r20_dhuhr_before"; case .dhuhrAfter: "r20_dhuhr_after"
        case .maghribAfter: "r20_maghrib_after"; case .ishaAfter: "r20_isha_after"
        }
    }
    /// On Friday the two after the noon prayer are those after Jumu'ah.
    static func title(_ r: Ratiba, jumuah: Bool) -> String { jumuah && r == .dhuhrAfter ? "r20_jumuah_after_ios" : title(r) }
    static func virtue(_ r: Ratiba) -> String { r == .fajrBefore ? "r20_virtue_fajr" : "r20_virtue_house" }
    /// Al-Fatihah in every rak'ah, ten for each letter: the approved rule "prayer.fatihah".
    static let perRakah = QuranLetters.fatihah * 10
}

/// Twelve arcs, one per rak'ah, lit as they are prayed; full, a house appears in the middle.
struct RakahRing: View {
    @EnvironmentObject private var model: AppModel
    let rakahs: Int
    var size: CGFloat = 112
    var body: some View {
        let line = max(4, min(size / 12, 9))
        let part = 1.0 / Double(Ratiba.dayRakahs)
        ZStack {
            ForEach(0..<Ratiba.dayRakahs, id: \.self) { i in
                Circle()
                    .trim(from: Double(i) * part + 0.012, to: Double(i + 1) * part - 0.012)
                    .stroke(i < rakahs ? Ui.goldInk : Ui.track, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            if rakahs >= Ratiba.dayRakahs {
                Image(systemName: "house.fill").font(.system(size: size * 0.24, weight: .semibold)).foregroundStyle(Ui.goldInk)
            } else {
                VStack(spacing: 0) {
                    Text(model.number(rakahs)).font(.system(size: size < 80 ? 15 : 26, weight: .bold, design: .rounded))
                    if size >= 80 { Text(T("r20_of", Ratiba.dayRakahs)).font(.caption2).foregroundStyle(Ui.secondary) }
                }
            }
        }
        .padding(line / 2)
        .frame(width: size, height: size)
        .animation(.snappy, value: rakahs)
        .accessibilityElement().accessibilityLabel(T("r20_ring", rakahs, Ratiba.dayRakahs))
    }
}

/// On home: today's rak'at, opening their page.
struct RawatibCard: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let rakahs = model.worship.log.rawatibRakahs(model.day)
        Button { model.homePath.append(.rawatib) } label: {
            GlassCard(interactive: true) {
                HStack(spacing: 12) {
                    RakahRing(rakahs: rakahs, size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "r20_title").font(.headline)
                        Text(rakahs >= Ratiba.dayRakahs ? T("r20_house_today") : T("r20_left_today", Ratiba.dayRakahs - rakahs, Ratiba.dayRakahs))
                            .font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary)
                }
            }
        }.buttonStyle(.plain).accessibilityIdentifier("home.rawatib")
    }
}

/// The twelve rak'at: today's five one by one, the house promised for them, what they add to the counter, the week,
/// reminders, and the hadith they rest on.
struct RawatibView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let day = model.day
        let log = model.worship.log
        let rakahs = log.rawatibRakahs(day)
        ToolPage(title: "r20_title", settings: .reminders) {
            Text(t: "r20_intro").font(.subheadline).foregroundStyle(Ui.secondary).frame(maxWidth: .infinity, alignment: .leading)
            summary(log, day, rakahs)
            SectionTitle(key: "r20_today")
            GlassCard(padding: 6) {
                VStack(spacing: 0) {
                    ForEach(Ratiba.allCases, id: \.self) { r in
                        row(r, log.rawatibDone(day).contains(r), day)
                        if r != .ishaAfter { Divider().padding(.horizontal, 12) }
                    }
                }
            }
            SectionTitle(key: "r20_week")
            week(log, day)
            GlassCard {
                VStack(alignment: .leading, spacing: 8) {
                    Toggle(isOn: $model.prefs.rawatibReminder) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t: "r20_reminders_switch").font(.headline)
                            Text(t: "r20_reminders_switch_help").font(.caption).foregroundStyle(Ui.secondary)
                        }
                    }.accessibilityIdentifier("rawatib.reminders")
                    Text(t: "r20_reminders_help").font(.caption).foregroundStyle(Ui.secondary)
                }
            }
            SectionTitle(key: "r20_virtues")
            ForEach(1...4, id: \.self) { i in
                GlassCard {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t: "r20_h\(i)").font(.body).lineSpacing(5)
                        Text(t: "r20_h\(i)_src").font(.caption.weight(.bold)).foregroundStyle(Ui.goldInk)
                    }
                }
            }
            Text(t: "r20_note").font(.caption2).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).padding(.vertical, 6)
        }
    }

    private func summary(_ log: PrayerLog, _ day: CivilDate, _ rakahs: Int) -> some View {
        GlassCard(tint: Ui.goldInk) {
            VStack(spacing: 14) {
                HStack(spacing: 18) {
                    RakahRing(rakahs: rakahs)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(rakahs >= Ratiba.dayRakahs ? T("r20_house_today") : T("r20_left_today", Ratiba.dayRakahs - rakahs, Ratiba.dayRakahs)).font(.headline)
                        Text(t: "r20_house_hadith").font(.caption).foregroundStyle(Ui.secondary)
                        if model.prefs.prayerLog { Text(T("r20_counter", model.number(rakahs * RatibaText.perRakah), model.number(Ratiba.dayRakahs * RatibaText.perRakah)))
                            .font(.caption.weight(.bold)).foregroundStyle(Ui.goldInk) }
                    }
                }
                HStack(spacing: 8) {
                    stat("r20_streak", log.rawatibStreak(day, jumuah: model.prefs.jumuah))
                    stat("r20_month", log.rawatibDays(day, 30))
                    stat("r20_houses", log.rawatibDays(day, 365))
                }
            }
        }
    }
    private func stat(_ key: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text(model.number(value)).font(.title3.weight(.bold)).contentTransition(.numericText())
            Text(t: key).font(.caption2).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).lineLimit(2)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 10)
        .background(Ui.selected, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    private func row(_ r: Ratiba, _ on: Bool, _ day: CivilDate) -> some View {
        let event = model.days.first { $0.date == day }?.events.first { $0.prayer == r.prayer }
        // Before its adhan a sunnah cannot have been prayed; a mark made can always be taken back.
        let early = !on && event.map { $0.time > model.now } ?? false
        return Button {
            model.record { $0.log.setRatiba(day, r, !on) }
            Haptic.tap(model.prefs.haptics)
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(on ? Ui.solid : Madar.green.opacity(0.14))
                    if on { Image(systemName: "checkmark").font(.headline).foregroundStyle(.white) }
                    else { Text(model.number(r.rakahs)).font(.headline).foregroundStyle(Ui.mint) }
                }.frame(width: 44, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t: RatibaText.title(r, jumuah: event.map(model.prefs.isJumuah) ?? false)).font(.body.weight(.semibold))
                    Text(([T(r.rakahs == 4 ? "r20_four" : "r20_two")] + [window(r, event)].compactMap { $0 }).joined(separator: " · "))
                        .font(.caption).foregroundStyle(Ui.secondary)
                }
                Spacer(minLength: 4)
                Text(t: on ? "r20_prayed" : "r20_mark").font(.caption.weight(.bold)).foregroundStyle(on ? Ui.mint : Ui.secondary)
            }
            .padding(.horizontal, 10).padding(.vertical, 8).contentShape(Rectangle())
        }
        .buttonStyle(.plain).disabled(early).opacity(early ? 0.55 : 1)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("rawatib." + r.rawValue)
    }
    /// When it is prayed today, from the adhan and the iqama of this mosque.
    private func window(_ r: Ratiba, _ event: PrayerEvent?) -> String? {
        guard let e = event, !model.prefs.isJumuah(e) else { return nil }
        let iqama = e.time.addingTimeInterval(Double(model.prefs.iqama(e)) * 60)
        return r.before ? T("r20_window_before", model.time(e.time), model.time(iqama)) : T("r20_window_after", model.time(iqama))
    }
    private func week(_ log: PrayerLog, _ day: CivilDate) -> some View {
        var style = Date.FormatStyle.dateTime.weekday(.abbreviated)
        style.timeZone = TimeZone(identifier: "UTC")!
        return GlassCard {
            HStack(spacing: 6) {
                ForEach((0..<7).reversed(), id: \.self) { back in
                    let d = day.adding(days: -back)
                    let n = log.rawatibRakahs(d)
                    VStack(spacing: 6) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Ui.track)
                            RoundedRectangle(cornerRadius: 10, style: .continuous).fill(n >= Ratiba.dayRakahs ? Ui.goldInk : Madar.green.opacity(0.75))
                                .frame(height: 64 * CGFloat(n) / CGFloat(Ratiba.dayRakahs))
                        }.frame(height: 64)
                        Text(d.utcStart.addingTimeInterval(43_200).formatted(style)).font(.caption2).foregroundStyle(back == 0 ? Ui.text : Ui.secondary).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement().accessibilityLabel(d.utcStart.addingTimeInterval(43_200).formatted(style) + " " + T("r20_ring", n, Ratiba.dayRakahs))
                }
            }
        }
    }
}

// MARK: Setup: the iqama at the person's mosque

struct SetupIqamaStep: View {
    @EnvironmentObject private var model: AppModel
    @Binding var iqama: Bool
    var body: some View {
        let today = model.days.first { $0.date == CivilDate(model.now, in: model.prefs.city.timeZone) }
        Group {
            VStack(alignment: .leading, spacing: 6) {
                Text(t: "s20_iqama_title").font(.largeTitle.weight(.bold))
                Text(t: "s20_iqama_help").font(.subheadline).foregroundStyle(Ui.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading).padding(.top, 10)
            GlassCard {
                Toggle(isOn: $iqama) {
                    HStack(spacing: 12) {
                        IconBadge(symbol: "person.3.fill", color: Color(hex: 0xC8893A))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t: "alerts.iqama").font(.body.weight(.semibold))
                            Text(t: "alerts.iqama_help").font(.caption).foregroundStyle(Ui.secondary)
                        }
                    }
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t: "s20_presets").font(.headline)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                        preset("s20_preset_default", nil)
                        preset("s20_preset_10", 10)
                        preset("s20_preset_15", 15)
                        preset("s20_preset_20", 20)
                    }
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    Text(t: "s20_minutes_help").font(.caption).foregroundStyle(Ui.secondary)
                    ForEach(Prayer.daily, id: \.self) { p in
                        prayerRow(p, today?.time(p))
                        if p != .isha { Divider() }
                    }
                }
            }
        }
    }
    private func preset(_ key: String, _ minutes: Int?) -> some View {
        let on = Prayer.daily.allSatisfy { p in model.prefs.iqamaClock[p] == nil && model.prefs.iqama(p) == (minutes ?? defaultIqamaMinutes[p] ?? 15) }
        return Button {
            var d = model.prefs
            for p in Prayer.daily { d.iqamaMinutes[p] = minutes ?? defaultIqamaMinutes[p]; d.iqamaClock[p] = nil }
            d.activeMosque = nil
            model.prefs = d
            Haptic.tap(model.prefs.haptics)
        } label: {
            Text(t: key).font(.subheadline.weight(on ? .semibold : .regular)).multilineTextAlignment(.center)
                .foregroundStyle(on ? .white : Ui.text).frame(maxWidth: .infinity, minHeight: 44).padding(.horizontal, 6)
                .background(on ? AnyShapeStyle(Ui.solid) : AnyShapeStyle(Color.primary.opacity(0.06)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("setup.iqama." + (minutes.map(String.init) ?? "default"))
    }
    private var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = model.prefs.city.timeZone; return c }
    @ViewBuilder private func prayerRow(_ p: Prayer, _ adhan: Date?) -> some View {
        let fixed = model.prefs.iqamaClock[p] != nil
        VStack(alignment: .leading, spacing: 6) {
            if fixed {
                DatePicker(p.title, selection: clock(p), displayedComponents: .hourAndMinute).environment(\.timeZone, model.prefs.city.timeZone)
            } else {
                Stepper(value: Binding(get: { model.prefs.iqama(p) }, set: { model.prefs.iqamaMinutes[p] = $0; model.prefs.activeMosque = nil }), in: 1...120) {
                    HStack { Text(p.title); Spacer(); Text(T("minutes_ios", model.number(model.prefs.iqama(p)))).foregroundStyle(Ui.mint).contentTransition(.numericText()) }
                }
            }
            HStack {
                if let adhan { Text(T("system_adhan") + " " + model.time(adhan)).font(.caption).foregroundStyle(Ui.secondary) }
                Spacer()
                Toggle(T("iqama_clock_title_ios"), isOn: Binding(get: { fixed }, set: { on in
                    var d = model.prefs
                    d.iqamaClock[p] = on ? suggested(p, adhan) : nil
                    d.activeMosque = nil
                    model.prefs = d
                })).toggleStyle(.button).font(.caption).controlSize(.small)
            }
        }
    }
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

// MARK: Quran settings in one place

struct QuranSettingsView: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage(TahfizKeys.enabled) private var tahfiz = false
    @State private var showPlan = false
    var body: some View {
        Form {
            Section { Text(t: "qs20_intro").font(.subheadline).foregroundStyle(Ui.secondary) }
            Section {
                Picker(T("qs20_theme"), selection: $model.prefs.readingMode) {
                    Text(t: "qs20_follow").tag(ReadingMode.system)
                    Text(t: "qs20_paper").tag(ReadingMode.paper)
                    Text(t: "qs20_night").tag(ReadingMode.night)
                    Text(t: "reading_mode_custom").tag(ReadingMode.custom)
                }
                Toggle(isOn: $model.prefs.tajweed) { label("qs20_tajweed", "qs20_tajweed_help") }
                Picker(T("mushaf_view"), selection: $model.prefs.mushafFlow) {
                    Text(t: "mushaf_view_page").tag(false)
                    Text(t: "mushaf_reflow").tag(true)
                }
                Toggle(isOn: $model.prefs.mushafAwake) { label("qs20_awake", "qs20_awake_help") }
                NavigationLink { ReadingStyleSheet().readableForm().navigationTitle(T("quran_settings_ios")) } label: { Label(T("quran_settings_ios"), systemImage: "paintpalette") }
            } header: { Text(t: "qs20_look") } footer: { Text(t: "qs20_look_help") }
            Section {
                Button { showPlan = true } label: { Label(T("mushaf_plan_title"), systemImage: "target") }
                Toggle(T("wird_reminder_title"), isOn: $model.prefs.wirdReminder)
                if model.prefs.wirdReminder {
                    Picker(T("wird_reminder_after", ""), selection: $model.prefs.wirdReminderAfter) { ForEach([Prayer.fajr, .asr, .isha], id: \.self) { Text($0.title).tag($0) } }
                }
                Toggle(T("mushaf_auto_title"), isOn: $model.prefs.autoRecord)
                Toggle(T("kahf_reminder"), isOn: $model.prefs.kahfReminder)
            } header: { Text(t: "qs20_khatma") } footer: { Text(t: "qs20_khatma_help") }
            Section {
                Toggle(isOn: $tahfiz) { label("t20_title", "qs20_tahfiz_help") }.accessibilityIdentifier("quran.tahfiz.toggle")
                if tahfiz { NavigationLink { TahfizHomeView() } label: { Label(T("qs20_open_tahfiz"), systemImage: "person.2.wave.2") } }
            } header: { Text(t: "qs20_hifz") } footer: { Text(t: "qs20_hifz_help") }
        }
        .readableForm()
        .navigationTitle(T("qs20_title"))
        // Without the circle its reminder has nothing to say.
        .onChange(of: tahfiz) { _, on in if !on { model.prefs.circleReminder = false } }
        .onChange(of: model.prefs.wirdReminder) { _, on in if on { Task { _ = await model.requestNotifications() } } }
        .onChange(of: model.prefs.kahfReminder) { _, on in if on { Task { _ = await model.requestNotifications() } } }
        .sheet(isPresented: $showPlan) { PlanSheet().presentationDetents([.medium, .large]) }
    }
    private func label(_ title: String, _ help: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(t: title); Text(t: help).font(.caption).foregroundStyle(Ui.secondary) }
    }
}

// MARK: The family hifz circle

enum TahfizKeys { static let enabled = "tahfiz.enabled" }

/// What the circle keeps: the children, and the parent's code as a salted digest.
struct TahfizFile: Codable, Sendable {
    var students: [Student] = []
    var salt: String?
    var hash: String?
    private static let key = "najwa.tahfiz"
    static func stored() -> TahfizFile? {
        guard let d = SettingsStore.defaults.data(forKey: key), let f = try? JSONDecoder().decode(TahfizFile.self, from: d) else { return nil }
        return f.sanitized()
    }
    func store() { if let d = try? JSONEncoder().encode(self) { SettingsStore.defaults.set(d, forKey: Self.key) } }
    func sanitized() -> TahfizFile {
        var f = self
        var ids = Set<String>()
        f.students = Array(students.map { $0.sanitized() }.filter { !$0.name.isEmpty && ids.insert($0.id).inserted }.prefix(20))
        if salt == nil || hash == nil { f.salt = nil; f.hash = nil }
        return f
    }
}

/// The children and the parent's code, kept on this phone only.
@MainActor final class TahfizModel: ObservableObject {
    static let shared = TahfizModel()
    typealias File = TahfizFile
    @Published private(set) var file: File

    init() { file = TahfizFile.stored() ?? TahfizFile() }
    private func save() { file.store() }
    /// From a backup: the circle as it was saved, replacing this one.
    func restore(_ f: File) { file = f.sanitized(); save() }
    var students: [Student] { file.students }
    func student(_ id: String) -> Student? { file.students.first { $0.id == id } }
    func put(_ s: Student) {
        let s = s.sanitized()
        guard !s.name.isEmpty else { return }
        if let i = file.students.firstIndex(where: { $0.id == s.id }) { file.students[i] = s } else if file.students.count < 20 { file.students.append(s) }
        save()
    }
    func remove(_ id: String) { file.students.removeAll { $0.id == id }; save() }
    var hasCode: Bool { file.hash != nil }
    private static func digest(_ code: String, _ salt: String) -> String { SHA256.hash(data: Data((salt + code).utf8)).map { String(format: "%02x", $0) }.joined() }
    func setCode(_ code: String?) {
        if let code, !code.isEmpty {
            let salt = UUID().uuidString
            file.salt = salt; file.hash = Self.digest(code, salt)
        } else { file.salt = nil; file.hash = nil }
        save()
    }
    func check(_ code: String) -> Bool { guard let salt = file.salt, let hash = file.hash else { return true }; return Self.digest(code, salt) == hash }
}

enum TahfizLook {
    static let colors: [UInt32] = [0x2E8B6E, 0x2F7BD6, 0xC8893A, 0x8A5CD0, 0xD9534A, 0x1A9AA0, 0xB5487E, 0x6B7A2E]
    static func color(_ i: Int) -> Color { Color(hex: colors[min(max(i, 0), colors.count - 1)]) }
    static func rungKey(_ p: PageProgress?) -> String { p?.mastered == true ? "t20_l_mastered" : p?.memorized == true ? "t20_l_memorized" : "t20_l_new" }
    static func rungColor(_ p: PageProgress?) -> Color {
        guard let p, p.memorized else { return Ui.track }
        return p.mastered ? Ui.goldInk : Madar.green.opacity(0.18 + 0.08 * Double(min(p.rung, 4)))
    }
    /// The four marks of an ayah, the same in the recitation and in the links; each holds white words.
    static func markColor(_ k: AyahMark) -> Color { switch k { case .clean: Ui.solid; case .hesitation: Color(hex: 0x854F0B); case .prompted: Color(hex: 0xA3520A); case .missed: Color(hex: 0xA93B2C) } }
    static func gradeKey(_ score: Int) -> String { "t20_g_" + TahfizScore.grade(score).rawValue }
    static func gradeColor(_ score: Int) -> Color {
        switch TahfizScore.grade(score) { case .excellent: Color(hex: 0x854F0B); case .veryGood, .good: Ui.solid; case .again: Color(hex: 0xA93B2C) }
    }
}

/// The share of the mushaf memorized, as a thin bar.
struct PathBar: View {
    let student: Student
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Ui.track)
                Capsule().fill(TahfizLook.color(student.color)).frame(width: max(g.size.width * CGFloat(student.memorized) / CGFloat(Tahfiz.pages), student.memorized > 0 ? 6 : 0))
            }
        }.frame(height: 6).accessibilityHidden(true)
    }
}

struct TahfizHomeView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var circle = TahfizModel.shared
    @State private var editing: Student?
    @State private var codeSheet = false
    @AppStorage(TahfizViewMode.teacher) private var teacher = false
    var body: some View {
        ToolPage(title: "t20_title") {
            Text(t: "t20_intro").font(.subheadline).foregroundStyle(Ui.secondary).frame(maxWidth: .infinity, alignment: .leading)
            if circle.students.isEmpty { how }
            if circle.students.count >= 2 {
                Picker("", selection: $teacher) { Text(t: "c22_view_family").tag(false); Text(t: "c22_view_teacher").tag(true) }
                    .pickerStyle(.segmented).accessibilityIdentifier("tahfiz.mode")
            }
            if teacher && circle.students.count >= 2 { TeacherCircle(students: circle.students) }
            else {
                ForEach(circle.students) { s in
                    NavigationLink { TahfizStudentView(id: s.id) } label: { card(s) }.buttonStyle(.plain)
                }
            }
            Button { editing = Student(id: UUID().uuidString, name: "", color: circle.students.count % TahfizLook.colors.count) } label: {
                Label(T("t20_add"), systemImage: "person.badge.plus").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
            }.prominent().accessibilityIdentifier("tahfiz.add")
            TahfizCircleTools()
            GlassCard {
                HStack(spacing: 12) {
                    SoftBadge(symbol: "lock.fill")
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "t20_code").font(.headline)
                        Text(t: "t20_code_help").font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Spacer(minLength: 4)
                    Button(T(circle.hasCode ? "t20_code_change" : "t20_code_set")) { codeSheet = true }.buttonStyle(.glass)
                }
            }
            Text(t: "t20_private").font(.caption2).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
        }
        .sheet(item: $editing) { s in StudentEditor(student: s, isNew: circle.student(s.id) == nil) }
        .sheet(isPresented: $codeSheet) { CodeSetter() }
    }
    private var how: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                step("1.circle.fill", "t20_how1", "t20_how1_help")
                step("2.circle.fill", "t20_how2", "t20_how2_help")
                step("3.circle.fill", "t20_how3", "t20_how3_help")
            }
        }
    }
    private func step(_ symbol: String, _ title: String, _ help: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.title2).foregroundStyle(Ui.mint)
            VStack(alignment: .leading, spacing: 2) { Text(t: title).font(.headline); Text(t: help).font(.caption).foregroundStyle(Ui.secondary) }
        }
    }
    private func card(_ s: Student) -> some View {
        let tasks = s.due(model.day).count + (s.wantsNew(model.day) ? 1 : 0)
        return GlassCard(tint: TahfizLook.color(s.color), interactive: true) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Text(String(s.name.prefix(1))).font(.title2.weight(.bold)).foregroundStyle(.white)
                        .frame(width: 46, height: 46).background(TahfizLook.color(s.color).gradient, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.name).font(.headline)
                        Text(T("t20_memorized_of", s.memorized, s.mastered)).font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Spacer(minLength: 4)
                    if tasks > 0 {
                        Text(T("t20_today_tasks", tasks)).font(.caption.weight(.bold)).foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 5).background(Color(hex: 0xB4471B), in: Capsule())
                    }
                }
                PathBar(student: s)
                Text(T("t20_path_share", NajwaFormat.render(String(format: "%.1f", 100 * Double(s.memorized) / Double(Tahfiz.pages)), model.prefs.digits)))
                    .font(.caption2).foregroundStyle(Ui.secondary)
            }
        }
    }
}

struct StudentEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var circle = TahfizModel.shared
    @State var student: Student
    let isNew: Bool
    @State private var confirmDelete = false
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(T("t20_name"), text: $student.name).accessibilityIdentifier("tahfiz.name")
                    HStack(spacing: 10) {
                        ForEach(TahfizLook.colors.indices, id: \.self) { i in
                            Circle().fill(TahfizLook.color(i)).frame(width: 30, height: 30)
                                .overlay { if student.color == i { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white) } }
                                .onTapGesture { student.color = i }
                                .accessibilityElement().accessibilityLabel(T("color_n_ios", i + 1)).accessibilityAddTraits(student.color == i ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                }
                Section {
                    Picker(T("t20_direction"), selection: $student.direction) {
                        Text(t: "t20_dir_nas").tag(TahfizDirection.fromNas)
                        Text(t: "t20_dir_fatihah").tag(TahfizDirection.fromFatihah)
                    }
                    Stepper(T("t20_per_week", student.newPerWeek), value: $student.newPerWeek, in: 1...7)
                }
                Section {
                    TextField(T("t20_promise_what"), text: $student.promise)
                    Stepper(value: $student.promiseAt, in: 0...Tahfiz.pages, step: 5) { LabeledContent(T("t20_promise_at"), value: model.number(student.promiseAt)) }
                } header: { Text(t: "t20_promise") }
                if !isNew {
                    Section { Button(T("t20_delete"), role: .destructive) { confirmDelete = true } }
                }
            }
            .navigationTitle(T(isNew ? "t20_add" : "t20_edit"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("action_cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("action_save")) { circle.put(student); dismiss() }
                        .disabled(student.name.trimmingCharacters(in: .whitespaces).isEmpty).accessibilityIdentifier("tahfiz.save")
                }
            }
            .confirmationDialog(T("t20_delete"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(T("t20_delete"), role: .destructive) { circle.remove(student.id); Recitations.remove(student.id); dismiss() }
            } message: { Text(T("t20_delete_help", student.name)) }
        }
    }
}

struct CodeSetter: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var circle = TahfizModel.shared
    @State private var code = ""
    @State private var again = ""
    /// The code there is now, asked for before anything about it changes.
    @State private var current = ""
    @State private var known = false
    @State private var wrong = false
    private var open: Bool { known || !circle.hasCode }
    var body: some View {
        NavigationStack {
            Form {
                if !open {
                    Section {
                        SecureField(T("t20_code_enter"), text: $current).keyboardType(.numberPad).accessibilityIdentifier("tahfiz.code.current")
                        Button(T("setup.next")) { known = circle.check(current); wrong = !known; if wrong { current = "" } }.disabled(current.isEmpty)
                    } footer: { if wrong { Text(t: "t20_code_wrong").foregroundStyle(Ui.coral) } }
                    // A forgotten code opens with the phone's own passcode, never without any.
                    Section { Button(T("t20_code_forgot_ios")) { forgot() } } footer: { Text(t: "t20_code_forgot_help_ios") }
                }
                if open { Section {
                    SecureField(T("t20_code"), text: $code).keyboardType(.numberPad)
                    SecureField(T("t20_code_again"), text: $again).keyboardType(.numberPad)
                } footer: { Text(t: "t20_code_set_help") } }
                if open, circle.hasCode { Section { Button(T("t20_code_remove"), role: .destructive) { circle.setCode(nil); dismiss() } } }
            }
            .navigationTitle(T("t20_code"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("action_cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(T("action_save")) { circle.setCode(code); dismiss() }
                        .disabled(!open || !(4...6).contains(code.count) || !code.allSatisfy(\.isASCIIDigitLike) || code != again)
                }
            }
        }
        .presentationDetents([.medium])
    }
}

extension CodeSetter {
    private func forgot() {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: nil) else { wrong = false; return }
        Task { if (try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: T("t20_code_forgot_help_ios"))) == true { known = true } }
    }
}

private extension Character { var isASCIIDigitLike: Bool { ("0"..."9").contains(self) } }

struct TahfizStudentView: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var circle = TahfizModel.shared
    let id: String
    @State private var juz = 30
    @State private var editing: Student?
    @State private var reciting: Int?
    @State private var linking = false
    var body: some View {
        if let s = circle.student(id) {
            ToolPage(title: "t20_title") {
                header(s)
                today(s)
                metrics(s)
                if let m = model.mushaf { HifzForecast(student: s, mushaf: m) }
                HifzCalendar(student: s)
                if let m = model.mushaf { HifzBadges(student: s, mushaf: m) }
                if let m = model.mushaf { path(s, m); slips(s, m) }
                if s.promiseAt > 0 && !s.promise.isEmpty { promise(s) }
                sessions(s)
                ShareLink(item: report(s)) { Label(T("t20_share"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.glass)
                ShareLink(item: HifzRecordFile(student: s), preview: SharePreview(T("c22_send_text", s.name))) {
                    Label(T("c22_send"), systemImage: "arrow.left.arrow.right").frame(maxWidth: .infinity).padding(.vertical, 6)
                }.buttonStyle(.glass).accessibilityIdentifier("tahfiz.send")
                Text(t: "c22_send_help").font(.caption2).foregroundStyle(Ui.secondary)
                if let m = model.mushaf { RecordingsCard(student: s, mushaf: m) }
            }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(T("t20_edit")) { editing = s } } }
            .sheet(item: $editing) { s in StudentEditor(student: s, isNew: false) }
            .navigationDestination(item: $reciting) { page in TahfizSessionView(id: id, page: page) }
            .navigationDestination(isPresented: $linking) { TahfizLinksView(id: id) }
            .onAppear { if let next = s.nextNew() { juz = Mushaf.juz(page: next) } }
        } else {
            ContentUnavailableView(T("t20_title"), systemImage: "person.crop.circle.badge.questionmark")
        }
    }
    private func header(_ s: Student) -> some View {
        HStack(spacing: 14) {
            Text(String(s.name.prefix(1))).font(.largeTitle.weight(.bold)).foregroundStyle(.white)
                .frame(width: 64, height: 64).background(TahfizLook.color(s.color).gradient, in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(s.name).font(.title2.weight(.bold))
                Text(T("t20_memorized_of", s.memorized, s.mastered)).font(.subheadline).foregroundStyle(Ui.secondary)
                PathBar(student: s)
            }
        }
    }
    private func today(_ s: Student) -> some View {
        let due = s.due(model.day)
        return VStack(spacing: 10) {
            SectionTitle(key: "t20_today")
            if s.wantsNew(model.day), let next = s.nextNew() { task(next, "t20_new_page", "sparkles", TahfizLook.color(s.color)) }
            ForEach(due.prefix(5), id: \.self) { p in task(p, "t20_review", "arrow.triangle.2.circlepath", Madar.green) }
            // The teacher's test across everything memorized: once a day, from two pages on.
            if s.canLink {
                if s.linkedToday(model.day) {
                    GlassCard { Label(T("h21_links_today"), systemImage: "checkmark.circle.fill").foregroundStyle(Ui.mint) }
                } else {
                    Button { linking = true } label: {
                        GlassCard(tint: Color(hex: 0x8A5CD0), interactive: true) {
                            HStack(spacing: 12) {
                                IconBadge(symbol: "link", color: Color(hex: 0x8A5CD0))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t: "h21_f_links").font(.caption).foregroundStyle(Ui.secondary)
                                    Text(T("h21_links_task", TahfizLinks.count)).font(.headline)
                                }
                                Spacer(minLength: 4)
                                Text(t: "t20_recite").font(.subheadline.weight(.bold)).foregroundStyle(Ui.mint)
                            }
                        }
                    }.buttonStyle(.plain).accessibilityIdentifier("tahfiz.links")
                }
            }
            if due.isEmpty && !s.wantsNew(model.day) {
                GlassCard { Label(T("t20_all_done"), systemImage: "checkmark.seal.fill").foregroundStyle(Ui.mint) }
            }
        }
    }
    private func task(_ page: Int, _ kind: String, _ symbol: String, _ color: Color) -> some View {
        Button { reciting = page } label: {
            GlassCard(tint: color, interactive: true) {
                HStack(spacing: 12) {
                    IconBadge(symbol: symbol, color: color)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: kind).font(.caption).foregroundStyle(Ui.secondary)
                        Text(T("t20_page", page) + (model.mushaf.map { " · " + $0.surah(on: page).name } ?? "")).font(.headline)
                    }
                    Spacer(minLength: 4)
                    Text(t: "t20_recite").font(.subheadline.weight(.bold)).foregroundStyle(Ui.mint)
                }
            }
        }.buttonStyle(.plain).accessibilityIdentifier("tahfiz.recite.\(page)")
    }
    private func metrics(_ s: Student) -> some View {
        let letters = model.mushaf.map { m in s.sessions.filter { $0.kind != .links }.reduce(0) { sum, x in sum + m.letters(from: m.firstIndex(x.page), count: m.page(x.page).count) } } ?? 0
        return VStack(spacing: 10) {
            HStack(spacing: 8) {
                metric("t20_m_memorized", s.memorized)
                metric("t20_m_mastered", s.mastered)
                metric("t20_m_streak", s.streak(model.day))
            }
            Text(T("t20_hasanat", model.number(letters * 10))).font(.caption.weight(.bold)).foregroundStyle(Ui.goldInk).frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func metric(_ key: String, _ value: Int) -> some View {
        VStack(spacing: 2) {
            Text(model.number(value)).font(.title3.weight(.bold))
            Text(t: key).font(.caption2).foregroundStyle(Ui.secondary)
        }.frame(maxWidth: .infinity).padding(.vertical, 10).background(Ui.selected, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
    private func path(_ s: Student, _ m: Mushaf) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(key: "t20_path")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach((1...30).reversed(), id: \.self) { j in
                        let on = juz == j
                        Button { juz = j } label: {
                            Text(model.number(j)).font(.subheadline.weight(on ? .bold : .regular)).foregroundStyle(on ? .white : Ui.text)
                                .frame(minWidth: 36, minHeight: 36).background(on ? AnyShapeStyle(Ui.solid) : AnyShapeStyle(Color.primary.opacity(0.06)), in: Capsule())
                        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 6) {
                        ForEach(Array(Mushaf.juzPages(juz)), id: \.self) { p in
                            let progress = s.pages[p]
                            Button { reciting = p } label: {
                                VStack(spacing: 0) {
                                    Text(model.number(p)).font(.caption.weight(.semibold)).foregroundStyle(progress?.mastered == true ? Ui.bg : Ui.text)
                                    if progress?.mastered == true { Image(systemName: "star.fill").font(.system(size: 8)).foregroundStyle(Ui.bg) }
                                }
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(TahfizLook.rungColor(progress), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }.buttonStyle(.plain).accessibilityLabel(T("t20_page", p) + " · " + T(TahfizLook.rungKey(progress)))
                        }
                    }
                    HStack(spacing: 14) {
                        legend(Ui.track, "t20_l_new"); legend(Madar.green.opacity(0.34), "t20_l_memorized"); legend(Ui.goldInk, "t20_l_mastered")
                    }.font(.caption2).foregroundStyle(Ui.secondary)
                }
            }
        }
    }
    private func legend(_ c: Color, _ key: String) -> some View { HStack(spacing: 4) { RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 12, height: 12); Text(t: key) } }
    @ViewBuilder private func slips(_ s: Student, _ m: Mushaf) -> some View {
        let worst = s.slips.sorted { ($0.value, -$0.key) > ($1.value, -$1.key) }.prefix(5)
        if !worst.isEmpty {
            SectionTitle(key: "t20_slips")
            GlassCard(padding: 8) {
                VStack(spacing: 0) {
                    ForEach(Array(worst), id: \.key) { item in
                        let v = item.key, n = item.value
                        let verse = m.verses[v]
                        Button { model.reader = ReaderTarget(page: m.page(ofVerse: v), verse: v) } label: {
                            HStack(spacing: 10) {
                                Text(model.number(n)).font(.caption.weight(.bold)).foregroundStyle(Madar.night).frame(width: 28, height: 28).background(Madar.coral, in: Circle())
                                Text(verse.text).font(.custom(MushafFont.name, size: 18)).lineLimit(1).environment(\.layoutDirection, .rightToLeft)
                                Spacer(minLength: 4)
                                Text(m.surahs[verse.sura - 1].name + " " + Mushaf.arabicDigits(verse.aya)).font(.caption).foregroundStyle(Ui.secondary)
                            }.padding(8).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
    private func promise(_ s: Student) -> some View {
        GlassCard(tint: Ui.goldInk) {
            VStack(alignment: .leading, spacing: 8) {
                Label(T("t20_promise") + ": " + s.promise, systemImage: "gift.fill").font(.headline)
                ProgressView(value: Double(min(s.memorized, s.promiseAt)), total: Double(s.promiseAt)).tint(Ui.goldInk)
                Text(s.memorized >= s.promiseAt ? T("t20_promise_done") : T("t20_promise_left", s.promiseAt - s.memorized)).font(.caption).foregroundStyle(Ui.secondary)
            }
        }
    }
    @ViewBuilder private func sessions(_ s: Student) -> some View {
        if !s.sessions.isEmpty {
            SectionTitle(key: "t20_sessions")
            GlassCard(padding: 10) {
                VStack(spacing: 8) {
                    ForEach(Array(s.sessions.suffix(6).reversed().enumerated()), id: \.offset) { pair in
                        let x = pair.element
                        HStack {
                            Text(x.kind == .links ? T("h21_f_links") : T("t20_page", x.page)).font(.subheadline.weight(.semibold))
                            if x.kind != .links { Text(t: x.kind == .new ? "t20_new_page" : "t20_review").font(.caption).foregroundStyle(Ui.secondary) }
                            Spacer()
                            Text(model.number(x.score)).font(.subheadline.weight(.bold))
                            Text(t: TahfizLook.gradeKey(x.score)).font(.caption.weight(.bold)).foregroundStyle(.white)
                                .padding(.horizontal, 8).padding(.vertical, 3).background(TahfizLook.gradeColor(x.score), in: Capsule())
                        }
                    }
                }
            }
        }
    }
    private func report(_ s: Student) -> String {
        let week = s.sessions.filter { $0.date >= model.day.adding(days: -6) }
        let avg = week.isEmpty ? 0 : week.reduce(0) { $0 + $1.score } / week.count
        var lines = [T("t20_report_title", s.name), T("t20_report_line1", s.memorized, s.mastered), T("t20_report_line2", week.count, s.newThisWeek(model.day), avg)]
        let due = s.due(model.day)
        if !due.isEmpty { lines.append(T("t20_report_due", due.prefix(5).map { model.number($0) }.joined(separator: T("list_separator_ios")))) }
        if let next = s.nextNew(), let m = model.mushaf { lines.append(T("t20_report_next", next, m.surah(on: next).name)) }
        if let m = model.mushaf {
            let weak = s.slips.sorted { $0.value > $1.value }.prefix(3).map { m.surahs[m.verses[$0.key].sura - 1].name + " " + Mushaf.arabicDigits(m.verses[$0.key].aya) }
            if !weak.isEmpty { lines.append(T("t20_report_slips", weak.joined(separator: T("list_separator_ios")))) }
        }
        lines.append(T("t20_report_footer"))
        return lines.joined(separator: "\n")
    }
}

/// One recitation: the page veiled, each ayah marked by the parent, and the result.
struct TahfizSessionView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var circle = TahfizModel.shared
    let id: String
    let page: Int
    @State private var unlocked = false
    @State private var code = ""
    @State private var wrong = false
    @State private var marks: [Int: AyahMark] = [:]
    @State private var shown: Set<Int> = []
    @State private var revealAll = false
    @State private var started = Date()
    @State private var result: Student?
    @State private var askUnmarked = false
    @State private var earned: [Milestone] = []
    @State private var tafsirAt: Int?
    var body: some View {
        Group {
            if circle.hasCode && !unlocked { gate } else if let m = model.mushaf, let s = circle.student(id) { recitation(m, s) } else { ProgressView() }
        }
        .background { BrandBackground() }
        .navigationTitle(T("t20_page", page))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { started = Date() }
        .sheet(item: Binding(get: { tafsirAt.map(TafsirAt.init) }, set: { tafsirAt = $0?.id })) { TafsirView(index: $0.id) }
        .alert(result.map { T("t20_result_score", $0.pages[page]?.lastScore ?? 0) } ?? "", isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil; dismiss() } })) {
            Button(T("mushaf_done")) { result = nil; dismiss() }
        } message: { Text(resultText) }
    }
    private var gate: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(Ui.mint)
            Text(t: "t20_code_enter").font(.title2.weight(.bold))
            Text(t: "t20_code_enter_help").font(.subheadline).foregroundStyle(Ui.secondary)
            SecureField(T("t20_code"), text: $code).keyboardType(.numberPad).textFieldStyle(.roundedBorder).frame(maxWidth: 220).multilineTextAlignment(.center)
            if wrong { Text(t: "t20_code_wrong").font(.footnote).foregroundStyle(Ui.amber) }
            Button(T("setup.next")) { if circle.check(code) { unlocked = true; started = Date() } else { wrong = true; code = "" } }.prominent()
        }.padding(30).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func recitation(_ m: Mushaf, _ s: Student) -> some View {
        let verses = Array(m.page(page).indices)
        let weak = Set(s.weakest(verses, limit: 10))
        return ScrollView {
            VStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(s.name + " · " + m.surah(on: page).name).font(.headline)
                    Text(t: "t20_session_help").font(.caption).foregroundStyle(Ui.secondary)
                    HStack {
                        Button { tafsirAt = verses.first } label: { Label(T("f22_understand"), systemImage: "text.book.closed").font(.subheadline.weight(.bold)) }
                            .buttonStyle(.glass).accessibilityIdentifier("tahfiz.understand")
                        Spacer()
                        RecordButton(student: s.id, page: page)
                    }
                    if !weak.isEmpty { Label(T("t20_weak_first", weak.count), systemImage: "exclamationmark.triangle.fill").font(.caption.weight(.semibold)).foregroundStyle(Ui.coral) }
                    Toggle(T("t20_reveal_all"), isOn: $revealAll).font(.subheadline)
                }.frame(maxWidth: .infinity, alignment: .leading)
                ForEach(verses, id: \.self) { v in verseCard(m, v, weak.contains(v)) }
                Text(T("t20_live_score", TahfizScore.of(verses.map { marks[$0] ?? .clean }))).font(.headline).contentTransition(.numericText())
                Button { if marks.isEmpty && verses.count >= 3 { askUnmarked = true } else { finish(s, verses) } } label: { Text(t: "t20_finish").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8) }
                    .prominent().accessibilityIdentifier("tahfiz.finish")
                    // A page left all clean is often a parent who forgot to mark: ask once before it counts.
                    .confirmationDialog(T("t20_unmarked_title"), isPresented: $askUnmarked, titleVisibility: .visible) {
                        Button(T("t20_unmarked_yes")) { finish(s, verses) }
                        Button(T("t20_unmarked_back"), role: .cancel) {}
                    } message: { Text(t: "t20_unmarked_text") }
            }
            .padding(.horizontal, 18).padding(.bottom, 30).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
    }
    private func verseCard(_ m: Mushaf, _ v: Int, _ weak: Bool) -> some View {
        let verse = m.verses[v]
        let open = revealAll || shown.contains(v)
        let first = verse.text.split(separator: " ").first.map(String.init) ?? ""
        let mark = marks[v] ?? .clean
        return GlassCard(padding: 12, tint: weak ? Madar.coral : nil) {
            VStack(alignment: .trailing, spacing: 10) {
                Button { if shown.contains(v) { shown.remove(v) } else { shown.insert(v) } } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Text(Mushaf.arabicDigits(verse.aya)).font(.caption.weight(.bold)).foregroundStyle(Ui.secondary)
                            .frame(width: 26, height: 26).background(Color.primary.opacity(0.06), in: Circle())
                        if open {
                            Text(verse.text).font(.custom(MushafFont.name, size: 22)).lineSpacing(8).frame(maxWidth: .infinity, alignment: .trailing).multilineTextAlignment(.trailing)
                        } else {
                            HStack(spacing: 8) {
                                Text(first).font(.custom(MushafFont.name, size: 22))
                                Capsule().fill(Ui.track).frame(height: 12)
                            }.frame(maxWidth: .infinity, alignment: .trailing)
                        }
                    }.environment(\.layoutDirection, .rightToLeft).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityHint(T("t20_reveal"))
                HStack(spacing: 6) {
                    ForEach(AyahMark.allCases, id: \.self) { k in
                        let on = mark == k
                        Button { marks[v] = k; Haptic.tap(model.prefs.haptics) } label: {
                            Text(t: "t20_mark_" + k.rawValue.lowercased()).font(.caption.weight(on ? .bold : .regular)).lineLimit(1).minimumScaleFactor(0.7)
                                .foregroundStyle(on ? .white : Ui.text).frame(maxWidth: .infinity, minHeight: 34)
                                .background(on ? AnyShapeStyle(color(k)) : AnyShapeStyle(Color.primary.opacity(0.06)), in: Capsule())
                        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
    }
    private func color(_ k: AyahMark) -> Color { TahfizLook.markColor(k) }
    private func finish(_ s: Student, _ verses: [Int]) {
        let all = Dictionary(uniqueKeysWithValues: verses.map { ($0, marks[$0] ?? .clean) })
        let next = s.recite(page, all, today: model.day, seconds: Int(Date().timeIntervalSince(started)))
        circle.put(next)
        if let m = model.mushaf { let r = TahfizRanges.of(m); earned = TahfizMilestones.earned(s, next, juzPages: r.juz, surahPages: r.surahs) }
        Haptic.done(model.prefs.haptics)
        result = next
    }
    private var resultText: String {
        guard let s = result, let p = s.pages[page] else { return "" }
        let letters = model.mushaf.map { $0.letters(from: $0.firstIndex(page), count: $0.page(page).count) } ?? 0
        var style = Date.FormatStyle.dateTime.day().month(.wide)
        style.timeZone = TimeZone(identifier: "UTC")!
        let lines = [
            T(TahfizLook.gradeKey(p.lastScore)),
            T("t20_result_rung", T(TahfizLook.rungKey(p))),
            T("t20_result_next", p.due.utcStart.addingTimeInterval(43_200).formatted(style)),
            T("t20_result_hasanat", model.number(letters * 10)),
            p.lastScore >= Tahfiz.pass ? T("t20_result_praise", s.name) : T("t20_result_again"),
        ] + earned.compactMap { e in model.mushaf.map { "🏅 " + T("h21_new_badge", HifzText.badge(e, $0, model)) } }
        return lines.joined(separator: "\n")
    }
}


/// An ayah index to open the tafsir at.
struct TafsirAt: Identifiable { let id: Int }
