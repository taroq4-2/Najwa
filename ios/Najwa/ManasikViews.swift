import SwiftUI
import NajwaCore

extension Manasik.Rite {
    var titleKey: String { "man_\(rawValue.lowercased())_ios" }
    var helpKey: String { "man_\(rawValue.lowercased())_help_ios" }
    var symbol: String {
        switch self {
        case .ihram, .hajjIhram: "figure.stand"
        case .enter: "door.left.hand.open"
        case .tawaf, .ifadah, .farewell: "arrow.trianglehead.counterclockwise"
        case .maqam: "building.columns.fill"
        case .sai: "figure.walk"
        case .hair: "scissors"
        case .mina: "tent.fill"
        case .arafah: "sun.max.fill"
        case .muzdalifah: "moon.stars.fill"
        case .aqabah, .jamarat: "circle.grid.3x3.fill"
        case .hady: "gift.fill"
        }
    }
}
extension Manasik.Step {
    /// The first tawaf of one who stays in ihram is that of arrival.
    var title: String { T(part == .arrival && rite == .tawaf ? "man_qudum_ios" : rite.titleKey) }
    var help: String { part == .arrival && rite == .sai ? T("man_sai_help_ios") + "\n\n" + T("man_sai_early_ios") : T(rite.helpKey) }
}

/// The screen stays on while any counting view is open, whichever of two closes first.
@MainActor enum ScreenAwake {
    private static var holds = 0
    static func hold(_ on: Bool) { holds = max(holds + (on ? 1 : -1), 0); UIApplication.shared.isIdleTimerDisabled = holds > 0 }
}

/// Umrah or Hajj, rite by rite.
struct ManasikView: View {
    @EnvironmentObject private var model: AppModel
    @State private var confirm = false
    var body: some View {
        let s = model.worship.manasik, steps = Manasik.steps(s), parts = Manasik.Part.allCases.filter { p in steps.contains { $0.part == p } }
        let eighth = s.hajj ? Manasik.eighth(model.day, offset: model.prefs.hijriOffset, underWay: s.started) : nil
        ToolPage(title: "man_title_ios") {
            Picker(T("man_title_ios"), selection: Binding(get: { s.hajj }, set: { v in model.record { $0.manasik.hajj = v } })) {
                Text(t: "man_umrah_ios").tag(false); Text(t: "man_hajj_ios").tag(true)
            }.pickerStyle(.segmented)
            if !Manasik.approved {
                GlassCard(radius: 20, padding: 14, tint: Madar.gold) { Label { Text(t: "man_review_ios").font(.footnote) } icon: { Image(systemName: "exclamationmark.shield.fill").foregroundStyle(Ui.amber) }.frame(maxWidth: .infinity, alignment: .leading) }
            }
            if s.hajj {
                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        LabeledContent(T("man_kind_ios")) {
                            Picker(T("man_kind_ios"), selection: Binding(get: { s.kind }, set: { v in model.record { $0.manasik.kind = v } })) {
                                ForEach(Manasik.Kind.allCases, id: \.self) { Text(T("man_\($0.rawValue)_ios")).tag($0) }
                            }.labelsHidden()
                        }
                        Text(T("man_\(s.kind.rawValue)_help_ios")).font(.footnote).foregroundStyle(Ui.secondary)
                        // One sa'i is enough here: on arrival, or after the tawaf of ifadah.
                        if s.kind != .tamattu, !s.done.contains("arrival.sai") {
                            Toggle(isOn: Binding(get: { s.saiLater == true }, set: { v in model.record { $0.manasik.saiLater = v ? true : nil } })) { Text(t: "man_sai_later_ios") }.accessibilityIdentifier("manasik.sai.later")
                        }
                        Toggle(isOn: Binding(get: { s.late }, set: { v in model.record { $0.manasik.late = v } })) { Text(t: "man_late_ios") }
                        Text(t: "man_dates_ios").font(.caption).foregroundStyle(Ui.secondary)
                    }
                }
            }
            NowCard(steps: steps)
            // Every rite on one line: done, now, ahead; the days of Hajj with their dates.
            GlassCard(padding: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(parts, id: \.self) { part in
                        let date = part.hijriDay.flatMap { d in eighth.map { $0.adding(days: d - 8) } }
                        header(part, date)
                        let list = steps.filter { $0.part == part }
                        ForEach(list) { step in timeline(step, s, last: step == list.last && part == parts.last) }
                    }
                }
            }
            Button { model.homePath.append(.ihramRules) } label: {
                GlassCard(radius: 20, padding: 14, interactive: true) {
                    HStack { Label(T("man_rules_ios"), systemImage: "list.bullet.clipboard"); Spacer(); Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary) }
                }
            }.buttonStyle(.plain)
            if s.started { Button(T("man_restart_ios"), role: .destructive) { confirm = true }.buttonStyle(.glass) }
            Text(t: "man_sources_ios").font(.caption).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
        }
        .confirmationDialog(T("man_restart_ios"), isPresented: $confirm, titleVisibility: .visible) {
            Button(T("man_restart_ios"), role: .destructive) { model.record { $0.manasik.restart() } }
        } message: { Text(t: "man_restart_text_ios") }
    }
    private func header(_ part: Manasik.Part, _ date: CivilDate?) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(T("man_part_\(part.rawValue)_ios")).font(.subheadline.weight(.bold)).foregroundStyle(Ui.mint).accessibilityAddTraits(.isHeader)
            Spacer()
            if let date {
                if date == model.day { Text(t: "log_today").font(.caption.weight(.semibold)).foregroundStyle(Ui.amber) }
                else { Text(NajwaFormat.weekdayDate(date.utcStart.addingTimeInterval(43_200), zone: TimeZone(identifier: "UTC")!, digits: model.prefs.digits)).font(.caption).foregroundStyle(Ui.secondary) }
            }
        }
        .padding(.top, 10).padding(.bottom, 4)
    }
    /// A rite on the line: a circle (done, now, ahead) joined to the next by a thin line.
    private func timeline(_ step: Manasik.Step, _ s: ManasikState, last: Bool) -> some View {
        let done = s.done.contains(step.id), now = s.next == step, n = s.count(step)
        return HStack(alignment: .top, spacing: 12) {
            Button { model.record { $0.manasik.set(step, !done) }; Haptic.tap(model.prefs.haptics) } label: {
                VStack(spacing: 0) {
                    ZStack {
                        Circle().fill(done ? Ui.solid : now ? Ui.amber : Color.clear).frame(width: 30, height: 30)
                        Circle().stroke(done ? Ui.solid : now ? Ui.amber : Ui.secondary.opacity(0.4), lineWidth: 1.5).frame(width: 30, height: 30)
                        Image(systemName: done ? "checkmark" : step.rite.symbol).font(.caption.weight(.bold)).foregroundStyle(done ? .white : now ? Ui.bg : Ui.secondary)
                    }
                    if !last { Rectangle().fill(done ? Madar.green.opacity(0.6) : Ui.secondary.opacity(0.25)).frame(width: 2).frame(maxHeight: .infinity) }
                }
                .frame(width: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityLabel(step.title + ", " + T("man_finish_ios")).accessibilityAddTraits(done ? .isSelected : [])
            Button { model.homePath.append(.rite(step.id)) } label: {
                HStack {
                    Text(step.title).font(now ? .body.weight(.semibold) : .body).foregroundStyle(done ? Ui.secondary : Ui.text).multilineTextAlignment(.leading)
                    Spacer()
                    if step.rite.count > 0 && !done { Text(model.number(n) + " / " + model.number(step.rite.count)).font(.subheadline.monospacedDigit()).foregroundStyle(now ? Ui.amber : Ui.secondary) }
                    Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary)
                }
                .frame(minHeight: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityIdentifier("manasik.open." + step.id)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Where you are: how far, the rite at hand, and its rounds counted right here.
private struct NowCard: View {
    @EnvironmentObject private var model: AppModel
    let steps: [Manasik.Step]
    var body: some View {
        let s = model.worship.manasik, done = steps.filter { s.done.contains($0.id) }.count
        GlassCard(radius: 28, tint: Ui.amber) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(T("q19_man_progress_ios", model.number(done), model.number(steps.count))).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.amber)
                    Spacer()
                }
                HStack(spacing: 3) {
                    ForEach(steps) { st in
                        Capsule().fill(s.done.contains(st.id) ? Madar.green : st == s.next ? Ui.amber : Ui.secondary.opacity(0.2)).frame(height: 5)
                    }
                }
                .accessibilityHidden(true)
                if let next = s.next {
                    HStack(alignment: .center, spacing: 16) {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(t: "man_next_ios").font(.caption).foregroundStyle(Ui.secondary)
                            Text(next.title).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                            if next.rite.count > 0 {
                                let n = s.count(next)
                                if n > 0 { Text(next.place(n, model.number)).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).fixedSize(horizontal: false, vertical: true) }
                                else { Text(t: "q19_man_tap_ring_ios").font(.caption).foregroundStyle(Ui.secondary) }
                            }
                        }
                        Spacer(minLength: 0)
                        if next.rite.count > 0 { ring(next, s) } else { IconBadge(symbol: next.rite.symbol, color: Color(hex: 0x81551E), size: 54) }
                    }
                    HStack {
                        Button { model.homePath.append(.rite(next.id)) } label: {
                            Label(T("q19_man_open_rite_ios"), systemImage: "book").font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                        .prominent().accessibilityIdentifier("manasik.next")
                        if next.rite.count > 0 && s.count(next) > 0 {
                            Button { model.record { $0.manasik.untap(next) }; Haptic.tap(model.prefs.haptics) } label: { Image(systemName: "arrow.uturn.backward").frame(minWidth: 30, minHeight: 30) }
                                .buttonStyle(.glass).accessibilityLabel(T("undo"))
                        }
                    }
                } else {
                    Label(T("man_complete_ios"), systemImage: "checkmark.seal.fill").font(.headline).foregroundStyle(Ui.mint).frame(maxWidth: .infinity)
                }
            }
        }
    }
    /// The rounds of the rite at hand: a tap counts one; the seventh finishes it.
    private func ring(_ step: Manasik.Step, _ s: ManasikState) -> some View {
        let n = s.count(step), total = step.rite.count
        return Button {
            let finished = model.record(replans: false) { $0.manasik.tap(step) }
            // Each jamrah's seventh stone is felt: the next one follows.
            if finished || (step.rite == .jamarat && (n + 1) % 7 == 0) { Haptic.done(model.prefs.haptics) } else { Haptic.tap(model.prefs.haptics) }
        } label: {
            ZStack {
                Ring(value: Double(n) / Double(max(total, 1)), color: Ui.amber, width: 8)
                VStack(spacing: 0) {
                    Text(model.number(n)).font(.title.weight(.bold).monospacedDigit())
                    Text("/ " + model.number(total)).font(.caption2).foregroundStyle(Ui.secondary)
                }
            }
            .frame(width: 104, height: 104).contentShape(Circle())
        }
        .buttonStyle(.plain)
        // Counting from here keeps the screen on, as it does inside the rite.
        .onAppear { ScreenAwake.hold(true) }
        .onDisappear { ScreenAwake.hold(false) }
        .accessibilityLabel(step.title).accessibilityValue(model.number(n) + " / " + model.number(total)).accessibilityHint(T("q19_man_tap_ring_ios"))
        .accessibilityIdentifier("manasik.quick")
    }
}

/// One rite: how it is done, what is said, and its counter.
struct RiteView: View {
    @EnvironmentObject private var model: AppModel
    let step: Manasik.Step
    var body: some View {
        let s = model.worship.manasik, done = s.done.contains(step.id)
        ScrollView {
            VStack(spacing: 16) {
                if step.rite.count > 0 { counter(s, done) }
                GlassCard {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(step.help).font(.body).frame(maxWidth: .infinity, alignment: .leading)
                        if step.rite.isTawaf || step.rite == .sai { Label(T("man_no_set_dua_ios"), systemImage: "info.circle").font(.footnote).foregroundStyle(Ui.secondary) }
                    }
                }
                ForEach(Manasik.words(step, s)) { d in
                    GlassCard {
                        VStack(spacing: 10) {
                            DhikrFont.text(d.text, model.prefs.arabicFont, 24 * model.prefs.adhkarScale).lineSpacing(8).multilineTextAlignment(.center).frame(maxWidth: .infinity)
                                .environment(\.layoutDirection, .rightToLeft)
                            if let note = note(d) { Text(note).font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center) }
                            Text((d.count > 1 ? "× " + model.number(d.count) + " · " : "") + d.source).font(.caption).foregroundStyle(Ui.secondary)
                        }
                    }
                }
                Button {
                    model.record { $0.manasik.set(step, !done) }
                    if done { Haptic.tap(model.prefs.haptics) } else { Haptic.done(model.prefs.haptics); if !model.homePath.isEmpty { model.homePath.removeLast() } }
                } label: { Label(T(done ? "man_reopen_ios" : "man_finish_ios"), systemImage: done ? "arrow.uturn.backward" : "checkmark").frame(maxWidth: .infinity) }
                    .prominent(done ? Color(hex: 0x9A6A20) : Ui.solid).accessibilityIdentifier("manasik.finish")
                if !Manasik.approved { Text(t: "man_review_ios").font(.caption).foregroundStyle(Ui.secondary).multilineTextAlignment(.center) }
            }
            .padding(.horizontal, 18).padding(.bottom, 30).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background { BrandBackground() }
        .navigationTitle(step.title).navigationBarTitleDisplayMode(.inline)
        // Walking with the phone in hand: the screen stays on while there is something to count.
        .onAppear { if step.rite.count > 0 { ScreenAwake.hold(true) } }
        .onDisappear { if step.rite.count > 0 { ScreenAwake.hold(false) } }
    }
    /// Where a supplication is said.
    private func note(_ d: Dhikr) -> String? {
        if d == Manasik.corners { return T("man_at_corners_ios") }
        if d == Manasik.takbir { return T("man_at_stone_ios") }
        if step.rite == .sai { return T(d.count > 1 ? "man_at_hills_ios" : "man_at_safa_ios") }
        if step.rite.isStones { return T("man_each_pebble_ios") }
        return nil
    }
    private func counter(_ s: ManasikState, _ done: Bool) -> some View {
        let n = s.count(step), jamarat = step.rite == .jamarat, shown = jamarat ? (n == 0 ? 0 : (n - 1) % 7 + 1) : n
        return VStack(spacing: 12) {
            Button {
                let last = model.record(replans: false) { $0.manasik.tap(step) }
                if last || (jamarat && (n + 1) % 7 == 0) { Haptic.done(model.prefs.tasbeehHaptics) } else { Haptic.step(model.prefs.tasbeehHaptics) }
                UIAccessibility.post(notification: .announcement, argument: model.number(n + 1) + ". " + place(n + 1, last))
            } label: {
                ZStack {
                    Ring(value: Double(shown) / 7, color: Madar.green, width: 16)
                    VStack(spacing: 6) {
                        Text(model.number(shown)).font(.system(size: 76, weight: .semibold, design: .rounded)).contentTransition(.numericText(value: Double(n)))
                        Text(T(step.rite.isStones ? "man_of_pebbles_ios" : "man_of_rounds_ios", model.number(7))).font(.subheadline).foregroundStyle(Ui.secondary)
                    }
                }
                .frame(maxWidth: 260, maxHeight: 260).aspectRatio(1, contentMode: .fit).padding(10)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .glassEffect(.regular.interactive(), in: .circle).animation(.snappy, value: n)
            }
            .buttonStyle(.plain).disabled(n >= step.rite.count)
            .accessibilityLabel(step.title).accessibilityValue(model.number(shown) + " " + T(step.rite.isStones ? "man_of_pebbles_ios" : "man_of_rounds_ios", model.number(7)))
            .accessibilityIdentifier("manasik.counter")
            Text(place(n, done)).font(.headline).foregroundStyle(Ui.mint).multilineTextAlignment(.center)
            Button { model.record { $0.manasik.untap(step) }; Haptic.tap(model.prefs.haptics) } label: { Label(T("undo"), systemImage: "arrow.uturn.backward").foregroundStyle(Ui.mint) }.buttonStyle(.glass).disabled(n == 0)
        }
    }
    private func place(_ n: Int, _ done: Bool) -> String { step.place(n, model.number) }
}

private extension Manasik.Step {
    /// What comes now, after `n` rounds or pebbles.
    func place(_ n: Int, _ number: (Int) -> String) -> String {
        if n >= rite.count { return T("man_count_done_ios") }
        switch rite {
        // Odd rounds go from Safa to Marwah, even ones come back.
        case .sai: return T(n % 2 == 0 ? "man_to_marwah_ios" : "man_to_safa_ios")
        case .jamarat:
            if n == 7 || n == 14 { return T("man_stand_ios", T("man_jamrah\(n / 7 + 1)_ios")) }
            return T("man_jamrah\(n / 7 + 1)_ios")
        default: return T(n == 0 ? "man_tap_ios" : "man_go_on_ios", number(n + 1))
        }
    }
}

/// What one in ihram keeps away from.
struct IhramRulesView: View {
    var body: some View {
        ToolPage(title: "man_rules_ios") {
            ForEach([("man_rules_all_ios", "person.2.fill"), ("man_rules_men_ios", "person.fill"), ("man_rules_women_ios", "person.fill"), ("man_rules_allowed_ios", "checkmark.circle.fill")], id: \.0) { key, symbol in
                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(T(key), systemImage: symbol).font(.headline)
                        Text(T(key.replacingOccurrences(of: "_ios", with: "_text_ios"))).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            Text(t: "man_ask_ios").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
            Text(t: "man_sources_ios").font(.caption).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
        }
    }
}

/// Home's way into the journey, and back to where it stopped.
struct ManasikCard: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let s = model.worship.manasik, steps = Manasik.steps(s), n = steps.filter { s.done.contains($0.id) }.count
        Button { model.homePath.append(.manasik) } label: {
            GlassCard(interactive: true) {
                HStack(spacing: 14) {
                    IconBadge(symbol: "figure.walk", color: Color(hex: 0x8A6A3A))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t: "man_title_ios").font(.headline)
                        Text(s.started ? s.next.map { T("man_next_is_ios", $0.title) } ?? T("man_complete_ios") : T("man_card_ios")).font(.caption).foregroundStyle(Ui.secondary)
                        if s.started { StageBar(value: Double(n) / Double(max(steps.count, 1)), color: Madar.green, height: 5, dot: false) }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary)
                }
            }
        }.buttonStyle(.plain).accessibilityIdentifier("manasik.card")
    }
}
