import SwiftUI
import NajwaCore

/// What is typed in the mushaf's search, and the verses found for it.
@MainActor final class MushafSearch: ObservableObject {
    @Published var query = ""
    @Published private(set) var found: [Int] = []
    /// What the results belong to.
    @Published private(set) var searched = ""
    func run(_ m: Mushaf?) {
        guard let m else { return }
        let q = query
        Task {
            let r = await Task.detached { m.search(q) }.value
            if q == query { found = r; searched = q }
        }
    }
}

/// Keeps a surah at hand, or lets it go.
struct PinButton: View {
    @EnvironmentObject private var model: AppModel
    let surah: Int
    var body: some View {
        let on = model.worship.quran.pinned.contains(surah)
        Button { model.record { s in if on { s.quran.pinned.removeAll { $0 == surah } } else { s.quran.pinned.append(surah) } } } label: {
            Label(T(on ? "mushaf_unpin_ios" : "mushaf_pin_ios"), systemImage: on ? "pin.slash" : "pin")
        }
    }
}

/// Surahs, juz with their hizbs, and marks; or what the search found. The same in the mushaf's page and inside the reader.
struct MushafIndex: View {
    @EnvironmentObject private var model: AppModel
    let mushaf: Mushaf
    @ObservedObject var search: MushafSearch
    /// The part chosen by the Quran tab; nil keeps the index's own choice.
    var part: QuranPart? = nil
    let open: (ReaderTarget) -> Void
    private enum Part { case surahs, juz, marks }
    private enum Kind { case all, meccan, medinan }
    @State private var own = Part.surahs
    @State private var kind = Kind.all
    @State private var fromEnd = false
    @State private var opened: Set<Int> = []
    @State private var sajdahs = false
    @State private var doomed: Int?

    init(mushaf: Mushaf, search: MushafSearch, part: QuranPart? = nil, open: @escaping (ReaderTarget) -> Void) {
        self.mushaf = mushaf; self.search = search; self.part = part; self.open = open
    }
    private var visiblePart: Part {
        switch part { case .juz: .juz; case .marks: .marks; case .surahs, .khatma, .hifz: .surahs; case nil: own }
    }
    @ViewBuilder var body: some View {
        if search.query.isEmpty {
            if part == nil {
                Picker("", selection: $own) {
                    Text(t: "index_surahs_ios").tag(Part.surahs)
                    Text(t: "index_juz_ios").tag(Part.juz)
                    Text(t: "mushaf_marks").tag(Part.marks)
                }.pickerStyle(.segmented).labelsHidden()
            }
            switch visiblePart {
            case .surahs: surahs
            case .juz: juzs; sajdahList
            case .marks: marks
            }
        } else { results }
    }

    private func go(_ s: Mushaf.Surah) {
        model.record { $0.quran.opened(s.number) }
        // On its first verse: many surahs begin low on their page.
        open(ReaderTarget(page: s.page, verse: mushaf.verses.firstIndex { $0.sura == s.number }))
    }

    // MARK: Surahs

    @ViewBuilder private var surahs: some View {
        let list = mushaf.surahs.filter { kind == .all || $0.meccan == (kind == .meccan) }
        HStack {
            Menu {
                Picker("", selection: $kind) {
                    Text(t: "index_all_ios").tag(Kind.all)
                    Text(t: "mushaf_meccan").tag(Kind.meccan)
                    Text(t: "mushaf_medinan").tag(Kind.medinan)
                }
            } label: {
                Label(T(kind == .all ? "index_all_ios" : kind == .meccan ? "mushaf_meccan" : "mushaf_medinan"), systemImage: "line.3.horizontal.decrease").font(.subheadline).foregroundStyle(Ui.mint).frame(minHeight: 44)
            }
            Spacer()
            Button { withAnimation(.snappy) { fromEnd.toggle() } } label: {
                Label(T(fromEnd ? "index_from_end_ios" : "index_from_start_ios"), systemImage: "arrow.up.arrow.down").font(.subheadline).foregroundStyle(Ui.mint).frame(minHeight: 44)
            }.buttonStyle(.plain)
        }
        LazyVStack(spacing: 0) {
            ForEach(fromEnd ? Array(list.reversed()) : list) { s in
                Button { go(s) } label: { SurahRow(surah: s, read: state(s)).padding(.horizontal, 14).padding(.vertical, 8).contentShape(Rectangle()) }
                    .buttonStyle(.plain)
                    .contextMenu { PinButton(surah: s.number); QuizSurahButton(surah: s.number) }
                Divider().padding(.leading, 62)
            }
        }
        .padding(.vertical, 6)
        .glassEffect(.regular, in: .rect(cornerRadius: 26, style: .continuous))
        .task { await QuizLinks.shared.load(mushaf) }
    }

    /// Where a surah stands in the khatma: read, the khatma is in it, or ahead.
    private func state(_ s: Mushaf.Surah) -> Bool? {
        let page = model.worship.quran.page
        guard page > 0 else { return nil }
        let end = mushaf.verses.lastIndex { $0.sura == s.number }.map(mushaf.page(ofVerse:)) ?? s.page
        if (s.page...end).contains(min(page + 1, Mushaf.pages)) && page < Mushaf.pages { return false }
        return end <= page ? true : nil
    }

    // MARK: Juz, hizbs and the places of sajdah

    private var juzs: some View {
        LazyVStack(spacing: 0) {
            ForEach(1...30, id: \.self) { j in
                juzRow(j)
                if opened.contains(j) { ForEach((j - 1) * 8..<j * 8, id: \.self) { quarter($0) } }
                if j < 30 { Divider().padding(.leading, 66) }
            }
        }
        .padding(.vertical, 6)
        .glassEffect(.regular, in: .rect(cornerRadius: 26, style: .continuous))
    }
    private func juzRow(_ j: Int) -> some View {
        let start = mushaf.quarterStarts[(j - 1) * 8], first = mushaf.verses[start], on = opened.contains(j)
        return HStack(spacing: 0) {
            Button { open(ReaderTarget(page: mushaf.page(ofJuz: j), verse: start)) } label: {
                HStack(spacing: 14) {
                    let page = model.worship.quran.page, share = mushaf.juzShare(j, page), done = share >= 1, here = !done && share > 0
                    Text(model.number(j)).font(.headline).foregroundStyle(done ? .white : Ui.mint).frame(width: 38, height: 38)
                        .background(done ? Ui.solid : Madar.green.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        .overlay { if here { RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(Ui.amber, lineWidth: 2) } }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(T("juz_ios", model.number(j))).font(.headline)
                        Text(T("index_from_ios", mushaf.surahs[first.sura - 1].title, model.number(first.aya))).font(.caption).foregroundStyle(Ui.secondary)
                        if here { ProgressView(value: share).tint(Ui.amber).frame(maxWidth: 160) }
                    }
                    Spacer()
                    Text(model.number(mushaf.page(ofJuz: j))).font(.subheadline.monospacedDigit()).foregroundStyle(Ui.secondary)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            Button { withAnimation(.snappy) { if on { opened.remove(j) } else { opened.insert(j) } } } label: {
                Image(systemName: on ? "chevron.up" : "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Ui.mint).frame(width: 44, height: 44).contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityLabel(T("index_hizbs_ios", model.number(j))).accessibilityAddTraits(on ? .isSelected : [])
        }
        .padding(.leading, 14).padding(.vertical, 6)
    }
    private func quarter(_ q: Int) -> some View {
        let i = mushaf.quarterStarts[q], v = mushaf.verses[i]
        let words = v.text.split(separator: " ").filter { $0 != "\u{06DE}" }.prefix(5).joined(separator: " ")
        return Button { open(ReaderTarget(page: mushaf.page(ofVerse: i), verse: i)) } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(hizbLabel(q, model)).font(.subheadline.weight(q % 4 == 0 ? .semibold : .regular))
                    Text(words).font(.custom(MushafFont.name, size: 17)).foregroundStyle(Ui.secondary).lineLimit(1)
                }
                Spacer()
                Text("\(mushaf.surahs[v.sura - 1].title) · \(model.number(v.aya))").font(.caption).foregroundStyle(Ui.secondary)
            }
            .padding(.leading, 66).padding(.trailing, 16).padding(.vertical, 6).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var sajdahList: some View {
        GlassCard(radius: 22, padding: 14) {
            DisclosureGroup(isExpanded: $sajdahs) {
                ForEach(mushaf.sajdahs, id: \.self) { i in
                    let v = mushaf.verses[i]
                    Button { open(ReaderTarget(page: mushaf.page(ofVerse: i), verse: i)) } label: {
                        HStack { Text("\(mushaf.surahs[v.sura - 1].title) · \(model.number(v.aya))"); Spacer(); Text(model.number(mushaf.page(ofVerse: i))).foregroundStyle(Ui.secondary) }
                            .font(.subheadline).frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            } label: { Label(T("index_sajdahs_ios", model.number(mushaf.sajdahs.count)), systemImage: "bookmark.square").font(.headline).foregroundStyle(Ui.text) }
        }
    }

    // MARK: Marks and notes

    @ViewBuilder private var marks: some View {
        let q = model.worship.quran, m = mushaf
        if q.bookmarks.isEmpty && q.highlights.isEmpty && q.verses.isEmpty && q.notes.isEmpty {
            ContentUnavailableView(T("mushaf_marks_none"), systemImage: "bookmark")
        }
        ForEach(q.bookmarks.sorted { $0.date > $1.date }) { b in
            Button { open(ReaderTarget(page: b.page)) } label: {
                GlassCard(radius: 22, padding: 14, interactive: true) {
                    HStack { Image(systemName: "bookmark.fill").foregroundStyle(Ui.coral); Text(m.surah(on: b.page).name).font(.custom(MushafFont.name, size: 20)); Spacer(); Text(model.number(b.page)).foregroundStyle(Ui.secondary) }
                }
            }.buttonStyle(.plain)
            .contextMenu { Button(role: .destructive) { model.record { $0.quran.bookmarks.removeAll { $0.page == b.page } } } label: { Label(T("mushaf_mark_remove"), systemImage: "bookmark.slash") } }
        }
        let noted = q.notes.keys.sorted().filter { m.verses.indices.contains($0) }
        let kept = q.verses.sorted().filter { m.verses.indices.contains($0) && q.notes[$0] == nil }
        let coloured = q.highlights.keys.sorted().filter { m.verses.indices.contains($0) && q.notes[$0] == nil && !q.verses.contains($0) }
        ForEach(noted, id: \.self) { v in verseRow(v, color: q.highlights[v], note: q.notes[v]) }
        ForEach(kept, id: \.self) { v in verseRow(v, color: nil) }
        ForEach(coloured, id: \.self) { v in verseRow(v, color: q.highlights[v]) }
    }

    // MARK: Search

    @ViewBuilder private var results: some View {
        let m = mushaf, jumps = m.jumps(search.query), names = m.surahs(named: search.query), found = search.found
        ForEach(jumps, id: \.self) { jump($0) }
        ForEach(names.prefix(8)) { surahCard($0) }
        // Said only once the search has ended, and never under a surah or a page that was found.
        if !found.isEmpty { Text(T("mushaf_search_count", model.number(found.count) + (found.count >= 200 ? "+" : ""))).font(.footnote).foregroundStyle(Ui.secondary) }
        else if names.isEmpty, jumps.isEmpty, search.searched == search.query { ContentUnavailableView(T("mushaf_search_none"), systemImage: "magnifyingglass", description: Text(t: "mushaf_search_tips_ios")) }
        ForEach(found, id: \.self) { verseRow($0, color: nil, match: search.searched) }
    }
    @ViewBuilder private func jump(_ j: Mushaf.Jump) -> some View {
        switch j {
        case .verse(let i): verseRow(i, color: nil)
        case .surah(let n): surahCard(mushaf.surahs[n - 1])
        case .page(let p): place(T("mushaf_open_page_ios", model.number(p)), mushaf.surah(on: p).title, "book") { open(ReaderTarget(page: p)) }
        case .juz(let n): place(T("juz_ios", model.number(n)), surah(at: mushaf.quarterStarts[(n - 1) * 8]).title, "square.stack.3d.up") { open(ReaderTarget(page: mushaf.page(ofJuz: n), verse: mushaf.quarterStarts[(n - 1) * 8])) }
        case .hizb(let n): place(hizbLabel((n - 1) * 4, model), surah(at: mushaf.quarterStarts[(n - 1) * 4]).title, "square.stack.3d.up") { open(ReaderTarget(page: mushaf.page(ofHizb: n), verse: mushaf.quarterStarts[(n - 1) * 4])) }
        }
    }
    private func surah(at verse: Int) -> Mushaf.Surah { mushaf.surahs[mushaf.verses[verse].sura - 1] }
    private func surahCard(_ s: Mushaf.Surah) -> some View {
        Button { go(s) } label: { GlassCard(radius: 22, padding: 14, interactive: true) { SurahRow(surah: s) } }.buttonStyle(.plain).contextMenu { PinButton(surah: s.number); QuizSurahButton(surah: s.number) }
    }
    private func place(_ title: String, _ detail: String, _ symbol: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            GlassCard(radius: 22, padding: 14, interactive: true) { HStack { Label(title, systemImage: symbol); Spacer(); Text(detail).font(.subheadline).foregroundStyle(Ui.secondary) } }
        }.buttonStyle(.plain)
    }
    /// The verse with what was searched for in colour.
    private func shown(_ text: String, _ match: String?) -> AttributedString {
        var a = AttributedString(text)
        guard let match, let r = Mushaf.match(match, in: text) else { return a }
        if let from = AttributedString.Index(r.lowerBound, within: a), let to = AttributedString.Index(r.upperBound, within: a), from < to { a[from..<to].foregroundColor = Ui.mint }
        return a
    }
    private func tint(_ color: Int?) -> Color? {
        guard let color, MushafPageView.marks.indices.contains(color) else { return nil }
        return Color(hex: MushafPageView.marks[color])
    }
    private func verseRow(_ index: Int, color: Int?, note: String? = nil, match: String? = nil) -> some View {
        let m = mushaf, v = m.verses[index], q = model.worship.quran
        let plain = v.text + "\n" + citation(m.surahs[v.sura - 1], v.aya), page = m.page(ofVerse: index)
        return Button { open(ReaderTarget(page: page, verse: index)) } label: {
            GlassCard(radius: 22, padding: 14, tint: tint(color), interactive: true) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(shown(v.text, match)).font(.custom(MushafFont.name, size: 20)).lineLimit(match == nil ? 2 : 4).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
                    if let note { Label(note, systemImage: "note.text").font(.subheadline).lineLimit(4).foregroundStyle(Ui.text) }
                    HStack { Text("\(m.surahs[v.sura - 1].title) · \(model.number(v.aya))"); Spacer(); Text(T("mushaf_open_page_ios", model.number(page))) }.font(.caption).foregroundStyle(Ui.secondary)
                }.multilineTextAlignment(.leading)
            }
        }.buttonStyle(.plain)
        // What was written by hand is not lost to a stray touch.
        .confirmationDialog(T("note_delete_ios"), isPresented: Binding(get: { note != nil && doomed == index }, set: { if !$0 { doomed = nil } }), titleVisibility: .visible) {
            Button(T("note_delete_ios"), role: .destructive) { model.record { $0.quran.notes[index] = nil }; doomed = nil }
        }
        .contextMenu {
            Button { UIPasteboard.general.string = plain } label: { Label(T("mushaf_copy"), systemImage: "doc.on.doc") }
            ShareLink(item: plain) { Label(T("share_link_ios"), systemImage: "square.and.arrow.up") }
            // Revise it by heart: the page opens with its words covered.
            Button { model.prefs.mushafFlow = false; open(ReaderTarget(page: page, verse: index, memorise: true)) } label: { Label(T("mushaf_memorize"), systemImage: "eye.slash") }
            if note != nil { Button(role: .destructive) { doomed = index } label: { Label(T("note_delete_ios"), systemImage: "trash") } }
            if color != nil || q.verses.contains(index) {
                Button(role: .destructive) {
                    model.record { s in if color != nil { s.quran.highlights[index] = nil } else { s.quran.verses.remove(index) } }
                } label: { Label(T("mushaf_mark_remove"), systemImage: "bookmark.slash") }
            }
        }
    }
}

/// «ربع الحزب ١٢», as the margin of the mushaf says it.
@MainActor func hizbLabel(_ quarter: Int, _ model: AppModel) -> String { T("hizb_\(quarter % 4)_ios", model.number(quarter / 4 + 1)) }

/// Going elsewhere without leaving the reader: the index, the search, and a slider over the pages.
struct MushafJump: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var search = MushafSearch()
    @State private var slide: Double
    let page: Int
    let open: (ReaderTarget) -> Void
    init(page: Int, open: @escaping (ReaderTarget) -> Void) { self.page = page; self.open = open; _slide = State(initialValue: Double(page)) }
    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    if let m = model.mushaf {
                        if search.query.isEmpty { pages(m) }
                        MushafIndex(mushaf: m, search: search) { leave($0) }
                    }
                }
                .padding(.horizontal, 18).padding(.bottom, 30).frame(maxWidth: 720).frame(maxWidth: .infinity)
            }
            .background { BrandBackground() }
            .navigationTitle(T("mushaf_go_ios")).navigationBarTitleDisplayMode(.inline)
            .searchable(text: $search.query, placement: .navigationBarDrawer(displayMode: .always), prompt: T("mushaf_search_all_ios"))
            .onChange(of: search.query) { _, _ in search.run(model.mushaf) }
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
        }
    }
    private func leave(_ t: ReaderTarget) { dismiss(); open(t) }
    private func pages(_ m: Mushaf) -> some View {
        let p = min(max(Int(slide.rounded()), 1), Mushaf.pages)
        return GlassCard(radius: 22, padding: 16) {
            VStack(spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(m.surah(on: p).title).font(.headline)
                        Text(T("mushaf_last_ios", model.number(p), model.number(m.juz(of: p)))).font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Spacer()
                    Button { leave(ReaderTarget(page: p)) } label: { Text(t: "mushaf_go_page_ios").font(.subheadline.weight(.semibold)) }.prominent().disabled(p == page)
                }
                // The first page on the right, as in the mushaf.
                Slider(value: $slide, in: 1...604, step: 1).tint(Madar.green).environment(\.layoutDirection, .rightToLeft)
                    .accessibilityLabel(T("mushaf_go_page_ios")).accessibilityValue(model.number(p)).accessibilityIdentifier("reader.slider")
            }
        }
    }
}

/// How the reading goes: days, months and runs, from what is kept on the phone.
struct ReadingStatsView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        ToolPage(title: "stats_title_ios", settings: .reading) {
            numbers
            lastDays
            months
            khatmas
            Text(t: "stats_note_ios").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
        }
    }
    private var month: [CivilDate] { let day = model.day; return (0..<30).reversed().map { day.adding(days: -$0) } }
    private var numbers: some View {
        let w = model.worship, day = model.day, sum = w.pages(day, last: 30), days = month.filter { w.pagesToday($0) > 0 }.count
        return LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            stat("stats_week_ios", w.pages(day, last: 7), "calendar")
            stat("stats_month_ios", sum, "calendar.badge.clock")
            stat("stats_streak_ios", w.quranStreak(day), "flame.fill")
            stat("stats_best_ios", w.quranBest(day), "trophy.fill")
            stat("stats_average_ios", days == 0 ? 0 : Int((Double(sum) / Double(days)).rounded()), "book.pages")
            stat("stats_khatmas_ios", w.quran.khatmas, "checkmark.seal.fill")
        }
    }
    private var lastDays: some View {
        let w = model.worship, list = month, top = max(list.map { w.pagesToday($0) }.max() ?? 1, 1), goal = w.goal(model.day)
        let said = T("stats_days_ios", model.number(list.filter { w.pagesToday($0) > 0 }.count), model.number(30))
        return GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text(t: "stats_last30_ios").font(.headline)
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(list, id: \.self) { d in bar(w.pagesToday(d), top, goal) }
                }.frame(height: 112, alignment: .bottom).accessibilityHidden(true)
                Text(said).font(.caption).foregroundStyle(Ui.secondary)
                Text(t: "stats_gold_ios").font(.caption).foregroundStyle(Ui.secondary)
            }
        }
    }
    private func bar(_ n: Int, _ top: Int, _ goal: Int) -> some View {
        let color = n == 0 ? Color.primary.opacity(0.08) : n >= goal ? Madar.gold : Madar.green
        return RoundedRectangle(cornerRadius: 3, style: .continuous).fill(color).frame(height: max(CGFloat(n) / CGFloat(top) * 110, 5)).frame(maxWidth: .infinity)
    }
    @ViewBuilder private var months: some View {
        let sums = monthly, most = max(sums.map(\.pages).max() ?? 1, 1)
        if !sums.isEmpty {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t: "stats_months_ios").font(.headline)
                    ForEach(sums) { m in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack { Text(name(m.month)); Spacer(); Text(T("quran_pages", model.number(m.pages))).foregroundStyle(Ui.secondary) }.font(.subheadline)
                            StageBar(value: Double(m.pages) / Double(most), color: Madar.green, height: 6, dot: false)
                        }.accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
    private struct Month: Identifiable { let month: String, pages: Int; var id: String { month } }
    private var monthly: [Month] {
        var sums: [String: Int] = [:]
        for (day, n) in model.worship.quran.days where n > 0 { sums[String(day.prefix(7)), default: 0] += n }
        return sums.sorted { $0.key > $1.key }.prefix(12).map { Month(month: $0.key, pages: $0.value) }
    }
    @ViewBuilder private var khatmas: some View {
        let log = model.worship.quran.khatmaLog
        if !log.isEmpty {
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t: "khatma_log_title").font(.headline)
                    ForEach(Array(log.enumerated()), id: \.offset) { _, k in
                        HStack {
                            Text(CivilDate(iso: k.date).map { format("dMMMMyyyy", $0) } ?? k.date)
                            Spacer()
                            if k.days > 0 { Text(NajwaFormat.agree(model.number(k.days) + " " + T("log_days"))).foregroundStyle(Ui.secondary) }
                        }.font(.subheadline)
                    }
                }
            }
        }
    }
    private func stat(_ key: String, _ value: Int, _ symbol: String) -> some View {
        GlassCard(radius: 22, padding: 14) {
            HStack(spacing: 12) {
                SoftBadge(symbol: symbol, size: 36)
                VStack(alignment: .leading, spacing: 0) { Text(model.number(value)).font(.title3.weight(.bold)); Text(t: key).font(.caption).foregroundStyle(Ui.secondary).lineLimit(2).minimumScaleFactor(0.8) }
                Spacer(minLength: 0)
            }
        }.accessibilityElement(children: .combine)
    }
    private func format(_ template: String, _ d: CivilDate) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian); f.timeZone = TimeZone(identifier: "UTC")
        f.setLocalizedDateFormatFromTemplate(template)
        return NajwaFormat.render(f.string(from: d.utcStart.addingTimeInterval(43_200)), model.prefs.digits)
    }
    private func name(_ month: String) -> String { CivilDate(iso: month + "-01").map { format("MMMMyyyy", $0) } ?? month }
}
