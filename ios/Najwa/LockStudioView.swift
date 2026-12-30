import SwiftUI
import NajwaCore

// «Lock Screen studio»: Najwa's designs and the person's own for the Lock Screen widgets. The widget finds them by name in
// `Preferences.lockDesigns`, after `LockDesign.ready`.

/// The wide and the round shape at their true size, as they stand under the clock. While editing, the one being edited is framed.
struct StudioUnder: View {
    @Environment(\.colorScheme) private var scheme
    let design: LockDesign, data: LockData
    var editing: StudioShape?
    var pick: ((StudioShape) -> Void)?
    var body: some View {
        HStack(spacing: editing == nil ? 14 : 8) {
            inked(LockRectView(design: design, data: data).frame(width: 160, height: 72)).modifier(StudioFrame(on: editing == .wide, shown: editing != nil, radius: 18, inset: 10) { pick?(.wide) })
            inked(LockRoundView(design: design, data: data).frame(width: 72, height: 72)).modifier(StudioFrame(on: editing == .round, shown: editing != nil, radius: 42) { pick?(.round) })
        }
    }
    /// The widgets are drawn in white alone, for iOS to tint: on a light wallpaper their shape is filled with ink.
    @ViewBuilder private func inked<V: View>(_ v: V) -> some View { if scheme == .light { v.hidden().overlay { Madar.ink.mask { v } } } else { v.foregroundStyle(.white) } }
}

/// The line iOS draws round a place that can be edited, bright on the one in hand. A tap takes the place.
struct StudioFrame: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let on: Bool, shown: Bool, radius: CGFloat
    var inset: CGFloat = 6
    let tap: () -> Void
    func body(content: Content) -> some View {
        let ink = scheme == .light ? Madar.ink : .white
        if shown {
            content.padding(.horizontal, inset).padding(.vertical, 6).overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(ink.opacity(on ? 0.95 : 0.24), lineWidth: on ? 2 : 1) }
                .contentShape(Rectangle()).onTapGesture(perform: tap)
        } else { content }
    }
}

/// The Lock Screen while editing: low enough to leave room for the choices under it, each of its three places a tap away.
struct StudioScreen: View {
    let design: LockDesign, data: LockData
    let paper: LockWallpaper
    let editing: StudioShape
    /// With the keyboard up there is room for the widgets alone.
    var small = false
    let pick: (StudioShape) -> Void
    var body: some View {
        VStack(spacing: small ? 6 : 2) {
            LockInlineView(design: design, data: data).font(.system(size: 16, weight: .semibold)).frame(maxWidth: 234).fixedSize(horizontal: false, vertical: true)
                .frame(height: 22).padding(.horizontal, 6).modifier(StudioFrame(on: editing == .line, shown: true, radius: 14) { pick(.line) })
            if !small { Text(verbatim: clock).font(.system(size: 62, weight: .semibold, design: .rounded)).lineLimit(1).opacity(0.94).frame(height: 62).transition(.opacity) }
            StudioUnder(design: design, data: data, editing: editing, pick: pick)
        }
        .padding(.top, 12).padding(.bottom, 14).frame(maxWidth: .infinity)
        .foregroundStyle(paper.ink).environment(\.colorScheme, paper.light ? .light : .dark)
        // The wallpaper's upper part: the mosque at its foot would stand behind the words.
        .background(alignment: .top) { LockWallpaperView(paper).frame(height: 336) }
        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(paper.light ? Ui.border : .white.opacity(0.16), lineWidth: 1) }
    }
    /// The phone's own figures and choice of 12 or 24 hours, as on its Lock Screen.
    private var clock: String {
        let f = DateFormatter()
        f.dateFormat = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current)?.contains("a") == true ? "h:mm" : "HH:mm"
        return f.string(from: data.date)
    }
}

/// The wallpapers of the preview, to see the design on dark, warm and light screens.
struct StudioWallpapers: View {
    @Binding var wallpaper: Int
    var body: some View {
        HStack(spacing: 2) {
            ForEach(LockWallpaper.allCases) { w in
                let on = LockWallpaper(at: wallpaper) == w
                Button { withAnimation(.snappy) { wallpaper = w.rawValue } } label: {
                    StudioSwatch(paper: w).padding(3).overlay { Circle().strokeBorder(on ? Ui.mint : .clear, lineWidth: 2) }.frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityLabel(T("studio_wallpaper") + "، " + w.title).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}
struct StudioSwatch: View {
    let paper: LockWallpaper
    var body: some View { LockWallpaperView(paper).frame(width: 26, height: 26).clipShape(Circle()).overlay { Circle().strokeBorder(Ui.border, lineWidth: 1) } }
}
/// The same choice in the corner of the editor's screen.
struct StudioWallpaperMenu: View {
    @Binding var wallpaper: Int
    var body: some View {
        let paper = LockWallpaper(at: wallpaper)
        Menu {
            Picker(T("studio_wallpaper"), selection: Binding(get: { paper.rawValue }, set: { wallpaper = $0 })) { ForEach(LockWallpaper.allCases) { Text($0.title).tag($0.rawValue) } }
        } label: {
            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 13, weight: .semibold)).foregroundStyle(paper.ink)
                .frame(width: 30, height: 30).background(paper.ink.opacity(0.16), in: Circle()).frame(width: 46, height: 46).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityLabel(T("studio_wallpaper")).accessibilityValue(paper.title)
    }
}

/// What the preview says to someone who does not see it.
func studioSpoken(_ design: LockDesign, _ data: LockData) -> String {
    let said = StudioShape.allCases.map { s in s.title + ": " + design.shown(s).map { data.value($0).text }.filter { !$0.isEmpty }.joined(separator: "، ") }
    return T("studio_preview", design.studioTitle) + ". " + said.joined(separator: ". ")
}

struct LockStudioView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still
    @AppStorage("najwa.studio.wallpaper") private var wallpaper = 0
    @State private var focus = ""
    @State private var base: LockData?
    @State private var opened: LockDesign?
    /// The design being named: a copy to make, or one to call otherwise.
    @State private var naming: LockDesign?
    @State private var renames = false
    @State private var name = ""
    @State private var removing: LockDesign?
    @State private var arranging = false
    @State private var inSight = true
    /// The moment of the day looked at, and the phone as it will be then; nil is now.
    @State private var seen: LockMoment?
    @State private var later: LockData?
    @State private var sharing: LockDesign?
    @State private var guiding = false
    /// The way to the Lock Screen was shown once, after the first design was made.
    @AppStorage("najwa.studio.guided") private var guided = false

    private var mine: [LockDesign] { model.prefs.lockDesigns }
    private var full: Bool { mine.count >= LockDesign.most }
    private var focused: LockDesign { (mine + LockDesign.ready).first { $0.id == focus } ?? mine.first ?? LockDesign.ready.first ?? LockDesign() }

    var body: some View {
        ScrollViewReader { page in
            ScrollView {
                VStack(spacing: 26) {
                    if let base { stage(focused, base).id("stage").onScrollVisibilityChange(threshold: 0.55) { inSight = $0 } }
                    if model.prefs.hideDetails { StudioHidden() }
                    if let base {
                        if !mine.isEmpty { section("studio_mine", mine, base, page, new: true) }
                        section("studio_ready", LockDesign.ready, base, page, new: false)
                        if mine.isEmpty { empty }
                        StudioPaste()
                    }
                    VStack(spacing: 12) {
                        SectionTitle(key: "studio_guide")
                        GlassCard { VStack(spacing: 16) { StudioGuide(); Button { guiding = true } label: { Label(T("studio_way_open"), systemImage: "hand.tap").frame(maxWidth: .infinity) }.buttonStyle(.glass).accessibilityIdentifier("studio.way") } }
                    }
                }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 32)
                .frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
        }
        .background(BrandBackground())
        .navigationTitle(T("studio_title")).navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if mine.count > 1 { ToolbarItem(placement: .topBarTrailing) { Button { arranging = true } label: { Image(systemName: "arrow.up.arrow.down") }.accessibilityLabel(T("studio_arrange")) } }
        }
        .navigationDestination(item: $opened) { LockEditorView($0) }
        .onAppear { refresh(); arrived(); if focus.isEmpty { focus = focused.id } }
        .onChange(of: opened) { old, new in
            // Back from the first design made: the way to the real Lock Screen, once.
            if old != nil, new == nil, !guided, !mine.isEmpty, model.pendingDesign == nil { guided = true; Task { try? await Task.sleep(for: .milliseconds(500)); guiding = true } }
        }
        .onChange(of: mine.count) { arrived() }
        .onChange(of: focused.id) { seen = nil }
        .onChange(of: seen) { look() }
        .onChange(of: model.arrivals) { sharing = nil; guiding = false; arranging = false; opened = nil }
        .sheet(item: $sharing) { LockShareView(design: $0) }
        .sheet(isPresented: $guiding) { StudioWay(design: focused) }
        .onChange(of: model.now) { refresh() }
        .onChange(of: model.prefs) { refresh() }
        .alert(T(renames ? "studio_rename" : "studio_name_title"), isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } }), presenting: naming) { d in
            TextField(T("studio_name_hint"), text: $name)
            Button(T("action_cancel"), role: .cancel) {}
            Button(T(renames ? "action_save" : "studio_make")) { named(d) }
        } message: { _ in Text(t: "studio_name_help") }
        .confirmationDialog(T("studio_delete_title", removing?.studioTitle ?? ""), isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), titleVisibility: .visible, presenting: removing) { d in
            Button(T("companion_delete_confirm"), role: .destructive) { delete(d) }
        } message: { _ in Text(t: "studio_delete_text") }
        .sheet(isPresented: $arranging) { StudioArrange() }
    }

    /// The design in focus on a Lock Screen, and what can be done with it.
    private func stage(_ d: LockDesign, _ base: LockData) -> some View {
        // As the widget shows it now, or as it will at the moment chosen.
        let moment = seen ?? d.day(base.date, base.prefs, base.entry.state).moment(at: base.date), data = (seen == nil ? base : later ?? base).wearing(d), worn = data.facing(d.worn(moment, base.prefs))
        return VStack(spacing: 16) {
            VStack(spacing: 8) {
                LockPhonePreview(wallpaper: wallpaper, design: worn, data: data) { StudioUnder(design: worn, data: data) }
                    .frame(maxWidth: 400).shadow(color: .black.opacity(0.18), radius: 18, y: 8)
                    .id(d.id).transition(still ? .opacity : .opacity.combined(with: .scale(scale: 0.97)))
                    .accessibilityElement(children: .ignore).accessibilityLabel(studioSpoken(worn, data))
                StudioWallpapers(wallpaper: $wallpaper)
                if !d.moments.isEmpty { StudioMomentChips(design: d, base: "studio_moment_now", seen: $seen, hidden: base.prefs.hideDetails) }
            }
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(d.studioTitle).font(.title2.weight(.bold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                    Text(d.studioHelp).font(.subheadline).foregroundStyle(Ui.secondary)
                }.fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if !d.isReady {
                    Menu { actions(d) } label: { Image(systemName: "ellipsis").font(.body.weight(.semibold)).frame(width: 30, height: 30) }
                        .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("studio_more"))
                }
            }
            Button { d.isReady ? ask(copyOf: d) : open(d) } label: {
                Label(T(d.isReady ? "studio_use" : "studio_edit"), systemImage: d.isReady ? "wand.and.stars" : "slider.horizontal.3").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
            }
            .prominent().disabled(d.isReady && full).accessibilityIdentifier("studio.use")
            if full { Text(T("studio_full", NajwaFormat.number(LockDesign.most, model.prefs))).font(.footnote).foregroundStyle(Ui.amber).frame(maxWidth: .infinity, alignment: .leading) }
        }
    }

    private func section(_ key: String, _ list: [LockDesign], _ base: LockData, _ page: ScrollViewProxy, new: Bool) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(key: key)
            LazyVGrid(columns: type.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 158, maximum: 230), spacing: 12)], spacing: 12) {
                ForEach(list) { d in
                    Button {
                        withAnimation(still ? nil : .snappy) { focus = d.id; if !inSight { page.scrollTo("stage", anchor: .top) } }
                    } label: { StudioCard(design: d, data: base.wearing(d), on: focused.id == d.id) }
                        .buttonStyle(.plain).contextMenu { actions(d) }
                }
                if new, !full { Button { ask(copyOf: LockDesign()) } label: { StudioNewCard() }.buttonStyle(.plain) }
            }
            if !new { Text(t: "studio_ready_help").font(.footnote).foregroundStyle(Ui.secondary) }
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(key: "studio_mine")
            GlassCard {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) { IconBadge(symbol: "paintbrush.pointed.fill", size: 42); Text(t: "studio_empty").font(.subheadline).foregroundStyle(Ui.secondary).fixedSize(horizontal: false, vertical: true) }
                    Button { ask(copyOf: LockDesign()) } label: { Label(T("studio_new"), systemImage: "plus").frame(maxWidth: .infinity) }.buttonStyle(.glass)
                }
            }
        }
    }

    @ViewBuilder private func actions(_ d: LockDesign) -> some View {
        if d.isReady { Button { ask(copyOf: d) } label: { Label(T("studio_use"), systemImage: "wand.and.stars") }.disabled(full) } else {
            Button { open(d) } label: { Label(T("studio_edit"), systemImage: "slider.horizontal.3") }
            Button { sharing = d } label: { Label(T("studio_share"), systemImage: "square.and.arrow.up") }
            Button { duplicate(d) } label: { Label(T("studio_duplicate"), systemImage: "plus.square.on.square") }.disabled(full)
            Button { name = d.name; renames = true; naming = d } label: { Label(T("studio_rename"), systemImage: "pencil") }
            if mine.count > 1 { Button { arranging = true } label: { Label(T("studio_arrange"), systemImage: "arrow.up.arrow.down") } }
            Divider()
            Button(role: .destructive) { removing = d } label: { Label(T("companion_delete_confirm"), systemImage: "trash") }
        }
    }

    // MARK: Changes

    /// A design just taken from a link stands in front.
    private func arrived() { if let id = StudioArrival.id, mine.contains(where: { $0.id == id }) { StudioArrival.id = nil; withAnimation(still ? nil : .snappy) { focus = id } } }
    private func look() { withAnimation(still ? nil : .snappy) { later = seen.flatMap { LockData.later($0, focused, model) } } }
    private func refresh() { base = LockData.make(LockDesign(), DayEntry.make(at: model.now, prefs: model.prefs, state: model.worship, mushaf: model.mushaf)) }
    private func open(_ d: LockDesign) { focus = d.id; opened = d }
    private func ask(copyOf d: LockDesign) {
        name = LockDesign.freeName(d.isReady ? d.studioTitle : T("studio_unnamed"), in: mine)
        renames = false; naming = d
    }
    private func named(_ d: LockDesign) {
        let given = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if renames {
            guard !given.isEmpty, let i = mine.firstIndex(where: { $0.id == d.id }) else { return }
            model.prefs.lockDesigns[i].name = String(given.prefix(40))
        } else {
            guard !full else { return }
            var copy = d
            copy.id = UUID().uuidString; copy.name = given.isEmpty ? LockDesign.freeName(T("studio_unnamed"), in: mine) : String(given.prefix(40))
            model.prefs.lockDesigns.append(copy.sanitized()); open(copy)
        }
    }
    private func duplicate(_ d: LockDesign) {
        guard !full, let i = mine.firstIndex(where: { $0.id == d.id }) else { return }
        var copy = d
        copy.id = UUID().uuidString; copy.name = LockDesign.freeName(d.studioTitle, in: mine)
        withAnimation(still ? nil : .snappy) { model.prefs.lockDesigns.insert(copy, at: i + 1); focus = copy.id }
    }
    private func delete(_ d: LockDesign) {
        withAnimation(still ? nil : .snappy) { model.prefs.lockDesigns.removeAll { $0.id == d.id }; if focus == d.id { focus = focused.id } }
    }
}

extension LockData {
    /// The same moment under another design: only the person's words differ, so nothing is worked out again.
    func wearing(_ d: LockDesign) -> LockData { var v = self; v.text = d.text; return v }
}

/// With «hide details» on, the Lock Screen says less than the studio lets one choose.
struct StudioHidden: View {
    var body: some View {
        StudioNote(symbol: "lock.fill", text: T("studio_hidden")) { PageLink(.alerts) { Text(t: "studio_hidden_open").font(.footnote.weight(.semibold)).foregroundStyle(Ui.mint) } }
    }
}

/// The person's designs in the order the widget lists them.
struct StudioArrange: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.prefs.lockDesigns) { d in
                        HStack(spacing: 12) {
                            StudioSketch(shape: .wide, rect: d.rect).padding(8).frame(width: 60, height: 42).background(StudioGround()).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            Text(d.studioTitle).font(.body.weight(.medium)).foregroundStyle(Ui.text)
                        }
                    }
                    .onMove { from, to in model.prefs.lockDesigns.move(fromOffsets: from, toOffset: to) }
                } footer: { Text(t: "studio_arrange_help") }
            }
            .environment(\.editMode, .constant(.active)).readableForm()
            .navigationTitle(T("studio_arrange")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Image(systemName: "checkmark") }.accessibilityLabel(T("close")) } }
        }
        .presentationDetents([.medium, .large])
    }
}
