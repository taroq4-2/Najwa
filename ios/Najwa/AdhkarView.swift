import SwiftUI
import NajwaCore

/// Adhkar: one glass card per dhikr turned like pages, a large counter that moves on by itself, or a plain list.
struct AdhkarView: View {
    @EnvironmentObject private var model: AppModel
    @State private var category: AdhkarCategory = .morning
    @State private var index: Int? = 0
    @State private var remaining: [Int] = []
    /// Counts taken back one by one, within this category and day.
    @State private var history: [Int] = []
    @State private var confirmRestart = false
    @State private var opened = false
    @State private var moment: AdhkarCategory?

    @Environment(\.colorScheme) private var scheme
    private var palette: ReadingPalette { ReadingPalette.resolve(model.prefs, scheme) }
    private var ink: Color { model.prefs.adhkarColors ? Color(palette.ink) : .primary }
    /// Quiet words on whatever the page is coloured.
    private var soft: Color { model.prefs.adhkarColors ? Color(palette.muted) : Ui.secondary }
    /// A wide card on iPad holds larger words.
    private func base(_ phone: Double) -> Double { wide == .regular ? (phone * 1.26).rounded() : phone }
    @Environment(\.horizontalSizeClass) private var wide
    @Environment(\.accessibilityReduceMotion) private var still
    private var items: [Dhikr] { Adhkar.items(category) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                categories
                if category == .ruqyah {
                    Label { Text(t: "q19_ruqyah_intro").font(.footnote) } icon: { Image(systemName: "shield.fill").foregroundStyle(Madar.coral) }
                        .frame(maxWidth: .infinity, alignment: .leading).padding(12)
                        .background(Madar.coral.opacity(0.10), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .padding(.horizontal, 18).padding(.bottom, 6)
                }
                if model.prefs.adhkarList { list } else { cards }
            }
            .environment(\.colorScheme, model.prefs.adhkarColors ? (palette.dark ? .dark : .light) : scheme)
            .background { if model.prefs.adhkarColors { Color(palette.page).ignoresSafeArea() } else { BrandBackground() } }
            .navigationTitle(T("adhkar_title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(model.prefs.adhkarColors ? (palette.dark ? .dark : .light) : nil, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Picker("", selection: $model.prefs.adhkarList) {
                            Label(T("adhkar_view_cards"), systemImage: "rectangle.portrait.on.rectangle.portrait").tag(false)
                            Label(T("adhkar_view_list"), systemImage: "list.bullet").tag(true)
                        }
                        Button { model.prefs.adhkarScale = min(model.prefs.adhkarScale + 0.1, 2.2) } label: { Label(T("adhkar_larger"), systemImage: "textformat.size.larger") }
                        Button { model.prefs.adhkarScale = max(model.prefs.adhkarScale - 0.1, 0.7) } label: { Label(T("adhkar_smaller"), systemImage: "textformat.size.smaller") }
                        Button { model.tab = .settings; model.settingsPath = [.adhkar] } label: { Label(T("adhkar_settings_ios"), systemImage: "gearshape") }
                        Button { if remaining == items.map(\.count) { restart() } else { confirmRestart = true } } label: { Label(T("adhkar_restart"), systemImage: "arrow.counterclockwise") }
                    } label: { Image(systemName: "ellipsis") }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { undoLast() } label: { Image(systemName: "arrow.uturn.backward") }.disabled(history.isEmpty).accessibilityLabel(T("undo"))
                }
            }
        }
        .onAppear {
            let now = model.summary.adhkarNow
            if let c = model.adhkarCategory { pick(c); model.adhkarCategory = nil } else if !opened || moment != now { pick(now) } else if category == .after { pick(.after) }
            opened = true; moment = now
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = model.prefs.adhkarAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        // The next worship day starts afresh, even with this page left open.
        .onChange(of: model.day) { _, _ in pick(category) }
        // The next prayer has come with this page open: its own adhkar after it.
        .onChange(of: model.currentPrayer) { _, _ in if category == .after { pick(.after) } }
        // Reset or restored elsewhere: never the old counts over the new.
        .onChange(of: model.worship.remaining(category, model.day)) { _, v in
            if v != remaining { remaining = v; history = []; index = v.firstIndex { $0 > 0 } ?? 0 }
        }
        .confirmationDialog(T("restart_confirm"), isPresented: $confirmRestart, titleVisibility: .visible) { Button(T("restart_confirm")) { restart() } } message: { Text(t: "restart_confirm_text") }
        .onChange(of: model.adhkarCategory) { _, c in if let c { pick(c); model.adhkarCategory = nil } }
    }

    private func pick(_ c: AdhkarCategory) {
        category = c
        if c == .after, let p = model.currentPrayer, model.worship.left(.after, model.day) == 0 || model.worship.afterIsForAnother(p, model.day), !model.worship.afterDone.contains("\(model.day):\(p.rawValue)") {
            let d = model.day
            model.record { $0.restart(.after, d) }
        }
        // The mosque adhkar begin afresh with each adhan.
        // Like the mosque adhkar, ruqyah and the adhan duas open afresh once finished.
        if [.mosque, .ruqyah, .adhan].contains(c), model.worship.left(c, model.day) == 0 { let d = model.day; model.record { $0.restart(c, d) } }
        remaining = model.worship.remaining(c, model.day)
        history = []
        index = remaining.firstIndex { $0 > 0 } ?? 0
    }
    private func restart() {
        let d = model.day, c = category
        model.record { $0.restart(c, d) }
        pick(c)
    }
    private func count(_ i: Int) {
        if model.worship.remaining(category, model.day) != remaining { pick(category) }
        guard remaining.indices.contains(i), remaining[i] > 0 else { return }
        remaining[i] -= 1
        history.append(i)
        let values = remaining, d = model.day, c = category, current = model.currentPrayer
        model.record { $0.setRemaining(c, values, d, current: current) }
        if remaining[i] > 0 { Haptic.tap(model.prefs.haptics); return }
        Haptic.done(model.prefs.haptics)
        if values.allSatisfy({ $0 == 0 }) { finished(c) }
        guard !model.prefs.adhkarList, model.prefs.adhkarAutoNext, let next = remaining.indices.first(where: { $0 > i && remaining[$0] > 0 }) ?? remaining.firstIndex(where: { $0 > 0 }) else { return }
        Task { try? await Task.sleep(for: .milliseconds(420)); if category == c { withAnimation(still ? nil : .snappy) { index = next } } }
    }
    /// Its reminder is no longer needed.
    private func finished(_ c: AdhkarCategory) {
        let prefix = switch c { case .morning: "morningAdhkar"; case .evening: "eveningAdhkar"; case .sleep: "sleepAdhkar"; default: "" }
        guard !prefix.isEmpty else { return }
        let end = model.calculator.calculate(model.day.adding(days: 1), model.prefs).time(.fajr)?.timeIntervalSince1970 ?? 0
        NotificationScheduler.drop { id in id.hasPrefix(prefix + ":") && (id.split(separator: ":").last.flatMap { Double($0) } ?? 0) < end }
    }
    private func undoLast() {
        if model.worship.remaining(category, model.day) != remaining { pick(category); return }
        guard let i = history.popLast() else { return }
        undo(i)
        if !model.prefs.adhkarList { withAnimation(still ? nil : .snappy) { index = i } }
    }
    private func undo(_ i: Int) {
        guard remaining.indices.contains(i), remaining[i] < items[i].count else { return }
        remaining[i] += 1
        let values = remaining, d = model.day, c = category, current = model.currentPrayer
        model.record { $0.setRemaining(c, values, d, current: current) }
    }

    private var categories: some View {
        ScrollViewReader { proxy in ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(AdhkarCategory.allCases) { c in
                        let on = c == category, left = model.worship.left(c, model.day)
                        Button { withAnimation(.snappy) { pick(c) } } label: {
                            HStack(spacing: 6) {
                                Image(systemName: left == 0 ? "checkmark.circle.fill" : c.symbol)
                                Text(t: c.titleKey)
                            }
                            .font(.subheadline.weight(on ? .semibold : .regular))
                            .foregroundStyle(on ? .white : .primary)
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .glassEffect(on ? .regular.tint(Ui.solid).interactive() : .regular.interactive(), in: .capsule)
                        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).id(c)
                    }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 8)
        }
        // The chosen one is always in sight.
        .onAppear { proxy.scrollTo(category, anchor: .center) }
        .onChange(of: category) { _, c in withAnimation(still ? nil : .snappy) { proxy.scrollTo(c, anchor: .center) } }
        }
    }

    // MARK: Cards

    private var cards: some View {
        VStack(spacing: 14) {
            if allDone { banner.padding(.horizontal, 18) }
            if !focus { HStack(spacing: 4) {
                ForEach(items.indices, id: \.self) { i in
                    Capsule().fill(done(i) ? Madar.green : i == (index ?? 0) ? Madar.green.opacity(0.45) : Color.primary.opacity(0.12)).frame(height: 5)
                }
                Text(T("day_of_five", model.number(remaining.filter { $0 == 0 }.count), model.number(items.count))).font(.caption2).foregroundStyle(soft).lineLimit(1).fixedSize().padding(.leading, 6)
                if model.worship.adhkarStreak(category, model.day) > 1 { Label(model.number(model.worship.adhkarStreak(category, model.day)), systemImage: "flame.fill").font(.caption2).foregroundStyle(Madar.coral).fixedSize() }
            }
            .padding(.horizontal, 22) }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(items.indices, id: \.self) { i in
                        card(i).containerRelativeFrame(.horizontal).scrollTransition { [still] v, phase in
                            v.scaleEffect(phase.isIdentity || still ? 1 : 0.94).opacity(phase.isIdentity ? 1 : 0.6)
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, 18, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $index)
            .scrollClipDisabled()
            counter
        }
        .padding(.bottom, 14)
    }
    private var focus: Bool { model.prefs.companionFocus }
    private var allDone: Bool { !remaining.isEmpty && remaining.allSatisfy { $0 == 0 } }
    private var banner: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.seal.fill").font(.title2).foregroundStyle(Ui.mint).symbolEffect(.bounce, value: allDone)
            VStack(alignment: .leading, spacing: 1) {
                Text(T("adhkar_done_title", T(category.titleKey))).font(.headline)
                Text(t: "adhkar_done_text").font(.caption).foregroundStyle(soft)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).padding(.vertical, 10).glassEffect(.regular.tint(Madar.green.opacity(0.18)), in: .rect(cornerRadius: 22, style: .continuous))
        .transition(still ? AnyTransition.opacity : AnyTransition.scale.combined(with: .opacity))
    }
    private func done(_ i: Int) -> Bool { remaining.indices.contains(i) && remaining[i] == 0 }

    private func card(_ i: Int) -> some View {
        let d = items[i]
        return VStack(spacing: 0) {
            HStack {
                if !focus { Text(T("day_of_five", model.number(i + 1), model.number(items.count))).font(.caption).foregroundStyle(soft) }
                Spacer()
                if d.count > 1 { Text(T("adhkar_times", model.number(d.count))).font(.caption.weight(.semibold)).foregroundStyle(Ui.amber) }
            }
            ScrollView {
                Text(d.text)
                    .font(DhikrFont.font(model.prefs.arabicFont, base(25) * model.prefs.adhkarScale))
                    .foregroundStyle(ink)
                    .lineSpacing(12 * model.prefs.adhkarScale * model.prefs.adhkarSpacing).multilineTextAlignment(.center)
                    .environment(\.layoutDirection, .rightToLeft)
                    .frame(maxWidth: .infinity).padding(.vertical, 18)
            }
            .scrollBounceBehavior(.basedOnSize)
            .defaultScrollAnchor(.center, for: .alignment)
            // Words that go on past the edge fade instead of being cut, and the bar shows itself.
            .scrollIndicatorsFlash(trigger: index)
            .mask { VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 16)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 16)
            } }
            Divider().opacity(0.5)
            HStack {
                if model.prefs.adhkarSource { Text(NajwaFormat.render(d.source, model.prefs.digits)).font(.caption).foregroundStyle(soft) }
                Spacer()
                ShareLink(item: d.text + "\n\n" + d.source) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).contentShape(Rectangle()) }.font(.subheadline).foregroundStyle(soft).padding(.trailing, -14).padding(.vertical, -12).accessibilityLabel(T("share_link_ios"))
            }.padding(.top, 12)
        }
        .padding(20)
        .glassEffect(done(i) ? .regular.tint(Madar.green.opacity(0.2)) : .regular, in: .rect(cornerRadius: 32, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 32))
        .onTapGesture { count(i) }
        .accessibilityAddTraits(.isButton)
        .frame(maxWidth: 720)
    }

    private var counter: some View {
        let i = index ?? 0
        let d = items.indices.contains(i) ? items[i] : items[0]
        let left = remaining.indices.contains(i) ? remaining[i] : 0
        return HStack(spacing: 22) {
            Button { withAnimation(still ? nil : .snappy) { index = max(i - 1, 0) } } label: { Image(systemName: "chevron.backward").foregroundStyle(Ui.mint).frame(width: 30, height: 30) }.accessibilityLabel(T("action_back_ios")).buttonStyle(.glass).buttonBorderShape(.circle).disabled(i == 0)
            Button { count(i) } label: {
                ZStack {
                    Ring(value: 1 - Double(left) / Double(max(d.count, 1)), color: Madar.green, width: 9)
                    if left == 0 { Image(systemName: "checkmark").font(.system(size: 34, weight: .bold)).foregroundStyle(Ui.mint).transition(still ? AnyTransition.opacity : AnyTransition.scale) }
                    else {
                        VStack(spacing: 0) {
                            Text(model.number(left)).font(.system(size: 40, weight: .semibold, design: .rounded)).contentTransition(.numericText(value: Double(left)))
                            Text(t: "adhkar_tap_count").font(.caption2).foregroundStyle(soft)
                        }
                    }
                }
                .frame(width: 118, height: 118).padding(6)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .glassEffect(.regular.interactive(), in: .circle)
                .animation(.snappy, value: left)
            }
            .buttonStyle(.plain)
            .contextMenu { Button { undo(i) } label: { Label(T("undo"), systemImage: "arrow.uturn.backward") } }
            .accessibilityLabel(T("adhkar_count_label", model.number(left)))
            Button { withAnimation(still ? nil : .snappy) { index = min(i + 1, items.count - 1) } } label: { Image(systemName: "chevron.forward").foregroundStyle(Ui.mint).frame(width: 30, height: 30) }.accessibilityLabel(T("setup.next")).buttonStyle(.glass).buttonBorderShape(.circle).disabled(i >= items.count - 1)
        }
        .padding(.bottom, 4)
    }

    // MARK: List

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(items.indices, id: \.self) { i in
                    let d = items[i], left = remaining.indices.contains(i) ? remaining[i] : d.count
                    Button { count(i) } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            Text(d.text).font(DhikrFont.font(model.prefs.arabicFont, base(21) * model.prefs.adhkarScale)).foregroundStyle(ink).lineSpacing(9 * model.prefs.adhkarScale * model.prefs.adhkarSpacing)
                                .frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
                            HStack {
                                if model.prefs.adhkarSource { Text(NajwaFormat.render(d.source, model.prefs.digits)).font(.caption).foregroundStyle(soft) }
                                Spacer()
                                Group { if left == 0 { Image(systemName: "checkmark.circle.fill") } else { Text(model.number(left)).contentTransition(.numericText()) } }
                                    .font(.headline).foregroundStyle(model.prefs.adhkarColors ? Color(palette.ink) : Ui.mint)
                            }
                        }
                        .padding(16)
                        .glassEffect(left == 0 ? .regular.tint(Madar.green.opacity(0.2)).interactive() : .regular.interactive(), in: .rect(cornerRadius: 24, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button { undo(i) } label: { Label(T("undo"), systemImage: "arrow.uturn.backward") }
                        ShareLink(item: d.text + "\n\n" + d.source) { Label(T("share_link_ios"), systemImage: "square.and.arrow.up") }
                    }
                }
                if allDone {
                    banner
                    // And what comes next today, a tap away.
                    if model.summary.next.kind != .done { NextStepCard(step: model.summary.next) }
                }
                Text(t: "adhkar_source_note").font(.footnote).foregroundStyle(soft).padding(.top, 8)
            }
            .padding(18)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
    }
}
