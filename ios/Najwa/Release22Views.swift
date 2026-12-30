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
    /// The karat shown among the essentials; 21 unless chosen.
    static var karat: Int {
        get { let k = SettingsStore.defaults.integer(forKey: "najwa.zakat.karat"); return [24, 22, 21, 18].contains(k) ? k : 21 }
        set { SettingsStore.defaults.set(newValue, forKey: "najwa.zakat.karat") }
    }
    /// What was given, as the person recorded it. Kept on this phone.
    struct Paid: Codable, Identifiable {
        var id = UUID().uuidString
        var date: Double
        var amount: Double
        var currency: String
    }
    static var paid: [Paid] {
        get { (SettingsStore.defaults.data(forKey: "najwa.zakat.paid").flatMap { try? JSONDecoder().decode([Paid].self, from: $0) } ?? []).filter { $0.amount.isFinite && $0.amount > 0 && $0.date.isFinite } }
        set { SettingsStore.defaults.set(try? JSONEncoder().encode(Array(newValue.suffix(200))), forKey: "najwa.zakat.paid") }
    }
    /// An amount as the person reads digits, with the currency they typed.
    /// `up`: what is owed is never shown a little short.
    static func money(_ v: Double, _ currency: String, _ prefs: Preferences, up: Bool = false) -> String {
        let f = NumberFormatter(); f.locale = Locale(identifier: "en_US"); f.numberStyle = .decimal; f.maximumFractionDigits = v >= 1000 ? 0 : 2
        if up { f.roundingMode = .up }
        let n = NajwaFormat.render(f.string(from: NSNumber(value: up ? (v * 10_000).rounded() / 10_000 : v)) ?? "0", prefs.digits)
        return currency.isEmpty ? n : n + " " + currency
    }
}

/// A typed or pasted amount: Arabic, Persian or Latin digits. "10,000" is ten thousand and "10.5" ten and a half; where the
/// comma is the decimal mark (`decimalComma`) the two change places.
func parseAmount(_ text: String, decimalComma: Bool = Locale.current.decimalSeparator == ",") -> Double {
    var s = ""
    for ch in text {
        if ch.isNumber, let v = ch.wholeNumberValue, (0...9).contains(v) { s.append(String(v)) }
        else if ch == "," || ch == "،" { s.append(",") }
        else if ch == "." || ch == "٫" { s.append(ch) }
    }
    func value(_ whole: Substring, _ part: Substring) -> Double {
        let v = Double(whole.filter(\.isNumber) + "." + part.filter(\.isNumber) + "0") ?? 0
        return v.isFinite ? v : 0
    }
    if let i = s.firstIndex(of: "٫") { return value(s[..<i], s[s.index(after: i)...]) }
    guard let last = s.lastIndex(where: { !$0.isNumber }) else { return value(s[...], "") }
    let mark = s[last], after = s[s.index(after: last)...], before = s[..<last]
    if before.contains(where: { !$0.isNumber }) {
        // The same mark again and again parts the thousands; two different ones: the last is the decimal.
        return before.contains(mark) ? value(s[...], "") : value(before, after)
    }
    let grouping: Character = decimalComma ? "." : ","
    if mark == grouping, after.count == 3, (1...3).contains(before.count), before.first != "0" { return value(s[...], "") }
    return value(before, after)
}

struct ZakatView: View {
    @EnvironmentObject private var model: AppModel
    @State private var input = ZakatStore.load()
    /// The karat most people save in, asked once: the other karats wait in the optional part.
    @State private var karat = ZakatStore.karat
    @State private var more = false
    @State private var paid = ZakatStore.paid
    @State private var given = 0.0
    @State private var askClear = false
    @State private var doomed: ZakatStore.Paid?
    /// The gold price known for the person's own karat, rather than for pure gold.
    @AppStorage("najwa.zakat.pricekarat", store: SettingsStore.defaults) private var ownPrice = false
    var body: some View {
        let r = Zakat.of(input)
        ToolPage(title: "z22_title") {
            Text(t: "z22_intro").font(.subheadline).foregroundStyle(Ui.secondary).frame(maxWidth: .infinity, alignment: .leading)
            result(r)
            // What nearly everyone needs: money, gold and today's gold price.
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    head("z22_essentials", "z22_essentials_help")
                    AmountField(key: "z22_cash", value: $input.cash)
                    Text(t: "z22_money_help").font(.caption2).foregroundStyle(Ui.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        AmountField(title: T("z22_gold_grams"), value: gold(karat)).id(karat)
                        Picker(T("z22_karat_label"), selection: $karat) { ForEach([24, 22, 21, 18], id: \.self) { Text(model.number($0)).tag($0) } }
                            .pickerStyle(.segmented).accessibilityLabel(T("z22_karat_label"))
                        Text(t: "z22_karat_move_help").font(.caption2).foregroundStyle(Ui.secondary)
                        Text(t: "z22_gold_help").font(.caption2).foregroundStyle(Ui.secondary)
                    }
                    if ownPrice, karat != 24 {
                        AmountField(title: T("z22_gold_price_karat", karat), value: Binding(get: { (input.goldPrice * Double(karat) / 24 * 10_000).rounded() / 10_000 }, set: { input.goldPrice = $0 * 24 / Double(karat) })).id("price\(karat)")
                    } else { AmountField(key: "z22_gold_price", value: $input.goldPrice).id("price24") }
                    if karat != 24 { Toggle(T("z22_price_own_karat", karat), isOn: $ownPrice).font(.footnote).accessibilityIdentifier("zakat.price.karat") }
                    // Asked for only when the answer needs it: silver has the lower nisab.
                    if r.missing == .silver || input.silverPrice > 0 || input.silver > 0 || input.basis == .silver { AmountField(key: "z22_silver_price", value: $input.silverPrice) }
                    Text(t: "z22_prices_help").font(.caption2).foregroundStyle(Ui.secondary)
                }
            }
            HawlCard(due: r.missing == nil ? r.due : 0, currency: input.currency)
            // The rest, for those who have it: closed until asked for.
            GlassCard {
                DisclosureGroup(isExpanded: $more) {
                    VStack(alignment: .leading, spacing: 10) {
                        TextField(T("z22_currency"), text: $input.currency).textFieldStyle(.roundedBorder)
                        AmountField(key: "z22_trade", value: $input.trade)
                        AmountField(key: "z22_receivable", value: $input.receivable)
                        AmountField(key: "z22_debts_now", value: $input.debts)
                        Text(t: "z22_debts_help").font(.caption2).foregroundStyle(Ui.secondary)
                        Divider()
                        HStack(alignment: .bottom) { ForEach([24, 22, 21, 18].filter { $0 != karat }, id: \.self) { k in AmountField(title: T("z22_karat", k), value: gold(k)) } }
                        if r.pureGold > 0 { Text(T("z22_pure_gold", money(r.pureGold, ""))).font(.caption).foregroundStyle(Ui.goldInk) }
                        AmountField(key: "z22_silver", value: $input.silver)
                        Divider()
                        Text(t: "z22_basis").font(.subheadline.weight(.semibold))
                        Picker(T("z22_basis"), selection: $input.basis) {
                            Text(t: "z22_basis_lower").tag(NisabBasis.lower)
                            Text(t: "z22_basis_gold").tag(NisabBasis.gold)
                            Text(t: "z22_basis_silver").tag(NisabBasis.silver)
                        }.pickerStyle(.segmented)
                        Text(t: "z22_basis_help").font(.caption2).foregroundStyle(Ui.secondary)
                    }.padding(.top, 8)
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "z22_more").font(.headline).foregroundStyle(Ui.text)
                        Text(t: "z22_more_help").font(.caption).foregroundStyle(Ui.secondary)
                    }
                }.accessibilityIdentifier("zakat.more")
            }
            if r.reached {
                ShareLink(item: [T("z22_title"), T("z22_total") + ": " + money(r.total, input.currency), T("z22_due") + ": " + money(r.due, input.currency, up: true), r.missing.map { T($0 == .silver ? "z22_silver_unpriced" : "z22_gold_unpriced") }].compactMap { $0 }.joined(separator: "\n")) {
                    Label(T("z22_share"), systemImage: "square.and.arrow.up").frame(maxWidth: .infinity).padding(.vertical, 6)
                }.buttonStyle(.glass)
            }
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    head("zakat_paid_ios", "zakat_paid_help_ios")
                    if r.reached, r.missing == nil, given == 0 {
                        Button { given = (r.due * 100 - 0.0001).rounded(.up) / 100 } label: { Text(T("zakat_paid_fill_ios", money(r.due, input.currency, up: true))).font(.footnote.weight(.semibold)).frame(minHeight: 34) }
                            .buttonStyle(.plain).foregroundStyle(Ui.mint).accessibilityIdentifier("zakat.paid.fill")
                    }
                    AmountField(key: "zakat_paid_amount_ios", value: $given).id(paid.count)
                    Button {
                        paid.append(.init(date: Date().timeIntervalSince1970, amount: given, currency: input.currency)); ZakatStore.paid = paid; given = 0; Haptic.done(model.prefs.haptics)
                    } label: { Label(T("zakat_paid_add_ios"), systemImage: "checkmark.circle").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.glass).disabled(given <= 0).accessibilityIdentifier("zakat.paid.add")
                    ForEach(paid.reversed().prefix(12)) { x in
                        let amount = Text(money(x.amount, x.currency)).font(.subheadline.weight(.semibold))
                        let date = Text(NajwaFormat.render(Date(timeIntervalSince1970: x.date).formatted(.dateTime.day().month().year()), model.prefs.digits)).font(.caption).foregroundStyle(Ui.secondary)
                        HStack {
                            ViewThatFits(in: .horizontal) {
                                HStack { amount; Spacer(minLength: 8); date }
                                VStack(alignment: .leading, spacing: 2) { amount; date }.frame(maxWidth: .infinity, alignment: .leading)
                            }
                            Button(role: .destructive) { doomed = x } label: { Image(systemName: "trash").font(.footnote).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).foregroundStyle(Ui.secondary).accessibilityLabel(T("zakat_paid_remove_ios"))
                        }
                    }
                }
            }
            .confirmationDialog(T("zakat_paid_remove_ios"), isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } }), titleVisibility: .visible) {
                Button(T("zakat_paid_remove_ios"), role: .destructive) { if let x = doomed { paid.removeAll { $0.id == x.id }; ZakatStore.paid = paid }; doomed = nil }
            } message: { Text(doomed.map { money($0.amount, $0.currency) } ?? "") }
            Button(role: .destructive) { askClear = true } label: { Text(t: "zakat_clear_ios").font(.footnote) }.accessibilityIdentifier("zakat.clear")
                .confirmationDialog(T("zakat_clear_ios"), isPresented: $askClear, titleVisibility: .visible) {
                    Button(T("zakat_clear_ios"), role: .destructive) { let c = input.currency; input = ZakatInput(); input.currency = c }
                } message: { Text(t: "zakat_clear_help_ios") }
            Text(t: "z22_note").font(.caption2).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).padding(.vertical, 6)
        }
        .keypadDone()
        .onChange(of: input) { _, i in ZakatStore.save(i) }
        .onChange(of: karat) { old, k in
            ZakatStore.karat = k
            // The grams follow the karat being put right; when both are filled, the other one stays in sight below.
            if gold(old).wrappedValue > 0 {
                if gold(k).wrappedValue == 0 { gold(k).wrappedValue = gold(old).wrappedValue; gold(old).wrappedValue = 0 } else { more = true }
            }
        }
        // Something already entered beyond the essentials stays in sight.
        .onAppear { if input.silver + input.trade + input.receivable + input.debts > 0 || [24, 22, 21, 18].contains(where: { $0 != karat && gold($0).wrappedValue > 0 }) { more = true } }
    }
    private func gold(_ k: Int) -> Binding<Double> {
        switch k {
        case 24: return $input.gold24
        case 22: return $input.gold22
        case 18: return $input.gold18
        default: return $input.gold21
        }
    }
    private func head(_ title: String, _ help: String) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(t: title).font(.headline); Text(t: help).font(.caption).foregroundStyle(Ui.secondary) }
    }
    private func money(_ v: Double, _ currency: String, up: Bool = false) -> String { ZakatStore.money(v, currency, model.prefs, up: up) }
    private func result(_ r: ZakatResult) -> some View {
        GlassCard(tint: r.reached ? Madar.green : nil) {
            VStack(alignment: .leading, spacing: 8) {
                Text(t: "z22_due").font(.caption).foregroundStyle(Ui.secondary)
                if r.total == 0 && r.missing == nil && r.nisab == nil { Text(t: "z22_need_price").font(.headline) }
                else if !r.reached, let m = r.missing { Text(t: m == .silver ? "z22_missing_silver" : "z22_missing_gold").font(.headline) }
                else if r.nisab == nil { Text(t: "z22_need_price").font(.headline) }
                else if r.reached { Text(money(r.due, input.currency, up: true)).font(.system(size: 34, weight: .bold, design: .rounded)).foregroundStyle(Ui.mint).contentTransition(.numericText()) }
                else { Text(t: "z22_below").font(.headline) }
                HStack(spacing: 10) {
                    fact("z22_total", money(r.total, input.currency))
                    fact("z22_nisab", r.nisab.map { money($0, input.currency) } ?? "—")
                }
                if r.reached, let m = r.missing { Text(t: m == .silver ? "z22_silver_unpriced" : "z22_gold_unpriced").font(.caption).foregroundStyle(Ui.amber) }
                if let n = r.nisab, !r.reached, r.missing == nil, r.total > 0 { Text(T("z22_left_to_nisab", money(n - r.total, input.currency))).font(.caption).foregroundStyle(Ui.secondary) }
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

/// A number pad has no return key: a check above it puts it away.
extension View {
    func keypadDone() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button(role: .confirm) { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
            }
        }
    }
}

/// An amount typed as text and kept as a number.
private struct AmountField: View {
    @EnvironmentObject private var model: AppModel
    var key: String? = nil
    var title: String? = nil
    @Binding var value: Double
    @State private var text = ""
    var body: some View {
        let name = title ?? T(key ?? "")
        VStack(alignment: .leading, spacing: 3) {
            // Once a number is in it, the field still says what it is for.
            if !text.isEmpty { Text(name).font(.caption2).foregroundStyle(Ui.secondary).accessibilityHidden(true) }
            TextField(name, text: $text).keyboardType(.decimalPad).textFieldStyle(.roundedBorder).accessibilityLabel(name)
                .onAppear { if text.isEmpty && value != 0 { text = plain(value) } }
                .onChange(of: text) { _, t in value = parseAmount(String(t.prefix(18))) }
                // Changed from outside (the grams moved to another karat): the field says so.
                .onChange(of: value) { _, v in if parseAmount(String(text.prefix(18))) != v { text = v == 0 ? "" : plain(v) } }
        }
    }
    /// 19.99, not 19.98999999: as it would be typed here.
    private func plain(_ v: Double) -> String {
        let f = NumberFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.numberStyle = .decimal; f.usesGroupingSeparator = false; f.maximumFractionDigits = 4
        f.decimalSeparator = Locale.current.decimalSeparator == "," ? "," : "."
        return NajwaFormat.render(f.string(from: NSNumber(value: v)) ?? "", model.prefs.digits)
    }
}

/// The zakat year: from the day the money was owned (a purchase, or reaching the nisab), one Hijri year on, with a
/// reminder that morning every year saying the amount last worked out.
private struct HawlCard: View {
    @EnvironmentObject private var model: AppModel
    let due: Double, currency: String
    @State private var manual = false
    /// A year or more has already gone by since the day just picked.
    @State private var passed = false
    private static let months = (1...12).map { "z22_hm_\($0)" }
    var body: some View {
        let hawl = Zakat.cleanHawl(model.prefs.zakatHawl)
        GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                Label { Text(t: "z22_hawl").font(.headline) } icon: { Image(systemName: "bell.badge.fill").foregroundStyle(Ui.mint) }
                Text(t: "z22_hawl_date_help").font(.caption).foregroundStyle(Ui.secondary)
                // The day it was owned, picked on the calendar people know; Najwa keeps its Hijri day.
                DatePicker(T("z22_hawl_date"), selection: Binding(get: { start(hawl) }, set: { set($0) }), in: ...Date(), displayedComponents: .date)
                    .accessibilityIdentifier("zakat.hawl.date")
                if hawl > 0 {
                    Text(T("z22_hawl_on", model.number(hawl % 100), T(Self.months[hawl / 100 - 1] + (hawl / 100 > 10 ? "_in" : "")))).font(.subheadline.weight(.semibold))
                    if zakatDue(today, model.prefs) { Label(T("z22_reminder_title"), systemImage: "checkmark.seal.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.goldInk) }
                    else if passed { Label(T("z22_hawl_passed"), systemImage: "exclamationmark.circle.fill").font(.caption.weight(.semibold)).foregroundStyle(Ui.amber) }
                    if let next = (1...400).lazy.map({ today.adding(days: $0) }).first(where: { zakatDue($0, model.prefs) }) {
                        let left = next.epochDay - today.epochDay
                        VStack(alignment: .leading, spacing: 4) {
                            Text(T("z22_hawl_next", NajwaFormat.hijri(next.utcStart.addingTimeInterval(43_200), zone: TimeZone(identifier: "UTC")!, offset: model.prefs.hijriOffset, digits: model.prefs.digits),
                                   model.number(left))).font(.caption)
                            Text(NajwaFormat.render(noon(next).formatted(.dateTime.day().month(.wide).year()), model.prefs.digits)).font(.caption).foregroundStyle(Ui.secondary)
                            if due > 0 { Text(T("z22_hawl_amount", ZakatStore.money(due, currency, model.prefs, up: true))).font(.caption.weight(.semibold)).foregroundStyle(Ui.mint) }
                        }
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(Ui.selected, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    Text(t: "z22_hawl_reminder").font(.caption2).foregroundStyle(Ui.secondary)
                    DisclosureGroup(isExpanded: $manual) {
                        VStack(alignment: .leading, spacing: 8) {
                            Picker(T("z22_hawl"), selection: Binding(get: { hawl / 100 }, set: { byHand($0 * 100 + hawl % 100) })) {
                                ForEach(1...12, id: \.self) { Text(t: Self.months[$0 - 1]).tag($0) }
                            }
                            Stepper(value: Binding(get: { hawl % 100 }, set: { byHand(hawl / 100 * 100 + min(max($0, 1), 30)) }), in: 1...30) {
                                Text(T("z22_hawl_day") + ": " + model.number(hawl % 100))
                            }
                        }
                    } label: { Text(t: "z22_hawl_manual").font(.subheadline) }
                    Button(T("z22_hawl_off"), role: .destructive) { byHand(0) }.font(.subheadline)
                } else {
                    Button { set(Date()) } label: { Text(t: "z22_hawl_today").frame(maxWidth: .infinity).padding(.vertical, 6) }.buttonStyle(.glass)
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private var zone: TimeZone { Calendar.current.timeZone }
    /// The calendar's day, not the prayer day: before Fajr Najwa's day is still yesterday, a year's reckoning is not.
    private var today: CivilDate { CivilDate(Date(), in: zone) }
    /// The last day before today that fell on the hawl's Hijri day, so the picker shows it; today when none is set.
    private func start(_ hawl: Int) -> Date {
        guard hawl > 0 else { return Date() }
        // The very day that was picked, however long ago.
        if model.prefs.zakatSince > 0 { return min(noon(today.adding(days: model.prefs.zakatSince - today.epochDay)), Date()) }
        let day = (0...400).lazy.map { today.adding(days: -$0) }.first { zakatDue($0, model.prefs) } ?? today
        return noon(day)
    }
    /// Midday here, so the date reads the same on this phone's calendar east and west.
    private func noon(_ d: CivilDate) -> Date {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = zone
        return c.date(from: DateComponents(year: d.year, month: d.month, day: d.day, hour: 12)) ?? d.utcStart.addingTimeInterval(43_200)
    }
    private func set(_ date: Date) {
        let d = CivilDate(date, in: zone)
        passed = today.epochDay - d.epochDay >= 354
        if let m = Hijri.month(d, offset: model.prefs.hijriOffset), let day = Hijri.day(d, offset: model.prefs.hijriOffset) { var p = model.prefs; p.zakatHawl = m * 100 + min(day, 30); p.zakatSince = d.epochDay; model.prefs = p }
    }
    /// A Hijri day set by hand belongs to no year in particular.
    private func byHand(_ hawl: Int) { var p = model.prefs; p.zakatHawl = hawl; p.zakatSince = 0; model.prefs = p; passed = false }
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

/// Where a quoted phrase sits in the ayah.
func findPhrase(_ ayah: String, _ phrase: String) -> Range<String.Index>? { Tafsir.find(ayah, phrase) }

/// The ayah on top, then its tafsir as a thread of knots, one for each phrase and what it means.
/// A tap on a knot lights that phrase in the ayah; "the whole text" shows the tafsir as one paragraph.
struct TafsirView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var index: Int
    /// Opens the verse in the mushaf, where there is no mushaf behind this page.
    var toMushaf: ((Int) -> Void)?
    @State private var lit: Int?
    @State private var whole = false
    var body: some View {
        NavigationStack {
            if let m = model.mushaf, m.verses.indices.contains(index) {
                let v = m.verses[index]
                let text = TafsirStore.text(v.sura, v.aya) ?? ""
                let glosses = Tafsir.glosses(text, in: v.text)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        ayah(v, glosses).environment(\.layoutDirection, .rightToLeft)
                        Picker("", selection: $whole) { Text(t: "f22_keys").tag(false); Text(t: "f22_whole").tag(true) }.pickerStyle(.segmented)
                        if text.isEmpty { Text(t: "f22_missing").foregroundStyle(Ui.secondary) }
                        else if whole { wholeText(text, v.text).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft) }
                        else { VStack(alignment: .leading, spacing: 14) { ForEach(glosses.indices, id: \.self) { i in knot(i, glosses[i], last: i == glosses.count - 1) } }.environment(\.layoutDirection, .rightToLeft) }
                        Text(T("f22_credit") + (whole || text.isEmpty ? "" : " " + T("f22_touch_ios"))).font(.caption2).foregroundStyle(Ui.secondary)
                    }
                    .padding(18)
                }
                .navigationTitle(m.surahs[v.sura - 1].title + " · " + model.number(v.aya))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) { Button(T("mushaf_done")) { dismiss() } }
                    if let toMushaf { ToolbarItem(placement: .cancellationAction) { Button { toMushaf(index) } label: { Image(systemName: "book.pages") }.accessibilityLabel(T("quiz_open_verse")).accessibilityIdentifier("tafsir.mushaf") } }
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
        if let l = lit, glosses.indices.contains(l), let place = glosses[l].place, place.upperBound <= v.text.count,
           let lo = AttributedString.Index(v.text.index(v.text.startIndex, offsetBy: place.lowerBound), within: a),
           let hi = AttributedString.Index(v.text.index(v.text.startIndex, offsetBy: place.upperBound), within: a) {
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
                    Text(model.number(i + 1)).font(.caption2.weight(.bold)).foregroundStyle(on ? Ui.bg : Ui.goldInk)
                        .frame(width: 22, height: 22).background(on ? Ui.goldInk : Ui.goldTint, in: Circle())
                    if !last { Rectangle().fill(Ui.track).frame(width: 2).frame(maxHeight: .infinity) }
                }
                VStack(alignment: .leading, spacing: 4) {
                    if !g.phrase.isEmpty { Text(g.phrase).font(g.other ? .system(size: 18, weight: .semibold) : .custom(MushafFont.name, size: 21)).foregroundStyle(Ui.goldInk) }
                    Text(g.meaning).font(.body).foregroundStyle(Ui.text).lineSpacing(4).multilineTextAlignment(.leading)
                }.frame(maxWidth: .infinity, alignment: .leading).padding(.bottom, 12)
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
    private func wholeText(_ text: String, _ ayah: String) -> some View {
        var out = AttributedString()
        var rest = Substring(text)
        while let open = rest.firstIndex(of: "«"), let close = rest[open...].firstIndex(of: "»") {
            out += AttributedString(String(rest[..<open]))
            var q = AttributedString(String(rest[rest.index(after: open)..<close]))
            q.foregroundColor = Ui.goldInk
            // Only what is in this ayah wears the mushaf's letters.
            if findPhrase(ayah, String(rest[rest.index(after: open)..<close])) != nil { q.font = .custom(MushafFont.name, size: 19) }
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
        let gloss = Tafsir.glosses(TafsirStore.text(v.sura, v.aya) ?? "", in: v.text).first { !$0.phrase.isEmpty }
        Button { open = true } label: {
            GlassCard(interactive: true) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        SoftBadge(symbol: "text.book.closed")
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t: "f22_ponder").font(.headline)
                            Text(mushaf.surahs[v.sura - 1].title + " · " + model.number(v.aya)).font(.caption).foregroundStyle(Ui.secondary)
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
                let joined = circle.receive(s)
                // With no room left the child is not here: never say it was added.
                message = T(joined ? "c22_received_joined" : circle.student(s.id) != nil ? "c22_received_new" : "c22_full_ios", s.name)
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
    /// The microphone is not allowed: said beside the button, with the way to allow it.
    @Published private(set) var denied = false
    private var recorder: AVAudioRecorder?
    private var watchers: [any NSObjectProtocol] = []
    private var player: AVAudioPlayer?
    func start(_ student: String, _ page: Int) {
        AVAudioApplication.requestRecordPermission { ok in
            Task { @MainActor in
                self.denied = !ok
                guard ok else { return }
                let session = AVAudioSession.sharedInstance()
                try? session.setCategory(.playAndRecord, mode: .spokenAudio, options: [.defaultToSpeaker])
                try? session.setActive(true)
                let settings: [String: Any] = [AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 22_050, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 64_000]
                guard let r = try? AVAudioRecorder(url: Recitations.newURL(student, page), settings: settings), r.record() else { return }
                self.recorder = r; self.recording = true; UIApplication.shared.isIdleTimerDisabled = true; self.saved = false; self.started = Date()
                self.watch()
                Recitations.prune(student)
            }
        }
    }
    /// A call, or the phone locked by its button, ends the recording there and then: the button says it was saved,
    /// rather than counting on over silence.
    private func watch() {
        let c = NotificationCenter.default
        watchers = [c.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] n in
            guard (n.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt) == AVAudioSession.InterruptionType.began.rawValue else { return }
            MainActor.assumeIsolated { self?.stop() }
        }, c.addObserver(forName: UIApplication.didEnterBackgroundNotification, object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.stop() } }]
    }
    func stop() {
        guard let r = recorder else { return }
        watchers.forEach(NotificationCenter.default.removeObserver); watchers = []
        r.stop(); recorder = nil; recording = false; saved = true; UIApplication.shared.isIdleTimerDisabled = false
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
    func stopPlaying() { guard player != nil else { return }; player?.stop(); player = nil; playing = nil; try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) { Task { @MainActor in self.stopPlaying() } }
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
        if rec.denied { FixNote(key: "c22_mic_denied_ios") }
    }
}

/// The recitations recorded in sessions: listen back to how the child sounded a week or a month ago.
struct RecordingsCard: View {
    @EnvironmentObject private var model: AppModel
    let student: Student
    let mushaf: Mushaf
    @StateObject private var player = RecitationRecorder()
    @State private var version = 0
    @State private var doomed: URL?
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
                                Image(systemName: on ? "stop.fill" : "play.fill").frame(width: 34, height: 34).foregroundStyle(on ? .white : Ui.mint).background(on ? Ui.solid : Ui.selected, in: Circle())
                            }.buttonStyle(.plain).accessibilityLabel([T(on ? "sound_stop_ios" : "sound_play_ios"), T("t20_page", t.page), t.at.formatted(date: .abbreviated, time: .shortened)].joined(separator: " · ")).accessibilityAddTraits(on ? .isSelected : [])
                            VStack(alignment: .leading, spacing: 2) {
                                Text(T("t20_page", t.page) + " · " + mushaf.surah(on: t.page).name).font(.subheadline.weight(.bold)).lineLimit(1)
                                Text(NajwaFormat.render(t.at.formatted(date: .abbreviated, time: .shortened), model.prefs.digits)).font(.caption2).foregroundStyle(Ui.secondary)
                            }
                            Spacer()
                            Button(role: .destructive) { doomed = t.url } label: { Image(systemName: "trash").frame(width: 34, height: 34).contentShape(Rectangle()) }.accessibilityLabel(T("c22_recording_delete_ios"))
                        }.padding(8)
                    }
                }
            }
            .id(version)
            .confirmationDialog(T("c22_recording_delete_ios"), isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } }), titleVisibility: .visible) {
                Button(T("c22_recording_delete_ios"), role: .destructive) { if let u = doomed { player.stopPlaying(); try? FileManager.default.removeItem(at: u); version += 1 }; doomed = nil }
            }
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
        guard SettingsStore.setupDone else { return }
        // Back on the city's clock: the next journey is told of again, even to the same place.
        guard let kind = p.travel(phone: .current, now: now) else { SettingsStore.defaults.removeObject(forKey: key); return }
        let zone = TimeZone.current.identifier
        guard SettingsStore.defaults.string(forKey: key) != zone else { return }
        SettingsStore.defaults.set(zone, forKey: key)
        let c = UNMutableNotificationContent()
        c.title = kind == .home ? T("travel_home_title", p.homeCity?.name ?? "") : T("travel_title")
        c.body = kind == .home ? T("travel_home_text") : T("travel_text", p.city.name, zone)
        // Hidden details hide the places too.
        if p.hideDetails { c.title = T("system_brand"); c.body = T("system_private_alert") }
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
