import SwiftUI
import NajwaCore

/// Editing one design: its Lock Screen stays in sight above, and everything below changes it at once. Nothing to save:
/// each change is kept as it is made, a slider's when the finger lifts.
struct LockEditorView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var still
    @AppStorage("najwa.studio.wallpaper") private var wallpaper = 0
    @State private var design: LockDesign
    /// As it was when the editor opened.
    @State private var original: LockDesign
    @State private var past: [LockDesign] = []
    /// The design before a slider or the keyboard began to change it: one step to undo, not one for each point or letter.
    @State private var held: LockDesign?
    @State private var sliding = false
    @State private var shape = StudioShape.wide
    @State private var place: StudioPlace?
    @State private var filling = false
    @State private var writeNext = false
    @State private var base: LockData?
    @State private var size = CGSize.zero
    @State private var renaming = false
    @State private var name = ""
    @FocusState private var writing: Bool
    /// The moment of the day looked at above, and the phone as it will be then; nil is the design itself.
    @State private var seen: LockMoment?
    @State private var later: LockData?
    @State private var sharing: LockDesign?
    @State private var guiding = false

    init(_ design: LockDesign) { _design = State(initialValue: design); _original = State(initialValue: design) }

    /// Beside each other on iPad and on a phone held sideways.
    private var beside: Bool { size.width >= 700 || size.width > size.height * 1.15 && size.width >= 560 }

    var body: some View {
        Group {
            if beside {
                HStack(spacing: 0) {
                    ScrollView { header(tall: size.height > 560, small: size.height < 300).padding(16) }.scrollBounceBehavior(.basedOnSize).frame(width: min(size.width * 0.46, 440))
                    controls
                }
            } else {
                VStack(spacing: 0) { header(small: writing || size.height < 480).padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 10); controls }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        .background(BrandBackground())
        .navigationTitle(design.studioTitle).navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { Button { undo() } label: { Image(systemName: "arrow.uturn.backward") }.disabled(past.isEmpty).accessibilityLabel(T("undo")).accessibilityIdentifier("studio.undo") }
            ToolbarItem(placement: .topBarTrailing) { Menu { menu } label: { Image(systemName: "ellipsis") }.accessibilityLabel(T("studio_more")) }
            ToolbarItemGroup(placement: .keyboard) { Spacer(); Button(T("close")) { writing = false } }
        }
        .sheet(isPresented: $filling, onDismiss: { if writeNext { writeNext = false; writing = true } }) {
            if let base { StudioFiller(design: design, data: base.wearing(design), place: $place) { p, s in fill(p, s) } }
        }
        .alert(T("studio_rename"), isPresented: $renaming) {
            TextField(T("studio_name_hint"), text: $name)
            Button(T("action_cancel"), role: .cancel) {}
            Button(T("action_save")) { let n = name.trimmingCharacters(in: .whitespacesAndNewlines); if !n.isEmpty { edit { $0.name = String(n.prefix(40)) } } }
        } message: { Text(t: "studio_name_help") }
        .sheet(item: $sharing) { LockShareView(design: $0) }
        .sheet(isPresented: $guiding) { StudioWay(design: design) }
        .onChange(of: seen) { withAnimation(still ? nil : .snappy) { later = seen.flatMap { LockData.later($0, design, model) } } }
        // Changing what the design holds brings the design itself back in sight.
        .onChange(of: design.shown(shape)) { seen = nil }.onChange(of: design.rect) { seen = nil }.onChange(of: design.round) { seen = nil }
        .onChange(of: design.moments) { _, on in if let s = seen, !on.contains(s) { seen = nil } }
        .onChange(of: model.arrivals) { sharing = nil; guiding = false; filling = false }
        .sensoryFeedback(.selection, trigger: past.count)
        .onAppear(perform: refresh)
        .onChange(of: model.now) { refresh() }
        .onChange(of: model.prefs) { refresh() }
        .onChange(of: writing) { _, on in on ? hold() : release() }
        // The open list follows the shape and the layout.
        .onChange(of: design.places(shape)) { _, all in if filling, !all.contains(where: { $0 == place }) { place = all.first { $0.id == place?.id } ?? all.first; filling = place != nil } }
        .onChange(of: phase) { _, p in if p != .active { save() } }
        .onDisappear(perform: save)
        // Typing is kept at each pause.
        .task(id: design) { try? await Task.sleep(for: .milliseconds(700)); if !Task.isCancelled, !sliding { save() } }
    }

    // MARK: The Lock Screen above

    @ViewBuilder private func header(tall: Bool = false, small: Bool = false) -> some View {
        if let base {
            let data = (seen == nil ? base : later ?? base).wearing(design), design = design.worn(seen, base.prefs)
            VStack(spacing: 12) {
                Group {
                    if tall {
                        LockPhonePreview(wallpaper: wallpaper, design: design, data: data) { StudioUnder(design: design, data: data, editing: shape) { pick($0) } }
                    } else { StudioScreen(design: design, data: data, paper: LockWallpaper(at: wallpaper), editing: shape, small: small) { pick($0) } }
                }
                .shadow(color: .black.opacity(0.14), radius: 14, y: 6)
                .accessibilityElement(children: .ignore).accessibilityLabel(studioSpoken(design, data))
                .overlay(alignment: .topTrailing) { if !tall { StudioWallpaperMenu(wallpaper: $wallpaper).padding(3) } }
                if tall { StudioWallpapers(wallpaper: $wallpaper) }
                Picker(T("studio_shape"), selection: Binding(get: { shape }, set: { pick($0) })) { ForEach(StudioShape.allCases) { Text($0.title).tag($0) } }
                    .pickerStyle(.segmented).labelsHidden().accessibilityIdentifier("studio.shape")
            }
            .animation(still ? nil : .snappy, value: small)
        }
    }

    // MARK: What can be changed

    private var controls: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if shape != .line { part("studio_layout", surprises: true) {
                    let row = StudioLayouts(design: design, shape: shape, edit: edit)
                    if shape == .wide { strip(row, at: design.rect) } else { strip(row, at: design.round) }
                } }
                contents
                if design.shown(shape).contains(.text) { part("studio_words") { StudioWords(text: $design.text, focus: $writing).padding(.horizontal, 16) } }
                if model.prefs.hideDetails, design.shown(shape).contains(where: { $0 != .none }) { StudioHidden().padding(.horizontal, 16) }
                if !model.prefs.prayerLog, design.shown(shape).contains(where: \.needsLog) || shape == .wide && design.rect == .week {
                    StudioNote(symbol: "checklist", text: T("studio_log_off")) {
                        Button(T("log_setting")) { withAnimation(.snappy) { model.prefs.prayerLog = true } }.font(.footnote.weight(.semibold)).buttonStyle(.glass)
                    }.padding(.horizontal, 16)
                }
                part("studio_moments") { GlassCard { StudioMoments(design: design, hidden: model.prefs.hideDetails, seen: $seen, edit: edit) }.padding(.horizontal, 16) }
                if shape == .line { StudioNote(symbol: "textformat", text: T("studio_line_help")).padding(.horizontal, 16) } else { style }
            }
            .padding(.top, 10).padding(.bottom, 36).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .id(shape)
    }
    private func part<V: View>(_ key: String, surprises: Bool = false, @ViewBuilder _ content: () -> V) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 12) { SectionTitle(key: key); if surprises { StudioSurprise(pick: surprise) } }.padding(.horizontal, 20)
            content()
        }
    }
    /// A row that runs off both edges, brought to the chosen one.
    private func strip<V: View, ID: Hashable>(_ row: V, at chosen: ID) -> some View {
        ScrollViewReader { side in
            ScrollView(.horizontal, showsIndicators: false) { row.padding(.horizontal, 16).padding(.vertical, 1) }.scrollClipDisabled()
                .onAppear { side.scrollTo(chosen, anchor: .center) }
                .onChange(of: chosen) { _, c in withAnimation(still ? nil : .snappy) { side.scrollTo(c, anchor: .center) } }
        }
    }
    @ViewBuilder private var contents: some View {
        let places = design.places(shape)
        if let base, !places.isEmpty {
            part("studio_fill", surprises: shape == .line) {
                GlassCard(padding: 14) {
                    VStack(spacing: 4) {
                        ForEach(places) { p in
                            StudioSlotRow(design: design, place: p, data: base.wearing(design)) { writing = false; place = p; filling = true }.accessibilityIdentifier("studio.place.\(p.id)")
                            if p.id != places.last?.id { Divider().padding(.leading, 73) }
                        }
                    }
                }.padding(.horizontal, 16)
            }
        }
    }
    @ViewBuilder private var style: some View {
        part("studio_style") {
            if let base { strip(StudioFonts(design: design, data: base, edit: edit), at: design.font) }
            if design.font.arabicOnly, !StudioFonts.arabicPage { Text(t: "studio_font_arabic").font(.caption).foregroundStyle(Ui.secondary).padding(.horizontal, 20) }
            GlassCard { StudioStyle(design: design, shape: shape, scale: scale(), edit: edit) { on in sliding = on; on ? hold() : release() } }.padding(.horizontal, 16)
        }
    }
    @ViewBuilder private var menu: some View {
        Button { name = design.name; renaming = true } label: { Label(T("studio_rename"), systemImage: "pencil") }
        Button { release(); save(); sharing = design } label: { Label(T("studio_share"), systemImage: "square.and.arrow.up") }
        Button { guiding = true } label: { Label(T("studio_guide"), systemImage: "hand.tap") }
        Divider()
        Menu { ForEach(LockDesign.ready) { r in Button(r.studioTitle) { edit { $0 = $0.wearing(r) } } } } label: { Label(T("studio_from_ready"), systemImage: "square.grid.2x2") }
        Button { let o = original; edit { $0 = o } } label: { Label(T("studio_original"), systemImage: "arrow.counterclockwise") }.disabled(design == original)
    }

    // MARK: Changes

    private func refresh() { base = LockData.make(design, DayEntry.make(at: model.now, prefs: model.prefs, state: model.worship, mushaf: model.mushaf)) }
    private func pick(_ s: StudioShape) { guard s != shape else { return }; writing = false; withAnimation(still ? nil : .snappy) { shape = s } }
    private func fill(_ p: StudioPlace, _ s: LockSlot) {
        edit { $0[p] = s }
        // Words to show, but none written yet: straight to writing them.
        if s == .text, design.text.isEmpty { writeNext = true; filling = false }
    }
    /// Moved by the finger it changes the drawing alone; by VoiceOver or a key, it is a step of its own.
    private func scale() -> Binding<Double> { Binding(get: { design.scale }, set: { v in if sliding { design.scale = v } else { edit { $0.scale = v } } }) }
    private func remember(_ d: LockDesign) { past.append(d); if past.count > 80 { past.removeFirst() } }
    private func edit(_ change: (inout LockDesign) -> Void) {
        release()
        var d = design
        change(&d)
        guard d != design else { return }
        remember(design)
        withAnimation(still ? nil : .snappy) { design = d }
        save(d)
        if writing { held = d }
    }
    /// Another design that goes together, one step to undo.
    private func surprise() {
        writing = false
        let p = model.prefs, words = !design.text.isEmpty
        edit { d in
            d = LockSurprise.design(from: d, seed: UInt64.random(in: 0 ... .max), arabic: StudioFonts.arabicPage) { s in s == .text ? words && !p.hideDetails : !(s.personal && p.hideDetails) && !(s.needsLog && !p.prayerLog) }
        }
    }
    private func hold() { if held == nil { held = design } }
    private func release() { if let h = held { held = nil; if h != design { remember(h); save() } } }
    private func undo() {
        release()
        guard let last = past.popLast() else { return }
        withAnimation(still ? nil : .snappy) { design = last }
        save(last)
        if writing { held = last }
    }
    private func save() { save(design) }
    private func save(_ d: LockDesign) {
        let kept = d.sanitized()
        guard let i = model.prefs.lockDesigns.firstIndex(where: { $0.id == kept.id }), model.prefs.lockDesigns[i] != kept else { return }
        model.prefs.lockDesigns[i] = kept
    }
}

/// What can fill a place, in families, each with its value now. The Lock Screen stays in sight above the sheet.
struct StudioFiller: View {
    @Environment(\.dismiss) private var dismiss
    let design: LockDesign, data: LockData
    @Binding var place: StudioPlace?
    let pick: (StudioPlace, LockSlot) -> Void
    var body: some View {
        let places = place.map { design.places($0.shape) } ?? []
        NavigationStack {
            ScrollViewReader { page in
                List {
                    if let place {
                        Section { row(.none, place) }
                        ForEach(StudioGroup.allCases) { g in Section { ForEach(g.slots) { row($0, place) } } header: { Text(g.title) } }
                    }
                }
                .listStyle(.insetGrouped).scrollContentBackground(.hidden)
                .onAppear { show(page) }.onChange(of: place) { show(page) }
            }
            .safeAreaInset(edge: .top, spacing: 0) { if places.count > 1 { chips(places) } }
            .navigationTitle(places.count > 1 ? T("studio_fill") : place?.title ?? "").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Image(systemName: "checkmark") }.accessibilityLabel(T("close")) } }
        }
        .presentationDetents([.medium, .large]).presentationBackgroundInteraction(.enabled(upThrough: .medium)).presentationContentInteraction(.scrolls)
    }
    private func show(_ page: ScrollViewProxy) { if let place { page.scrollTo(design[place], anchor: .center) } }
    private func row(_ s: LockSlot, _ p: StudioPlace) -> some View {
        Button { pick(p, s) } label: { StudioFillRow(slot: s, value: data.value(s), date: data.date, on: design[p] == s) }.buttonStyle(.plain).listRowBackground(Ui.surface.opacity(0.7)).id(s)
    }
    /// The places of the shape, to fill one after another without closing.
    private func chips(_ places: [StudioPlace]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(places) { p in StudioChip(title: p.title, on: p.id == place?.id) { withAnimation(.snappy) { place = p } } }
            }.padding(.horizontal, 16)
        }.padding(.bottom, 4)
    }
}

/// One of a few, as a word in a capsule.
struct StudioChip: View {
    let title: String, on: Bool, pick: () -> Void
    var body: some View {
        Button(action: pick) {
            Text(title).font(.subheadline.weight(on ? .bold : .medium)).foregroundStyle(on ? .white : Ui.text)
                .padding(.horizontal, 14).frame(minHeight: 36).background(on ? Ui.solid : Ui.track, in: Capsule()).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}
