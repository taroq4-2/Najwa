import SwiftUI
import NajwaCore

struct ReaderTarget: Identifiable {
    let page: Int
    var verse: Int?
    var memorise = false
    /// Read for a shared khatma.
    var family: String?
    /// Opened to look a verse up, from the challenge: the place of reading stays where it was.
    var look = false
    let id = UUID()
}

/// The mushaf tab: where you stopped, the surahs at hand, the day's portion, shared khatmas and the index.
struct MushafHub: View {
    @EnvironmentObject private var model: AppModel
    @StateObject private var search = MushafSearch()
    @State private var showPlan = false
    @State private var showReading = false
    @State private var askPage = false
    /// A memorised page whose review record is about to go.
    @State private var doomed: Int?
    @State private var pageText = ""
    /// Pages to add by hand, waiting for a yes.
    @State private var outside: Int?
    /// The part of the Quran tab in view: the khatma, the surahs, the juz or the marks; kept between visits.
    @AppStorage("quran.part") private var partRaw = QuranPart.khatma.rawValue
    private var part: QuranPart { QuranPart(rawValue: partRaw) ?? .khatma }

    var body: some View {
        NavigationStack {
            Group {
                if let m = model.mushaf { content(m) } else { ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity) }
            }
            .background { BrandBackground() }
            .navigationTitle(T("tab_mushaf"))
            .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always), prompt: T("mushaf_search_all_ios"))
            .onChange(of: search.query) { _, _ in search.run(model.mushaf) }
            .toolbar {
                // Every Quran setting on one page.
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { QuranSettingsView() } label: { Image(systemName: "gearshape") }.accessibilityLabel(T("qs20_title")).accessibilityIdentifier("quran.settings")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { showPlan = true } label: { Label(T("mushaf_plan_title"), systemImage: "target") }
                        Button { showReading = true } label: { Label(T("quran_settings_ios"), systemImage: "paintpalette") }
                    } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel(T("mushaf_settings"))
                }
            }
            // Opened here, so Back returns to the mushaf.
            .navigationDestination(isPresented: $showReading) { ReadingStyleSheet().readableForm().navigationTitle(T("quran_settings_ios")) }
            .sheet(isPresented: $showPlan) { PlanSheet().presentationDetents([.medium, .large]) }
            .alert(T("quran_set_page_title"), isPresented: $askPage) {
                TextField(T("quran_page_label"), text: $pageText).keyboardType(.numberPad).keypadDone()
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
        // Asked to go elsewhere from a widget or an alert: this sheet steps aside.
        .onChange(of: model.arrivals) { _, _ in showPlan = false }
        .onAppear(perform: openRequested)
        .onChange(of: model.openPage) { _, _ in openRequested() }
        .onChange(of: model.mushaf == nil) { _, _ in openRequested() }
    }

    private func openRequested() {
        guard model.mushaf != nil, let p = model.openPage else { return }
        model.openPage = nil
        model.reader = ReaderTarget(page: p)
    }
    private var khatmaPage: Int { min(model.worship.quran.page + 1, 604) }
    private var lastPage: Int { model.worship.quran.resume }

    /// An iPad turned: what you are reading on one side, the index on the other.
    @State private var wide = false
    private func content(_ m: Mushaf) -> some View {
        ScrollView {
            LazyVStack(spacing: 16) {
                if wide && search.query.isEmpty {
                    // An iPad turned: the khatma on one side, the index on the other.
                    HStack(alignment: .top, spacing: 22) {
                        VStack(spacing: 16) { khatma(m) }.frame(maxWidth: .infinity)
                        LazyVStack(spacing: 16) {
                            partPicker(QuranPart.allCases.filter { $0 != .khatma })
                            if part == .surahs || part == .khatma { atHand(m) }
                            if part == .hifz { HifzPart() }
                            else { MushafIndex(mushaf: m, search: search, part: part == .khatma ? .surahs : part) { model.reader = $0 } }
                        }.frame(maxWidth: .infinity)
                    }
                } else if !search.query.isEmpty {
                    MushafIndex(mushaf: m, search: search) { model.reader = $0 }
                } else {
                    partPicker(QuranPart.allCases)
                    // From any part, one tap back to the page left open.
                    if part != .khatma { resume(m) }
                    switch part {
                    case .khatma: khatma(m)
                    case .hifz: HifzPart()
                    case .surahs: atHand(m); MushafIndex(mushaf: m, search: search, part: .surahs) { model.reader = $0 }
                    case .juz, .marks: MushafIndex(mushaf: m, search: search, part: part) { model.reader = $0 }
                    }
                }
                if search.query.isEmpty { Text(t: "mushaf_source").font(.caption).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).padding(.top, 6) }
            }
            .padding(.horizontal, 18).padding(.bottom, 30)
            .frame(maxWidth: wide && search.query.isEmpty ? 1_120 : 720).frame(maxWidth: .infinity)
        }
        .onGeometryChange(for: Bool.self) { $0.size.width >= 900 } action: { wide = $0 }
        .task { await QuizLinks.shared.load(m) }
    }
    /// Four plain choices, in place of one long page.
    private func partPicker(_ parts: [QuranPart]) -> some View {
        Picker("", selection: Binding(get: { parts.contains(part) ? part : parts[0] }, set: { partRaw = $0.rawValue })) {
            ForEach(parts, id: \.self) { Text(t: $0.title).tag($0) }
        }
        .pickerStyle(.segmented).labelsHidden().accessibilityIdentifier("quran.parts")
    }
    @ViewBuilder private func khatma(_ m: Mushaf) -> some View {
        hero(m)
        let done = (1...30).last { Mushaf.juzPages($0).upperBound <= model.worship.quran.page } ?? 0
        if done > 0, done < 30, model.worship.quran.page - Mushaf.juzPages(done).upperBound < 3 {
            // The juz just finished, for a moment of joy and whoever wants to tell it.
            HStack(spacing: 12) {
                Image(systemName: "sparkles").foregroundStyle(Ui.goldInk)
                Text(T("juz_done_ios", model.number(done))).font(.subheadline.weight(.semibold))
                Spacer(minLength: 4)
                ShareLink(item: T("juz_done_share_ios", model.number(done))) { Image(systemName: "square.and.arrow.up").foregroundStyle(Ui.mint).frame(width: 44, height: 44).contentShape(Rectangle()) }.accessibilityLabel(T("share_link_ios"))
            }
            .padding(.leading, 16).padding(.trailing, 6).glassEffect(.regular.tint(Madar.gold.opacity(0.14)), in: .rect(cornerRadius: 22, style: .continuous))
        }
        JuzMap(mushaf: m) { model.reader = ReaderTarget(page: m.page(ofJuz: $0)) }
        wird
        PonderCard(mushaf: m)
        RewardCard(mushaf: m)
        family
        if !model.worship.quran.memo.isEmpty { reviews(m) }
    }

    private func resume(_ m: Mushaf) -> some View {
        Button { model.reader = ReaderTarget(page: lastPage) } label: {
            let place = m.surah(on: lastPage).title + " · " + model.number(lastPage)
            HStack(spacing: 10) {
                Image(systemName: "book.fill").foregroundStyle(Ui.mint)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        Text(t: "mushaf_resume_ios").font(.subheadline.weight(.semibold))
                        Spacer(minLength: 4)
                        Text(place).font(.subheadline).foregroundStyle(Ui.secondary)
                    }.lineLimit(1)
                    // Large text: the place goes under its title.
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "mushaf_resume_ios").font(.subheadline.weight(.semibold))
                        Text(place).font(.subheadline).foregroundStyle(Ui.secondary)
                    }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                }
                Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(Ui.secondary)
            }
            .padding(.horizontal, 16).padding(.vertical, 13).contentShape(Rectangle())
            .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22, style: .continuous))
        }.buttonStyle(.plain).accessibilityIdentifier("quran.resume")
    }
    /// Where you stopped, and the way back to it.
    private func hero(_ m: Mushaf) -> some View {
        let q = model.worship.quran
        return GlassCard(radius: 30, tint: Madar.green) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(t: "mushaf_stopped_ios").font(.caption.weight(.semibold)).foregroundStyle(Ui.mint)
                        Text(m.surah(on: lastPage).name).font(.custom(MushafFont.name, size: 32)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(T("q19_page_juz_hizb_ios", model.number(lastPage), model.number(m.juz(of: lastPage)), model.number(m.hizb(of: lastPage)))).font(.subheadline).foregroundStyle(Ui.secondary)
                    }
                    Spacer(minLength: 0)
                    ZStack {
                        Ring(value: Double(q.page) / 604, color: Madar.green, width: 8)
                        VStack(spacing: 0) {
                            Text(model.number(q.page * 100 / 604) + NajwaFormat.render("%", model.prefs.digits)).font(.headline)
                            Text(t: "quran_of_khatma").font(.caption2).foregroundStyle(Ui.secondary).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 10)
                        }
                    }.frame(width: 82, height: 82).dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityElement(children: .combine)
                }
                // What is left of the khatma, at a glance.
                HStack(spacing: 8) {
                    fact(model.number(604 - q.page), "q19_stat_pages_left_ios")
                    fact(model.number(30 - m.juzDone(q.page)), "q19_stat_juz_left_ios")
                    fact(date(model.worship.finishDate(model.day)), "q19_stat_finish_ios")
                }
                Button { model.reader = ReaderTarget(page: lastPage) } label: {
                    Label(T("mushaf_continue"), systemImage: "book.fill").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }.prominent()
                if q.page > 0 && lastPage != khatmaPage {
                    Button { model.reader = ReaderTarget(page: khatmaPage) } label: {
                        Label(T("mushaf_to_khatma_ios", model.number(khatmaPage)), systemImage: "bookmark.fill").font(.subheadline.weight(.medium)).foregroundStyle(Ui.mint).frame(maxWidth: .infinity).padding(.vertical, 3)
                    }.buttonStyle(.glass)
                }
            }
        }
    }

    private func fact(_ value: String, _ key: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            Text(t: key).font(.caption2).foregroundStyle(Ui.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 9)
        .background(Madar.green.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// The surahs kept at hand, then those opened last.
    @ViewBuilder private func atHand(_ m: Mushaf) -> some View {
        let q = model.worship.quran, list = (q.pinned + q.recent.filter { !q.pinned.contains($0) }).filter { (1...114).contains($0) }
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(t: "mushaf_at_hand_ios").font(.headline)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) { ForEach(list, id: \.self) { n in chip(m.surahs[n - 1], pinned: q.pinned.contains(n)) } }.padding(.vertical, 2)
                }
                .scrollClipDisabled()
                if q.pinned.isEmpty { Text(t: "mushaf_pin_hint_ios").font(.caption).foregroundStyle(Ui.secondary) }
            }
        }
    }
    private func chip(_ s: Mushaf.Surah, pinned: Bool) -> some View {
        Button { model.record { $0.quran.opened(s.number) }; model.reader = ReaderTarget(page: s.page, verse: model.mushaf?.verses.firstIndex { $0.sura == s.number }) } label: {
            HStack(spacing: 6) {
                Image(systemName: pinned ? "pin.fill" : "clock").font(.caption2).foregroundStyle(pinned ? Ui.amber : Ui.secondary)
                Text(s.title).font(.subheadline.weight(.medium)).foregroundStyle(Ui.text)
            }
            .padding(.horizontal, 14).frame(minHeight: 44).glassEffect(.regular.interactive(), in: .capsule)
        }
        .buttonStyle(.plain)
        .contextMenu { PinButton(surah: s.number); QuizSurahButton(surah: s.number) }
    }

    /// Shared khatmas: this phone's share, or the way to begin one.
    @ViewBuilder private var family: some View {
        let list = model.worship.families
        if list.isEmpty {
            NavigationLink { FamilyListView() } label: {
                GlassCard(radius: 22, padding: 14, interactive: true) {
                    HStack(spacing: 12) {
                        IconBadge(symbol: "person.2.fill", color: Color(hex: 0x9A6A20), size: 36)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t: "family_title_ios").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                            Text(t: "family_intro_short_ios").font(.caption).foregroundStyle(Ui.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary)
                    }.multilineTextAlignment(.leading)
                }
            }.buttonStyle(.plain).accessibilityIdentifier("family.start")
        } else {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(t: "family_title_ios").font(.headline)
                    Spacer()
                    NavigationLink { FamilyListView() } label: { Text(t: "family_all_ios").font(.subheadline).foregroundStyle(Ui.mint).frame(minHeight: 44) }
                }
                ForEach(list.prefix(2)) { k in NavigationLink { FamilyView(id: k.id) } label: { FamilyRow(khatma: k) }.buttonStyle(.plain) }
            }
        }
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
                NavigationLink { MemoPagesView(mushaf: m) } label: { MemoAllRow(count: all) }.buttonStyle(.plain).accessibilityIdentifier("memo.all")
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
                    .contextMenu { Button(role: .destructive) { doomed = p } label: { Label(T("memo_remove_ios"), systemImage: "trash") } }
                    .confirmationDialog(T("memo_remove_ios"), isPresented: Binding(get: { doomed == p }, set: { if !$0 { doomed = nil } }), titleVisibility: .visible) {
                        Button(T("memo_remove_ios"), role: .destructive) { model.record { $0.quran.memo[p] = nil }; doomed = nil }
                    } message: { Text(T("t20_page", p)) }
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
                    if model.worship.quranStreak(day) > 1 { Label(model.number(model.worship.quranStreak(day)), systemImage: "flame.fill").font(.subheadline).foregroundStyle(Ui.coral) }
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
                        Button { add(wholeJuz) } label: { Text(t: "quran_add_juz") }
                        Button { pageText = ""; askPage = true } label: { Label(T("quran_set_page"), systemImage: "bookmark") }
                        Button { model.record { $0.undoRead(day) } } label: { Label(T("quran_undo"), systemImage: "arrow.uturn.backward") }.disabled(!canUndo)
                    } label: { Image(systemName: "ellipsis").foregroundStyle(Ui.mint).frame(minWidth: 22, minHeight: 30) }.buttonStyle(.glass).accessibilityLabel(T("quran_add"))
                }
                NavigationLink { ReadingStatsView() } label: {
                    HStack {
                        Label(T("quran_week", model.number(model.worship.pages(day, last: 7))), systemImage: "chart.bar.fill")
                        Spacer()
                        Text(t: "stats_title_ios").fontWeight(.semibold)
                        Image(systemName: "chevron.forward").font(.caption2)
                    }.font(.caption).foregroundStyle(Ui.mint).frame(minHeight: 44).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("reading.stats")
                QuizAfterWird()
                // A plan whose date has passed says so, instead of promising to finish on time.
                if let raw = model.worship.quran.planEnd, let end = CivilDate(iso: raw) {
                    if end >= model.day { Text(t: "plan_adaptive_note").font(.caption2).foregroundStyle(Ui.secondary) }
                    else { Button { showPlan = true } label: { Label(T("plan_passed_ios"), systemImage: "calendar.badge.exclamationmark").font(.caption.weight(.semibold)) }.buttonStyle(.glass) }
                }
            }
        }
    }
    /// From the end of one juz to the end of the next (a juz is not always twenty pages); in the middle of one, twenty.
    private var wholeJuz: Int {
        let at = model.worship.quran.page
        guard at < Mushaf.pages, at == 0 || (1...30).contains(where: { Mushaf.juzPages($0).upperBound == at }) else { return 20 }
        return ((1...30).first { Mushaf.juzPages($0).upperBound > at }.map { Mushaf.juzPages($0).upperBound } ?? at + 20) - at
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
}

/// The parts of the Quran tab.
enum QuranPart: String, CaseIterable {
    case khatma, surahs, juz, marks, hifz
    var title: String { switch self { case .khatma: "q19_tab_khatma_ios"; case .surahs: "index_surahs_ios"; case .juz: "q19_tab_juz_ios"; case .marks: "mushaf_marks"; case .hifz: "h21_tab" } }
}

extension Mushaf {
    /// The last page of a juz.
    func lastPage(ofJuz j: Int) -> Int { Mushaf.juzPages(j).upperBound }
    /// Juz finished when the khatma has reached [page].
    func juzDone(_ page: Int) -> Int { (1...30).filter { lastPage(ofJuz: $0) <= page }.count }
    /// How much of juz [j] lies at or before [page], 0…1.
    func juzShare(_ j: Int, _ page: Int) -> Double {
        let first = self.page(ofJuz: j), last = lastPage(ofJuz: j)
        return min(max(Double(page - first + 1) / Double(last - first + 1), 0), 1)
    }
}

/// Thirty cells, one per juz, filled as far as the khatma has read; the current one ringed in gold.
struct JuzMap: View {
    @EnvironmentObject private var model: AppModel
    let mushaf: Mushaf
    let open: (Int) -> Void
    var body: some View {
        let page = model.worship.quran.page, now = page >= Mushaf.pages ? 30 : mushaf.juz(of: min(page + 1, Mushaf.pages))
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(t: "q19_map_title_ios").font(.headline)
                    Spacer()
                    Text(T("q19_map_done_ios", model.number(mushaf.juzDone(page)), model.number(30))).font(.caption.weight(.semibold)).foregroundStyle(Ui.mint)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 6), spacing: 7) {
                    ForEach(1...30, id: \.self) { j in
                        let share = mushaf.juzShare(j, page), current = j == now && page < Mushaf.pages
                        Button { open(j) } label: {
                            ZStack(alignment: .bottom) {
                                RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Ui.secondary.opacity(0.10))
                                GeometryReader { g in
                                    VStack { Spacer(minLength: 0); Rectangle().fill(share >= 1 ? Ui.solid : Madar.green.opacity(0.4)).frame(height: g.size.height * share) }
                                }.clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                Text(model.number(j)).font(.footnote.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(share >= 1 ? .white : Ui.text).frame(maxWidth: .infinity, maxHeight: .infinity)
                            }
                            .frame(height: 44)
                            .overlay { if current { RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(Ui.amber, lineWidth: 2.5) } }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(T("juz_ios", model.number(j)))
                        .accessibilityValue(share >= 1 ? T("q19_map_done_one_ios") : current ? T("q19_map_now_ios") : "")
                    }
                }
                HStack(spacing: 14) {
                    legend(Ui.solid, "q19_map_done_one_ios"); legend(Ui.amber, "q19_map_now_ios"); legend(Ui.secondary.opacity(0.25), "q19_map_left_ios")
                }.font(.caption2).foregroundStyle(Ui.secondary)
            }
        }
    }
    private func legend(_ c: Color, _ key: String) -> some View {
        HStack(spacing: 5) { RoundedRectangle(cornerRadius: 3).fill(c).frame(width: 10, height: 10); Text(t: key) }
    }
}

/// The reward of reading, by the hadith of the ten hasanat for every letter: today, this khatma, a whole khatma.
struct RewardCard: View {
    @EnvironmentObject private var model: AppModel
    let mushaf: Mushaf
    var body: some View {
        if model.prefs.companion && mushaf.pageLetters.count == Mushaf.pages {
            let page = model.worship.quran.page
            let read = mushaf.letters(from: 1, count: page) * 10, whole = mushaf.letters(from: 1, count: Mushaf.pages) * 10
            GlassCard(tint: Madar.gold) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        IconBadge(symbol: "sparkles", color: Color(hex: 0x9A6A20), size: 34)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t: "q19_reward_title_ios").font(.headline)
                            Text(t: "q19_reward_rule_ios").font(.caption).foregroundStyle(Ui.secondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "q19_reward_today_ios").font(.caption.weight(.semibold)).foregroundStyle(Ui.secondary)
                        Text(T("mushaf_hasanat", model.number(model.summary.sources.quran))).font(.title2.weight(.bold).monospacedDigit()).foregroundStyle(Ui.goldInk)
                    }
                    if read > 0 {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(t: "q19_reward_khatma_ios").font(.subheadline)
                                Spacer()
                                Text(T("mushaf_hasanat", model.number(read))).font(.subheadline.weight(.semibold).monospacedDigit())
                            }
                            ProgressView(value: Double(read) / Double(max(whole, 1))).tint(Ui.amber)
                            Text(T("q19_reward_left_ios", T("mushaf_hasanat", model.number(whole - read)))).font(.caption).foregroundStyle(Ui.secondary)
                        }
                    }
                    Divider()
                    HStack {
                        Text(t: "q19_reward_whole_ios").font(.subheadline)
                        Spacer()
                        Text(T("mushaf_hasanat", model.number(whole))).font(.subheadline.weight(.semibold).monospacedDigit())
                    }
                    if model.worship.quran.khatmas > 0 {
                        Label(T("q19_khatmas_done_ios", model.number(model.worship.quran.khatmas)), systemImage: "checkmark.seal.fill").font(.subheadline).foregroundStyle(Ui.mint)
                    }
                    Text(t: "q19_reward_note_ios").font(.caption2).foregroundStyle(Ui.secondary)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("quran.reward")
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
    /// In the khatma: true read, false the khatma is here, nil ahead or not shown.
    var read: Bool? = nil
    var body: some View {
        let arabic = Locale.current.language.languageCode?.identifier == "ar"
        HStack(spacing: 14) {
            ZStack {
                Image(systemName: read == true ? "seal.fill" : "seal").font(.system(size: 34, weight: .ultraLight)).foregroundStyle(read == false ? Ui.amber : Ui.mint)
                Text(model.number(surah.number)).font(.caption2.weight(.semibold)).foregroundStyle(read == true ? .white : Ui.text)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(surah.title).font(arabic ? .custom(MushafFont.name, size: 21) : .headline)
                Text(T(surah.meccan ? "mushaf_meccan" : "mushaf_medinan") + " · " + model.number(surah.verses)).font(.caption).foregroundStyle(Ui.secondary)
                if read == false { Text(t: "q19_here_ios").font(.caption2.weight(.bold)).foregroundStyle(Ui.goldInk) }
            }
            Spacer()
            Text(model.number(surah.page)).font(.subheadline.monospacedDigit()).foregroundStyle(Ui.secondary)
        }
    }
}

struct MemoAllRow: View {
    @EnvironmentObject private var model: AppModel
    let count: Int
    var body: some View {
        HStack {
            Text(T("memo_all_ios", model.number(count))).font(.subheadline.weight(.medium)).foregroundStyle(Ui.mint)
            Spacer()
            Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary)
        }.frame(minHeight: 44).contentShape(Rectangle())
    }
}

/// Every page being memorised and the day it comes back, the nearest first: any of them can be reviewed early or let go.
struct MemoPagesView: View {
    @EnvironmentObject private var model: AppModel
    let mushaf: Mushaf
    @State private var doomed: Int?
    var body: some View {
        let list = model.worship.quran.memo.sorted { ($0.value.due, $0.key) < ($1.value.due, $1.key) }
        List {
            ForEach(list, id: \.key) { p, memo in
                Button { model.prefs.mushafFlow = false; model.reader = ReaderTarget(page: p, memorise: true) } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(mushaf.surah(on: p).name).font(.custom(MushafFont.name, size: 20)).foregroundStyle(Ui.text)
                            if let due = CivilDate(iso: memo.due) { Text(T("memo_next_ios", NajwaFormat.weekdayDate(due.utcStart.addingTimeInterval(43_200), zone: TimeZone(identifier: "UTC")!, digits: model.prefs.digits))).font(.caption).foregroundStyle(due <= model.day ? Ui.amber : Ui.secondary) }
                        }
                        Spacer()
                        Text(model.number(p)).foregroundStyle(Ui.secondary)
                    }.frame(minHeight: 44).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .swipeActions { Button { doomed = p } label: { Label(T("memo_remove_ios"), systemImage: "trash") }.tint(.red) }
                .contextMenu { Button(role: .destructive) { doomed = p } label: { Label(T("memo_remove_ios"), systemImage: "trash") } }
            }
        }
        .readableForm()
        .navigationTitle(T("memo_title_ios")).navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(T("memo_remove_ios"), isPresented: Binding(get: { doomed != nil }, set: { if !$0 { doomed = nil } }), titleVisibility: .visible) {
            Button(T("memo_remove_ios"), role: .destructive) { if let p = doomed { model.record { $0.quran.memo[p] = nil } }; doomed = nil }
        } message: { Text(T("t20_page", doomed ?? 0)) }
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
    @State private var toast: [Int]?
    /// The review just written over, for one touch back.
    @State private var rated: (pages: [Int], before: [Int: QuranState.Memo])?
    @State private var nextTask: Task<Void, Never>?
    /// The day's portion just completed, said for a moment.
    @State private var wirdDone = false
    /// The size while two fingers are on the page.
    @GestureState private var pinch: CGFloat?
    private var zoom: Double? { pinch.map { p in (min(max(model.prefs.mushafScale * Double(p), 0.7), 2.8) * 20).rounded() / 20 } }
    @Environment(\.scenePhase) private var phase
    /// The index and the search, over the page.
    @State private var showJump = false
    /// The page changed by the index, not by a hand turning it.
    @State private var jumped = false
    /// The page left by the index or the search.
    @State private var returnTo: Int?
    /// A juz of the shared khatma just finished here: which khatma and which juz.
    @State private var finishedShare: (id: String, juz: Int)?
    /// Where today's portion ends, while reading inside it.
    private var wirdEnd: Int? {
        let q = model.worship.quran, s = model.summary, left = s.goal - s.pages
        guard family == nil, !memorise, left > 0 else { return nil }
        let end = min(q.page + left, Mushaf.pages)
        return current > q.page && current <= end ? end : nil
    }
    let start: Int
    var target: Int?
    /// The shared khatma this reading is for.
    var family: String?
    /// Opened to review what is memorised: the place of reading stays where it was.
    let review: Bool

    struct VerseTarget: Identifiable { let id: Int }

    init(start: Int, verse: Int? = nil, memorise: Bool = false, family: String? = nil, look: Bool = false) { self.start = start; review = memorise || look; target = verse; self.family = family; _page = State(initialValue: start); _memorise = State(initialValue: memorise) }

    /// The room the reader has: an iPad turned, or a window made wider or narrower.
    @State private var room = CGSize.zero
    private var spread: Bool { model.prefs.mushafSpread && !model.prefs.mushafFlow && room.width >= 900 && room.width > room.height }
    private var current: Int { page ?? start }
    /// The pages lying open together with this one.
    private func open(with p: Int) -> [Int] {
        guard spread else { return [p] }
        let right = p % 2 == 1 ? p : p - 1
        return [right, right + 1]
    }
    /// Pages turned sideways. `place` is where a page is among them, and `first` the page read first there.
    private func pager<V: View>(_ count: Int, _ place: @escaping (Int) -> Int, _ first: @escaping (Int) -> Int, @ViewBuilder _ content: @escaping (Int) -> V) -> some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(1...count, id: \.self) { n in content(n).containerRelativeFrame([.horizontal, .vertical]).id(n) }
            }
            .scrollTargetLayout()
        }
        .scrollIndicators(.hidden)
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: Binding(get: { Optional(place(current)) }, set: { if let n = $0, n != place(current) { page = first(n) } }))
        .environment(\.layoutDirection, .rightToLeft)
        .ignoresSafeArea(edges: .bottom)
    }
    private func turn(_ by: Int) {
        let now = open(with: current), next = by > 0 ? (now.last ?? current) + 1 : (now.first ?? current) - 1
        guard (1...Mushaf.pages).contains(next) else { return }
        withAnimation(still ? nil : .snappy) { page = next }
    }
    /// For a keyboard on iPad: the arrows turn the pages as a hand would, and Escape closes.
    private var keys: some View {
        Group {
            Button("") { turn(1) }.keyboardShortcut(.leftArrow, modifiers: [])
            Button("") { turn(-1) }.keyboardShortcut(.rightArrow, modifiers: [])
            Button("") { turn(1) }.keyboardShortcut(.space, modifiers: [])
            Button("") { openJump() }.keyboardShortcut("f")
            Button("") { dismiss() }.keyboardShortcut(.cancelAction)
        }.frame(width: 0, height: 0).opacity(0).accessibilityHidden(true)
    }
    private var palette: ReadingPalette { ReadingPalette.resolve(model.prefs, scheme) }
    private var appScheme: ColorScheme? { model.prefs.theme == .dark ? .dark : model.prefs.theme == .light ? .light : nil }
    /// Of two pages open together, only the one being memorised is marked.
    private var due: [Int] { let both = open(with: current), known = both.filter { model.worship.quran.memo[$0] != nil }; return known.isEmpty ? both : known }

    var body: some View {
        ZStack {
            Color(palette.page).ignoresSafeArea()
            if let m = model.mushaf {
                if model.prefs.mushafFlow {
                    // Enlarged, the reading goes on downwards: the next page is under this one.
                    MushafFlow(mushaf: m, page: current, size: 24 * (zoom ?? model.prefs.mushafScale), palette: palette, tajweed: model.prefs.tajweed, highlights: model.worship.quran.highlights, ribbons: model.worship.quran.verses.union(model.worship.quran.notes.keys), selected: verse?.id ?? flash, spacing: model.prefs.mushafSpacing, target: flash,
                               onTap: { chrome.toggle() }, onVerse: { openVerse($0) }, onPage: { page = $0 }, footer: { model.number($0) })
                        .frame(maxWidth: 820)
                        .padding(.top, 54)
                        .ignoresSafeArea(edges: .bottom)
                } else {
                    if spread {
                        // Sideways on iPad the mushaf lies open: the odd page on the right, as printed.
                        pager(302, { ($0 + 1) / 2 }, { $0 * 2 - 1 }) { n in
                            HStack(spacing: 0) {
                                pageView(m, n * 2 - 1)
                                LinearGradient(colors: [.clear, Color(palette.frame), .clear], startPoint: .top, endPoint: .bottom).frame(width: 1.5).padding(.vertical, 70)
                                pageView(m, n * 2)
                            }
                        }
                    } else { pager(Mushaf.pages, { $0 }, { $0 }) { pageView(m, $0) } }
                }
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { room = $0 }
        .background { keys }
        .modifier(ArrowKeys(turn: turn))
        .overlay(alignment: .top) { if chrome { topBar.dynamicTypeSize(...DynamicTypeSize.xxxLarge).environment(\.colorScheme, palette.dark ? .dark : .light) } }
        .overlay(alignment: .bottom) {
            if chrome {
                VStack(spacing: 8) {
                    if let f = finishedShare, toast == nil, let k = model.worship.families.first(where: { $0.id == f.id }) {
                        HStack(spacing: 10) {
                            Label(T("juz_done_ios", model.number(f.juz)), systemImage: "checkmark.seal.fill").font(.footnote.weight(.semibold)).foregroundStyle(Ui.goldInk)
                            ShareLink(item: familyMessage(k, model)) { Text(t: "family_tell_ios").font(.footnote.weight(.bold)).frame(minHeight: 44).contentShape(Rectangle()) }
                            Button { finishedShare = nil } label: { Image(systemName: "xmark").font(.caption.weight(.bold)).frame(width: 44, height: 44).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityLabel(T("common_close"))
                        }
                        .padding(.leading, 16).padding(.trailing, 4).glassEffect(.regular, in: .capsule).accessibilityIdentifier("reader.family.done")
                    }
                    if rated != nil {
                        Button { unrate() } label: { Label(T("undo"), systemImage: "arrow.uturn.backward").font(.footnote.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 4) }
                            .buttonStyle(.glass).accessibilityIdentifier("reader.review.undo")
                    }
                    if let p = returnTo, p != current, toast == nil, rated == nil {
                        Button { returnTo = nil; jumped = true; page = p } label: { Label(T("mushaf_return_ios", model.number(p)), systemImage: "arrow.uturn.backward").font(.footnote.weight(.semibold)).padding(.horizontal, 6).padding(.vertical, 4) }
                            .buttonStyle(.glass).accessibilityIdentifier("reader.return")
                    }
                    bottomBar
                }.dynamicTypeSize(...DynamicTypeSize.xxxLarge).environment(\.colorScheme, palette.dark ? .dark : .light)
            }
        }
        // The clock above the page and the sheets over it follow the page's colour.
        .preferredColorScheme(model.prefs.readingMode == .system ? appScheme : palette.dark ? .dark : .light)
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
        .task(id: page) { await lastPage() }
        .onChange(of: model.prefs.mushafFlow) { _, flow in if flow { memorise = false } }
        .onAppear {
            keepPlace(current)
            entered = Date()
            model.reading = true
            UIApplication.shared.isIdleTimerDisabled = model.prefs.mushafAwake
            // A verse reached by search shows itself for a moment.
            if let target { flash = target; Task { try? await Task.sleep(for: .seconds(3.5)); if flash == target { flash = nil } } }
        }
        .onDisappear {
            // Closed straight after a turn: what was read and the page are still saved.
            viewedTask?.cancel(); settle(current)
            model.reading = false; UIApplication.shared.isIdleTimerDisabled = false
        }
        // Time away from the page is not reading.
        .onChange(of: phase) { _, p in
            if p != .active { flush() }
            if p == .active { if let l = left { entered = entered.addingTimeInterval(Date().timeIntervalSince(l)); left = nil } } else if left == nil { left = Date() }
        }
        .sheet(isPresented: $model.khatmaMoment) { KhatmaMomentView() }
        .overlay(alignment: .bottom) {
            if let p = toast {
                HStack(spacing: 12) {
                    Label(T("mushaf_auto_recorded", p.map { model.number($0) }.joined(separator: "–")), systemImage: "checkmark.circle.fill").font(.footnote.weight(.medium))
                    Button(T("undo")) { p.reversed().forEach(unread); toast = nil }.font(.footnote.weight(.bold))
                }
                .padding(.horizontal, 18).padding(.vertical, 12).glassEffect(.regular, in: .capsule).padding(.bottom, chrome ? 86 : 24)
                .transition(still ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: toast)
        .onChange(of: model.worship.families) { old, new in
            for k in new { if let before = old.first(where: { $0.id == k.id }), let juz = k.done.subtracting(before.done).min() { finishedShare = (k.id, juz) } }
            // Taken back: the juz is no longer finished.
            if let f = finishedShare, new.first(where: { $0.id == f.id })?.done.contains(f.juz) != true { finishedShare = nil }
        }
        .overlay(alignment: .top) {
            if wirdDone {
                Label(T("day_wird_done"), systemImage: "checkmark.seal.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.goldInk)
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
        .sheet(isPresented: $showStyle) { NavigationStack {
            ReadingStyleSheet().readableForm().navigationTitle(T("quran_settings_ios")).navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button(T("mushaf_done")) { showStyle = false } } }
        }.presentationDetents([.medium, .large]).presentationBackgroundInteraction(.enabled(upThrough: .medium)) }
        .sheet(item: $verse) { v in VerseSheet(index: v.id) }
        .background { Color.clear.sheet(isPresented: $showJump) { MushafJump(page: current) { go($0) } } }
    }
    private func rate(_ pages: [Int], well: Bool) {
        let day = model.day, before = model.worship.quran.memo.filter { pages.contains($0.key) }
        model.record { s in for p in pages { s.reviewed(p, day, well: well) } }
        rated = (pages, before)
        Task { try? await Task.sleep(for: .seconds(6)); if rated?.pages == pages { rated = nil } }
        nextReview(pages)
    }
    private func unrate() {
        guard let r = rated else { return }
        nextTask?.cancel(); rated = nil
        model.record { s in for p in r.pages { s.quran.memo[p] = r.before[p] } }
        if let p = r.pages.first, !open(with: current).contains(p) { jumped = true; page = p }
        Haptic.tap(model.prefs.haptics)
    }
    /// The next page waiting for its review, straight after this one.
    private func nextReview(_ done: [Int]) {
        guard let p = model.worship.memoDue(model.day).first(where: { !done.contains($0) }) else { return }
        nextTask = Task { try? await Task.sleep(for: .milliseconds(500)); if !Task.isCancelled { jumped = true; page = p } }
    }
    private func go(_ t: ReaderTarget) {
        // Gone far to look something up: the way back stays in sight.
        if returnTo == nil, abs(t.page - current) > 2 { returnTo = current }
        if t.page != current { jumped = true; page = t.page }
        if t.memorise { memorise = true }
        if let v = t.verse { flash = v; Task { try? await Task.sleep(for: .seconds(3.5)); if flash == v { flash = nil } } }
    }
    /// The shared khatma a page counts for, when it is in this phone's share.
    private func shared(_ p: Int) -> FamilyKhatma? {
        guard let family, let k = model.worship.families.first(where: { $0.id == family }), k.myPages.contains(p) else { return nil }
        return k
    }
    private func isRead(_ p: Int) -> Bool { pending.contains(p) || (shared(p)?.read.contains(p) ?? model.worship.ownPages(model.day).contains(p)) }
    private func unread(_ p: Int) {
        flush()
        let d = model.day
        if let k = shared(p) { model.record { $0.unreadShared(p, d, family: k.id) } } else { model.record { $0.undoRead(page: p, d) } }
    }

    /// One sheet at a time.
    private func openVerse(_ i: Int) {
        guard showStyle else { verse = VerseTarget(id: i); return }
        showStyle = false
        Task { try? await Task.sleep(for: .milliseconds(500)); verse = VerseTarget(id: i) }
    }
    private func openJump() {
        guard showStyle else { showJump = true; return }
        showStyle = false
        Task { try? await Task.sleep(for: .milliseconds(500)); showJump = true }
    }
    private func resize(_ by: Double) {
        withAnimation(.snappy) { model.prefs.mushafScale = min(max(model.prefs.mushafScale + by, 0.8), 2.8) }
        Haptic.tap(model.prefs.haptics)
    }
    /// A page counts as read when it was open long enough before turning to the next one.
    private func turned(from old: Int?, to new: Int?) {
        defer { jumped = false }
        // With its words hidden a page is being recited, not read.
        if !jumped, !memorise, model.prefs.autoRecord, let old, let new {
            // Two pages open together need the time of two.
            let pages = open(with: old), fresh = pages.filter { !isRead($0) }
            if open(with: new).first == (pages.last ?? old) + 1, !fresh.isEmpty, Date().timeIntervalSince(entered) >= Double(model.prefs.readDwell * pages.count) {
                recorded(fresh)
            }
        }
        entered = Date()
        // Where the reading is, saved once the pages are still: a save on every page in a quick run of turns is what
        // made the turning stutter.
        if let new {
            viewedTask?.cancel()
            viewedTask = Task { try? await Task.sleep(for: .milliseconds(800)); if !Task.isCancelled { settle(new) } }
        }
    }
    @State private var viewedTask: Task<Void, Never>?
    /// Pages read whose saving waits until the turning stops.
    @State private var pending: [Int] = []
    private func recorded(_ fresh: [Int]) {
        pending += fresh
        Haptic.tap(model.prefs.haptics)
        toast = fresh
        UIAccessibility.post(notification: .announcement, argument: T("mushaf_auto_recorded", fresh.map { model.number($0) }.joined(separator: "–")))
        Task { try? await Task.sleep(for: .seconds(4)); if toast == fresh { toast = nil } }
    }
    private func flush() {
        let pages = pending
        pending = []
        for p in pages { model.readPage(p, family: shared(p)?.id) }
    }
    private func settle(_ p: Int) { flush(); keepPlace(p) }
    /// Where the person's own reading is: a shared khatma's pages do not move it.
    private func keepPlace(_ p: Int) {
        guard family == nil, !review, !memorise, model.worship.quran.viewed != p else { return }
        model.record(quiet: true) { $0.quran.viewed = p }
    }
    /// The last page has none after it to turn to: it is recorded once it has been open long enough.
    /// So is the last page of Al-Kahf on Friday, where that reading ends.
    private func lastPage() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(1))
            let pages = open(with: current)
            guard !Task.isCancelled, pages.last == Mushaf.pages || (model.day.isoWeekday == 5 && pages.contains(304)) else { return }
            guard phase == .active, model.prefs.autoRecord, !memorise, Date().timeIntervalSince(entered) >= Double(model.prefs.readDwell * pages.count) else { continue }
            let fresh = pages.filter { !isRead($0) }
            if !fresh.isEmpty { recorded(fresh); flush() }
            return
        }
    }

    private func pageView(_ m: Mushaf, _ p: Int) -> some View {
        // Sideways on iPad the column is no wider than its lines can fill.
        GeometryReader { g in VStack(spacing: 6) {
            HStack {
                Text(m.surahs.filter { s in m.page(p).contains { $0.sura == s.number } }.map(\.name).joined(separator: " · ")).font(.custom(MushafFont.name, size: 15)).lineLimit(1)
                Spacer()
                // The quarter that begins here, as in the margin of the mushaf.
                Text(T("juz_ios", model.number(m.quarter(startingOn: p).map { $0 / 8 + 1 } ?? m.juz(of: p))) + " · " + hizbLabel(m.quarter(startingOn: p) ?? (m.hizb(of: p) - 1) * 4, model)).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
            }
            .foregroundStyle(Color(palette.muted)).padding(.horizontal, 6)
            MushafPageCanvas(mushaf: m, page: p, palette: palette, tajweed: model.prefs.tajweed, highlights: model.worship.quran.highlights, ribbons: model.worship.quran.verses.union(model.worship.quran.notes.keys), selected: verse?.id ?? flash, memorise: memorise, byVerse: model.prefs.memoriseByVerse,
                             onVerse: { openVerse($0) }, onTap: { chrome.toggle() })
            HStack(spacing: 10) {
                Text(model.number(p)).foregroundStyle(Color(palette.muted))
                if m.hasSajdah(p) { Text(t: "mushaf_sajdah_ios").foregroundStyle(Color(palette.marker)) }
            }.font(.caption)
        }
        .padding(.horizontal, 16).padding(.top, 58).padding(.bottom, 92)
        .frame(maxWidth: min(g.size.width >= 700 ? 1_000 : 640, max((g.size.height - 200) * 0.83 + 32, 320)))
        .frame(maxWidth: .infinity) }
    }

    private var topBar: some View {
        // Seven buttons with large text: closer together, so a narrow phone holds them.
        let gap: CGFloat = model.prefs.mushafFlow ? 4 : 10
        return GlassEffectContainer(spacing: gap) {
            HStack(spacing: gap) {
                Button { dismiss() } label: { Image(systemName: "xmark").foregroundStyle(Ui.mint).frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("common_close"))
                Spacer(minLength: 0)
                Button { openJump() } label: { Image(systemName: "magnifyingglass").foregroundStyle(Ui.mint).frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("mushaf_go_ios"))
                Button { withAnimation(.snappy) { model.prefs.mushafFlow.toggle() } } label: { Image(systemName: model.prefs.mushafFlow ? "book.pages" : "arrow.up.left.and.arrow.down.right").foregroundStyle(Ui.mint).frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T(model.prefs.mushafFlow ? "mushaf_view_page" : "mushaf_reflow"))
                if model.prefs.mushafFlow {
                    Button { resize(-0.15) } label: { Image(systemName: "textformat.size.smaller").foregroundStyle(Ui.mint).frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("adhkar_smaller"))
                    Button { resize(0.15) } label: { Image(systemName: "textformat.size.larger").foregroundStyle(Ui.mint).frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("adhkar_larger"))
                }
                if !model.prefs.mushafFlow {
                    Button { memorise.toggle(); Haptic.tap(model.prefs.haptics) } label: { Image(systemName: memorise ? "eye.slash.fill" : "eye").frame(width: 26, height: 26).foregroundStyle(memorise ? Madar.deepAccent(.iqama) : Ui.mint) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("mushaf_memorize")).accessibilityAddTraits(memorise ? .isSelected : [])
                }
                let pages = open(with: current), marked = pages.contains(where: isMarked)
                if pages.count > 1 {
                    // Which of the two pages the ribbon is for.
                    Menu {
                        ForEach(pages, id: \.self) { p in Button { mark(p) } label: { Label(T("mushaf_open_page_ios", model.number(p)), systemImage: isMarked(p) ? "bookmark.fill" : "bookmark") } }
                    } label: { Image(systemName: marked ? "bookmark.fill" : "bookmark").frame(width: 26, height: 26).foregroundStyle(marked ? Madar.deepAccent(.soon) : Ui.mint) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("mushaf_mark_add"))
                } else { Button { mark(current) } label: { Image(systemName: marked ? "bookmark.fill" : "bookmark").frame(width: 26, height: 26).foregroundStyle(marked ? Madar.deepAccent(.soon) : Ui.mint) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("mushaf_mark_add")).accessibilityAddTraits(marked ? .isSelected : []) }
                Button { showStyle = true } label: { Image(systemName: "paintpalette").foregroundStyle(Ui.mint).frame(width: 26, height: 26) }.buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("quran_settings_ios"))
            }
        }
        .padding(.horizontal, model.prefs.mushafFlow ? 8 : 16).padding(.top, 4)
        .transition(still ? AnyTransition.opacity : AnyTransition.move(edge: .top).combined(with: .opacity))
    }

    private func isMarked(_ p: Int) -> Bool { model.worship.quran.bookmarks.contains { $0.page == p } }
    private func mark(_ p: Int) {
        let on = isMarked(p)
        model.record { s in if on { s.quran.bookmarks.removeAll { $0.page == p } } else { s.quran.bookmarks.append(.init(page: p, date: Date())) } }
        Haptic.tap(model.prefs.haptics)
    }
    /// How to use the hidden words, or when this page comes back once it was reviewed today.
    private var memoNote: String {
        guard let memo = model.worship.quran.memo[current], memo.last == model.day.description, let due = CivilDate(iso: memo.due) else { return T("mushaf_memorize_help") }
        return T("memo_next_ios", NajwaFormat.weekdayDate(due.utcStart.addingTimeInterval(43_200), zone: TimeZone(identifier: "UTC")!, digits: model.prefs.digits))
    }
    private var bottomBar: some View {
        let pages = open(with: current), read = pages.allSatisfy(isRead), s = model.summary, k = pages.lazy.compactMap { shared($0) }.first
        return HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 3) {
                // Enlarged, the page has no head of its own: where the reader is, said here.
                if model.prefs.mushafFlow, let m = model.mushaf {
                    Text(m.surahs.filter { s in m.page(current).contains { $0.sura == s.number } }.map(\.title).joined(separator: " · ") + " · " + T("mushaf_last_ios", model.number(current), model.number(m.juz(of: current)))).font(.caption2).foregroundStyle(Ui.secondary).lineLimit(1).minimumScaleFactor(0.7)
                }
                Text(memorise ? memoNote : k.map { T("family_pages_left_ios", model.number($0.left.count)) } ?? T("quran_today", model.number(s.pages), model.number(s.goal))).font(.caption.weight(.medium)).lineLimit(memorise ? 2 : 1).minimumScaleFactor(0.7)
                ProgressView(value: min(Double(s.pages) / Double(max(s.goal, 1)), 1)).tint(Madar.green)
                if let end = wirdEnd { Text(T("wird_ends_ios", model.number(end))).font(.caption2).foregroundStyle(Ui.secondary).lineLimit(1).minimumScaleFactor(0.7) }
            }
            // The page's reading time: when the ring is full, turning the page records it.
            if model.prefs.autoRecord && !read && !memorise {
                TimelineView(.periodic(from: entered, by: 1)) { c in
                    Ring(value: min(max(c.date.timeIntervalSince(entered), 0) / Double(max(model.prefs.readDwell * pages.count, 1)), 1), color: Madar.green, width: 3)
                }.frame(width: 22, height: 22).accessibilityHidden(true)
            }
            if memorise {
                Button { rate(due, well: false); Haptic.tap(model.prefs.haptics) } label: { Text(t: "memo_again_ios").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint) }.buttonStyle(.glass)
                Button { rate(due, well: true); Haptic.done(model.prefs.haptics) } label: { Text(t: "memo_well_ios").font(.subheadline.weight(.semibold)) }.prominent()
            } else {
            // Read for the family on an earlier day: said so, and one touch does not undo it.
            let earlier = read && pages.allSatisfy { p in !pending.contains(p) && (shared(p).map { !model.worship.sharedToday(p, model.day, family: $0.id) } ?? false) }
            Button {
                if read { pages.reversed().forEach(unread) } else { for p in pages where !isRead(p) { model.readPage(p, family: shared(p)?.id) }; Haptic.done(model.prefs.haptics) }
            } label: {
                Label(earlier ? T("family_read_before_ios") : read ? T("mushaf_read_today") : T(pages.count > 1 ? "mushaf_record_two_ios" : "mushaf_record"), systemImage: read ? "checkmark.seal.fill" : "checkmark").font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }.layoutPriority(1)
            .prominent(read ? Color(hex: 0x9A6A20) : Ui.solid).disabled(earlier)
            }
        }
        .padding(.leading, 20).padding(.trailing, 10).padding(.vertical, 10)
        .glassEffect(.regular, in: .capsule)
        .padding(.horizontal, 16).padding(.bottom, 6)
        .frame(maxWidth: 640)
        .transition(still ? AnyTransition.opacity : AnyTransition.move(edge: .bottom).combined(with: .opacity))
    }
}

/// On iPad the pages' own scrolling can take the arrow keys before a shortcut hears them: here the page hears them itself.
private struct ArrowKeys: ViewModifier {
    let turn: (Int) -> Void
    @FocusState private var reading: Bool
    func body(content: Content) -> some View {
        if UIDevice.current.userInterfaceIdiom == .pad {
            content.focusable().focusEffectDisabled().focused($reading)
                .onKeyPress(.leftArrow) { turn(1); return .handled }
                .onKeyPress(.rightArrow) { turn(-1); return .handled }
                .onAppear { reading = true }
        } else { content }
    }
}

/// Where a verse is, or a few together, as they are cited: [الكهف: ١١٠], or Al-Kahf 18:110 in other languages.
func citation(_ s: Mushaf.Surah, _ aya: Int, to last: Int? = nil, locale: Locale = .current) -> String {
    let end = last.flatMap { $0 > aya ? $0 : nil }
    if locale.language.languageCode?.identifier == "ar" { return "[" + s.name + ": " + Mushaf.arabicDigits(aya) + (end.map { "–" + Mushaf.arabicDigits($0) } ?? "") + "]" }
    return NajwaFormat.render(s.latin + " \(s.number):\(aya)" + (end.map { "–\($0)" } ?? ""), DigitStyle.current, locale: locale)
}

/// Copy, share, highlight a verse.
struct VerseSheet: View {
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let index: Int
    @State private var note = ""
    @State private var tafsir = false
    var body: some View {
        if let m = model.mushaf, m.verses.indices.contains(index) {
            let v = m.verses[index]
            let plain = v.text + "\n" + citation(m.surahs[v.sura - 1], v.aya)
            VStack(spacing: 18) {
                ScrollView {
                    Text(v.text + " " + MushafPageLayout.verseMark(v.aya)).font(.custom(MushafFont.name, size: 25)).lineSpacing(10).multilineTextAlignment(.center)
                        .environment(\.layoutDirection, .rightToLeft).frame(maxWidth: .infinity)
                    Text(T("verse_place_ios", m.surahs[v.sura - 1].title, model.number(v.aya), model.number(m.page(ofVerse: index)))).font(.caption).foregroundStyle(Ui.secondary).padding(.top, 4)
                    QuizVerseLine(verse: index)
                }
                Button { tafsir = true } label: { Label(T("f22_open"), systemImage: "text.book.closed").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
                    .prominent().accessibilityIdentifier("verse.tafsir")
                // Saved as the sheet closes.
                TextField(T("note_hint_ios"), text: $note, axis: .vertical).lineLimit(1...4).font(.subheadline)
                    .padding(12).background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous)).accessibilityIdentifier("verse.note")
                HStack(spacing: 14) {
                    let kept = model.worship.quran.verses.contains(index)
                    Button { model.record { if kept { $0.quran.verses.remove(index) } else { $0.quran.verses.insert(index) } }; Haptic.tap(model.prefs.haptics); dismiss() } label: {
                        Image(systemName: kept ? "bookmark.fill" : "bookmark").font(.title3).foregroundStyle(kept ? Madar.deepAccent(.soon) : Ui.mint).frame(width: 44, height: 44)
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
            .sheet(isPresented: $tafsir) { TafsirView(index: index) }
            .onAppear { note = model.worship.quran.notes[index] ?? "" }
            .task { await QuizLinks.shared.load(m) }
            .onDisappear { keepNote() }
            // Left for another app with the sheet open: what was written is already safe.
            .onChange(of: phase) { _, p in if p != .active { keepNote() } }
            .presentationDetents([.medium, .large])
        }
    }
    private func keepNote() {
        let text = note
        if text != model.worship.quran.notes[index] ?? "" { model.record { $0.quran.note(index, text) } }
    }
    @ViewBuilder private func verseActions(_ plain: String) -> some View {
        Button { UIPasteboard.general.string = plain; dismiss() } label: { Label(T("mushaf_copy"), systemImage: "doc.on.doc").foregroundStyle(Ui.mint) }.buttonStyle(.glass)
        ShareLink(item: plain) { Label(T("share_link_ios"), systemImage: "square.and.arrow.up").foregroundStyle(Ui.mint) }.buttonStyle(.glass)
        if let m = model.mushaf { ShareImage(image: card(m.verses[index], m.surahs[m.verses[index].sura - 1].name)) { Label(T("mushaf_share_image"), systemImage: "photo") }.prominent() }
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
                Picker(T("qs20_theme"), selection: $model.prefs.readingMode) {
                    Text(t: "qs20_follow").tag(ReadingMode.system)
                    Text(t: "reading_mode_paper").tag(ReadingMode.paper)
                    Text(t: "reading_mode_night").tag(ReadingMode.night)
                    Text(t: "reading_mode_custom").tag(ReadingMode.custom)
                }
                if model.prefs.readingMode == .custom {
                    swatches("reading_background", ReadingPalette.pages, $model.prefs.readingBackground)
                    swatches("reading_text_colour", ReadingPalette.inks, $model.prefs.readingText)
                    if UIColor.contrast(palette.page, palette.ink) < 4.5 { Label(T("reading_low_contrast"), systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Ui.amber) }
                }
            } header: { Text(t: "qs20_theme") }
            Section {
                Picker(T("mushaf_view"), selection: $model.prefs.mushafFlow) {
                    Text(t: "mushaf_view_page").tag(false)
                    Text(t: "mushaf_reflow").tag(true)
                }.pickerStyle(.segmented)
                if UIDevice.current.userInterfaceIdiom == .pad { Toggle(T("mushaf_spread_ios"), isOn: $model.prefs.mushafSpread).disabled(model.prefs.mushafFlow) }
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
