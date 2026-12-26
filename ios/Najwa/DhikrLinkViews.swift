import SwiftUI
import NajwaCore

// One dhikr and the ways from it: where it is counted, whether it comes in the changing adhkar, and onto the Lock Screen.

// MARK: What can be done

extension AppModel {
    /// The adhkar of this hour, the nearest first: as the adhkar tab chooses them.
    var adhkarHere: [AdhkarCategory] {
        let step: AdhkarCategory? = switch summary.next.kind { case .afterPrayer: .after; case .sleep: .sleep; default: nil }
        return [countdown?.phase == .iqama ? .mosque : nil, step, summary.adhkarNow].compactMap { $0 }
    }
    /// The dhikr a widget showed. False when the link names none that is known here.
    func showDhikr(_ key: String) -> Bool {
        guard setupDone, let d = prefs.dhikr.linked(key, now: adhkarHere) else { return false }
        openDhikr = d
        return true
    }
    /// To the one place where it is counted.
    func count(_ at: DhikrCounter) {
        openDhikr = nil; reader = nil; arrivals += 1
        switch at {
        case .page(let p): adhkarAt = p.index; adhkarCategory = p.category; tab = .adhkar
        case .tasbeeh(let words):
            if !worship.tasbeeh.counts(words) { record(replans: false) { $0.tasbeeh.choose(words) } }
            tab = .home; homePath = [.tasbeeh]
        }
    }
    /// The design of this dhikr: the one made before, or a new one among the person's own. Nil when there is no room for another.
    func lockDesign(of d: Dhikr) -> LockDesign? {
        if let old = prefs.lockDesigns.first(where: { $0.isOf(d) }) { return old }
        guard prefs.lockDesigns.count < LockDesign.most else { return nil }
        let new = LockDesign.of(d, name: LockDesign.freeName(DhikrTell.name(d), in: prefs.lockDesigns))
        prefs.lockDesigns.append(new)
        return new
    }
    func setShown(_ d: Dhikr, _ on: Bool) {
        if on { prefs.dhikr.putIn(d.text) } else { prefs.dhikr.takeOut(d.text) }
        Haptic.done(prefs.haptics)
    }
}

enum DhikrTell {
    /// Its first words without their marks: what the design is called in the widget's list.
    static func name(_ d: Dhikr) -> String {
        let bare = String(String.UnicodeScalarView(d.text.unicodeScalars.filter { $0.properties.generalCategory != .nonspacingMark }))
        var out = ""
        for w in bare.split(whereSeparator: { $0.isWhitespace || $0 == "،" }) { if out.isEmpty { out = String(w.prefix(28)) } else if out.count + w.count < 28 { out += " " + w } else { break } }
        return out
    }
    static func page(_ c: AdhkarCategory) -> String { T("dhikr_page_of", T(c.titleKey)) }
    /// How it comes in the changing adhkar, in a few words.
    static func shown(_ s: DhikrShown) -> String {
        switch s {
        case .no: T("dhikr_in_no"); case .turn: T("dhikr_in_turn"); case .daily: T("dhikr_in_daily")
        case .moment(let when): T("dhikr_in_moment", when.map { T($0.titleKey) }.formatted(.list(type: .and)))
        }
    }
    /// The largest widget can hold it whole.
    static func fits(_ d: Dhikr, _ p: Preferences) -> Bool { DhikrFace.fits(d, .systemLarge, plan: p.dhikr) }
}

// MARK: Its page

/// One dhikr, whole and with its source, as it was touched in the widget.
struct DhikrPage: View {
    @EnvironmentObject private var model: AppModel
    let dhikr: Dhikr
    @State private var made: LockDesign?
    @State private var full = false
    @State private var asks: DhikrCounter?
    /// Read once on opening, so that nothing changes its place under the finger.
    @State private var counter: DhikrCounter?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    card
                    if let counter { main(counter) } else if canLock { VStack(spacing: 8) { Button { toLock() } label: { wideLabel("dhikr_to_lock", "lock.iphone") }.prominent().accessibilityIdentifier("dhikr.lock"); note(T("dhikr_to_lock_help")) } }
                    GlassCard(padding: 6) { ways }
                }
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 30).frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .background { BrandBackground() }
            .navigationTitle(T("dhikr_page_title")).navigationBarTitleDisplayMode(.inline)
            .toolbar { DhikrClose { model.openDhikr = nil } }
            .navigationDestination(item: $made) { DhikrLockReady(design: $0) }
        }
        .onAppear { if counter == nil { counter = model.worship.counter(dhikr.text, now: model.adhkarHere, model.day, current: model.currentPrayer) } }
        .confirmationDialog(T("dhikr_count_it"), isPresented: Binding(get: { asks != nil }, set: { if !$0 { asks = nil } }), titleVisibility: .visible, presenting: asks) { c in
            Button(T("dhikr_count_it"), role: .destructive) { model.count(c) }
        } message: { _ in Text(T("tasbeeh_lose_ios", model.number(model.worship.tasbeeh.count))) }
    }

    private var card: some View {
        VStack(spacing: 16) {
            DhikrFont.text(dhikr.text, model.prefs.arabicFont, 26 * model.prefs.adhkarScale).foregroundStyle(Ui.text)
                .lineSpacing(12 * model.prefs.adhkarScale * model.prefs.adhkarSpacing).multilineTextAlignment(.center)
                .frame(maxWidth: .infinity).environment(\.layoutDirection, DhikrFace.direction(dhikr.text)).padding(.vertical, 10)
                .accessibilityIdentifier("dhikr.text")
            Divider().opacity(0.5)
            HStack(spacing: 10) {
                Text(dhikr.source.isEmpty ? T("dhikr_source_own") : NajwaFormat.render(dhikr.source, model.prefs.digits)).font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.leading).accessibilityIdentifier("dhikr.source")
                Spacer(minLength: 0)
                if dhikr.count > 1 { Text(T("adhkar_times", model.number(dhikr.count))).font(.footnote.weight(.semibold)).foregroundStyle(Ui.amber).fixedSize() }
                ShareLink(item: [dhikr.text, dhikr.source].filter { !$0.isEmpty }.joined(separator: "\n\n")) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44).contentShape(Rectangle()) }
                    .foregroundStyle(Ui.secondary).padding(.trailing, -12).padding(.vertical, -10).accessibilityLabel(T("share_link_ios"))
            }
        }
        .padding(20).glassEffect(.regular, in: .rect(cornerRadius: 32, style: .continuous))
    }

    private func wideLabel(_ key: String, _ symbol: String) -> some View { Label(T(key), systemImage: symbol).font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
    private func note(_ s: String) -> some View { Text(s).font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true) }

    /// Counting is done where it is always done, so it is recorded there and once.
    private func main(_ c: DhikrCounter) -> some View {
        VStack(spacing: 8) {
            Button { go(c) } label: { wideLabel("dhikr_count_it", "hand.tap.fill") }.prominent().accessibilityIdentifier("dhikr.count")
            note(place(c))
        }
    }
    private func place(_ c: DhikrCounter) -> String {
        guard case .page(let p) = c else { return T("dhikr_count_tasbeeh") }
        let left = model.worship.left(p, model.day, current: model.currentPrayer)
        return left == 0 ? T("dhikr_count_done", T(p.category.titleKey)) : T("dhikr_count_page", T(p.category.titleKey), model.number(left))
    }
    /// A long count of another dhikr is not lost without asking.
    private func go(_ c: DhikrCounter) {
        if case .tasbeeh(let w) = c, !model.worship.tasbeeh.counts(w), model.worship.tasbeeh.count > 33 { asks = c } else { model.count(c) }
    }

    // MARK: The other ways

    private var canLock: Bool { LockDesign.holds(dhikr) }
    @ViewBuilder private var ways: some View {
        let state = model.prefs.dhikr.shows(dhikr.text), own = dhikr.source.isEmpty, fits = DhikrTell.fits(dhikr, model.prefs)
        VStack(spacing: 0) {
            Toggle(isOn: Binding(get: { model.prefs.dhikr.shows(dhikr.text).on }, set: { model.setShown(dhikr, $0) })) {
                row("arrow.trianglehead.2.clockwise", T("dhikr_in_title"), fits ? DhikrTell.shown(state) : T("dhikr_in_long"))
            }
            .disabled(!fits && !state.on).padding(.horizontal, 12).padding(.vertical, 10).accessibilityIdentifier("dhikr.shown")
            if counter != nil || !canLock {
                line
                Button { toLock() } label: { row("lock.iphone", T("dhikr_to_lock"), canLock ? T("dhikr_to_lock_help") : T("dhikr_to_lock_long"), leads: canLock) }
                    .buttonStyle(.plain).disabled(!canLock).padding(.horizontal, 12).padding(.vertical, 10).accessibilityIdentifier("dhikr.lock")
            }
            if full { Text(T("studio_full", model.number(LockDesign.most))).font(.footnote).foregroundStyle(Ui.amber).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 12).padding(.bottom, 10) }
            if !own { ForEach(others, id: \.self) { c in
                line
                Button { go(c) } label: { way(c) }.buttonStyle(.plain).padding(.horizontal, 12).padding(.vertical, 10)
            } }
            line
            Button { model.openDhikr = nil; if !onPlan { model.openPath("dhikr", nil) } } label: { row("slider.horizontal.3", T("dhikr_plan_link"), T("dhikr_plan_link_help"), leads: true) }
                .buttonStyle(.plain).padding(.horizontal, 12).padding(.vertical, 10).accessibilityIdentifier("dhikr.plan")
        }
    }
    private var onPlan: Bool { model.tab == .settings && model.settingsPath.last == .dhikr }
    /// Its other pages, and the tasbeeh when the page of the hour comes first.
    private var others: [DhikrCounter] {
        let pages = Adhkar.places(dhikr.text).map(DhikrCounter.page), all = pages + (Adhkar.tasbeehWords(dhikr.text).map { [.tasbeeh($0)] } ?? [])
        return all.filter { $0 != counter }
    }
    @ViewBuilder private func way(_ c: DhikrCounter) -> some View {
        switch c {
        case .page(let p): row(p.category.symbol, DhikrTell.page(p.category), place(c), leads: true)
        case .tasbeeh: row("hand.tap.fill", T("tasbeeh_title"), T("dhikr_count_tasbeeh"), leads: true)
        }
    }
    private var line: some View { Divider().padding(.leading, 62) }
    private func row(_ symbol: String, _ title: String, _ help: String, leads: Bool = false) -> some View {
        HStack(spacing: 12) {
            SoftBadge(symbol: symbol)
            VStack(alignment: .leading, spacing: 2) { Text(title).foregroundStyle(Ui.text); Text(help).font(.caption).foregroundStyle(Ui.secondary) }
                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if leads { Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true) }
        }.frame(minHeight: 44).contentShape(Rectangle())
    }
    private func toLock() { if let d = model.lockDesign(of: dhikr) { full = false; made = d } else { full = true } }
}

private struct DhikrClose: ToolbarContent {
    let close: () -> Void
    var body: some ToolbarContent { ToolbarItem(placement: .confirmationAction) { Button(action: close) { Image(systemName: "checkmark") }.accessibilityLabel(T("close")).accessibilityIdentifier("dhikr.close") } }
}

// MARK: On the Lock Screen

/// The design just made of a dhikr, as it will look, and the three steps that put it there.
struct DhikrLockReady: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage("najwa.studio.wallpaper") private var wallpaper = 0
    let design: LockDesign
    @State private var editing: LockDesign?
    /// As it is now: it may have been changed in the editor.
    private var now: LockDesign { model.prefs.lockDesigns.first { $0.id == design.id } ?? design }
    var body: some View {
        let d = now, data = LockData.make(d, DayEntry.make(at: model.now, prefs: model.prefs, state: model.worship, mushaf: nil))
        ScrollView {
            VStack(spacing: 20) {
                LockPhonePreview(wallpaper: wallpaper, design: d, data: data) { StudioUnder(design: d, data: data) }
                    .frame(maxWidth: 400).shadow(color: .black.opacity(0.18), radius: 18, y: 8)
                    .accessibilityElement(children: .ignore).accessibilityLabel(studioSpoken(d, data))
                VStack(spacing: 4) {
                    Text(t: "dhikr_lock_ready").font(.title3.weight(.bold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                    Text(T("dhikr_lock_ready_help", d.studioTitle)).font(.subheadline).foregroundStyle(Ui.secondary)
                }.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                if model.prefs.hideDetails { StudioHidden() }
                VStack(spacing: 12) { SectionTitle(key: "studio_guide"); GlassCard { StudioGuide() } }
                Button { editing = d } label: { Label(T("studio_edit"), systemImage: "slider.horizontal.3").frame(maxWidth: .infinity) }.buttonStyle(.glass).accessibilityIdentifier("dhikr.lock.edit")
            }
            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 30).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .background { BrandBackground() }
        .navigationTitle(T("studio_title")).navigationBarTitleDisplayMode(.inline)
        .navigationDestination(item: $editing) { LockEditorView($0) }
    }
}

// MARK: In the pages

/// What the menu of a dhikr offers, wherever it stands.
struct DhikrMenuItems: View {
    @EnvironmentObject private var model: AppModel
    let dhikr: Dhikr
    var body: some View {
        let state = model.prefs.dhikr.shows(dhikr.text)
        if dhikr.guide == nil, state.on || DhikrTell.fits(dhikr, model.prefs) {
            Button {
                model.setShown(dhikr, !state.on)
                model.dhikrNote = DhikrNote(on: !state.on, text: DhikrTell.shown(model.prefs.dhikr.shows(dhikr.text)))
            } label: { Label(T(state.on ? "dhikr_take_out" : "dhikr_put_in"), systemImage: state.on ? "minus.circle" : "plus.circle") }
        }
        if LockDesign.holds(dhikr) {
            Button { if let d = model.lockDesign(of: dhikr) { model.madeDesign = d } else { model.notice = T("studio_full", model.number(LockDesign.most)) } } label: { Label(T("dhikr_to_lock"), systemImage: "lock.iphone") }
        }
    }
    /// Nothing to offer: no button that opens an empty menu.
    @MainActor static func any(_ d: Dhikr, _ p: Preferences) -> Bool { d.guide == nil && (p.dhikr.shows(d.text).on || DhikrTell.fits(d, p) || LockDesign.holds(d)) }
}
/// The same menu under a dhikr's card.
struct DhikrMore: View {
    @EnvironmentObject private var model: AppModel
    let dhikr: Dhikr
    var body: some View {
        if DhikrMenuItems.any(dhikr, model.prefs) {
            Menu { DhikrMenuItems(dhikr: dhikr) } label: { Image(systemName: "ellipsis").frame(width: 44, height: 44).contentShape(Rectangle()) }
                .accessibilityLabel(T("studio_more")).accessibilityIdentifier("dhikr.more")
        }
    }
}

/// What was just done with a dhikr, said for a moment.
struct DhikrNote: Equatable { let id = UUID(); let on: Bool, text: String }

private struct DhikrLinks: ViewModifier {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still
    func body(content: Content) -> some View {
        content
            .sheet(item: $model.openDhikr) { d in DhikrPage(dhikr: d).id(d.id) }
            .sheet(item: $model.madeDesign) { d in NavigationStack { DhikrLockReady(design: d).toolbar { DhikrClose { model.madeDesign = nil } } } }
            .overlay(alignment: .top) {
                if let n = model.dhikrNote {
                    HStack(spacing: 10) {
                        Image(systemName: n.on ? "checkmark.circle.fill" : "minus.circle.fill").foregroundStyle(Ui.mint)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t: n.on ? "dhikr_added" : "dhikr_removed").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                            if n.on { Text(n.text).font(.caption).foregroundStyle(Ui.secondary) }
                        }.fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10).glassEffect(.regular, in: .rect(cornerRadius: 22, style: .continuous)).padding(.horizontal, 24).padding(.top, 4)
                    .transition(still ? .opacity : .move(edge: .top).combined(with: .opacity)).allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .animation(still ? nil : .snappy, value: model.dhikrNote)
            .task(id: model.dhikrNote) {
                guard let n = model.dhikrNote else { return }
                UIAccessibility.post(notification: .announcement, argument: T(n.on ? "dhikr_added" : "dhikr_removed") + (n.on ? ". " + n.text : ""))
                try? await Task.sleep(for: .seconds(2.6)); if !Task.isCancelled { model.dhikrNote = nil }
            }
    }
}
extension View {
    /// The page of a dhikr, the design made of it, and the word that follows a change, over whatever is open.
    func dhikrLinks() -> some View { modifier(DhikrLinks()) }
}

// MARK: From the plan

/// Under the preview of the plan: the dhikr seen there, with its source and its counter.
struct DhikrNowButton: View {
    @EnvironmentObject private var model: AppModel
    let skip: Int
    var body: some View {
        Button { model.openDhikr = DhikrFace.pick(model.now, model.prefs, .accessoryRectangular, skip: DhikrSkip.today(model.prefs, model.now) + skip, moment: DhikrDeck.moment(model.now, model.prefs)) } label: {
            Label(T("dhikr_open_this"), systemImage: "text.book.closed").font(.subheadline.weight(.medium)).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityIdentifier("dhikr.open")
    }
}
/// The way from the plan to the adhkar pages, and what was chosen there.
struct DhikrPickedRow: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        NavigationLink { DhikrPickedView().readableForm() } label: {
            LabeledContent { if !model.prefs.dhikr.picked.isEmpty { Text(model.number(model.prefs.dhikr.picked.count)) } } label: { Label(T(model.prefs.dhikr.picked.isEmpty ? "dhikr_picked_none" : "dhikr_picked_title"), systemImage: "hand.tap") }
        }.accessibilityIdentifier("dhikr.picked")
    }
}
struct DhikrPickedView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Form {
            let list = model.prefs.dhikr.picked.compactMap(Adhkar.entry)
            if !list.isEmpty {
                Section {
                    ForEach(list) { d in
                        HStack(spacing: 12) {
                            Button { model.openDhikr = d } label: {
                                VStack(alignment: .leading, spacing: 3) {
                                    DhikrFont.text(d.text, model.prefs.arabicFont, 18).foregroundStyle(Ui.text).lineSpacing(5)
                                    Text(NajwaFormat.render(d.source, model.prefs.digits)).font(.caption).foregroundStyle(Ui.secondary)
                                }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                            Button { withAnimation(.snappy) { model.setShown(d, false) } } label: { Image(systemName: "minus.circle.fill").font(.title3).foregroundStyle(Ui.coral).frame(width: 44, height: 44).contentShape(Rectangle()) }
                                .buttonStyle(.plain).accessibilityLabel(T("dhikr_take_out") + ": " + d.text)
                        }
                    }
                }
            }
            Section {
                Button { model.arrivals += 1; model.tab = .adhkar } label: { Label(T("dhikr_picked_open"), systemImage: "circle.dotted.circle") }.accessibilityIdentifier("dhikr.pages")
            } footer: { Text(t: "dhikr_picked_help") }
        }
        .navigationTitle(T("dhikr_picked_title")).navigationBarTitleDisplayMode(.inline)
    }
}
