import AVFoundation
import SwiftUI
import UniformTypeIdentifiers
import UserNotifications
import WatchConnectivity
import NajwaCore

// MARK: Zakat

/// What was entered in the zakat calculator, kept on this iPhone only.
enum ZakatStore {
    private static let key = "najwa.zakat"
    static func load() -> ZakatInput {
        guard let d = SettingsStore.defaults.data(forKey: key), let i = try? JSONDecoder().decode(ZakatInput.self, from: d) else { return ZakatInput() }
        return i.sanitized()
    }
    static func save(_ i: ZakatInput) { if let d = try? JSONEncoder().encode(i.sanitized()) { SettingsStore.defaults.set(d, forKey: key) } }
}

/// A typed amount: Arabic or Persian digits, either decimal mark, thousands separators ignored.
func parseAmount(_ text: String) -> Double {
    var latin = ""
    for ch in text {
        if let v = ch.wholeNumberValue, ch.isNumber { latin.append(String(v)) }
        else if ch == "." || ch == "," || ch == "٫" { latin.append(".") }
    }
    guard let last = latin.lastIndex(of: ".") else { return Double(latin) ?? 0 }
    let whole = latin[..<last].replacingOccurrences(of: ".", with: "")
    let value = Double(whole + "." + latin[latin.index(after: last)...]) ?? 0
    return value.isFinite ? value : 0
}

struct ZakatView: View {
    @EnvironmentObject private var model: AppModel
    @State private var input = ZakatStore.load()
    var body: some View {
        let r = Zakat.of(input)
        ToolPage(title: "z22_title") {
            Text(t: "z22_intro").font(.subheadline).foregroundStyle(Ui.secondary).frame(maxWidth: .infinity, alignment: .leading)
            result(r)
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    head("z22_prices", "z22_prices_help")
                    AmountField(key: "z22_gold_price", value: $input.goldPrice)
                    AmountField(key: "z22_silver_price", value: $input.silverPrice)
                    TextField(T("z22_currency"), text: $input.currency).textFieldStyle(.roundedBorder)
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    head("z22_money", "z22_money_help")
                    AmountField(key: "z22_cash", value: $input.cash)
                    AmountField(key: "z22_trade", value: $input.trade)
                    AmountField(key: "z22_receivable", value: $input.receivable)
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    head("z22_gold", "z22_gold_help")
                    HStack { AmountField(title: T("z22_karat", 24), value: $input.gold24); AmountField(title: T("z22_karat", 22), value: $input.gold22) }
                    HStack { AmountField(title: T("z22_karat", 21), value: $input.gold21); AmountField(title: T("z22_karat", 18), value: $input.gold18) }
                    if r.pureGold > 0 { Text(T("z22_pure_gold", money(r.pureGold, ""))).font(.caption).foregroundStyle(Ui.goldInk) }
                    AmountField(key: "z22_silver", value: $input.silver)
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    head("z22_debts", "z22_debts_help")
                    AmountField(key: "z22_debts_now", value: $input.debts)
                }
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    head("z22_basis", "z22_basis_help")
                    Picker(T("z22_basis"), selection: $input.basis) {
                        Text(t: "z22_basis_lower").tag(NisabBasis.lower)
                        Text(t: "z22_basis_gold").tag(NisabBasis.gold)
                        Text(t: "z22_basis_silver").tag(NisabBasis.silver)
                    }.pickerStyle(.segmented)
                }
            }
            HawlCard()
            if r.reached {
                ShareLink(item: [T("z22_title"), T("z22_total") + ": " + money(r.total, input.currency), T("z22_due") + ": " + money(r.due, input.currency)].joined(separator: "\n")) {
                    Label(T("z22_share"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(.vertical, 6)
                }.buttonStyle(.glass)
            }
            Text(t: "z22_note").font(.caption2).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).padding(.vertical, 6)
        }
        .onChange(of: input) { _, i in ZakatStore.save(i) }
        // The number pad has no key to close it: a button above it, and scrolling puts it away too.
        .scrollDismissesKeyboard(.immediately)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(T("mushaf_done")) { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
                    .accessibilityIdentifier("zakat.keyboardDone")
            }
        }
    }
    private func head(_ title: String, _ help: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(t: title).font(.headline); Text(t: help).font(.caption).foregroundStyle(Ui.secondary) }
    }
    private func money(_ v: Double, _ currency: String) -> String {
        let f = NumberFormatter(); f.locale = Locale(identifier: "en_US"); f.numberStyle = .decimal; f.maximumFractionDigits = v >= 1000 ? 0 : 2
        let n = NajwaFormat.render(f.string(from: NSNumber(value: v)) ?? "0", model.prefs.digits)
        return currency.isEmpty ? n : n + " " + currency
    }
    private func result(_ r: ZakatResult) -> some View {
        GlassCard(tint: r.reached ? Madar.green : nil) {
            VStack(alignment: .leading, spacing: 8) {
                Text(t: "z22_due").font(.caption).foregroundStyle(Ui.secondary)
                if r.nisab == nil { Text(t: "z22_need_price").font(.headline) }
                else if r.reached { Text(money(r.due, input.currency)).font(.system(size: 34, weight: .bold, design: .rounded)).foregroundStyle(Ui.mint).contentTransition(.numericText()) }
                else { Text(t: "z22_below").font(.headline) }
                HStack(spacing: 10) {
                    fact("z22_total", money(r.total, input.currency))
                    fact("z22_nisab", r.nisab.map { money($0, input.currency) } ?? "—")
                }
                if let n = r.nisab, !r.reached, r.total > 0 { Text(T("z22_left_to_nisab", money(n - r.total, input.currency))).font(.caption).foregroundStyle(Ui.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
    private func fact(_ key: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t: key).font(.caption2).foregroundStyle(Ui.secondary)
            Text(value).font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(10).background(Ui.selected, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

/// An amount typed as text and kept as a number.
private struct AmountField: View {
    var key: String? = nil
    var title: String? = nil
    @Binding var value: Double
    @State private var text = ""
    var body: some View {
        TextField(title ?? T(key ?? ""), text: $text).keyboardType(.decimalPad).textFieldStyle(.roundedBorder)
            .onAppear { if text.isEmpty && value != 0 { text = NSDecimalNumber(value: value).stringValue } }
            .onChange(of: text) { _, t in value = parseAmount(String(t.prefix(18))) }
    }
}

/// The Hijri day the zakat year comes round, with a reminder on it each year.
private struct HawlCard: View {
    @EnvironmentObject private var model: AppModel
    private static let months = (1...12).map { "z22_hm_\($0)" }
    var body: some View {
        let hawl = Zakat.cleanHawl(model.prefs.zakatHawl)
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Text(t: "z22_hawl").font(.headline)
                Text(t: "z22_hawl_help").font(.caption).foregroundStyle(Ui.secondary)
                if hawl == 0 {
                    Button { setToday() } label: { Text(t: "z22_hawl_today").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.glass)
                } else {
                    Text(T("z22_hawl_on", model.number(hawl % 100), T(Self.months[hawl / 100 - 1]))).font(.headline)
                    if let next = (1...400).lazy.map({ model.day.adding(days: $0) }).first(where: { zakatDue($0, model.prefs) }) {
                        Text(T("z22_hawl_next", NajwaFormat.hijri(next.utcStart.addingTimeInterval(43_200), zone: TimeZone(identifier: "UTC")!, offset: model.prefs.hijriOffset, digits: model.prefs.digits),
                               model.number(next.epochDay - model.day.epochDay))).font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Picker(T("z22_hawl"), selection: Binding(get: { hawl / 100 }, set: { model.prefs.zakatHawl = $0 * 100 + hawl % 100 })) {
                        ForEach(1...12, id: \.self) { Text(t: Self.months[$0 - 1]).tag($0) }
                    }
                    Stepper(value: Binding(get: { hawl % 100 }, set: { model.prefs.zakatHawl = hawl / 100 * 100 + min(max($0, 1), 30) }), in: 1...30) {
                        Text(T("z22_hawl_day") + ": " + model.number(hawl % 100))
                    }
                    HStack {
                        Button(T("z22_hawl_reset")) { setToday() }.buttonStyle(.glass)
                        Button(T("z22_hawl_off")) { model.prefs.zakatHawl = 0 }.buttonStyle(.glass).tint(Ui.amber)
                    }
                    Text(t: "z22_hawl_reminder").font(.caption).foregroundStyle(Ui.secondary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func setToday() {
        if let m = Hijri.month(model.day, offset: model.prefs.hijriOffset), let d = Hijri.day(model.day, offset: model.prefs.hijriOffset) { model.prefs.zakatHawl = m * 100 + min(d, 30) }
    }
}

// MARK: The woven tafsir

/// Tafsir al-Jalalayn, bundled with the app, read once and kept in memory.
enum TafsirStore {
    nonisolated(unsafe) private static var cache: [Int: String]?
    private static let lock = NSLock()
    static func text(_ sura: Int, _ aya: Int) -> String? {
        lock.lock(); defer { lock.unlock() }
        if cache == nil {
            let url = Bundle.main.resourceURL?.appendingPathComponent("quran/tafsir-jalalayn.txt")
            cache = url.flatMap { try? String(contentsOf: $0, encoding: .utf8) }.map(Tafsir.parse) ?? [:]
        }
        return cache?[Tafsir.key(sura, aya)]
    }
}

/// Where a quoted phrase sits in the ayah, comparing letters only: the tafsir is in plain script, the ayah in the mushaf's.
func findPhrase(_ ayah: String, _ phrase: String) -> Range<String.Index>? {
    func base(_ c: Character) -> Character? {
        guard let u = c.unicodeScalars.first else { return nil }
        switch u.value {
        case 0x064B...0x065F, 0x0670, 0x0640, 0x06D6...0x06ED: return nil
        default: break
        }
        if "أإآٱءؤئا".contains(c) { return "ا" }
        if c == "ى" { return "ي" }
        if c == "ة" { return "ه" }
        return c.isLetter ? c : nil
    }
    let wanted = String(phrase.compactMap(base).filter { $0 != "ا" })
    guard wanted.count >= 2 else { return nil }
    var letters = "", at: [String.Index] = []
    var i = ayah.startIndex
    while i < ayah.endIndex { if let b = base(ayah[i]), b != "ا" { letters.append(b); at.append(i) }; i = ayah.index(after: i) }
    guard let r = letters.range(of: wanted) else { return nil }
    let start = letters.distance(from: letters.startIndex, to: r.lowerBound), count = wanted.count
    let lastLetter = at[start + count - 1]
    return at[start]..<ayah.index(after: lastLetter)
}

/// The ayah on top, then its tafsir as a thread of knots, one for each phrase and what it means.
/// A tap on a knot lights that phrase in the ayah; "the whole text" shows the tafsir as one paragraph.
struct TafsirView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var index: Int
    @State private var lit: Int?
    @State private var whole = false
    var body: some View {
        NavigationStack {
            if let m = model.mushaf, m.verses.indices.contains(index) {
                let v = m.verses[index]
                let text = TafsirStore.text(v.sura, v.aya) ?? ""
                let glosses = Tafsir.glosses(text) { findPhrase(v.text, $0) != nil }
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ayah(v, glosses)
                        Picker("", selection: $whole) { Text(t: "f22_keys").tag(false); Text(t: "f22_whole").tag(true) }.pickerStyle(.segmented)
                        if text.isEmpty { Text(t: "f22_missing").foregroundStyle(Ui.secondary) }
                        else if whole { wholeText(text) }
                        else { ForEach(glosses.indices, id: \.self) { i in knot(i, glosses[i], last: i == glosses.count - 1) } }
                        Text(t: "f22_credit").font(.caption2).foregroundStyle(Ui.secondary)
                    }
                    .padding(18)
                    .environment(\.layoutDirection, .rightToLeft)
                }
                .navigationTitle(m.surahs[v.sura - 1].name + " · " + model.number(v.aya))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button(T("mushaf_done")) { dismiss() } }
                    ToolbarItemGroup(placement: .bottomBar) {
                        Button(T("f22_previous")) { index -= 1; lit = nil }.disabled(index == 0)
                        Spacer()
                        ShareLink(item: v.text + " ﴿" + m.surahs[v.sura - 1].name + " " + model.number(v.aya) + "﴾\n\n" + text + "\n\n— " + T("f22_source")) { Label(T("f22_share"), systemImage: "square.and.arrow.up") }
                        Spacer()
                        Button(T("f22_next")) { index += 1; lit = nil }.disabled(index >= m.verses.count - 1)
                    }
                }
            }
        }
    }
    private func ayah(_ v: Mushaf.Verse, _ glosses: [Gloss]) -> some View {
        var a = AttributedString(v.text + " " + MushafPageLayout.verseMark(v.aya))
        if let l = lit, glosses.indices.contains(l), let r = findPhrase(v.text, glosses[l].phrase),
           let lo = AttributedString.Index(r.lowerBound, within: a), let hi = AttributedString.Index(r.upperBound, within: a) {
            a[lo..<hi].backgroundColor = Ui.goldInk.opacity(0.22)
            a[lo..<hi].foregroundColor = Ui.goldInk
        }
        return Text(a).font(.custom(MushafFont.name, size: 25)).lineSpacing(12).multilineTextAlignment(.center)
            .frame(maxWidth: .infinity).padding(14).background(Ui.goldTint, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
    private func knot(_ i: Int, _ g: Gloss, last: Bool) -> some View {
        let on = lit == i
        return Button { withAnimation(.snappy) { lit = on ? nil : i } } label: {
            HStack(alignment: .top, spacing: 10) {
                VStack(spacing: 0) {
                    Text(model.number(i + 1)).font(.caption2.weight(.bold)).foregroundStyle(on ? .white : Ui.goldInk)
                        .frame(width: 22, height: 22).background(on ? Ui.goldInk : Ui.goldTint, in: Circle())
                    if !last { Rectangle().fill(Ui.track).frame(width: 2).frame(maxHeight: .infinity) }
                }
                VStack(alignment: .leading, spacing: 4) {
                    if !g.phrase.isEmpty { Text(g.phrase).font(.custom(MushafFont.name, size: 21)).foregroundStyle(Ui.goldInk) }
                    Text(g.meaning).font(.body).foregroundStyle(Ui.text).lineSpacing(4).multilineTextAlignment(.leading)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 12)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
    private func wholeText(_ text: String) -> some View {
        var out = AttributedString()
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "«"), let close = rest[open...].firstIndex(of: "»") {
            out += AttributedString(String(rest[..<open]))
            var q = AttributedString(String(rest[rest.index(after: open)..<close]))
            q.foregroundColor = Ui.goldInk
            q.font = .custom(MushafFont.name, size: 19)
            out += q
            rest = rest[rest.index(after: close)...]
        }
        out += AttributedString(String(rest))
        return Text(out).font(.body).lineSpacing(6)
    }
}

/// One ayah a day from where the khatma stands, with the first knot of its tafsir.
struct PonderCard: View {
    @EnvironmentObject private var model: AppModel
    let mushaf: Mushaf
    @State private var open = false
    var body: some View {
        let page = min(model.worship.quran.page + 1, Mushaf.pages)
        let first = mushaf.firstIndex(page), n = max(mushaf.page(page).count, 1)
        let index = first + ((model.day.epochDay % n) + n) % n
        let v = mushaf.verses[index]
        let gloss = Tafsir.glosses(TafsirStore.text(v.sura, v.aya) ?? "").first { !$0.phrase.isEmpty }
        Button { open = true } label: {
            GlassCard(interactive: true) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SoftBadge(symbol: "text.book.closed")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t: "f22_ponder").font(.headline)
                            Text(mushaf.surahs[v.sura - 1].name + " · " + model.number(v.aya)).font(.caption).foregroundStyle(Ui.secondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.forward").foregroundStyle(Ui.secondary)
                    }
                    Text(v.text).font(.custom(MushafFont.name, size: 20)).lineLimit(3).lineSpacing(8).environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity, alignment: .leading)
                    if let g = gloss { (Text(g.phrase + ": ").bold().foregroundColor(Ui.mint) + Text(g.meaning)).font(.caption).foregroundStyle(Ui.secondary).lineLimit(3) }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("quran.ponder")
        .sheet(isPresented: $open) { TafsirView(index: index) }
    }
}

// MARK: The circle shared, taught and recorded

extension TahfizModel {
    /// Adds the child, or joins the record with the one already here. True when it was joined.
    func receive(_ s: Student) -> Bool {
        if let here = student(s.id) { put(TahfizCircle.merge(here, s)); return true }
        put(s); return false
    }
}

/// The child's record as a file another phone opens in Najwa, Android or iPhone alike.
struct HifzRecordFile: Transferable {
    let student: Student
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .json) { TahfizCircle.export($0.student) }
            .suggestedFileName { "najwa-hifz-\($0.student.name.filter { $0.isLetter || $0.isNumber }).json" }
    }
}

enum TahfizViewMode { static let teacher = "tahfiz.teacher" }

/// Receiving a record and the teacher's circle, under the children on the circle's page.
struct TahfizCircleTools: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var circle = TahfizModel.shared
    @AppStorage(TahfizViewMode.teacher) private var teacher = false
    @State private var picking = false
    @State private var message: String?
    var body: some View {
        VStack(spacing: 12) {
            Button { picking = true } label: { Label(T("c22_receive"), systemImage: "tray.and.arrow.down").frame(maxWidth: .infinity).padding(.vertical, 6) }
                .buttonStyle(.glass).accessibilityIdentifier("tahfiz.receive")
            if let message { Text(message).font(.footnote).foregroundStyle(Ui.mint) }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json, .data, .plainText]) { result in
            guard case .success(let url) = result else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), let s = TahfizCircle.read(data) {
                message = T(circle.receive(s) ? "c22_received_joined" : "c22_received_new", s.name)
            } else { message = T("c22_bad_file") }
        }
    }
}

/// The teacher's circle: every child in one list, the oldest waiting review first, and the week's report for all.
struct TeacherCircle: View {
    @EnvironmentObject private var model: AppModel
    let students: [Student]
    var body: some View {
        let rows = TahfizCircle.today(students, model.day)
        GlassCard(padding: 6) {
            VStack(spacing: 0) {
                ForEach(rows.indices, id: \.self) { i in
                    let row = rows[i], s = row.student
                    NavigationLink { TahfizStudentView(id: s.id) } label: {
                        HStack(spacing: 10) {
                            Text(String(s.name.prefix(1))).font(.headline).foregroundStyle(.white).frame(width: 36, height: 36).background(TahfizLook.color(s.color).gradient, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.name).font(.headline)
                                Text([row.due > 0 ? T("c22_due_reviews", row.due) : T("c22_nothing_due"), row.wantsNew ? T("c22_wants_new") : nil, T("c22_memorized", s.memorized)]
                                    .compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(Ui.secondary)
                            }
                            Spacer(minLength: 4)
                            if row.overdueDays > 0 {
                                Text(T("c22_late_days", row.overdueDays)).font(.caption2.weight(.bold)).foregroundStyle(Ui.amber)
                                    .padding(.horizontal, 8).padding(.vertical, 4).background(Ui.goldTint, in: Capsule())
                            }
                        }.padding(10).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    if i < rows.count - 1 { Divider().padding(.horizontal, 12) }
                }
            }
        }
        ShareLink(item: report) { Label(T("c22_circle_report"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.glass)
    }
    private var report: String {
        let lines = TahfizCircle.week(students, model.day).enumerated().map { i, w in
            model.number(i + 1) + ". " + w.name + ": " + T("c22_report_line", model.number(w.newPages), model.number(w.reviews), model.number(w.links),
                                                            w.average.map { model.number($0) } ?? "—", model.number(w.memorized), model.number(w.days))
        }
        return ([T("c22_report_title"), ""] + lines + ["", T("c22_report_footer")]).joined(separator: "\n")
    }
}

/// A child's recitations, recorded during a session and kept on this iPhone only (never sent, never in a backup).
enum Recitations {
    static let keep = 30
    struct Take: Identifiable { let url: URL; let at: Date; let page: Int; var id: URL { url } }
    private static let format: DateFormatter = { let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyyMMdd-HHmmss"; return f }()
    static func folder(_ student: String) -> URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var url = base.appendingPathComponent("recitations/" + student.filter { $0.isLetter || $0.isNumber || $0 == "-" }, isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var values = URLResourceValues(); values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
        return url
    }
    static func list(_ student: String) -> [Take] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder(student), includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { u in
            let name = u.deletingPathExtension().lastPathComponent
            let parts = name.components(separatedBy: "_p")
            guard parts.count == 2, let at = format.date(from: parts[0]), let page = Int(parts[1]) else { return nil }
            return Take(url: u, at: at, page: page)
        }.sorted { $0.at > $1.at }
    }
    static func newURL(_ student: String, _ page: Int) -> URL { folder(student).appendingPathComponent(format.string(from: Date()) + "_p\(page).m4a") }
    static func prune(_ student: String) { list(student).dropFirst(keep).forEach { try? FileManager.default.removeItem(at: $0.url) } }
    static func remove(_ student: String) { try? FileManager.default.removeItem(at: folder(student)) }
}

@MainActor final class RecitationRecorder: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published private(set) var recording = false
    @Published private(set) var saved = false
    @Published private(set) var started = Date()
    @Published private(set) var playing: URL?
    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    func start(_ student: String, _ page: Int) {
        AVAudioApplication.requestRecordPermission { ok in
            Task { @MainActor in
                guard ok else { return }
                let session = AVAudioSession.sharedInstance()
                try? session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker])
                try? session.setActive(true)
                let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 22_050, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000]
                guard let r = try? AVAudioRecorder(url: Recitations.newURL(student, page), settings: settings), r.record() else { return }
                self.recorder = r; self.recording = true; self.saved = false; self.started = Date()
                Recitations.prune(student)
            }
        }
    }
    func stop() {
        guard let r = recorder else { return }
        r.stop(); recorder = nil; recording = false; saved = true
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
    func play(_ url: URL) {
        stopPlaying()
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        player = try? AVAudioPlayer(contentsOf: url)
        player?.delegate = self
        if player?.play() == true { playing = url }
    }
    func stopPlaying() { player?.stop(); player = nil; playing = nil }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in self.playing = nil } }
}

/// Records the recitation while the parent listens.
struct RecordButton: View {
    let student: String
    let page: Int
    @StateObject private var rec = RecitationRecorder()
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { t in
            let s = max(0, Int(t.date.timeIntervalSince(rec.started)))
            Button { rec.recording ? rec.stop() : rec.start(student, page) } label: {
                Text(rec.recording ? T("c22_recording", String(format: "%d:%02d", s / 60, s % 60)) : T(rec.saved ? "c22_saved" : "c22_record"))
                    .font(.subheadline.weight(.bold)).foregroundStyle(rec.recording ? Ui.amber : Ui.text)
            }
            .buttonStyle(.glass)
            .accessibilityIdentifier("tahfiz.record")
        }
        .onDisappear { rec.stop() }
    }
}

/// The recitations recorded in sessions: listen back to how the child sounded a week or a month ago.
struct RecordingsCard: View {
    @EnvironmentObject private var model: AppModel
    let student: Student
    let mushaf: Mushaf
    @StateObject private var player = RecitationRecorder()
    @State private var version = 0
    var body: some View {
        let takes = Recitations.list(student.id)
        if !takes.isEmpty {
            SectionTitle(key: "c22_recordings")
            GlassCard(padding: 6) {
                VStack(spacing: 0) {
                    ForEach(takes.prefix(12)) { t in
                        let on = player.playing == t.url
                        HStack(spacing: 10) {
                            Button { on ? player.stopPlaying() : player.play(t.url) } label: {
                                Image(systemName: on ? "stop.fill" : "play.fill").frame(width: 34, height: 34).foregroundStyle(on ? .white : Ui.mint).background(on ? Ui.mint : Ui.selected, in: Circle())
                            }.buttonStyle(.plain).accessibilityLabel(T("t20_page", t.page))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(T("t20_page", t.page) + " · " + mushaf.surah(on: t.page).name).font(.subheadline.weight(.bold)).lineLimit(1)
                                Text(t.at.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundStyle(Ui.secondary)
                            }
                            Spacer()
                            Button(T("t20_delete"), role: .destructive) { if on { player.stopPlaying() }; try? FileManager.default.removeItem(at: t.url); version += 1 }.font(.caption)
                        }.padding(8)
                    }
                }
            }
            .id(version)
            Text(t: "c22_recordings_private").font(.caption2).foregroundStyle(Ui.secondary)
        }
    }
}

// MARK: Travelling, noticed in the background

/// When iOS refreshes Najwa in the background and the phone is now in another time zone than the city,
/// one notice says so (once for each zone), so the prayer times are put right before the next adhan.
/// No location is read: only the phone's time zone, which iOS changes on arrival.
enum TravelNotice {
    private static let key = "najwa.travel.noticed"
    static func check(_ p: Preferences, now: Date = Date()) {
        guard SettingsStore.setupDone, let kind = p.travel(phone: .current, now: now) else { return }
        let zone = TimeZone.current.identifier
        guard SettingsStore.defaults.string(forKey: key) != zone else { return }
        SettingsStore.defaults.set(zone, forKey: key)
        let c = UNMutableNotificationContent()
        c.title = kind == .home ? T("travel_home_title", p.homeCity?.name ?? "") : T("travel_title")
        c.body = kind == .home ? T("travel_home_text") : T("travel_text", p.city.name, zone)
        c.sound = .default
        c.threadIdentifier = "travel"
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "najwa.travel", content: c, trigger: nil))
    }
}

// MARK: The watch

/// Sends the settings to Najwa on the Apple Watch, which works out the times there.
final class WatchLink: NSObject, WCSessionDelegate {
    static let shared = WatchLink()
    func start() {
        guard WCSession.isSupported() else { return }
        WCSession.default.delegate = self
        WCSession.default.activate()
    }
    func send(_ p: Preferences) {
        guard WCSession.isSupported() else { return }
        let s = WCSession.default
        guard s.activationState == .activated, s.isPaired, s.isWatchAppInstalled, let d = try? JSONEncoder().encode(p) else { return }
        try? s.updateApplicationContext(["prefs": d])
    }
    func session(_ s: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) { send(SettingsStore.load()) }
    func sessionDidBecomeInactive(_ s: WCSession) {}
    func sessionDidDeactivate(_ s: WCSession) { WCSession.default.activate() }
    func sessionWatchStateDidChange(_ s: WCSession) { send(SettingsStore.load()) }
}
