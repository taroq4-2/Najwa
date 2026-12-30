import ActivityKit
import AlarmKit
import CommonCrypto
import CoreImage.CIFilterBuiltins
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications
import NajwaCore

// MARK: Health

/// What could keep an alert from arriving, and how to put it right.
struct HealthIssue: Identifiable { let id: String; let text: String; var fix: (@MainActor () -> Void)? }

@MainActor
final class HealthModel: ObservableObject {
    @Published var issues: [HealthIssue] = []
    @Published var ready = false
    /// How far the planned adhan alerts reach.
    @Published var until: Date?
    var score: Int { max(100 - issues.count * 20, 0) }
    func check(_ p: Preferences) async {
        var list: [HealthIssue] = []
        let s = await UNUserNotificationCenter.current().notificationSettings()
        let wants = p.adhanNotifications || p.iqamaNotifications || p.fridayReminder || p.preAdhanReminder || p.anyReminder
        if wants {
            if s.authorizationStatus != .authorized && s.authorizationStatus != .provisional {
                list.append(HealthIssue(id: "n", text: T("status_needs_ios")) { Task { _ = await NotificationScheduler.request() } })
            } else {
                if NotificationScheduler.failed { list.append(HealthIssue(id: "r", text: T("health_refused_ios")) { Task { await Planner.shared.plan(SettingsStore.load()) } }) }
                if s.soundSetting == .disabled { list.append(HealthIssue(id: "s", text: T("health_sound_ios"), fix: Self.settings)) }
                if p.timeSensitive, p.adhanNotifications, s.timeSensitiveSetting == .disabled { list.append(HealthIssue(id: "t", text: T("health_time_sensitive_ios"), fix: Self.settings)) }
                if s.alertSetting == .disabled && s.lockScreenSetting == .disabled { list.append(HealthIssue(id: "v", text: T("health_hidden_ios"), fix: Self.settings)) }
                if s.scheduledDeliverySetting == .enabled { list.append(HealthIssue(id: "d", text: T("health_summary_ios"), fix: Self.settings)) }
            }
        } else { list.append(HealthIssue(id: "off", text: T("status_off_ios"), fix: nil)) }
        if p.timerAdhan || p.timerIqama, !ActivityAuthorizationInfo().areActivitiesEnabled { list.append(HealthIssue(id: "l", text: T("timer_off_system"), fix: Self.settings)) }
        if p.alarmAdhan || p.alarmIqama || p.wakeAlarm, !PrayerAlarms.authorized { 
            list.append(HealthIssue(id: "a", text: T("alarm_denied")) {
                // A restored phone was never asked; iOS shows the switch in Settings only after that.
                if AlarmManager.shared.authorizationState == .notDetermined {
                    Task { if await PrayerAlarms.request() { await Planner.shared.plan(SettingsStore.load()) } }
                } else { Self.settings() }
            })
        }
        if p.alarmAdhan || p.alarmIqama || p.wakeAlarm, PrayerAlarms.authorized, PrayerAlarms.failed { list.append(HealthIssue(id: "ar", text: T("health_refused_ios")) { Task { await Planner.shared.plan(SettingsStore.load()) } }) }
        // Installed without its app group (a free signing): the widgets and the timer card cannot read the settings.
        if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: SettingsStore.appGroup) == nil { list.append(HealthIssue(id: "g", text: T("health_group_ios"), fix: nil)) }
        if UIApplication.shared.backgroundRefreshStatus != .available { list.append(HealthIssue(id: "b", text: T("health_refresh_ios"), fix: Self.settings)) }
        until = await NotificationScheduler.plannedUntil()
        issues = list
        ready = true
    }
    private static func settings() { if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) } }
}

/// The alarms are wanted and iPhone does not allow them: said beside their switches, with the way to put it right.
struct AlarmNote: View {
    @Environment(\.scenePhase) private var phase
    @State private var state = AlarmManager.shared.authorizationState
    var body: some View {
        Group {
            if state == .notDetermined {
                // A restored phone was never asked.
                Button { Task { if await PrayerAlarms.request() { await Planner.shared.plan(SettingsStore.load()) }; state = AlarmManager.shared.authorizationState } } label: { Label(T("alarm_allow_ios"), systemImage: "alarm") }
            } else if state == .denied { FixNote(key: "alarm_denied") }
        }
        .onChange(of: phase) { _, _ in state = AlarmManager.shared.authorizationState }
    }
}

struct HealthCard: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject var health: HealthModel
    var body: some View {
        GlassCard(radius: 26, tint: health.issues.isEmpty ? Madar.green : Madar.coral) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 14) {
                    ZStack {
                        Ring(value: Double(health.score) / 100, color: health.issues.isEmpty ? Madar.green : Madar.coral, width: 6)
                        Text(model.number(health.score)).font(.headline).contentTransition(.numericText())
                    }.frame(width: 58, height: 58)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.prefs.city.name).font(.headline)
                        Text(t: health.issues.isEmpty ? "status_ready_ios" : health.issues.allSatisfy { $0.id == "off" } ? "status_off_ios" : "settings_permissions_missing").font(.caption).foregroundStyle(health.issues.isEmpty ? Ui.secondary : Ui.text)
                        if let until = health.until { Text(T("alerts_until_ios", NajwaFormat.dayAndTime(until, model.prefs))).font(.caption).foregroundStyle(Ui.secondary) }
                    }
                    Spacer(minLength: 0)
                }
                ForEach(health.issues) { i in
                    HStack(spacing: 10) {
                        Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Madar.deepAccent(.soon))
                        Text(i.text).font(.footnote)
                        Spacer(minLength: 4)
                        if let fix = i.fix { Button(T("settings_fix")) { fix() }.buttonStyle(.glass).font(.footnote) }
                    }
                }
            }
        }
    }
}

// MARK: Mosques

/// Mosques with their own iqama times, switched with one tap and shared by link or QR code.
struct MosquesView: View {
    @EnvironmentObject private var model: AppModel
    @State private var edit: MosqueProfile?
    @State private var qr: MosqueProfile?
    /// A mosque waiting for a yes before it goes.
    @State private var removing: MosqueProfile?
    @State private var code = ""
    @State private var invalid = false
    var body: some View {
        Form {
            if model.prefs.mosques.isEmpty {
                Section { ContentUnavailableView { Label(T("mosque_empty_title"), systemImage: "building.columns") } description: { Text(t: "mosque_empty_help") } }
            }
            ForEach(model.prefs.mosques) { m in
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack { Text(m.name).font(.headline); if m.id == model.prefs.activeMosque { Text(t: "mosque_active").font(.caption2.weight(.semibold)).foregroundStyle(.white).padding(.horizontal, 8).padding(.vertical, 3).background(Color(hex: AccentStyle.current.light), in: Capsule()) } }
                            Text(Prayer.daily.map { "\($0.name) \(model.number(m.minutes($0)))" }.joined(separator: " · ")).font(.caption).foregroundStyle(Ui.secondary)
                        }
                    }
                    if m.id != model.prefs.activeMosque { Button { model.prefs.use(m) } label: { Label(T("mosque_use"), systemImage: "checkmark.circle") } }
                    Button { qr = m } label: { Label(T("mosque_share"), systemImage: "qrcode") }
                    Button { edit = m } label: { Label(T("mosque_edit"), systemImage: "pencil") }
                        .contextMenu { Button(role: .destructive) { removing = m } label: { Label(T("mosque_delete"), systemImage: "trash") } }
                }
                // On the rows themselves as well: a section's own may not reach them.
                .swipeActions(allowsFullSwipe: false) { Button(role: .destructive) { removing = m } label: { Label(T("mosque_delete"), systemImage: "trash") } }
            }
            Section { Button { edit = MosqueProfile(name: "", iqama: Dictionary(uniqueKeysWithValues: Prayer.daily.map { ($0, today($0)) })) } label: { Label(T("mosque_add"), systemImage: "plus") } } footer: { Text(T("mosque_intro") + (model.prefs.iqamaClock.isEmpty ? "" : "\n" + T("mosque_clock_ios"))) }
            Section {
                TextField(T("mosque_import"), text: $code).textInputAutocapitalization(.never).autocorrectionDisabled()
                Button(T("mosque_continue")) {
                    if let m = Mosque.decode(code) { model.pendingMosque = model.profile(m); code = ""; invalid = false } else { invalid = true }
                }.disabled(code.isEmpty)
                if invalid { Text(t: "mosque_import_invalid").font(.footnote).foregroundStyle(Ui.amber) }
            } header: { Text(t: "mosque_import") } footer: { Text(T("mosque_import_help") + "\n" + T("mosque_note")) }
        }
        .navigationTitle(T("mosque_title"))
        .alert(removing?.name ?? "", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { m in
            Button(T("mosque_delete"), role: .destructive) { remove(m) }
            Button(T("action_cancel"), role: .cancel) {}
        } message: { _ in Text(t: "mosque_delete_ask_ios") }
        .sheet(item: $edit) { MosqueEditor(mosque: $0) }
        .sheet(item: $qr) { MosqueShare(mosque: $0) }
    }
    /// The iqama as it is today, a fixed hour counted in minutes from its adhan.
    private func today(_ p: Prayer) -> Int {
        model.days.first { $0.date == model.day }?.events.first { $0.prayer == p }.flatMap { model.prefs.clockIqama($0) } ?? model.prefs.iqama(p)
    }
    private func remove(_ m: MosqueProfile) {
        model.prefs.mosques.removeAll { $0.id == m.id }
        if model.prefs.activeMosque == m.id { model.prefs.activeMosque = nil }
    }
}

struct MosqueEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var mosque: MosqueProfile
    var body: some View {
        NavigationStack {
            Form {
                Section { TextField(T("mosque_name"), text: $mosque.name) }
                Section {
                    ForEach(Prayer.daily, id: \.self) { p in
                        Stepper(value: Binding(get: { mosque.minutes(p) }, set: { mosque.iqama[p.rawValue] = $0 }), in: 1...120) { LabeledContent(p.name, value: T("minutes_ios", model.number(mosque.minutes(p)))) }
                    }
                } footer: { Text(t: "mosque_minutes_help") }
                Section {
                    Toggle(T("mosque_jumuah"), isOn: Binding(get: { mosque.jumuah != nil }, set: { mosque.jumuah = $0 ? 60 : nil }))
                    if let j = mosque.jumuah { Stepper(value: Binding(get: { j }, set: { mosque.jumuah = $0 }), in: 5...120, step: 5) { Text(T("minutes_ios", model.number(j))) } }
                }
                Section {
                    Button(T("mosque_save_use")) { model.prefs.use(mosque); dismiss() }
                    Button(T("mosque_save_only")) {
                        if let i = model.prefs.mosques.firstIndex(where: { $0.id == mosque.id }) {
                            model.prefs.mosques[i] = mosque
                            if model.prefs.activeMosque == mosque.id { model.prefs.use(mosque) }
                        } else { model.prefs.mosques.append(mosque) }
                        dismiss()
                    }
                }.disabled(!mosque.isValid)
            }
            .navigationTitle(T("mosque_editor_title")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("action_cancel")) { dismiss() } } }
        }
    }
}

/// A mosque that came by link: shown before anything changes.
struct MosqueIncomingView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let mosque: MosqueProfile
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach(Prayer.daily, id: \.self) { p in LabeledContent(p.name, value: T("minutes_ios", model.number(mosque.minutes(p)))) }
                    if let j = mosque.jumuah { LabeledContent(T("prayer_jumuah"), value: T("minutes_ios", model.number(j))) }
                } header: { Text(t: "mosque_incoming_help") } footer: { VStack(alignment: .leading, spacing: 6) {
                    if model.prefs.mosques.contains(where: { $0.id == mosque.id }) { Text(t: "mosque_replaces_ios") }
                    if !model.prefs.iqamaClock.isEmpty { Text(t: "mosque_clock_ios") }
                } }
                Section {
                    Button(T("mosque_save_use")) { model.prefs.use(mosque); dismiss() }
                    Button(T("mosque_save_only")) {
                        if let i = model.prefs.mosques.firstIndex(where: { $0.id == mosque.id }) { model.prefs.mosques[i] = mosque; if model.prefs.activeMosque == mosque.id { model.prefs.use(mosque) } }
                        else { model.prefs.mosques.append(mosque) }
                        dismiss()
                    }
                }
            }
            .navigationTitle(mosque.name).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
        }
    }
}

/// Shares a picture. Saving to Photos is left out: it needs a permission Najwa does not ask for, and iOS closes an app that tries without it.
/// The picture or the file is drawn when it is asked for, never before.
struct ShareImage<Content: View>: View {
    private struct Made: Identifiable { let id = UUID(), item: Any }
    private let make: () -> Any?
    private let label: Content
    @State private var made: Made?
    init(image: @autoclosure @escaping () -> UIImage?, @ViewBuilder label: () -> Content) { make = { image() }; self.label = label() }
    init(file: @autoclosure @escaping () -> URL?, @ViewBuilder label: () -> Content) { make = { file() }; self.label = label() }
    var body: some View {
        Button { made = make().map { Made(item: $0) } } label: { label }
            .sheet(item: $made) { ShareSheet(item: $0.item).presentationDetents([.medium, .large]).ignoresSafeArea() }
    }
}

private struct ShareSheet: UIViewControllerRepresentable {
    let item: Any
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let c = UIActivityViewController(activityItems: [item], applicationActivities: nil)
        c.excludedActivityTypes = [.saveToCameraRoll, .assignToContact]
        return c
    }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}

enum QRCode {
    static func image(_ text: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)), let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct MosqueShare: View {
    let mosque: MosqueProfile
    var body: some View {
        if let url = Mosque.link(mosque) { QRSheet(title: mosque.name, text: T("mosque_share_text", mosque.name) + "\n" + url.absoluteString, url: url.absoluteString, note: T("mosque_note")) }
    }
}

struct QRSheet: View {
    let title: String, text: String, url: String
    var note = ""
    var body: some View {
        ScrollView { VStack(spacing: 20) {
            Text(title).font(.title2.weight(.bold)).multilineTextAlignment(.center)
            if let q = QRCode.image(url) {
                Image(uiImage: q).interpolation(.none).resizable().scaledToFit().frame(width: 220, height: 220).padding(18).background(.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .accessibilityLabel(T("share_qr"))
            }
            HStack {
                ShareLink(item: text) { Label(T("share_link"), systemImage: "link") }.prominent()
                if let q = QRCode.image(url) { ShareImage(image: q) { Label(T("share_qr"), systemImage: "qrcode") }.buttonStyle(.glass) }
            }
            if !note.isEmpty { Text(note).font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center) }
        }
        .padding(26).frame(maxWidth: .infinity) }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.large])
    }
}

// MARK: Khatma

/// A whole khatma completed.
struct KhatmaMomentView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        let last = model.worship.quran.khatmaLog.first
        ZStack {
            HeroSurface(stage: .adhan, light: false).ignoresSafeArea()
            VStack(spacing: 22) {
                Spacer()
                Image(systemName: "book.closed.fill").font(.system(size: 54)).foregroundStyle(Madar.gold).symbolEffect(.bounce, value: last)
                Text(t: "khatma_done_title").font(.title.weight(.bold)).foregroundStyle(Madar.ivory).multilineTextAlignment(.center)
                Text(T("khatma_done_text", model.number(model.worship.quran.khatmas))).foregroundStyle(Madar.sage)
                if let d = last?.days, d > 0 { Text(T("khatma_done_days", model.number(d) + " " + T("log_days"))).foregroundStyle(Madar.sage) }
                if let m = model.mushaf, let i = m.verses.firstIndex(where: { $0.sura == 2 && $0.aya == 127 }) {
                    Text(m.verses[i].text).font(.custom(MushafFont.name, size: 24)).foregroundStyle(model.prefs.accent.bright).multilineTextAlignment(.center).lineSpacing(10).environment(\.layoutDirection, .rightToLeft)
                }
                Spacer()
                // The next khatma begins with its plan.
                Button { dismiss(); Task { try? await Task.sleep(for: .milliseconds(600)); model.tab = .mushaf; model.planRequested = true } } label: { Text(t: "khatma_next").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8) }.prominent()
            }
            .padding(28)
        }
        .presentationDetents([.large])
        .sensoryFeedback(.success, trigger: last)
    }
}

// MARK: Backup

/// Najwa's backup: one JSON file, with a password if wanted. Android's files open too.
enum Backup {
    struct Archive: Codable {
        var version: Int, prefs: Preferences, worship: WorshipState
        /// The family hifz circle, as kept on the phone (absent in older files).
        var tahfiz: TahfizFile?
        /// What was entered for zakat (absent in older files).
        var zakat: ZakatInput?
        var karat: Int?
        var zakatPaid: [ZakatStore.Paid]?
        /// The challenge: results, name and what was asked (absent in older files).
        var quiz: QuizState?
        /// Lessons read and kept (absent in older files).
        var learn: LearnState?
    }
    /// Everything of the file takes the place of what is on the phone. False when the worship could not be written.
    @MainActor static func restore(_ a: Archive, into model: AppModel) -> Bool {
        model.prefs = a.prefs
        // A copy with an empty circle never clears the children on this phone.
        if let c = a.tahfiz, !c.students.isEmpty {
            TahfizModel.shared.restore(c)
            // Children on the phone with the circle off would not be found.
            UserDefaults.standard.set(true, forKey: TahfizKeys.enabled)
        }
        // Nothing entered on the old phone never clears what was entered on this one.
        if let z = a.zakat, z != ZakatInput() {
            ZakatStore.save(z)
            if let k = a.karat, [24, 22, 21, 18].contains(k) { ZakatStore.karat = k }
        }
        if let paid = a.zakatPaid, !paid.isEmpty { ZakatStore.paid = paid }
        if let q = a.quiz, q != QuizState() { QuizModel.shared.restore(q) }
        if let l = a.learn, l != LearnState() { LearnModel.shared.restore(l) }
        return model.replaceWorship(a.worship)
    }
    enum Failure: Error { case invalid, needsPassword, wrongPassword }
    private static let rounds = 600_000

    static func make(_ p: Preferences, _ w: WorshipState, password: String?) throws -> Data {
        let plain = try JSONEncoder().encode(Archive(version: 2, prefs: p, worship: w, tahfiz: TahfizFile.stored(), zakat: ZakatStore.load(), karat: ZakatStore.karat, zakatPaid: ZakatStore.paid, quiz: QuizStore.load(), learn: LearnStore.load()))
        guard let password, !password.isEmpty else { return plain }
        var salt = Data(count: 16)
        guard salt.withUnsafeMutableBytes({ SecRandomCopyBytes(kSecRandomDefault, 16, $0.baseAddress!) }) == errSecSuccess else { throw Failure.invalid }
        let box = try AES.GCM.seal(plain, using: try key(password, salt, rounds))
        let body: [String: Any] = ["najwaEncrypted": 1, "kdf": "PBKDF2WithHmacSHA256", "rounds": rounds, "salt": salt.base64EncodedString(),
                                   "iv": Data(box.nonce).base64EncodedString(), "data": (box.ciphertext + box.tag).base64EncodedString()]
        return try JSONSerialization.data(withJSONObject: body)
    }
    private static func key(_ password: String, _ salt: Data, _ rounds: Int) throws -> SymmetricKey {
        var out = [UInt8](repeating: 0, count: 32)
        let pass = Array(password.utf8).map { Int8(bitPattern: $0) }
        let status = salt.withUnsafeBytes { s in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), pass, pass.count, s.bindMemory(to: UInt8.self).baseAddress, salt.count, CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), UInt32(rounds), &out, 32)
        }
        guard status == kCCSuccess else { throw Failure.invalid }
        return SymmetricKey(data: out)
    }
    static func open(_ data: Data, password: String?, current: Preferences, worship: WorshipState) throws -> Archive {
        guard data.count <= 32 * 1024 * 1024, let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { throw Failure.invalid }
        if o["najwaEncrypted"] as? Int == 1 {
            guard let password, !password.isEmpty else { throw Failure.needsPassword }
            guard let salt = (o["salt"] as? String).flatMap({ Data(base64Encoded: $0) }), let iv = (o["iv"] as? String).flatMap({ Data(base64Encoded: $0) }),
                  let body = (o["data"] as? String).flatMap({ Data(base64Encoded: $0) }), body.count > 16, salt.count >= 8, iv.count == 12, let n = o["rounds"] as? Int, (10_000...2_000_000).contains(n) else { throw Failure.invalid }
            guard let nonce = try? AES.GCM.Nonce(data: iv), let box = try? AES.GCM.SealedBox(nonce: nonce, ciphertext: body.dropLast(16), tag: body.suffix(16)),
                  let plain = try? AES.GCM.open(box, using: try key(password, salt, n)) else { throw Failure.wrongPassword }
            return try open(plain, password: nil, current: current, worship: worship)
        }
        if o["najwaBackup"] != nil { return try AndroidBackup.read(o, current: current, worship: worship) }
        // A bare number or text where a list belongs would stop the app itself: only what can be written again is read.
        func json(_ v: Any) -> Data? { JSONSerialization.isValidJSONObject(v) ? try? JSONSerialization.data(withJSONObject: v) : nil }
        guard let pd = o["prefs"].flatMap(json), let wd = o["worship"].flatMap(json), var p = Preferences.decode(pd, limit: 64 << 20), p.city.isValid,
              let w = Tolerant.decode(wd, WorshipState(), limit: 64 << 20) else { throw Failure.invalid }
        // Made before Najwa had designs or changing adhkar, a copy takes nothing of them away.
        if let kept = o["prefs"] as? [String: Any] { if kept["lockDesigns"] == nil { p.lockDesigns = current.lockDesigns }; if kept["dhikr"] == nil { p.dhikr = current.dhikr } }
        // A circle that cannot be read is left out, never the rest.
        let circle = o["tahfiz"].flatMap(json).flatMap { try? JSONDecoder().decode(TahfizFile.self, from: $0) }?.sanitized()
        let zakat = o["zakat"].flatMap(json).flatMap { try? JSONDecoder().decode(ZakatInput.self, from: $0) }?.sanitized()
        let paid = o["zakatPaid"].flatMap(json).flatMap { try? JSONDecoder().decode([ZakatStore.Paid].self, from: $0) }?.filter { $0.amount.isFinite && $0.amount > 0 && $0.date.isFinite }
        let quiz = o["quiz"].flatMap(json).flatMap { Tolerant.decode($0, QuizState(), limit: 32 << 20) }?.sanitized()
        let learn = o["learn"].flatMap(json).flatMap { Tolerant.decode($0, LearnState(), limit: 4 << 20) }?.sanitized()
        return Archive(version: 2, prefs: settle(p, current), worship: clean(w), tahfiz: circle, zakat: zakat, karat: o["karat"] as? Int, zakatPaid: paid.map { Array($0.suffix(200)) }, quiz: quiz, learn: learn)
    }
    /// Ranges kept, the sound really here, and the Shortcut the silence button runs never changed by a file.
    static func settle(_ p: Preferences, _ current: Preferences) -> Preferences {
        var p = AdhanFiles.heal(p.sanitized())
        p.silenceShortcutName = current.silenceShortcutName
        // A file never turns hidden details back on show.
        p.hideDetails = current.hideDetails || p.hideDetails
        return p
    }
    /// Values outside what the app itself could record are brought back inside.
    static func clean(_ state: WorshipState) -> WorshipState {
        var w = state
        w.quran.page = min(max(w.quran.page, 0), 603)
        w.quran.goal = min(max(w.quran.goal, 1), 120)
        w.quran.khatmas = min(max(w.quran.khatmas, 0), 10_000)
        w.quran.viewed = min(max(w.quran.viewed, 0), 604)
        w.quran.highlights = w.quran.highlights.filter { (0..<6236).contains($0.key) && (0..<4).contains($0.value) }
        w.quran.verses = w.quran.verses.filter { (0..<6236).contains($0) }
        w.quran.bookmarks = w.quran.bookmarks.filter { (1...604).contains($0.page) }
        w.quran.memo = w.quran.memo.filter { (1...604).contains($0.key) && CivilDate(iso: $0.value.due) != nil && CivilDate(iso: $0.value.last) != nil }
            .mapValues { var m = $0; m.step = min(max(m.step, 0), QuranState.Memo.gaps.count - 1); return m }
        w.manasik.sanitize()
        w.quran.notes = Dictionary(uniqueKeysWithValues: w.quran.notes.filter { (0..<6236).contains($0.key) }.sorted { $0.key < $1.key }.prefix(2_000).map { ($0.key, String($0.value.prefix(2_000))) })
        func surahs(_ list: [Int], _ n: Int) -> [Int] { var seen = Set<Int>(); return Array(list.filter { (1...114).contains($0) && seen.insert($0).inserted }.prefix(n)) }
        w.quran.pinned = surahs(w.quran.pinned, 114); w.quran.recent = surahs(w.quran.recent, 8)
        var ids = Set<String>()
        w.families = Array(w.families.compactMap { $0.sanitized() }.filter { ids.insert($0.id).inserted }.prefix(20))
        w.log.excused = Set(w.log.excused.filter { CivilDate(iso: $0) != nil }.sorted().suffix(400))
        if let s = w.log.excusedSince, CivilDate(iso: s) == nil { w.log.excusedSince = nil }
        if let s = w.log.resumed, CivilDate(iso: s) == nil { w.log.resumed = nil }
        w.fasts = Set(w.fasts.filter { CivilDate(iso: $0) != nil }.sorted().suffix(800))
        w.tasbeeh.step = min(max(w.tasbeeh.step, 0), 2)
        w.tasbeeh.phrase = min(max(w.tasbeeh.phrase, 0), max(Adhkar.tasbeeh.count - 1, 0)); w.tasbeeh.words = w.tasbeeh.words.flatMap(Adhkar.tasbeehWords)
        func c(_ v: Int, _ top: Int) -> Int { min(max(v, 0), top) }
        w.tasbeeh.count = c(w.tasbeeh.count, 1_000_000); w.tasbeeh.target = c(w.tasbeeh.target, 10_000); w.tasbeeh.rounds = c(w.tasbeeh.rounds, 1_000_000)
        w.tasbeeh.days = w.tasbeeh.days.mapValues { c($0, 1_000_000) }
        w.quran.days = w.quran.days.mapValues { c($0, 6040) }
        w.quran.khatmaLog = Array(w.quran.khatmaLog.prefix(60))
        // A point to go back to, a plan and a khatma's start that the app itself could have kept; anything else goes.
        if let u = w.quran.undo, !((0...603).contains(u.page) && (0...10_000).contains(u.khatmas) && (1...604).contains(u.count)) { w.quran.undo = nil }
        if let s = w.quran.planEnd, CivilDate(iso: s) == nil { w.quran.planEnd = nil }
        if let s = w.quran.khatmaStart, CivilDate(iso: s) == nil { w.quran.khatmaStart = nil }
        w.quran.khatmaLog = w.quran.khatmaLog.filter { CivilDate(iso: $0.date) != nil && (0...100_000).contains($0.days) }
        w.adhkar = w.adhkar.mapValues { var a = $0; a.session = c(a.session, 100_000); a.remaining = a.remaining.map { c($0, 10_000) }; a.carried = a.carried.map { c($0, 100_000) }; return a }
        if let l = w.tasbeeh.last, !((1...10_000).contains(l.target) && (0...2).contains(l.step) && (0...1_000_000).contains(l.rounds)) { w.tasbeeh.last = nil }
        w.sequence = c(w.sequence, 1_000_000_000)
        w.qadaDays = w.qadaDays.mapValues { c($0, 100_000) }
        w.records = w.records.mapValues { $0.filter { (1...10_000).contains($0.count) || $0.action != WorshipRecord.range && (1...1_000_000).contains($0.count) }.filter { $0.action != WorshipRecord.range || $0.count <= 604 && (1...604).contains($0.from) } }
        w.tasbeeh.total = min(max(w.tasbeeh.total, 0), 1_000_000_000)
        w.log.qada = min(max(w.log.qada, 0), 100_000)
        w.qadaPerDay = min(max(w.qadaPerDay, 0), 20)
        w.fastQada = min(max(w.fastQada, 0), 2_000)
        // Only the days the app itself keeps, under real dates, so no file can grow past what the widgets can read.
        let oldest = CivilDate(Date(), in: .current).adding(days: -400).description
        func recent<V>(_ d: [String: V]) -> [String: V] { d.filter { CivilDate(iso: $0.key) != nil && $0.key > oldest } }
        w.log.detail = recent(w.log.detail); w.log.sunnah = recent(w.log.sunnah); w.records = recent(w.records)
        w.quran.days = recent(w.quran.days); w.tasbeeh.days = recent(w.tasbeeh.days); w.qadaDays = recent(w.qadaDays)
        w.qadaFrom = w.qadaFrom.filter { k, _ in
            let parts = k.split(separator: ":").map(String.init)
            return parts.count == 2 && parts[0] > oldest && CivilDate(iso: parts[0]) != nil && Prayer(rawValue: parts[1])?.isPrayer == true
        }
        w.adhkar = w.adhkar.filter { AdhkarCategory(rawValue: $0.key) != nil }
        w.adhkarDone = w.adhkarDone.filter { AdhkarCategory(rawValue: $0.key) != nil }.mapValues { Set($0.filter { CivilDate(iso: $0) != nil && $0 > oldest }) }
        w.afterDone = Set(w.afterDone.filter { String($0.prefix(10)) > oldest }.prefix(64))
        w.records = w.records.mapValues { Array($0.prefix(500)) }
        return w
    }
}

/// Reads the Android app's backup: its settings and everything recorded.
enum AndroidBackup {
    static func read(_ o: [String: Any], current: Preferences, worship: WorshipState) throws -> Backup.Archive {
        guard let name = o["city"] as? String, let lat = num(o["lat"]), let lon = num(o["lon"]), let zone = o["zone"] as? String else { throw Backup.Failure.invalid }
        // The plain settings share their names and forms with iOS: lay them over the current ones.
        guard let base = try? JSONEncoder().encode(current), var d = (try? JSONSerialization.jsonObject(with: base)) as? [String: Any] else { throw Backup.Failure.invalid }
        for (k, v) in o where d[k] != nil && !(v is [String: Any]) && !["city", "offsets", "iqamaMinutes", "mosques", "adhanPrayers", "iqamaPrayers"].contains(k) { d[k] = v }
        guard var p = Preferences.decode(try JSONSerialization.data(withJSONObject: d)) else { throw Backup.Failure.invalid }
        p.city = City(name: name, latitude: lat, longitude: lon, zone: zone, countryCode: text(o["cityCountry"]), catalogId: text(o["cityCatalogId"]))
        guard p.city.isValid else { throw Backup.Failure.invalid }
        func minutes(_ key: String) -> [Prayer: Int] {
            var out: [Prayer: Int] = [:]
            for (k, v) in o[key] as? [String: Any] ?? [:] { if let q = Prayer(rawValue: k), let n = v as? Int { out[q] = n } }
            return out
        }
        func prayers(_ key: String) -> Set<Prayer>? { (o[key] as? [String]).map { Set($0.compactMap(Prayer.init(rawValue:))) } }
        p.iqamaMinutes.merge(minutes("iqamaMinutes")) { $1 }
        p.prayerMinutes.merge(minutes("silenceMinutes")) { $1 }
        p.offsets = minutes("offsets")
        if let s = prayers("adhanPrayers") { p.adhanPrayers = s }
        if let s = prayers("iqamaPrayers") { p.iqamaPrayers = s }
        if let h = (o["high"] as? String).flatMap(HighLatitude.init(rawValue:)) { p.highLatitude = h }
        if let a = num(o["fajr"]) { p.customFajr = a }
        if let a = num(o["isha"]) { p.customIsha = a }
        if let c = o["secondCity"] as? [String: Any], let n = c["name"] as? String, let a = num(c["lat"]), let b = num(c["lon"]), let z = c["zone"] as? String {
            let city = City(name: n, latitude: a, longitude: b, zone: z, countryCode: text(c["country"]), catalogId: text(c["catalogId"]))
            if city.isValid { p.secondCity = city }
        }
        // What the file does not hold stays as it is.
        var w = worship
        let data = o["data"] as? [String: Any] ?? [:]
        let sets = data["preferences"] as? [String: Any] ?? [:], files = data["files"] as? [String: Any] ?? [:]
        func set(_ name: String) -> [String: Any] { (sets[name] as? [String: Any] ?? [:]).compactMapValues { ($0 as? [String: Any])?["v"] } }
        func days(_ raw: Any?) -> [String: Int] {
            var out: [String: Int] = [:]
            for part in (raw as? String ?? "").split(separator: ";") { let f = part.split(separator: "="); if f.count == 2, let n = Int(f[1]) { out[String(f[0])] = n } }
            return out
        }
        let q = set("quran")
        if !q.isEmpty { w.quran.undo = nil; w.quran.dayStart = nil
        w.quran.page = q["page"] as? Int ?? 0; w.quran.goal = q["goal"] as? Int ?? 4; w.quran.khatmas = q["khatmas"] as? Int ?? 0; w.quran.viewed = q["viewed"] as? Int ?? 0
        w.quran.days = days(q["days"]); w.quran.planEnd = text(q["planEnd"]); w.quran.khatmaStart = text(q["khatmaStart"])
        w.quran.khatmaLog = (q["khatmaLog"] as? String ?? "").split(separator: ";").compactMap { part -> QuranState.Khatma? in
            let f = part.split(separator: "|", omittingEmptySubsequences: false)
            guard let d = f.first, CivilDate(iso: String(d)) != nil else { return nil }
            return QuranState.Khatma(date: String(d), days: f.count > 1 ? Int(f[1]) ?? 0 : 0)
        } }
        let reading = set("reading")
        if let list = reading["marks_BOOKMARK"] as? [String] { w.quran.verses = Set(list.compactMap { Int($0) }) }
        if let list = reading["marks_HIGHLIGHT"] as? [String] { w.quran.highlights = Dictionary(list.compactMap { Int($0) }.map { ($0, 0) }, uniquingKeysWith: { a, _ in a }) }
        if let auto = q["autoRecord"] as? Bool { p.autoRecord = auto }
        let a = set("adhkar")
        for c in AdhkarCategory.allCases {
            let done = (a["done_" + c.rawValue] as? String ?? "").split(separator: ",").map(String.init)
            if !done.isEmpty { w.adhkarDone[c.rawValue] = Set(done) }
            let f = (a["p_" + c.rawValue] as? String ?? "").split(separator: "|")
            if f.count == 2 {
                let left = f[1].split(separator: ",").compactMap { Int($0) }
                if left.count == Adhkar.items(c).count { w.adhkar[c.rawValue] = AdhkarProgress(date: String(f[0]), remaining: left) }
            }
        }
        let t = set("tasbeeh")
        if !t.isEmpty { w.tasbeeh.phrase = t["phrase"] as? Int ?? 0; w.tasbeeh.words = nil; w.tasbeeh.target = t["target"] as? Int ?? 33; w.tasbeeh.count = t["count"] as? Int ?? 0; w.tasbeeh.total = t["total"] as? Int ?? 0
        w.tasbeeh.rounds = t["rounds"] as? Int ?? 0; w.tasbeeh.step = t["step"] as? Int ?? 0; w.tasbeeh.sequence = t["sequence"] as? Bool ?? false; w.tasbeeh.days = days(t["days"]) }
        let rec = set("worship")
        if !rec.isEmpty { w.records = [:] }
        for (k, v) in rec where k.hasPrefix("d_") {
            let list = (v as? String ?? "").split(separator: ";").compactMap { r -> WorshipRecord? in
                let f = r.split(separator: ",", omittingEmptySubsequences: false).map(String.init)
                guard f.count >= 4, let n = Int(f[2]), let win = TimeWindow(rawValue: f[3]) else { return nil }
                return WorshipRecord(f[0], f[1], n, win, from: f.count > 4 ? Int(f[4]) ?? 0 : 0)
            }
            if !list.isEmpty { w.records[String(k.dropFirst(2))] = list }
        }
        if !rec.isEmpty { w.sequence = max(w.sequence, min(max(rec["seq"] as? Int ?? 0, 0), 1_000_000_000) + 1) }
        let plan = set("plan")
        if !plan.isEmpty { w.afterDone = Set(plan["afterDone"] as? [String] ?? []); w.qadaPerDay = plan["qadaPerDay"] as? Int ?? 0; w.qadaDays = days(plan["qadaDays"]) }
        if !plan.isEmpty {
            p.homeCity = nil
            if let c = object(plan["homeCity"]), let n = c["name"] as? String, let a = num(c["lat"]), let b = num(c["lon"]), let z = c["zone"] as? String {
                let home = City(name: n, latitude: a, longitude: b, zone: z, countryCode: text(c["country"]), catalogId: text(c["catalogId"]))
                if home.isValid { p.homeCity = home }
            }
        }
        let ws = set("worship_settings")
        if let on = ws["enabled"] as? Bool { p.companion = on }
        if let on = ws["summary"] as? Bool { p.companionSummary = on }
        if let on = ws["focus"] as? Bool { p.companionFocus = on }
        if let g = (ws["goalKind"] as? String).flatMap(GoalKind.init(rawValue:)), let n = ws["goal"] as? Int, n > 0 { p.goalKind = g; p.goalValue = n }
        if let l = object(files["prayer-log.json"]) {
            // Only what the file speaks of: the excused days and the rawatib kept here stay.
            w.log.detail = [:]; w.log.sunnah = [:]
            w.log.qada = l["qada"] as? Int ?? 0
            for (day, list) in l["days"] as? [String: [String]] ?? [:] { for q in list { w.log.detail[day, default: [:]][q] = .onTime } }
            for (day, map) in l["detail"] as? [String: [String: String]] ?? [:] { for (q, s) in map { if let st = PrayerStatus(rawValue: s) { w.log.detail[day, default: [:]][q] = st } } }
            for (day, list) in l["sunnah"] as? [String: [String]] ?? [:] { w.log.sunnah[day] = Set(list.compactMap(SunnahPrayer.init(rawValue:))) }
        }
        if let m = object(files["mosques.json"])?["mosques"] as? [[String: Any]] {
            p.mosques = m.compactMap { x in
                guard let id = x["id"] as? String, let n = x["name"] as? String else { return nil }
                var out: [Prayer: Int] = [:]
                for (k, v) in x["iqama"] as? [String: Any] ?? [:] { if let q = Prayer(rawValue: k), let n = v as? Int { out[q] = n } }
                let friday = x["jumuahSilence"] as? Int
                return MosqueProfile(id: id, name: n, iqama: out, jumuah: friday.flatMap { (5...120).contains($0) ? $0 : nil })
            }
            p.activeMosque = text(o["activeMosque"])
        }
        // The same choices under Android's names.
        // Android's lock-screen switch hides far less than the iPhone's, so that one stays as it is here.
        if let on = (o["auto"] ?? o["autoSilent"]) as? Bool { p.silenceButton = on }
        if let on = o["liveIqama"] as? Bool { p.timerIqama = on }
        if let s = prayers("enabled") { p.silencePrayers = s }
        p.soundFor = [:]
        if let on = reading["tajweed"] as? Bool { p.tajweed = on }
        if let v = reading["view"] as? String { p.mushafFlow = v == "LARGE" }
        if let v = num(reading["largeSize"]) { p.mushafScale = v / 24 }
        if reading["follow"] as? Bool == true { p.readingMode = .system } else if let m = (reading["mode"] as? String).flatMap(ReadingMode.init(rawValue:)) { p.readingMode = m }
        if let v = (reading["custom_page"] as? NSNumber)?.int64Value { p.readingBackground = UInt32(truncatingIfNeeded: v) & 0xFFFFFF }
        if let v = (reading["custom_ink"] as? NSNumber)?.int64Value { p.readingText = UInt32(truncatingIfNeeded: v) & 0xFFFFFF }
        if let v = t["haptics"] as? Bool { p.tasbeehHaptics = v }
        if let v = num(a["textScale"]) { p.adhkarScale = v }
        if let v = ws["widgetReward"] as? Bool { p.widgetReward = v }
        if let v = ws["widgetExpiation"] as? Bool { p.widgetExpiation = v }
        if let v = ws["widgetAdhkar"] as? Bool { p.widgetAdhkar = v }
        return Backup.Archive(version: 2, prefs: Backup.settle(p, current), worship: Backup.clean(w))
    }
    private static func num(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
    private static func text(_ v: Any?) -> String? { (v as? String).flatMap { $0.isEmpty ? nil : $0 } }
    private static func object(_ v: Any?) -> [String: Any]? {
        if let d = v as? [String: Any] { return d }
        return (v as? String).flatMap { try? JSONSerialization.jsonObject(with: Data($0.utf8)) } as? [String: Any]
    }
}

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
    @State private var document = BackupFile(data: Data())
    @State private var message: String?
    @State private var protect = false
    @State private var password = ""
    @State private var again = ""
    @State private var incoming: Data?
    @State private var unlock = ""
    @State private var askPassword = false
    @State private var preview: Backup.Archive?
    @State private var busy = false
    var body: some View {
        Form {
            Section {
                Toggle(T("backup_protect"), isOn: $protect)
                if protect {
                    SecureField(T("backup_password"), text: $password)
                    SecureField(T("backup_password_again"), text: $again)
                    if !password.isEmpty && !valid { Text(t: "backup_password_mismatch").font(.footnote).foregroundStyle(Ui.amber) }
                }
                Button { save() } label: { if busy { ProgressView() } else { Label(T("backup_save"), systemImage: "square.and.arrow.up") } }.disabled(protect && !valid || busy)
            } header: { Text(t: "backup_save_title") } footer: { Text(T("backup_worship_note") + (protect ? "\n" + T("backup_protect_help") : "")) }
            Section {
                Button { importing = true } label: { Label(T("backup_restore"), systemImage: "square.and.arrow.down") }
                if let message { Text(message).font(.footnote).foregroundStyle(Ui.secondary) }
            } header: { Text(t: "backup_restore_title") } footer: { Text(t: "backup_android_ios") }
            AutoBackupSection()
        }
        .navigationTitle(T("data_title"))
        .fileExporter(isPresented: $export, document: document, contentType: .json, defaultFilename: "najwa-backup-\(CivilDate(Date(), in: .current))") { r in
            switch r { case .success: message = T("backup_saved"); password = ""; again = ""; case .failure: message = T("backup_save_failed") }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data]) { r in
            guard case .success(let url) = r else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
            incoming = size <= 32 * 1024 * 1024 ? try? Data(contentsOf: url) : nil
            read(nil)
        }
        .alert(T("backup_password_needed"), isPresented: $askPassword) {
            SecureField(T("backup_password"), text: $unlock)
            Button(T("backup_open")) { read(unlock); unlock = "" }
            Button(T("action_cancel"), role: .cancel) { unlock = "" }
        }
        .confirmationDialog(T("backup_preview_title"), isPresented: Binding(get: { preview != nil }, set: { if !$0 { preview = nil } }), titleVisibility: .visible) {
            Button(T("backup_replace"), role: .destructive) {
                if let a = preview { message = T(Backup.restore(a, into: model) ? "backup_restored" : "backup_save_failed") }
                preview = nil
            }
            Button(T("action_cancel"), role: .cancel) { preview = nil }
        } message: {
            if let a = preview { Text(T("backup_preview_text", a.prefs.city.name, model.number(a.worship.quran.page), model.number(a.worship.quran.khatmas), model.number(a.worship.log.detail.count), model.number(a.prefs.mosques.count)) + (a.tahfiz?.students.isEmpty == false ? "\n\n" + T("backup_circle_ios") : "") + (a.quiz.map { $0.results.isEmpty && $0.daily.isEmpty ? "" : "\n\n" + T("backup_quiz_ios", model.number($0.results.count), model.number($0.daily.count)) } ?? "")) }
        }
    }
    private var valid: Bool { password.count >= 8 && password == again }
    private func save() {
        busy = true
        let p = model.prefs, w = model.worship, key = protect ? password : nil
        Task {
            let data = await Task.detached { try? Backup.make(p, w, password: key) }.value
            busy = false
            if let data { document = BackupFile(data: data); export = true } else { message = T("backup_save_failed") }
        }
    }
    private func read(_ key: String?) {
        guard let data = incoming else { message = T("backup_invalid"); return }
        let current = model.prefs, worship = model.worship
        Task {
            let result = await Task.detached { Result { try Backup.open(data, password: key, current: current, worship: worship) } }.value
            switch result {
            case .success(let a): preview = a; message = nil
            case .failure(let e):
                switch e as? Backup.Failure {
                case .needsPassword: askPassword = true
                case .wrongPassword: message = T("backup_password_wrong"); askPassword = true
                default: message = T("backup_invalid")
                }
            }
        }
    }
}

// MARK: Backup by itself

/// A copy each day in a folder the person chose, always under their password. Najwa itself sends it nowhere.
enum AutoBackup {
    enum Failure: Error { case folder, keychain, write }
    private static let folderKey = "najwa.backup.folder", lastKey = "najwa.backup.last", prefix = "najwa-auto-", kept = 7
    private static var item: [CFString: Any] { [kSecClass: kSecClassGenericPassword, kSecAttrService: "org.najwa.app.backup", kSecAttrAccount: "auto"] }
    static var on: Bool { UserDefaults.standard.data(forKey: folderKey) != nil }
    static var last: Date? { UserDefaults.standard.object(forKey: lastKey) as? Date }
    /// On, but its password did not come to this phone: no copy can be made until it is set again.
    static var broken: Bool { on && password == nil }
    /// Two phones sharing a folder each keep, and clear, their own copies.
    private static var mark: String {
        let key = "najwa.backup.mark"
        if let m = UserDefaults.standard.string(forKey: key) { return m }
        let m = String(UUID().uuidString.prefix(6)).lowercased()
        UserDefaults.standard.set(m, forKey: key)
        return m
    }

    /// The password stays in this phone's keychain: it goes into no backup and to no other device.
    private static func keep(_ password: String) -> Bool {
        SecItemDelete(item as CFDictionary)
        var add = item
        add[kSecValueData] = Data(password.utf8)
        add[kSecAttrAccessible] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
    private static var password: String? {
        var ask = item, out: CFTypeRef?
        ask[kSecReturnData] = true
        guard SecItemCopyMatching(ask as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func start(_ folder: URL, password: String) throws {
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        guard let mark = try? folder.bookmarkData() else { throw Failure.folder }
        guard keep(password) else { throw Failure.keychain }
        UserDefaults.standard.set(mark, forKey: folderKey)
        UserDefaults.standard.removeObject(forKey: lastKey)
    }
    static func stop() {
        SecItemDelete(item as CFDictionary)
        [folderKey, lastKey, "najwa.backup.mark"].forEach(UserDefaults.standard.removeObject)
    }
    /// Once a day, when Najwa is opened. A failure is tried again the next time, and the page shows how old the last copy is.
    static func runIfDue(_ p: Preferences) async {
        guard on, last.map({ !Calendar.current.isDateInToday($0) }) ?? true else { return }
        _ = await run(p)
    }
    static func run(_ p: Preferences) async -> Bool {
        // A record that cannot be read just now is not saved as an empty one over a good copy.
        await Task.detached(priority: .utility) { WorshipFile.loadIfReadable().map { (try? write(p, $0)) != nil } ?? false }.value
    }
    private static func write(_ p: Preferences, _ w: WorshipState) throws {
        var moved = false
        guard let place = UserDefaults.standard.data(forKey: folderKey), let password,
              let folder = try? URL(resolvingBookmarkData: place, bookmarkDataIsStale: &moved) else { throw Failure.folder }
        let scoped = folder.startAccessingSecurityScopedResource()
        defer { if scoped { folder.stopAccessingSecurityScopedResource() } }
        if moved, let fresh = try? folder.bookmarkData() { UserDefaults.standard.set(fresh, forKey: folderKey) }
        let data = try Backup.make(p, w, password: password)
        let file = folder.appending(path: "\(prefix)\(CivilDate(Date(), in: .current))-\(mark).json")
        var refused: NSError?, done = false
        NSFileCoordinator().coordinate(writingItemAt: file, options: .forReplacing, error: &refused) { url in done = (try? data.write(to: url, options: .atomic)) != nil }
        guard done else { throw Failure.write }
        UserDefaults.standard.set(Date(), forKey: lastKey)
        // A week of copies: only Najwa's own files go, and only once the new one is in place.
        let own = ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.lastPathComponent.hasPrefix(prefix) && $0.lastPathComponent.hasSuffix("-\(mark).json") }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        for old in own.dropFirst(kept) { try? FileManager.default.removeItem(at: old) }
    }
}

struct AutoBackupSection: View {
    @EnvironmentObject private var model: AppModel
    @State private var on = AutoBackup.on
    @State private var last = AutoBackup.last
    @State private var password = ""
    @State private var again = ""
    @State private var choosing = false
    @State private var busy = false
    @State private var problem = false
    private var valid: Bool { password.count >= 8 && password == again }
    var body: some View {
        Section {
            if on {
                LabeledContent(T("autobackup_last_ios"), value: last.map { NajwaFormat.dayAndTime($0, model.prefs, zone: .current) } ?? "—")
                Button { run() } label: { if busy { ProgressView() } else { Label(T("autobackup_now_ios"), systemImage: "arrow.clockwise") } }.disabled(busy)
                Button(T("autobackup_stop_ios"), role: .destructive) { AutoBackup.stop(); on = false; last = nil; problem = false }
            } else {
                SecureField(T("backup_password"), text: $password)
                SecureField(T("backup_password_again"), text: $again)
                if !password.isEmpty && !valid { Text(t: "backup_password_mismatch").font(.footnote).foregroundStyle(Ui.amber) }
                Button { choosing = true } label: { Label(T("autobackup_folder_ios"), systemImage: "folder") }.disabled(!valid)
                    .fileImporter(isPresented: $choosing, allowedContentTypes: [.folder]) { r in
                        guard case .success(let url) = r else { return }
                        do { try AutoBackup.start(url, password: password); on = true; password = ""; again = ""; run() } catch { problem = true }
                    }
            }
            if on && AutoBackup.broken { Text(t: "autobackup_broken_ios").font(.footnote).foregroundStyle(Ui.amber) }
            else if problem { Text(t: "autobackup_failed_ios").font(.footnote).foregroundStyle(Ui.amber) }
        } header: { Text(t: "autobackup_title_ios") } footer: { Text(t: "autobackup_help_ios") }
    }
    private func run() {
        busy = true
        let p = model.prefs
        Task { problem = !(await AutoBackup.run(p)); last = AutoBackup.last; busy = false }
    }
}

// MARK: Test and status

/// Sends a sample alert and says what is planned next.
struct AlertStatusSection: View {
    @EnvironmentObject private var model: AppModel
    @State private var result: String?
    var body: some View {
        Section {
            if let a = upcomingAlerts(from: model.now, prefs: model.prefs).first(where: { $0.kind != .renew }) {
                LabeledContent(T("alerts_next_ios"), value: "\(model.prefs.prayerName(a.event)) · \(model.time(a.at))")
            }
            Button { test(.adhan) } label: { Label(T("alerts_test_adhan"), systemImage: "bell") }
            Button { test(.iqama) } label: { Label(T("alerts_test_iqama"), systemImage: "person.3") }
            if let result { Text(result).font(.footnote).foregroundStyle(Ui.secondary) }
        } header: { Text(t: "alerts_status_title") }
    }
    private func test(_ kind: AlertKind) {
        let p = model.prefs
        Task { result = await NotificationScheduler.test(kind, p) ? T("alerts_test_sent_ios") : T("alerts_test_blocked_ios") }
    }
}

// MARK: Contact

struct ContactView: View {
    @State private var copied = false
    @State private var details = ""
    @State private var device = true
    static let address = "contact@os73.com"
    var body: some View {
        Form {
            Section {
                TextField(T("contact_message_ios"), text: $details, axis: .vertical).lineLimit(5...12)
                Toggle(T("contact_device_ios"), isOn: $device)
                Button { send() } label: { Label(T("contact_send_ios"), systemImage: "paperplane") }.disabled(details.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Section {
                Button { UIPasteboard.general.string = Self.address; copied = true } label: { LabeledContent { Image(systemName: copied ? "checkmark" : "doc.on.doc") } label: { Text(verbatim: Self.address) } }
                if copied { Text(t: "contact_email_copied").font(.footnote).foregroundStyle(Ui.secondary) }
            }
        }
        .navigationTitle(T("contact_title_ios"))
    }
    private func send() {
        var c = URLComponents()
        c.scheme = "mailto"; c.path = Self.address
        let info = device ? "\n\n— Najwa \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · iOS \(UIDevice.current.systemVersion) · \(UIDevice.current.model)" : ""
        c.queryItems = [URLQueryItem(name: "subject", value: "Najwa iOS"), URLQueryItem(name: "body", value: details + info)]
        if let url = c.url { UIApplication.shared.open(url) }
    }
}
