import SwiftUI
import NajwaCore

struct ReaderTarget: Identifiable { let page: Int; var verse: Int?; var memorise = false; let id = UUID() }

/// The mushaf tab: where you stopped, the khatma, the day's portion and the index.
struct MushafHub: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""
    @State private var found: [Int] = []
    /// What the results belong to.
    @State private var searched = ""
    @State private var section = 0
    @State private var showPlan = false
    @State private var askPage = false
    @State private var pageText = ""
    /// Pages to add by hand, waiting for a yes.
    @State private var outside: Int?

    var body: some View {
        NavigationStack {
            Group {
                if let m = model.mushaf { content(m) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .background { BrandBackground() }
            .navigationTitle(T("tab_mushaf"))
            .searchable(text: $query, prompt: T("mushaf_search_hint"))
            .onChange(of: query) { _, q in search(q) }
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showPlan = true } label: { Image(systemName: "target") }.accessibilityLabel(T("mushaf_plan_title")) } }
            .sheet(isPresented: $showPlan) { PlanSheet().presentationDetents([.medium, .large]) }
            .alert(T("quran_set_page_title"), isPresented: $askPage) {
                TextField(T("quran_page_label"), text: $pageText).keyboardType(.numberPad)
                Button(T("action_save")) { if let n = Int(NajwaFormat.normalizedNumber(pageText)), (0...604).contains(n) { let d = model.day; model.record { $0.movePage(n, d) } } }
                Button(T("action_cancel"), role: .cancel) {}
            }
        }
        .background {
            // Apart from the page's other questions: one view asks one thing.
            Color.clear.alert(T("quran_recent_mushaf", T("quran_pages", model.number(model.recentMushaf))), isPresented: Binding(get: { outside != nil }, set: { if !$0 { outside = nil } })) {
                Button(T("quran_add_anyway")) { if let n = outside { outside = nil; add(n, sure: true) } }
                Button(T("action_cancel"), role: .cancel) { outside = nil }
            }
        }
        .onChange(of: model.planRequested, initial: true) { _, on in if on { model.planRequested = false; showPlan = true } }
        .onAppear(perform: openRequested)
        .onChange(of: model.openPage) { _, _ in openRequested() }
        .onChange(of: model.mushaf == nil) { _, _ in openRequested() }
    }

    private func openRequested() {
        guard model.mushaf != nil, let p = model.openPage else { return }
        model.openPage = nil
        model.reader = ReaderTarget(page: p)
    }
    private func search(_ q: String) {
        guard let m = model.mushaf else { return }
        Task {
            let r = await Task.detached { m.search(q) }.value
            if q == query { found = r; searched = q }
        }
    }
    private var khatmaPage: Int { min(model.worship.quran.page + 1, 604) }
    private var lastPage: Int { model.worship.quran.resume }

    @ViewBuilder private func content(_ m: Mushaf) -> some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                if !query.isEmpty { results(m) } else {
                    hero(m)
                    if model.worship.quran.page > 0 && lastPage != khatmaPage {
                        Button { model.reader = ReaderTarget(page: khatmaPage) } label: {
                            HStack { Label(T("mushaf_resume", model.number(khatmaPage)), systemImage: "bookmark.fill").font(.subheadline.weight(.medium)); Spacer(); Text(t: "mushaf_khatma_mark").font(.caption).foregroundStyle(Ui.secondary) }
                                .padding(14).glassEffect(.regular.interactive(), in: .rect(cornerRadius: 20, style: .continuous))
                        }.buttonStyle(.plain)
                    }
                    wird
                    if !model.worship.quran.memo.isEmpty { reviews(m) }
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
                    Text(t: "mushaf_source").font(.caption).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).padding(.top, 6)
                }
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
            .frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
    }

    private func hero(_ m: Mushaf) -> some View {
        let q = model.worship.quran
        return Button { model.reader = ReaderTarget(page: lastPage) } label: {
            GlassCard(radius: 30, tint: Madar.green, interactive: true) {
                HStack(spacing: 18) {
                    ZStack {
                        Ring(value: Double(q.page) / 604, color: Madar.green, width: 9)
                        VStack(spacing: 0) {
                            Text(model.number(q.page * 100 / 604) + NajwaFormat.render("%", model.prefs.digits)).font(.headline)
                            Text(t: "quran_of_khatma").font(.system(size: 9)).foregroundStyle(Ui.secondary)
                        }
                    }.frame(width: 84, height: 84).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(m.surah(on: lastPage).name).font(.custom(MushafFont.name, size: 25))
                        Text(T("mushaf_last_ios", model.number(lastPage), model.number(m.juz(of: lastPage)))).font(.subheadline).foregroundStyle(Ui.secondary)
                        Text(T("quran_khatmas", model.number(q.khatmas))).font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "book.fill").font(.title2).foregroundStyle(Ui.mint)
                }
            }
        }
        .buttonStyle(.plain)
    }

    /// The memorised pages whose review has come.
    private func reviews(_ m: Mushaf) -> some View {
        let due = model.worship.memoDue(model.day), all = model.worship.quran.memo.count
        return GlassCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(T("memo_title_ios"), systemImage: "brain.head.profile").font(.headline)
                    Spacer()
                    if !due.isEmpty { Text(model.number(due.count)).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint) }
                }
                if due.isEmpty { Text(T("memo_none_ios", model.number(all))).font(.subheadline).foregroundStyle(Ui.secondary) }
                ForEach(due.prefix(5), id: \.self) { p in
                    Button { model.prefs.mushafFlow = false; model.reader = ReaderTarget(page: p, memorise: true) } label: {
                        HStack {
                            Text(m.surah(on: p).name).font(.custom(MushafFont.name, size: 20))
                            Spacer()
                            Text(model.number(p)).foregroundStyle(Ui.secondary)
                            Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary)
                        }
                        .frame(minHeight: 44).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu { Button(role: .destructive) { model.record { $0.quran.memo[p] = nil } } label: { Label(T("memo_remove_ios"), systemImage: "trash") } }
                }
            }
        }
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
                    Text(T("mushaf_plan_finish", date(model.worship.finishDate(day)))).font(.caption).foregroundStyle(Ui.secondary)
                }
                HStack(spacing: 8) {
                    Text(t: "quran_add_outside").font(.caption).foregroundStyle(Ui.secondary)
                    Spacer()
                    ForEach([1, 2, 5], id: \.self) { n in
                        Button { add(n) } label: { Text("+" + model.number(n)).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(minWidth: 22, minHeight: 30) }.buttonStyle(.glass)
                    }
                    Menu {
                        Button { add(10) } label: { Text("+" + model.number(10)) }
                        Button { add(20) } label: { Text(t: "quran_add_juz") }
                        Button { pageText = ""; askPage = true } label: { Label(T("quran_set_page"), systemImage: "bookmark") }
                        Button { model.record { $0.undoRead(day) } } label: { Label(T("quran_undo"), systemImage: "arrow.uturn.backward") }.disabled(!canUndo)
                    } label: { Image(systemName: "ellipsis").foregroundStyle(Ui.mint).frame(minWidth: 22, minHeight: 30) }.buttonStyle(.glass).accessibilityLabel(T("quran_add"))
                }
                let week = (0..<7).reduce(0) { $0 + model.worship.pagesToday(day.adding(days: -$1)) }
                HStack {
                    Text(T("quran_week", model.number(week)))
                    Spacer()
                    Text(T("mushaf_hasanat", model.number(s.sources.quran)))
                }.font(.caption).foregroundStyle(Ui.secondary)
                // A plan whose date has passed says so, instead of promising to finish on time.
                if let raw = model.worship.quran.planEnd, let end = CivilDate(iso: raw) {
                    if end >= model.day { Text(t: "plan_adaptive_note").font(.caption2).foregroundStyle(Ui.secondary) }
                    else { Button { showPlan = true } label: { Label(T("plan_passed_ios"), systemImage: "calendar.badge.exclamationmark").font(.caption.weight(.semibold)) }.buttonStyle(.glass) }
                }
            }
        }
    }
    private var canUndo: Bool {
        guard let u = model.worship.quran.undo else { return false }
        return (model.worship.records[model.day.description] ?? []).contains { $0.id == u.id }
    }
    private func add(_ n: Int, sure: Bool = false) {
        if !sure, model.recentMushaf > 0 { outside = n; return }
        let day = model.day
        if model.record({ $0.addPages(n, day) }) { model.khatmaMoment = true }
        Haptic.tap(model.prefs.haptics)
    }
    private func date(_ d: CivilDate) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.timeZone = TimeZone(identifier: "UTC")
        f.setLocalizedDateFormatFromTemplate("dMMMM")
        return NajwaFormat.render(f.string(from: d.utcStart.addingTimeInterval(43_200)), model.prefs.digits)
    }

    private func surahs(_ m: Mushaf) -> some View {
        LazyVStack(spacing: 0) {
            ForEach(m.surahs) { s in
                Button { model.reader = ReaderTarget(page: s.page) } label: {
                    SurahRow(surah: s)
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
                Button { model.reader = ReaderTarget(page: m.page(ofJuz: j)) } label: {
                    Text(model.number(j)).font(.headline).frame(maxWidth: .infinity, minHeight: 54)
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 18, style: .continuous))
                }.buttonStyle(.plain)
            }
        }
    }
    @ViewBuilder private func marks(_ m: Mushaf) -> some View {
        let q = model.worship.quran
        if q.bookmarks.isEmpty && q.highlights.isEmpty && q.verses.isEmpty {
            ContentUnavailableView(T("mushaf_marks_none"), systemImage: "bookmark")
        }
        ForEach(q.bookmarks.sorted { $0.date > $1.date }) { b in
            Button { model.reader = ReaderTarget(page: b.page) } label: {
                GlassCard(radius: 20, padding: 14, interactive: true) {
                    HStack { Image(systemName: "bookmark.fill").foregroundStyle(Madar.coral); Text(m.surah(on: b.page).name).font(.custom(MushafFont.name, size: 20)); Spacer(); Text(model.number(b.page)).foregroundStyle(Ui.secondary) }
                }
            }.buttonStyle(.plain)
            .contextMenu { Button(role: .destructive) { model.record { $0.quran.bookmarks.removeAll { $0.page == b.page } } } label: { Label(T("mushaf_mark_remove"), systemImage: "bookmark.slash") } }
        }
        ForEach(q.verses.sorted().filter { m.verses.indices.contains($0) }, id: \.self) { v in verseRow(m, v, color: nil) }
        ForEach(q.highlights.keys.sorted().filter { m.verses.indices.contains($0) }, id: \.self) { v in verseRow(m, v, color: q.highlights[v]) }
        if !q.khatmaLog.isEmpty {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t: "khatma_log_title").font(.headline)
                    ForEach(Array(q.khatmaLog.enumerated()), id: \.offset) { _, k in
                        HStack { Text(CivilDate(iso: k.date).map { date($0) + " " + NajwaFormat.render(String($0.year), model.prefs.digits) } ?? k.date); Spacer(); if k.days > 0 { Text(model.number(k.days) + " " + T("log_days")).foregroundStyle(Ui.secondary) } }.font(.subheadline)
                    }
                }
            }
        }
    }
    @ViewBuilder private func results(_ m: Mushaf) -> some View {
        // A number: a page, a surah, or surah:verse.
        let digits = NajwaFormat.render(query.trimmingCharacters(in: .whitespaces), .latin, locale: Locale(identifier: "ar")).replacingOccurrences(of: "：", with: ":")
        let pair = digits.split(separator: ":").compactMap { Int($0) }
        if pair.count == 2, (1...114).contains(pair[0]), let i = m.verses.firstIndex(where: { $0.sura == pair[0] && $0.aya == pair[1] }) { verseRow(m, i, color: nil) }
        if pair.count == 1, let n = pair.first {
            if (1...114).contains(n) {
                let s = m.surahs[n - 1]
                Button { model.reader = ReaderTarget(page: s.page) } label: {
                    GlassCard(radius: 20, padding: 14, interactive: true) { SurahRow(surah: s) }
                }.buttonStyle(.plain)
            }
            if (1...604).contains(n) {
                Button { model.reader = ReaderTarget(page: n) } label: {
                    GlassCard(radius: 20, padding: 14, interactive: true) { HStack { Label(T("mushaf_resume", model.number(n)), systemImage: "book"); Spacer() } }
                }.buttonStyle(.plain)
            }
        }
        let names = pair.isEmpty ? m.surahs.filter { $0.matches(query) } : []
        ForEach(names.prefix(6)) { s in
            Button { model.reader = ReaderTarget(page: s.page) } label: {
                GlassCard(radius: 20, padding: 14, interactive: true) { SurahRow(surah: s) }
            }.buttonStyle(.plain)
        }
        // Said only once the search has ended, and never under a surah or a page that was found.
        if !found.isEmpty { Text(T("mushaf_search_count", model.number(found.count) + (found.count >= 200 ? "+" : ""))).font(.footnote).foregroundStyle(Ui.secondary) }
        else if names.isEmpty, searched == query, !reaches(m, pair) { ContentUnavailableView(T("mushaf_search_none"), systemImage: "magnifyingglass") }
        ForEach(found, id: \.self) { verseRow(m, $0, color: nil) }
    }
    /// The digits typed lead to a page, a surah or a verse.
    private func reaches(_ m: Mushaf, _ n: [Int]) -> Bool {
        if n.count == 1 { return (1...604).contains(n[0]) }
        return n.count == 2 && (1...114).contains(n[0]) && (1...m.surahs[n[0] - 1].verses).contains(n[1])
    }
    private func verseRow(_ m: Mushaf, _ index: Int, color: Int?) -> some View {
        let v = m.verses[index], q = model.worship.quran
        let plain = v.text + "\n" + citation(m.surahs[v.sura - 1], v.aya)
        return Button { model.reader = ReaderTarget(page: m.page(ofVerse: index), verse: index) } label: {
            GlassCard(radius: 20, padding: 14, tint: color.flatMap { MushafPageView.marks.indices.contains($0) ? Color(hex: MushafPageView.marks[$0]) : nil }, interactive: true) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(v.text).font(.custom(MushafFont.name, size: 20)).lineLimit(2).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
                    Text("\(m.surahs[v.sura - 1].title) · \(model.number(v.aya))").font(.caption).foregroundStyle(Ui.secondary)
                }
            }
        }.buttonStyle(.plain)
        .contextMenu {
            Button { UIPasteboard.general.string = plain } label: { Label(T("mushaf_copy"), systemImage: "doc.on.doc") }
            ShareLink(item: plain) { Label(T("share_link_ios"), systemImage: "square.and.arrow.up") }
            // Revise it by heart: the page opens with its words covered.
            Button { model.reader = ReaderTarget(page: m.page(ofVerse: index), verse: index, memorise: true) } label: { Label(T("mushaf_memorize"), systemImage: "eye.slash") }
            if color != nil || q.verses.contains(index) {
                Button(role: .destructive) {
                    model.record { s in if color != nil { s.quran.highlights[index] = nil } else { s.quran.verses.remove(index) } }
                } label: { Label(T("mushaf_mark_remove"), systemImage: "bookmark.slash") }
            }
        }
    }
}

extension Mushaf.Surah {
    /// Its name as the person reads it.
    var title: String { Locale.current.language.languageCode?.identifier == "ar" ? name : latin }
}

/// A surah in the index and in the search.
struct SurahRow: View {
    @EnvironmentObject private var model: AppModel
    let surah: Mushaf.Surah
    var body: some View {
        let arabic = Locale.current.language.languageCode?.identifier == "ar"
        HStack(spacing: 14) {
            ZStack {
                Image(systemName: "seal").font(.system(size: 34, weight: .ultraLight)).foregroundStyle(Ui.mint)
                Text(model.number(surah.number)).font(.caption2.weight(.semibold))
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(surah.title).font(arabic ? .custom(MushafFont.name, size: 21) : .headline)
                Text(T(surah.meccan ? "mushaf_meccan" : "mushaf_medinan") + " · " + model.number(surah.verses)).font(.caption).foregroundStyle(Ui.secondary)
            }
            Spacer()
            Text(model.number(surah.page)).font(.subheadline.monospacedDigit()).foregroundStyle(Ui.secondary)
        }
    }
}

/// The khatma plan.
struct PlanSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            PlanForm(done: { dismiss() })
                .navigationTitle(T("mushaf_plan_title")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
        }
    }
}

struct PlanForm: View {
    @EnvironmentObject private var model: AppModel
    var done: () -> Void = {}
    var body: some View {
        let left = max(Mushaf.pages - model.worship.quran.page, 1)
        Form {
            Section {
                ForEach([7, 10, 15, 20, 30, 60], id: \.self) { d in
                    let on = model.worship.quran.planEnd != nil && model.worship.finishDate(model.day).epochDay - model.day.epochDay + 1 == d
                    Button { let day = model.day; model.record { $0.setPlan(days: d, from: day) }; done() } label: {
                        HStack { Text(T("mushaf_plan_\(d)")); if on { Image(systemName: "checkmark").foregroundStyle(Ui.mint) }; Spacer(); Text(T("plan_pages_ios", model.number(max((left + d - 1) / d, 1)))).foregroundStyle(Ui.secondary) }
                    }.foregroundStyle(.primary).accessibilityAddTraits(on ? .isSelected : [])
                }
            } header: { Text(t: "mushaf_plan_intro") } footer: { Text(t: "plan_adaptive_note") }
            Section {
                Stepper(value: Binding(get: { model.worship.goal(model.day) }, set: { v in model.record { $0.setGoal(v) } }), in: 1...120) {
                    Text(T("mushaf_plan_pages", model.number(model.worship.goal(model.day))))
                }
            }
        }
    }
}

/// The reader: full pages turned like a book, glass controls that step aside, or the enlarged text that reflows.
struct MushafReader: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var page: Int?
    @State private var chrome = true
    @State private var showStyle = false
    @State private var verse: VerseTarget?
    @State private var entered = Date()
    @State private var left: Date?
    /// Words are hidden and come back one by one.
    @State private var memorise = false
    @State private var flash: Int?
    @State private var toast: Int?
    /// The day's portion just completed, said for a moment.
    @State private var wirdDone = false
    /// The size while two fingers are on the page.
    @GestureState private var pinch: CGFloat?
    private var zoom: Double? { pinch.map { p in (min(max(model.prefs.mushafScale * Double(p), 0.7), 2.8) * 20).rounded() / 20 } }
    @Environment(\.scenePhase) private var phase
    let start: Int
    var target: Int?

    struct VerseTarget: Identifiable { let id: Int }

    init(start: Int, verse: Int? = nil, memorise: Bool = false) { self.start = start; target = verse; _page = State(initialValue: start); _memorise = State(initialValue: memorise) }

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
                .scrollDisabled(pinch != nil)
                .environment(\.layoutDirection, .rightToLeft)
                .ignoresSafeArea(edges: .bottom)
            }
        }
        .overlay(alignment: .top) { if chrome { topBar.environment(\.colorScheme, palette.dark ? .dark : .light) } }
        .overlay(alignment: .bottom) { if chrome { bottomBar.environment(\.colorScheme, palette.dark ? .dark : .light) } }
        .statusBarHidden(!chrome)
        .persistentSystemOverlays(chrome ? .automatic : .hidden)
        .animation(.snappy, value: chrome)
        // Two fingers: from the page to large text that flows, larger and smaller, and back to the page.
        .simultaneousGesture(MagnifyGesture(minimumScaleDelta: 0.04)
            .updating($pinch) { g, state, _ in if model.prefs.mushafFlow { state = g.magnification } }
            .onEnded { g in
                if !model.prefs.mushafFlow { if g.magnification > 1.12 { withAnimation(.snappy) { model.prefs.mushafFlow = true }; Haptic.tap(model.prefs.haptics) } }
                else {
                    let z = (min(max(model.prefs.mushafScale * Double(g.magnification), 0.7), 2.8) * 20).rounded() / 20
                    if z < 0.8 { withAnimation(.snappy) { model.prefs.mushafFlow = false; model.prefs.mushafScale = 1 }; Haptic.tap(model.prefs.haptics) } else { model.prefs.mushafScale = z }
                }
            })
        .onChange(of: model.prefs.mushafAwake) { _, on in UIApplication.shared.isIdleTimerDisabled = on }
        .onChange(of: page) { old, new in turned(from: old, to: new) }
        .onChange(of: model.prefs.mushafFlow) { _, flow in if flow { memorise = false } }
        .onAppear {
            model.record { $0.quran.viewed = current }
            entered = Date()
            model.reading = true
            UIApplication.shared.isIdleTimerDisabled = model.prefs.mushafAwake
            // A verse reached by search shows itself for a moment.
            if let target { flash = target; Task { try? await Task.sleep(for: .seconds(3.5)); flash = nil } }
        }
        .onDisappear { model.reading = false; UIApplication.shared.isIdleTimerDisabled = false }
        // Time away from the page is not reading.
        .onChange(of: phase) { _, p in
            if p == .active { if let l = left { entered = entered.addingTimeInterval(Date().timeIntervalSince(l)); left = nil } } else if left == nil { left = Date() }
        }
        .sheet(isPresented: $model.khatmaMoment) { KhatmaMomentView() }
        .overlay(alignment: .bottom) {
            if let p = toast {
                HStack(spacing: 12) {
                    Label(T("mushaf_auto_recorded", model.number(p)), systemImage: "checkmark.circle.fill").font(.footnote.weight(.medium))
                    Button(T("undo")) { let d = model.day; model.record { $0.undoRead(page: p, d) }; toast = nil }.font(.footnote.weight(.bold))
                }
                .padding(.horizontal, 18).padding(.vertical, 12).glassEffect(.regular, in: .capsule).padding(.bottom, chrome ? 86 : 24)
                .transition(still ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: toast)
        .overlay(alignment: .top) {
            if wirdDone {
                Label(T("day_wird_done"), systemImage: "checkmark.seal.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Madar.gold)
                    .padding(.horizontal, 18).padding(.vertical, 12).glassEffect(.regular, in: .capsule).padding(.top, chrome ? 64 : 20)
                    .transition(still ? AnyTransition.opacity : AnyTransition.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: wirdDone)
        .onChange(of: model.summary.pages) { old, new in
            let goal = model.summary.goal
            guard old < goal, new >= goal else { return }
            Haptic.done(model.prefs.haptics)
            UIAccessibility.post(notification: .announcement, argument: T("day_wird_done"))
            wirdDone = true
            Task { try? await Task.sleep(for: .seconds(3)); wirdDone = false }
        }
        .sheet(isPresented: $showStyle) { ReadingStyleSheet().presentationDetents([.medium, .large]).presentationBackgroundInteraction(.enabled(upThrough: .medium)) }
        .sheet(item: $verse) { v in VerseSheet(index: v.id) }
    }

    /// One sheet at a time.
    private func openVerse(_ i: Int) {
        guard showStyle else { verse = VerseTarget(id: i); return }
        showStyle = false
        Task { try? await Task.sleep(for: .milliseconds(500)); verse = VerseTarget(id: i) }
    }
    private func resize(_ by: Double) {
        withAnimation(.snappy) { model.prefs.mushafScale = min(max(model.prefs.mushafScale + by, 0.8), 2.8) }
        Haptic.tap(model.prefs.haptics)
    }
    /// A page counts as read when it was open long enough before turning to the next one.
    private func turned(from old: Int?, to new: Int?) {
        if model.prefs.autoRecord, let old, let new, new == old + 1, Date().timeIntervalSince(entered) >= Double(model.prefs.readDwell), !model.worship.readPages(model.day).contains(old) {
            model.readPage(old)
            Haptic.tap(model.prefs.haptics)
            toast = old
            UIAccessibility.post(notification: .announcement, argument: T("mushaf_auto_recorded", model.number(old)))
            Task { try? await Task.sleep(for: .seconds(4)); if toast == old { toast = nil } }
        }
        entered = Date()
        if let new { model.record { $0.quran.viewed = new } }
    }

    @ViewBuilder private func pageView(_ m: Mushaf, _ p: Int) -> some View {
        if model.prefs.mushafFlow {
            MushafFlow(mushaf: m, page: p, size: 24 * (zoom ?? model.prefs.mushafScale), palette: palette, tajweed: model.prefs.tajweed, highlights: model.worship.quran.highlights, ribbons: model.worship.quran.verses, selected: verse?.id ?? flash, spacing: model.prefs.mushafSpacing, target: flash, onTap: { chrome.toggle() }, onVerse: { openVerse($0) })
                .frame(maxWidth: 820)
                .padding(.top, 54)
        } else {
            // Sideways on iPad the column is no wider than its lines can fill.
            GeometryReader { g in VStack(spacing: 6) {
                HStack {
                    Text(m.surahs.filter { s in m.page(p).contains { $0.sura == s.number } }.map(\.name).joined(separator: " · ")).font(.custom(MushafFont.name, size: 15)).lineLimit(1)
                    Spacer()
                    Text(T("juz_ios", model.number(m.juz(of: p)))).font(.caption)
                }
                .foregroundStyle(Color(palette.muted)).padding(.horizontal, 6)
                MushafPageCanvas(mushaf: m, page: p, palette: palette, tajweed: model.prefs.tajweed, highlights: model.worship.quran.highlights, ribbons: model.worship.quran.verses, selected: verse?.id ?? flash, memorise: memorise, byVerse: model.prefs.memoriseByVerse,
                                 onVerse: { openVerse($0) }, onTap: { chrome.toggle() })
                Text(model.number(p)).font(.caption).foregroundStyle(Color(palette.muted))
            }
            .padding(.horizontal, 16).padding(.top, 58).padding(.bottom, 92)
            .frame(maxWidth: min(640, max((g.size.height - 200) * 0.83 + 32, 320)))
            .frame(maxWidth: .infinity) }
        }
    }

    private var topBar: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 10) {
                Button { dismiss() } label: { Image(systemName: "xmark").foregroundStyle(Ui.mint).frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("common_close"))
                Spacer()
                Button { withAnimation(.snappy) { model.prefs.mushafFlow.toggle() } } label: { Image(systemName: model.prefs.mushafFlow ? "book.pages" : "text.magnifyingglass").foregroundStyle(Ui.mint).frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T(model.prefs.mushafFlow ? "mushaf_view_page" : "mushaf_reflow"))
                if model.prefs.mushafFlow {
                    Button { resize(-0.15) } label: { Image(systemName: "textformat.size.smaller").foregroundStyle(Ui.mint).frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("adhkar_smaller"))
                    Button { resize(0.15) } label: { Image(systemName: "textformat.size.larger").foregroundStyle(Ui.mint).frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("adhkar_larger"))
                }
                if !model.prefs.mushafFlow {
                    Button { memorise.toggle(); Haptic.tap(model.prefs.haptics) } label: { Image(systemName: memorise ? "eye.slash.fill" : "eye").frame(width: 26, height: 26).foregroundStyle(memorise ? Madar.deepAccent(.iqama) : Ui.mint) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("mushaf_memorize")).accessibilityAddTraits(memorise ? .isSelected : [])
                }
                let marked = model.worship.quran.bookmarks.contains { $0.page == current }
                Button {
                    let p = current
                    model.record { s in
                        if marked { s.quran.bookmarks.removeAll { $0.page == p } } else { s.quran.bookmarks.append(.init(page: p, date: Date())) }
                    }
                    Haptic.tap(model.prefs.haptics)
                } label: { Image(systemName: marked ? "bookmark.fill" : "bookmark").frame(width: 26, height: 26).foregroundStyle(marked ? Madar.deepAccent(.soon) : Ui.mint) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("mushaf_mark_add")).accessibilityAddTraits(marked ? .isSelected : [])
                Button { showStyle = true } label: { Image(systemName: "textformat.size").foregroundStyle(Ui.mint).frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("reading_appearance"))
            }
        }
        .padding(.horizontal, 16).padding(.top, 4)
        .transition(still ? AnyTransition.opacity : AnyTransition.move(edge: .top).combined(with: .opacity))
    }

    /// How to use the hidden words, or when this page comes back once it was reviewed today.
    private var memoNote: String {
        guard let memo = model.worship.quran.memo[current], memo.last == model.day.description, let due = CivilDate(iso: memo.due) else { return T("mushaf_memorize_help") }
        return T("memo_next_ios", NajwaFormat.weekdayDate(due.utcStart.addingTimeInterval(43_200), zone: TimeZone(identifier: "UTC")!, digits: model.prefs.digits))
    }
    private var bottomBar: some View {
        let day = model.day, read = model.worship.readPages(day).contains(current), s = model.summary
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                Text(memorise ? memoNote : T("quran_today", model.number(s.pages), model.number(s.goal))).font(.caption.weight(.medium)).lineLimit(memorise ? 2 : 1).minimumScaleFactor(0.7)
                ProgressView(value: min(Double(s.pages) / Double(max(s.goal, 1)), 1)).tint(Madar.green)
            }
            // The page's reading time: when the ring is full, turning the page records it.
            if model.prefs.autoRecord && !read && !memorise && current < Mushaf.pages {
                TimelineView(.periodic(from: entered, by: 1)) { c in
                    Ring(value: min(max(c.date.timeIntervalSince(entered), 0) / Double(max(model.prefs.readDwell, 1)), 1), color: Madar.green, width: 3)
                }.frame(width: 22, height: 22).accessibilityHidden(true)
            }
            if memorise {
                let p = current
                Button { model.record { $0.reviewed(p, day, well: false) }; Haptic.tap(model.prefs.haptics) } label: { Text(t: "memo_again_ios").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint) }.buttonStyle(.glass)
                Button { model.record { $0.reviewed(p, day, well: true) }; Haptic.done(model.prefs.haptics) } label: { Text(t: "memo_well_ios").font(.subheadline.weight(.semibold)) }.prominent()
            } else {
            Button {
                if read { let p = current; model.record { $0.undoRead(page: p, day) } } else { model.readPage(current); Haptic.done(model.prefs.haptics) }
            } label: {
                Label(read ? T("mushaf_read_today") : T("mushaf_record"), systemImage: read ? "checkmark.seal.fill" : "checkmark").font(.subheadline.weight(.semibold))
            }
            .prominent(read ? Color(hex: 0x9A6A20) : Ui.solid)
            }
        }
        .padding(.leading, 20).padding(.trailing, 10).padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 16).padding(.bottom, 6)
        .frame(maxWidth: 640)
        .transition(still ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity))
    }
}

/// Where a verse is, as it is cited: [الكهف: ١١٠], or Al-Kahf 18:110 in other languages.
func citation(_ s: Mushaf.Surah, _ aya: Int) -> String {
    let ar = "[" + s.name + ": " + Mushaf.arabicDigits(aya) + "]"
    return Locale.current.language.languageCode?.identifier == "ar" ? ar : ar + " · " + s.latin + " \(s.number):\(aya)"
}

/// Copy, share, highlight a verse.
struct VerseSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let index: Int
    @State private var rendered: UIImage?
    var body: some View {
        if let m = model.mushaf, m.verses.indices.contains(index) {
            let v = m.verses[index], name = m.surahs[v.sura - 1].name
            let plain = v.text + "\n" + citation(m.surahs[v.sura - 1], v.aya)
            VStack(spacing: 18) {
                ScrollView {
                    Text(v.text + " " + MushafPageLayout.verseMark(v.aya)).font(.custom(MushafFont.name, size: 25)).lineSpacing(10).multilineTextAlignment(.center)
                        .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity)
                    Text(name).font(.caption).foregroundStyle(Ui.secondary).padding(.top, 4)
                }
                HStack(spacing: 14) {
                    let kept = model.worship.quran.verses.contains(index)
                    Button { model.record { if kept { $0.quran.verses.remove(index) } else { $0.quran.verses.insert(index) } }; Haptic.tap(model.prefs.haptics); dismiss() } label: {
                        Image(systemName: kept ? "bookmark.fill" : "bookmark").font(.title3).foregroundStyle(Madar.deepAccent(.soon)).frame(width: 44, height: 44)
                    }.buttonStyle(.plain).accessibilityLabel(T(kept ? "mushaf_mark_remove" : "mushaf_mark_add"))
                    ForEach(MushafPageView.marks.indices, id: \.self) { i in
                        let on = model.worship.quran.highlights[index] == i
                        Button { model.record { $0.quran.highlights[index] = on ? nil : i }; Haptic.tap(model.prefs.haptics); dismiss() } label: {
                            Circle().fill(Color(hex: MushafPageView.marks[i])).frame(width: 34, height: 34).overlay { if on { Image(systemName: "xmark").font(.caption.bold()).foregroundStyle(.white) } }
                        }.buttonStyle(.plain).accessibilityLabel(T("mushaf_highlight") + " " + model.number(i + 1)).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                // In a row when they fit, one under another on a narrow phone or with larger text.
                ViewThatFits {
                    HStack(spacing: 12) { verseActions(plain) }
                    VStack(spacing: 10) { verseActions(plain) }
                }
                .font(.subheadline)
            }
            .padding(22)
            .task { rendered = card(v, name) }
            .presentationDetents([.medium, .large])
        }
    }
    @ViewBuilder private func verseActions(_ plain: String) -> some View {
        Button { UIPasteboard.general.string = plain; dismiss() } label: { Label(T("mushaf_copy"), systemImage: "doc.on.doc").foregroundStyle(Ui.mint) }.buttonStyle(.glass)
        ShareLink(item: plain) { Label(T("share_link_ios"), systemImage: "square.and.arrow.up").foregroundStyle(Ui.mint) }.buttonStyle(.glass)
        if let image = rendered { ShareImage(image: image) { Label(T("mushaf_share_image"), systemImage: "photo") }.prominent() }
    }
    /// A calm card with the verse, to share as an image.
    @MainActor private func card(_ v: Mushaf.Verse, _ name: String) -> UIImage? {
        let view = VStack(spacing: 26) {
            NajwaMark().fill(Madar.mint).frame(width: 34, height: 40)
            Text(v.text + " " + MushafPageLayout.verseMark(v.aya)).font(.custom(MushafFont.name, size: v.text.count > 260 ? 30 : 42)).lineSpacing(16).multilineTextAlignment(.center).foregroundStyle(Madar.ivory)
                .environment(\.layoutDirection, .rightToLeft)
            Text(name).font(.custom(MushafFont.name, size: 24)).foregroundStyle(Madar.gold)
        }
        .padding(60).frame(width: 1080 / 1.5).background(Madar.heroGradient)
        let r = ImageRenderer(content: view)
        r.scale = 1.5
        return r.uiImage
    }
}

/// Everything about reading, with a live sample: colours, sizes, tajweed, recording and memorising.
struct ReadingStyleSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        let palette = ReadingPalette.resolve(model.prefs, scheme)
        Form {
            Section { sample(palette).listRowInsets(EdgeInsets()).listRowBackground(Color(palette.page)) } header: { Text(t: "widget_preview_ios") }
            Section {
                Picker(T("reading_appearance"), selection: $model.prefs.readingMode) {
                    Text(t: "theme.system").tag(ReadingMode.system)
                    Text(t: "reading_mode_paper").tag(ReadingMode.paper)
                    Text(t: "reading_mode_night").tag(ReadingMode.night)
                    Text(t: "reading_mode_custom").tag(ReadingMode.custom)
                }.pickerStyle(.segmented)
                if model.prefs.readingMode == .custom {
                    swatches("reading_background", ReadingPalette.pages, $model.prefs.readingBackground)
                    swatches("reading_text_colour", ReadingPalette.inks, $model.prefs.readingText)
                    if UIColor.contrast(palette.page, palette.ink) < 4.5 { Label(T("reading_low_contrast"), systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Ui.amber) }
                }
            } header: { Text(t: "reading_colors_title") }
            Section {
                Picker(T("mushaf_view"), selection: $model.prefs.mushafFlow) {
                    Text(t: "mushaf_view_page").tag(false)
                    Text(t: "mushaf_reflow").tag(true)
                }.pickerStyle(.segmented)
                if !model.prefs.mushafFlow { Text(t: "mushaf_size_flow_ios").font(.footnote).foregroundStyle(Ui.secondary) }
                VStack(alignment: .leading) {
                    LabeledContent(T("mushaf_text_size"), value: NajwaFormat.render("\(Int((model.prefs.mushafScale * 100).rounded()))%", model.prefs.digits))
                    HStack { Image(systemName: "textformat.size.smaller"); Slider(value: $model.prefs.mushafScale, in: 0.8...2.8, step: 0.05).accessibilityIdentifier("reading.size"); Image(systemName: "textformat.size.larger") }
                }.disabled(!model.prefs.mushafFlow)
                VStack(alignment: .leading) {
                    Text(t: "line_spacing_ios")
                    HStack { Image(systemName: "arrow.down.and.line.horizontal.and.arrow.up"); Slider(value: $model.prefs.mushafSpacing, in: 0.4...2.4, step: 0.1); Image(systemName: "arrow.up.and.line.horizontal.and.arrow.down") }
                }.disabled(!model.prefs.mushafFlow)
            } header: { Text(t: "mushaf_view") } footer: { Text(t: "mushaf_zoom_help_ios") }
            Section {
                Toggle(T("tajweed_title"), isOn: $model.prefs.tajweed)
                if model.prefs.tajweed {
                    ForEach(Tajweed.Rule.allCases, id: \.self) { r in
                        Toggle(isOn: Binding(get: { !model.prefs.tajweedOff.contains(r.rawValue) }, set: { on in if on { model.prefs.tajweedOff.remove(r.rawValue) } else { model.prefs.tajweedOff.insert(r.rawValue) } })) {
                            HStack { Circle().fill(Color(palette.color(r))).frame(width: 12, height: 12); Text(T("tajweed_" + r.rawValue)).font(.subheadline) }
                        }
                    }
                }
            } header: { Text(t: "tajweed_title") } footer: { Text(t: "tajweed_note") }
            Section {
                Toggle(T("mushaf_auto_title"), isOn: $model.prefs.autoRecord)
                if model.prefs.autoRecord { Picker(T("read_dwell_ios"), selection: $model.prefs.readDwell) { ForEach([5, 10, 20, 30, 45, 60], id: \.self) { Text(T("seconds_ios", model.number($0))).tag($0) } } }
                Toggle(T("tasbeeh_keep_awake"), isOn: $model.prefs.mushafAwake)
            } header: { Text(t: "mushaf_auto_title") } footer: { Text(T("mushaf_auto_text_ios", model.number(model.prefs.readDwell))) }
            Section {
                Picker(T("memorise_by_ios"), selection: $model.prefs.memoriseByVerse) {
                    Text(t: "memorise_word_ios").tag(false)
                    Text(t: "memorise_verse_ios").tag(true)
                }.pickerStyle(.segmented)
            } header: { Text(t: "mushaf_memorize") } footer: { Text(t: "mushaf_memorize_help") }
        }
    }
    /// The first verses in the chosen colours, size and rules.
    @ViewBuilder private func sample(_ palette: ReadingPalette) -> some View {
        if let m = model.mushaf {
            MushafFlow(mushaf: m, page: 1, size: 24 * model.prefs.mushafScale, palette: palette, tajweed: model.prefs.tajweed, spacing: model.prefs.mushafSpacing, edges: UIEdgeInsets(top: 12, left: 14, bottom: 14, right: 14))
                .background(Color(palette.page)).frame(height: 190)
        } else { ProgressView().frame(maxWidth: .infinity, minHeight: 120) }
    }
    private func swatches(_ key: String, _ values: [UInt32], _ selection: Binding<UInt32>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ColorPicker(selection: Binding(get: { Color(hex: selection.wrappedValue) }, set: { selection.wrappedValue = UIColor($0).hexValue }), supportsOpacity: false) { Text(t: key).font(.subheadline) }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(values, id: \.self) { v in
                        Circle().fill(Color(hex: v)).frame(width: 34, height: 34)
                            .overlay { Circle().strokeBorder(selection.wrappedValue == v ? Ui.fill : Color.primary.opacity(0.18), lineWidth: selection.wrappedValue == v ? 3 : 1) }
                            .onTapGesture { selection.wrappedValue = v }
                            .accessibilityElement().accessibilityLabel(T(key) + " " + model.number((values.firstIndex(of: v) ?? 0) + 1)).accessibilityAddTraits(selection.wrappedValue == v ? [.isButton, .isSelected] : .isButton)
                    }
                }.padding(.vertical, 2)
            }
        }
    }
}

extension UIColor {
    var hexValue: UInt32 {
        let (r, g, b) = rgb
        func c(_ v: CGFloat) -> UInt32 { UInt32(min(max(v, 0), 1) * 255 + 0.5) }
        return c(r) << 16 | c(g) << 8 | c(b)
    }
}
