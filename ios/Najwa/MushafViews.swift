import SwiftUI
import NajwaCore

/// The mushaf tab: where you stopped, the khatma, the day's portion and the index.
struct MushafHub: View {
    @EnvironmentObject private var model: AppModel
    @State private var reader: ReaderTarget?
    @State private var query = ""
    @State private var found: [Int] = []
    @State private var section = 0
    @State private var showPlan = false

    struct ReaderTarget: Identifiable { let id: Int }

    var body: some View {
        NavigationStack {
            Group {
                if let m = model.mushaf { content(m) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .background { SkyBackground(sky: .dhuhr) }
            .navigationTitle(T("tab_mushaf"))
            .searchable(text: $query, prompt: T("mushaf_search_hint"))
            .onChange(of: query) { _, q in search(q) }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showPlan = true } label: { Image(systemName: "target") }.accessibilityLabel(T("mushaf_plan_title")) } }
            .sheet(isPresented: $showPlan) { PlanSheet().presentationDetents([.medium, .large]) }
            .fullScreenCover(item: $reader) { MushafReader(start: $0.id) }
        }
        .onAppear(perform: openRequested)
        .onChange(of: model.openPage) { _, _ in openRequested() }
        .onChange(of: model.mushaf == nil) { _, _ in openRequested() }
    }

    private func openRequested() {
        guard model.mushaf != nil, let p = model.openPage else { return }
        model.openPage = nil
        reader = ReaderTarget(id: p)
    }
    private func search(_ q: String) {
        guard let m = model.mushaf else { return }
        Task {
            let r = await Task.detached { m.search(q) }.value
            if q == query { found = r }
        }
    }
    private var lastPage: Int { model.worship.quran.viewed > 0 ? model.worship.quran.viewed : min(model.worship.quran.page + 1, 604) }

    @ViewBuilder private func content(_ m: Mushaf) -> some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                if !query.isEmpty { results(m) } else {
                    hero(m)
                    wird
                    Picker("", selection: $section) {
                        Text(t: "mushaf_index").tag(0)
                        Text(t: "mushaf_juz_hint").tag(1)
                        Text(t: "mushaf_marks").tag(2)
                    }.pickerStyle(.segmented)
                    switch section {
                    case 0: surahs(m)
                    case 1: juzs(m)
                    default: marks(m)
                    }
                    Text(t: "mushaf_source").font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.top, 6)
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
    }

    private func hero(_ m: Mushaf) -> some View {
        let q = model.worship.quran
        return Button { reader = ReaderTarget(id: lastPage) } label: {
            GlassCard(radius: 30, tint: Madar.green, interactive: true) {
                HStack(spacing: 18) {
                    ZStack {
                        Ring(value: Double(q.page) / 604, color: Madar.green, width: 9)
                        VStack(spacing: 0) {
                            Text(model.number(q.page * 100 / 604) + NajwaFormat.render("%", model.prefs.digits)).font(.headline)
                            Text(t: "quran_of_khatma").font(.system(size: 9)).foregroundStyle(.secondary)
                        }
                    }.frame(width: 84, height: 84)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(m.surah(on: lastPage).name).font(.custom(MushafFont.name, size: 25))
                        Text(T("mushaf_last_ios", model.number(lastPage), model.number(m.juz(of: lastPage)))).font(.subheadline).foregroundStyle(.secondary)
                        Text(T("quran_khatmas", model.number(q.khatmas))).font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "book.fill").font(.title2).foregroundStyle(Madar.green)
                }
            }
        }
        .buttonStyle(.plain)
    }

    private var wird: some View {
        let s = model.summary, day = model.day
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(t: "day_wird_title").font(.headline)
                    Spacer()
                    if model.worship.quranStreak(day) > 1 { Label(model.number(model.worship.quranStreak(day)), systemImage: "flame.fill").font(.subheadline).foregroundStyle(Madar.coral) }
                }
                ProgressView(value: min(Double(s.pages) / Double(max(s.goal, 1)), 1)).tint(Madar.green)
                HStack {
                    Text(T("quran_today", model.number(s.pages), model.number(s.goal))).font(.subheadline)
                    Spacer()
                    Text(T("mushaf_plan_finish", date(model.worship.finishDate(day)))).font(.caption).foregroundStyle(.secondary)
                }
                HStack(spacing: 8) {
                    Text(t: "quran_add_outside").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    ForEach([1, 2, 5], id: \.self) { n in
                        Button { if model.record({ $0.addPages(n, day) }) { model.khatmaMoment = true }; Haptic.tap(model.prefs.haptics) } label: { Text("+" + model.number(n)).font(.subheadline.weight(.semibold)) }.buttonStyle(.glass)
                    }
                    Button { model.record { $0.undoRead(day) } } label: { Image(systemName: "arrow.uturn.backward") }.buttonStyle(.glass).disabled(model.worship.quran.undo == nil)
                }
            }
        }
    }
    private func date(_ d: CivilDate) -> String {
        let f = DateFormatter()
        f.timeZone = TimeZone(identifier: "UTC")
        f.setLocalizedDateFormatFromTemplate("dMMMM")
        return NajwaFormat.render(f.string(from: d.utcStart.addingTimeInterval(43_200)), model.prefs.digits)
    }

    private func surahs(_ m: Mushaf) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(m.surahs) { s in
                Button { reader = ReaderTarget(id: s.page) } label: {
                    HStack(spacing: 14) {
                        ZStack {
                            Image(systemName: "seal").font(.system(size: 34, weight: .ultraLight)).foregroundStyle(Madar.green)
                            Text(model.number(s.number)).font(.caption2.weight(.semibold))
                        }
                        VStack(alignment: .leading, spacing: 1) {
                            Text(Locale.current.language.languageCode?.identifier == "ar" ? s.name : s.latin).font(Locale.current.language.languageCode?.identifier == "ar" ? .custom(MushafFont.name, size: 21) : .headline)
                            Text(T(s.meccan ? "mushaf_meccan" : "mushaf_medinan") + " · " + model.number(s.verses)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(model.number(s.page)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14).padding(.vertical, 8).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if s.number < 114 { Divider().padding(.leading, 62) }
            }
        }
        .padding(.vertical, 6)
        .glassEffect(.regular, in: .rect(cornerRadius: 26, style: .continuous))
    }
    private func juzs(_ m: Mushaf) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
            ForEach(1...30, id: \.self) { j in
                Button { reader = ReaderTarget(id: m.page(ofJuz: j)) } label: {
                    Text(model.number(j)).font(.headline).frame(maxWidth: .infinity, minHeight: 54)
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18, style: .continuous))
                }.buttonStyle(.plain)
            }
        }
    }
    @ViewBuilder private func marks(_ m: Mushaf) -> some View {
        let q = model.worship.quran
        if q.bookmarks.isEmpty && q.highlights.isEmpty {
            ContentUnavailableView(T("mushaf_marks_none"), systemImage: "bookmark")
        }
        ForEach(q.bookmarks.sorted { $0.date > $1.date }) { b in
            Button { reader = ReaderTarget(id: b.page) } label: {
                GlassCard(radius: 20, padding: 14, interactive: true) {
                    HStack { Image(systemName: "bookmark.fill").foregroundStyle(Madar.coral); Text(m.surah(on: b.page).name).font(.custom(MushafFont.name, size: 20)); Spacer(); Text(model.number(b.page)).foregroundStyle(.secondary) }
                }
            }.buttonStyle(.plain)
        }
        ForEach(q.highlights.keys.sorted(), id: \.self) { v in verseRow(m, v, color: q.highlights[v]) }
    }
    @ViewBuilder private func results(_ m: Mushaf) -> some View {
        let names = m.surahs.filter { $0.name.contains(query) || $0.latin.localizedCaseInsensitiveContains(query) || Mushaf.searchKey($0.name).contains(Mushaf.searchKey(query)) && query.count > 1 }
        ForEach(names.prefix(6)) { s in
            Button { reader = ReaderTarget(id: s.page) } label: {
                GlassCard(radius: 20, padding: 14, interactive: true) { HStack { Text(s.name).font(.custom(MushafFont.name, size: 21)); Spacer(); Text(model.number(s.page)).foregroundStyle(.secondary) } }
            }.buttonStyle(.plain)
        }
        Text(found.isEmpty ? T("mushaf_search_none") : T("mushaf_search_count", model.number(found.count))).font(.footnote).foregroundStyle(.secondary)
        ForEach(found, id: \.self) { verseRow(m, $0, color: nil) }
    }
    private func verseRow(_ m: Mushaf, _ index: Int, color: Int?) -> some View {
        let v = m.verses[index]
        return Button { reader = ReaderTarget(id: m.page(ofVerse: index)) } label: {
            GlassCard(radius: 20, padding: 14, tint: color.flatMap { MushafPageView.marks.indices.contains($0) ? Color(hex: MushafPageView.marks[$0]) : nil }, interactive: true) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(v.text).font(.custom(MushafFont.name, size: 20)).lineLimit(2).environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity, alignment: .leading)
                    Text("\(m.surahs[v.sura - 1].name) · \(model.number(v.aya))").font(.caption).foregroundStyle(.secondary)
                }
            }
        }.buttonStyle(.plain)
    }
}

/// The khatma plan.
struct PlanSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach([7, 10, 15, 20, 30, 60], id: \.self) { d in
                        Button { model.record { $0.setPlan(days: d, from: model.day) }; dismiss() } label: {
                            HStack { Text(T("mushaf_plan_\(d)")); Spacer(); Text(T("plan_pages_ios", model.number((604 + d - 1) / d))).foregroundStyle(.secondary) }
                        }.foregroundStyle(.primary)
                    }
                } header: { Text(t: "mushaf_plan_intro") }
                Section {
                    Stepper(value: Binding(get: { model.worship.goal(model.day) }, set: { v in model.record { $0.setGoal(v) } }), in: 1...120) {
                        Text(T("mushaf_plan_pages", model.number(model.worship.goal(model.day))))
                    }
                }
            }
            .navigationTitle(T("mushaf_plan_title")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button { dismiss() } label: { Image(systemName: "checkmark") } } }
        }
    }
}

/// The reader: full pages turned like a book, glass controls that step aside, or the enlarged text that reflows.
struct MushafReader: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.horizontalSizeClass) private var width
    @State private var page: Int?
    @State private var chrome = true
    @State private var showStyle = false
    @State private var verse: VerseTarget?
    @State private var entered = Date()
    @State private var shareImage: ShareItem?
    let start: Int

    struct VerseTarget: Identifiable { let id: Int }
    struct ShareItem: Identifiable { let id = UUID(); let image: Image }

    init(start: Int) { self.start = start; _page = State(initialValue: start) }

    private var current: Int { page ?? start }
    private var palette: ReadingPalette { ReadingPalette.resolve(model.prefs, scheme) }

    var body: some View {
        ZStack {
            Color(palette.page).ignoresSafeArea()
            if let m = model.mushaf {
                ScrollView(.horizontal) {
                    LazyHStack(spacing: 0) {
                        ForEach(1...604, id: \.self) { p in
                            pageView(m, p).containerRelativeFrame([.horizontal, .vertical]).id(p)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollIndicators(.hidden)
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $page)
                .environment(\.layoutDirection, .rightToLeft)
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .overlay(alignment: .top) { if chrome { topBar } }
        .overlay(alignment: .bottom) { if chrome { bottomBar } }
        .statusBarHidden(!chrome)
        .persistentSystemOverlays(chrome ? .automatic : .hidden)
        .animation(.snappy, value: chrome)
        .onChange(of: page) { old, new in turned(from: old, to: new) }
        .onAppear { model.record { $0.quran.viewed = current }; entered = Date(); UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .sheet(isPresented: $showStyle) { ReadingStyleSheet().presentationDetents([.medium, .large]).presentationBackgroundInteraction(.enabled(upThrough: .medium)) }
        .sheet(item: $verse) { v in VerseSheet(index: v.id) }
    }

    /// A page counts as read when it was open for twenty seconds before turning to the next one.
    private func turned(from old: Int?, to new: Int?) {
        if model.prefs.autoRecord, let old, let new, new == old + 1, Date().timeIntervalSince(entered) >= 20, !model.worship.readPages(model.day).contains(old) {
            model.readPage(old)
            Haptic.tap(model.prefs.haptics)
        }
        entered = Date()
        if let new { model.record { $0.quran.viewed = new } }
    }

    @ViewBuilder private func pageView(_ m: Mushaf, _ p: Int) -> some View {
        if model.prefs.mushafFlow {
            FlowText(text: m.flow(page: p, size: 24 * model.prefs.mushafScale, palette: palette, tajweed: model.prefs.tajweed, highlights: model.worship.quran.highlights))
                .padding(.top, 54)
        } else {
            VStack(spacing: 6) {
                HStack {
                    Text(m.surah(on: p).name).font(.custom(MushafFont.name, size: 15))
                    Spacer()
                    Text(T("juz_ios", model.number(m.juz(of: p)))).font(.caption)
                }
                .foregroundStyle(Color(palette.muted)).padding(.horizontal, 6)
                MushafPageCanvas(mushaf: m, page: p, palette: palette, tajweed: model.prefs.tajweed, highlights: model.worship.quran.highlights, selected: verse?.id,
                                 onVerse: { verse = VerseTarget(id: $0) }, onTap: { chrome.toggle() })
                Text(model.number(p)).font(.caption).foregroundStyle(Color(palette.muted))
            }
            .padding(.horizontal, 16).padding(.top, 58).padding(.bottom, 92)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .onTapGesture { chrome.toggle() }
        }
    }

    private var topBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle)
                Spacer()
                let marked = model.worship.quran.bookmarks.contains { $0.page == current }
                Button {
                    let p = current
                    model.record { s in
                        if marked { s.quran.bookmarks.removeAll { $0.page == p } } else { s.quran.bookmarks.append(.init(page: p, date: Date())) }
                    }
                    Haptic.tap(model.prefs.haptics)
                } label: { Image(systemName: marked ? "bookmark.fill" : "bookmark").frame(width: 26, height: 26).foregroundStyle(marked ? Madar.coral : .primary) }.buttonStyle(.glass).buttonBorderShape(.circle)
                Button { showStyle = true } label: { Image(systemName: "textformat.size").frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle)
            }
        }
        .padding(.horizontal, 16).padding(.top, 4)
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private var bottomBar: some View {
        let day = model.day, read = model.worship.readPages(day).contains(current), s = model.summary
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(T("quran_today", model.number(s.pages), model.number(s.goal))).font(.caption.weight(.medium))
                ProgressView(value: min(Double(s.pages) / Double(max(s.goal, 1)), 1)).tint(Madar.green)
            }
            Button {
                if read { model.record { $0.undoRead(day) } } else { model.readPage(current); Haptic.done(model.prefs.haptics) }
            } label: {
                Label(read ? T("mushaf_read_today") : T("mushaf_record"), systemImage: read ? "checkmark.seal.fill" : "checkmark").font(.subheadline.weight(.semibold))
            }
            .buttonStyle(.glassProminent).tint(read ? Color(hex: 0xC89A4E) : Madar.green)
        }
        .padding(.leading, 20).padding(.trailing, 10).padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 16).padding(.bottom, 6)
        .frame(maxWidth: 640)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Copy, share, highlight a verse.
struct VerseSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let index: Int
    var body: some View {
        if let m = model.mushaf, m.verses.indices.contains(index) {
            let v = m.verses[index], name = m.surahs[v.sura - 1].name
            let plain = v.text + " ﴿" + Mushaf.arabicDigits(v.aya) + "﴾\n" + name
            VStack(spacing: 18) {
                ScrollView {
                    Text(v.text + " " + MushafPageLayout.verseMark(v.aya)).font(.custom(MushafFont.name, size: 25)).lineSpacing(10).multilineTextAlignment(.center)
                        .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity)
                    Text(name).font(.caption).foregroundStyle(.secondary).padding(.top, 4)
                }
                HStack(spacing: 14) {
                    ForEach(MushafPageView.marks.indices, id: \.self) { i in
                        let on = model.worship.quran.highlights[index] == i
                        Button { model.record { $0.quran.highlights[index] = on ? nil : i }; Haptic.tap(model.prefs.haptics); dismiss() } label: {
                            Circle().fill(Color(hex: MushafPageView.marks[i])).frame(width: 34, height: 34).overlay { if on { Image(systemName: "xmark").font(.caption.bold()).foregroundStyle(.white) } }
                        }.buttonStyle(.plain)
                    }
                }
                HStack(spacing: 12) {
                    Button { UIPasteboard.general.string = plain; dismiss() } label: { Label(T("mushaf_copy"), systemImage: "doc.on.doc") }.buttonStyle(.glass)
                    ShareLink(item: plain) { Label(T("share_link_ios"), systemImage: "square.and.arrow.up") }.buttonStyle(.glass)
                    if let image = card(v, name) { ShareLink(item: image, preview: SharePreview(name, image: image)) { Label(T("mushaf_share_image"), systemImage: "photo") }.buttonStyle(.glassProminent) }
                }
                .font(.subheadline)
            }
            .padding(22)
            .presentationDetents([.medium])
        }
    }
    /// A calm card with the verse, to share as an image.
    @MainActor private func card(_ v: Mushaf.Verse, _ name: String) -> Image? {
        let view = VStack(spacing: 26) {
            NajwaMark().fill(Madar.mint).frame(width: 34, height: 40)
            Text(v.text + " " + MushafPageLayout.verseMark(v.aya)).font(.custom(MushafFont.name, size: v.text.count > 260 ? 30 : 42)).lineSpacing(16).multilineTextAlignment(.center).foregroundStyle(Madar.ivory)
                .environment(\.layoutDirection, .rightToLeft)
            Text(name).font(.custom(MushafFont.name, size: 24)).foregroundStyle(Madar.gold)
        }
        .padding(60).frame(width: 1080 / 1.5).background(Madar.heroGradient)
        let r = ImageRenderer(content: view)
        r.scale = 1.5
        return r.uiImage.map { Image(uiImage: $0) }
    }
}

/// Reading appearance: mode, your colours, tajweed colours, text size.
struct ReadingStyleSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let palette = ReadingPalette.resolve(model.prefs, scheme)
        Form {
            Section(T("reading_appearance")) {
                Picker("", selection: $model.prefs.readingMode) {
                    Text(t: "theme.system").tag(ReadingMode.system)
                    Text(t: "reading_mode_paper").tag(ReadingMode.paper)
                    Text(t: "reading_mode_night").tag(ReadingMode.night)
                    Text(t: "reading_mode_custom").tag(ReadingMode.custom)
                }.pickerStyle(.segmented)
                if model.prefs.readingMode == .custom {
                    swatches("reading_background", ReadingPalette.pages, $model.prefs.readingBackground)
                    swatches("reading_text_colour", ReadingPalette.inks, $model.prefs.readingText)
                    if UIColor.contrast(palette.page, palette.ink) < 4.5 { Label(T("reading_low_contrast"), systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.orange) }
                }
            }
            Section {
                Picker(T("mushaf_view"), selection: $model.prefs.mushafFlow) {
                    Text(t: "mushaf_view_page").tag(false)
                    Text(t: "mushaf_reflow").tag(true)
                }
                if model.prefs.mushafFlow {
                    HStack { Image(systemName: "textformat.size.smaller"); Slider(value: $model.prefs.mushafScale, in: 0.8...2.2); Image(systemName: "textformat.size.larger") }
                }
            }
            Section {
                Toggle(T("tajweed_title"), isOn: $model.prefs.tajweed)
                if model.prefs.tajweed {
                    ForEach(Tajweed.Rule.allCases, id: \.self) { r in
                        HStack { Circle().fill(Color(palette.color(r))).frame(width: 12, height: 12); Text(T("tajweed_" + r.rawValue)).font(.subheadline) }
                    }
                }
            } footer: { Text(t: "tajweed_note") }
            Section { Toggle(T("mushaf_auto_title"), isOn: $model.prefs.autoRecord) } footer: { Text(t: "mushaf_auto_text") }
        }
    }
    private func swatches(_ key: String, _ values: [UInt32], _ selection: Binding<UInt32>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(t: key).font(.subheadline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(values, id: \.self) { v in
                        Circle().fill(Color(hex: v)).frame(width: 34, height: 34)
                            .overlay { Circle().strokeBorder(selection.wrappedValue == v ? Madar.green : Color.primary.opacity(0.18), lineWidth: selection.wrappedValue == v ? 3 : 1) }
                            .onTapGesture { selection.wrappedValue = v }
                    }
                }.padding(.vertical, 2)
            }
        }
    }
}
