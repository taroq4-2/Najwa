import SwiftUI
import NajwaCore

/// Adhkar: one glass card per dhikr turned like pages, a large counter that moves on by itself, or a plain list.
struct AdhkarView: View {
    @EnvironmentObject private var model: AppModel
    @State private var category: AdhkarCategory = .morning
    @State private var index: Int? = 0
    @State private var remaining: [Int] = []
    /// Counts taken back one by one, within this category and day.
    @State private var history: [(at: Int, by: Int)] = []
    @State private var confirmRestart = false
    @State private var opened = false
    @State private var moment: AdhkarCategory?
    /// A dhikr asked for by its own page: the list goes to it, each time it is asked for.
    @State private var sought = (at: 0, turn: 0)

    @Environment(\.colorScheme) private var scheme
    private var palette: ReadingPalette { ReadingPalette.resolve(model.prefs, scheme) }
    private var ink: Color { model.prefs.adhkarColors ? Color(palette.ink) : .primary }
    /// Quiet words on whatever the page is coloured.
    private var soft: Color { model.prefs.adhkarColors ? Color(palette.muted) : Ui.secondary }
    /// A wide card on iPad holds larger words.
    private func base(_ phone: Double) -> Double { wide == .regular ? (phone * 1.26).rounded() : phone }
    @Environment(\.horizontalSizeClass) private var wide
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var still
    private var items: [Dhikr] { Adhkar.items(category) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                categories
                if category == .ruqyah {
                    Label { Text(t: "q19_ruqyah_intro").font(.footnote) } icon: { Image(systemName: "shield.fill").foregroundStyle(Ui.coral) }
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
                        Button { model.openPath("dhikr", nil) } label: { Label(T("dhikr_title"), systemImage: SettingsPage.dhikr.symbol) }
                        Button { model.tab = .settings; model.settingsPath = [.adhkar] } label: { Label(T("adhkar_settings_ios"), systemImage: "gearshape") }
                        Button { if remaining == items.map(\.count) { restart() } else { confirmRestart = true } } label: { Label(T("adhkar_restart"), systemImage: "arrow.counterclockwise") }
                    } label: { Image(systemName: "ellipsis") }.accessibilityLabel(T("studio_more"))
                }
                ToolbarItem(placement: .topBarLeading) {
                    Button { undoLast() } label: { Image(systemName: "arrow.uturn.backward") }.disabled(history.isEmpty).accessibilityLabel(T("undo"))
                }
            }
        }
        .onAppear {
            let now = model.summary.adhkarNow
            if let c = model.adhkarCategory { pick(c); model.adhkarCategory = nil } else if !opened || moment != now { pick(now) } else if [.after, .mosque, .adhan].contains(category) { pick(category) }
            opened = true; moment = now
        }
        .onAppear { UIApplication.shared.isIdleTimerDisabled = model.prefs.adhkarAwake }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        // The next worship day starts afresh, even with this page left open.
        .onChange(of: model.day) { _, _ in pick(category) }
        // The next prayer has come with this page open: its own adhkar after it.
        .onChange(of: model.currentPrayer) { _, _ in if [.after, .mosque, .adhan].contains(category) { pick(category) } }
        // Back after hours away, the page is on the adhkar of now; never changed under a reader's eyes.
        .onChange(of: phase) { _, p in
            let now = model.summary.adhkarNow
            guard p == .active, opened, model.adhkarCategory == nil, moment != now else { return }
            moment = now; pick(now)
        }
        // Reset or restored elsewhere: never the old counts over the new.
        .onChange(of: model.worship.remaining(category, model.day)) { _, v in
            if v != remaining { remaining = v; history = []; index = v.firstIndex { $0 > 0 } ?? 0 }
        }
        .confirmationDialog(T("restart_confirm"), isPresented: $confirmRestart, titleVisibility: .visible) { Button(T("restart_confirm")) { restart() } } message: { Text(t: "restart_confirm_text") }
        // Asked for from outside: the page is then open on it, and does not go back to the hour's own.
        .onChange(of: model.adhkarCategory) { _, c in if let c { pick(c); model.adhkarCategory = nil; opened = true; moment = model.summary.adhkarNow } }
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
        else if c == .mosque || c == .adhan, let p = model.currentPrayer, model.worship.isForAnother(c, p, model.day) { let d = model.day; model.record { $0.restart(c, d) } }
        remaining = model.worship.remaining(c, model.day)
        history = []
        index = remaining.firstIndex { $0 > 0 } ?? 0
        if let at = model.adhkarAt { model.adhkarAt = nil; if remaining.indices.contains(at) { index = at; sought = (at, sought.turn + 1) } }
    }
    private func restart() {
        let d = model.day, c = category
        model.record { $0.restart(c, d) }
        pick(c)
    }
    private func count(_ i: Int, all: Bool = false) {
        if model.worship.remaining(category, model.day) != remaining { pick(category) }
        guard remaining.indices.contains(i), remaining[i] > 0 else { return }
        let n = all ? remaining[i] : 1
        remaining[i] -= n
        history.append((i, n))
        let values = remaining, d = model.day, c = category, current = model.currentPrayer
        model.record(replans: values.allSatisfy { $0 == 0 }) { $0.setRemaining(c, values, d, current: current) }
        if remaining[i] > 0 { Haptic.tap(model.prefs.haptics); return }
        Haptic.done(model.prefs.haptics)
        if values.allSatisfy({ $0 == 0 }) { finished(c) }
        guard !model.prefs.adhkarList, model.prefs.adhkarAutoNext, let next = remaining.indices.first(where: { $0 > i && remaining[$0] > 0 }) ?? remaining.firstIndex(where: { $0 > 0 }) else { return }
        Task { try? await Task.sleep(for: .milliseconds(420)); if category == c { withAnimation(still ? nil : .snappy) { index = next }; UIAccessibility.post(notification: .announcement, argument: T("day_of_five", model.number(next + 1), model.number(items.count))) } }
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
        undo(i.at, i.by)
        if !model.prefs.adhkarList { withAnimation(still ? nil : .snappy) { index = i.at } }
    }
    private func undo(_ i: Int, _ n: Int = 1) {
        guard remaining.indices.contains(i), remaining[i] < items[i].count else { return }
        remaining[i] = min(remaining[i] + n, items[i].count)
        let values = remaining, d = model.day, c = category, current = model.currentPrayer
        model.record { $0.setRemaining(c, values, d, current: current) }
    }

    private var categories: some View {
        ScrollViewReader { proxy in ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(AdhkarCategory.allCases) { c in
                        let on = c == category, left = model.worship.left(c, model.day)
                        Button { withAnimation(still ? nil : .snappy) { pick(c) } } label: {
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

    /// The dhikr in its own letters; a guidance ("say as the muezzin says") in the reader's language, and named as one.
    @ViewBuilder private func words(_ d: Dhikr, _ size: Double, spacing: Double, centred: Bool = false) -> some View {
        if let g = d.guide {
            VStack(alignment: .leading, spacing: 8) {
                Label(T("guide_label_ios"), systemImage: "info.circle").font(.caption.weight(.semibold)).foregroundStyle(soft)
                Text(t: g).font(DhikrFont.font(.system, base(size) * 0.8 * model.prefs.adhkarScale)).foregroundStyle(ink).lineSpacing(6)
            }.frame(maxWidth: .infinity, alignment: .leading).multilineTextAlignment(.leading)
        } else {
            DhikrFont.text(d.text, model.prefs.arabicFont, base(size) * model.prefs.adhkarScale).foregroundStyle(ink).lineSpacing(spacing * model.prefs.adhkarScale * model.prefs.adhkarSpacing)
                .frame(maxWidth: .infinity, alignment: centred ? .center : .leading).environment(\.layoutDirection, .rightToLeft)
        }
    }

    /// When it is said, in the reader's language, and the books it is from.
    @ViewBuilder private func origin(_ d: Dhikr) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            if let k = d.occasionKey, Locale.current.language.languageCode?.identifier != "ar" { Text(t: k).font(.caption.weight(.semibold)).foregroundStyle(ink) }
            if let s = model.prefs.adhkarSource ? d.source : d.occasion { Text(NajwaFormat.render(s, model.prefs.digits)).font(.caption).foregroundStyle(soft) }
        }.multilineTextAlignment(.leading)
    }
    /// A guidance is shared in the reader's language, as it is shown.
    private func shared(_ d: Dhikr) -> String { (d.guide.map { T($0) } ?? d.text) + "\n\n" + d.source }

    // MARK: Cards

    private var cards: some View {
        VStack(spacing: 14) {
            if allDone {
                VStack(spacing: 10) {
                    banner
                    if model.summary.next.kind != .done { NextStepCard(step: model.summary.next) }
                }.padding(.horizontal, 18).frame(maxWidth: 720)
            }
            if !focus, !allDone { HStack(spacing: 4) {
                ForEach(items.indices, id: \.self) { i in
                    Capsule().fill(done(i) ? Madar.green : i == (index ?? 0) ? Madar.green.opacity(0.45) : Color.primary.opacity(0.12)).frame(height: 5)
                }
                Text(T("adhkar_progress_ios", model.number(remaining.filter { $0 == 0 }.count), model.number(items.count))).font(.caption2).foregroundStyle(soft).lineLimit(1).fixedSize().padding(.leading, 6)
                if model.worship.adhkarStreak(category, model.day) > 1 { Label(model.number(model.worship.adhkarStreak(category, model.day)), systemImage: "flame.fill").font(.caption2).foregroundStyle(Ui.coral).fixedSize() }
            }
            .padding(.horizontal, 22).frame(maxWidth: 720) }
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
                words(d, 25, spacing: 12, centred: true).multilineTextAlignment(.center)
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
                origin(d)
                Spacer()
                DhikrMore(dhikr: d).font(.subheadline).foregroundStyle(soft).padding(.vertical, -12)
                ShareLink(item: shared(d)) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).contentShape(Rectangle()) }.font(.subheadline).foregroundStyle(soft).padding(.trailing, -14).padding(.vertical, -12).accessibilityLabel(T("share_link_ios"))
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
                    if left == 0 { Image(systemName: "checkmark").font(.system(size: allDone ? 24 : 34, weight: .bold)).foregroundStyle(Ui.mint).transition(still ? AnyTransition.opacity : AnyTransition.scale) }
                    else {
                        VStack(spacing: 0) {
                            Text(model.number(left)).font(.system(size: 40, weight: .semibold, design: .rounded)).contentTransition(.numericText(value: Double(left)))
                            Text(t: "adhkar_tap_count").font(.caption2).foregroundStyle(soft)
                        }
                    }
                }
                .frame(width: allDone ? 72 : 118, height: allDone ? 72 : 118).padding(6)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .glassEffect(.regular.interactive(), in: .circle)
                .animation(.snappy, value: left)
            }
            .buttonStyle(.plain)
            .contextMenu {
                if left > 1 { Button { count(i, all: true) } label: { Label(T("adhkar_mark_done_ios"), systemImage: "checkmark.circle") } }
                Button { undo(i) } label: { Label(T("undo"), systemImage: "arrow.uturn.backward") }
            }
            .accessibilityLabel(T("adhkar_count_label", model.number(left)))
            Button { withAnimation(still ? nil : .snappy) { index = min(i + 1, items.count - 1) } } label: { Image(systemName: "chevron.forward").foregroundStyle(Ui.mint).frame(width: 30, height: 30) }.accessibilityLabel(T("setup.next")).buttonStyle(.glass).buttonBorderShape(.circle).disabled(i >= items.count - 1)
        }
        .padding(.bottom, 4)
    }

    // MARK: List

    private var list: some View {
        ScrollViewReader { proxy in ScrollView {
            LazyVStack(spacing: 12) {
                ForEach(items.indices, id: \.self) { i in
                    let d = items[i], left = remaining.indices.contains(i) ? remaining[i] : d.count
                    Button {
                        count(i)
                        // Said in full: the next one comes into sight by itself.
                        if done(i), model.prefs.adhkarAutoNext, let next = remaining.indices.first(where: { $0 > i && remaining[$0] > 0 }) { withAnimation(still ? nil : .smooth) { proxy.scrollTo(next, anchor: .center) } }
                    } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            words(d, 21, spacing: 9)
                            HStack {
                                origin(d)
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
                        if left > 1 { Button { count(i, all: true) } label: { Label(T("adhkar_mark_done_ios"), systemImage: "checkmark.circle") } }
                        Button { undo(i) } label: { Label(T("undo"), systemImage: "arrow.uturn.backward") }
                        ShareLink(item: shared(d)) { Label(T("share_link_ios"), systemImage: "square.and.arrow.up") }
                        DhikrMenuItems(dhikr: d)
                    }
                }
                if allDone {
                    banner
                    // And what comes next today, a tap away.
                    if model.summary.next.kind != .done { NextStepCard(step: model.summary.next) }
                }
                if category != .ruqyah { Text(t: "adhkar_source_note").font(.footnote).foregroundStyle(soft).padding(.top, 8) }
            }
            .padding(18)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .id(category)
        // Opened again, the list is at the first dhikr not yet said.
        .task(id: category) {
            guard let first = remaining.firstIndex(where: { $0 > 0 }), first > 0 else { return }
            try? await Task.sleep(for: .milliseconds(60))
            proxy.scrollTo(first, anchor: .top)
        }
        .task(id: sought.turn) {
            guard sought.turn > 0 else { return }
            try? await Task.sleep(for: .milliseconds(140))
            withAnimation(still ? nil : .smooth) { proxy.scrollTo(sought.at, anchor: .center) }
        } }
    }
}
