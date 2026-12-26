import SwiftUI
import NajwaCore

// «بصيرة»: doors, branches and short lessons. A light that grows with each lesson read; nobody is ranked and no reward is counted for it.

/// Najwa's mark with a star for each door around it: a star lights with the first lesson, and is whole when its door is finished.
struct LearnSky: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    /// How much of each door has been read, from 0 to 1.
    let doors: [Double]
    @State private var arrived = false
    var body: some View {
        let accent = WidgetPalette(light: scheme == .light).accent(.iqama), mint = WidgetPalette(light: scheme == .light).accent(.adhan)
        GeometryReader { g in
            let d = min(g.size.width, g.size.height), n = max(doors.count, 1)
            ZStack {
                ForEach([0.30, 0.40], id: \.self) { r in Circle().stroke(accent.opacity(r > 0.35 ? 0.34 : 0.18), style: StrokeStyle(lineWidth: 1, dash: r > 0.35 ? [] : [2, 4])).frame(width: d * r * 2, height: d * r * 2) }
                ForEach(doors.indices, id: \.self) { i in
                    let v = doors[i], dot = d * (v >= 1 ? 0.062 : v > 0 ? 0.050 : 0.030)
                    ZStack {
                        if v > 0 { Circle().fill(accent.opacity(0.22)).frame(width: dot * 2, height: dot * 2) }
                        Circle().fill(v >= 1 ? accent : v > 0 ? accent.opacity(0.75) : accent.opacity(0.38)).frame(width: dot, height: dot)
                    }
                    .offset(y: -d * (i.isMultiple(of: 2) ? 0.40 : 0.30))
                    .rotationEffect(.degrees(Double(i) / Double(n) * 360 - (arrived || still ? 0 : 120)))
                }
                Circle().fill(RadialGradient(colors: [accent.opacity(0.36), accent.opacity(0)], center: .center, startRadius: 0, endRadius: d * 0.27)).frame(width: d * 0.54, height: d * 0.54)
                Circle().fill(LinearGradient(colors: [Color(hex: AccentStyle.current.fill), Color(hex: AccentStyle.current.nightStart)], startPoint: .top, endPoint: .bottom)).frame(width: d * 0.31, height: d * 0.31)
                    .overlay { Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
                    .shadow(color: mint.opacity(0.3), radius: d * 0.05)
                NajwaMark().fill(LinearGradient(colors: [.white, Color(hex: AccentStyle.current.dark)], startPoint: .top, endPoint: .bottom)).frame(width: d * 0.11, height: d * 0.135)
            }
            .frame(width: g.size.width, height: g.size.height)
        }
        .environment(\.layoutDirection, .leftToRight)
        .onAppear { withAnimation(.smooth(duration: 1.4)) { arrived = true } }
        .accessibilityHidden(true)
    }
}

/// «بصيرة» as a whole: the lessons, and the challenge as a page of its own over them.
/// The doors that belong together stand together under one heading; one that no heading names stands with the last.
struct LearnShelf: Identifiable {
    let id: String, doors: [LearnDoor]
    static let all: [(String, [String])] = [
        ("learn_shelf_faith", ["asma", "islam", "tawhid", "iman", "anbiya"]), ("learn_shelf_word", ["quran", "suwar", "hadith", "nawawi"]), ("learn_shelf_prophet", ["seerah", "shamail", "sahaba"]),
        ("learn_shelf_worship", ["tahara", "salah", "sawm", "hajj", "muamalat"]), ("learn_shelf_heart", ["adab", "qulub", "dhikr"]), ("learn_shelf_people", ["walidayn", "usra", "ikhwa", "suhba", "mara"]), ("learn_shelf_after", ["akhira", "qabr", "janna", "nar"]),
    ]
    static func of(_ doors: [LearnDoor]) -> [LearnShelf] {
        let named = Set(all.flatMap(\.1))
        return all.enumerated().map { i, s in LearnShelf(id: s.0, doors: doors.filter { s.1.contains($0.id) || (i == all.count - 1 && !named.contains($0.id)) }) }.filter { !$0.doors.isEmpty }
    }
}

struct LearnPlace: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let open = model.tab == .quiz
        ZStack {
            LearnView().accessibilityHidden(open).onAppear { Discover.shared.meet(.learn) }
            if open { QuizView().transition(still ? .opacity : .move(edge: .trailing)).zIndex(1).onAppear { Discover.shared.meet(.quiz) } }
        }
        .animation(still ? nil : .snappy(duration: 0.3), value: open)
    }
}

/// The door to the challenge, with its own cup: today's question while it waits, else what was reached.
struct LearnChallengeCard: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let streak = quiz.state.streak(model.quizDay), accent = WidgetPalette(light: false).accent(.iqama)
        Button { model.tab = .quiz } label: {
            let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 15))
            line {
                ZStack {
                    RoundedRectangle(cornerRadius: 17, style: .continuous).fill(LinearGradient(colors: [Color(hex: 0xF4DE9E), Color(hex: 0xC79A43)], startPoint: .top, endPoint: .bottom))
                        .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(.white.opacity(0.45), lineWidth: 1) }
                    Image(systemName: "trophy.fill").font(.system(size: 26, weight: .semibold)).foregroundStyle(Color(hex: AccentStyle.current.nightStart))
                }
                .frame(width: 58, height: 58).shadow(color: accent.opacity(0.35), radius: 10).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(t: "tab_quiz").font(.title3.weight(.bold)).foregroundStyle(.white)
                    Text(t: model.dailyWaits ? "learn_quiz_waits" : "learn_quiz_line").font(.footnote).foregroundStyle(.white.opacity(0.82)).fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                HStack(spacing: 9) {
                    if streak > 1 { Label { Text(model.number(streak)) } icon: { Image(systemName: "flame.fill") }.font(.subheadline.weight(.semibold)).foregroundStyle(accent) }
                    Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(.white.opacity(0.7)).accessibilityHidden(true)
                }
            }
            .padding(16)
            .background {
                ZStack {
                    LinearGradient(colors: [Color(hex: AccentStyle.current.fill), Color(hex: AccentStyle.current.nightStart)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    ForEach([150.0, 230.0], id: \.self) { d in Circle().stroke(.white.opacity(0.09), lineWidth: 1).frame(width: d, height: d) }.frame(maxWidth: .infinity, alignment: .leading).offset(x: -46)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1) }
        }
        .buttonStyle(QuizPress()).accessibilityElement(children: .combine).accessibilityIdentifier("learn.quiz")
    }
}

struct LearnView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var learn = LearnModel.shared
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.colorScheme) private var scheme
    @State private var query = ""
    @State private var wide = false
    @State private var about = false
    @ScaledMetric(relativeTo: .title2) private var orbit = 136.0

    var body: some View {
        NavigationStack(path: $learn.path) {
            QuizPage {
                if let library = learn.library {
                    if query.trimmingCharacters(in: .whitespaces).isEmpty {
                        hero(library)
                        LearnChallengeCard()
                        if let l = library.next(learn.state) { following(l, library) } else { finished }
                        kids
                        if learn.state.kids { QuizKidsCard() }
                        ForEach(LearnShelf.of(library.doors)) { shelf in
                            SectionTitle(key: shelf.id).padding(.top, 8)
                            doors(shelf.doors, library)
                        }
                        if !learn.state.saved.compactMap(library.lesson).isEmpty { saved(library) }
                        foot
                    } else { found(library.search(query), library) }
                } else { ProgressView().frame(maxWidth: .infinity, minHeight: 260) }
            }
            .onGeometryChange(for: Bool.self) { $0.size.width >= 680 } action: { wide = $0 }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: Text(t: "learn_search"))
            .navigationTitle(T("tab_learn")).navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: LearnRoute.self) { r in
                switch r {
                case .door(let id): if let d = learn.library?.doors.first(where: { $0.id == id }) { LearnDoorView(door: d) }
                case .lesson(let id): if let l = learn.library?.lesson(id) { LessonView(lesson: l).id(id) }
                case .saved: LearnSavedView()
                }
            }
            .sheet(isPresented: $about) { LearnAbout() }
        }
        .modifier(QuizVerseHost(over: .learn))
        .task { await learn.load(); await model.loadMushaf(); await QuizModel.shared.load() }
        .onChange(of: model.arrivals) { _, _ in about = false }
    }

    private func hero(_ library: Library) -> some View {
        let palette = WidgetPalette(light: scheme == .light), accent = palette.accent(.iqama), done = library.order.count { learn.state.done[$0] != nil }
        return VStack(alignment: .leading, spacing: 0) {
            let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 14)) : AnyLayout(HStackLayout(alignment: .center, spacing: 10))
            line {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 7) {
                        Circle().fill(accent).frame(width: 7, height: 7).accessibilityHidden(true)
                        Text(t: "learn_kicker").font(.footnote.weight(.semibold)).foregroundStyle(accent)
                    }
                    Text(t: "learn_headline").font(.system(.title, weight: .bold)).foregroundStyle(palette.text).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    Text(t: "learn_tagline").font(.footnote).foregroundStyle(palette.secondary).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                LearnSky(doors: library.doors.map { let p = library.progress($0, learn.state); return Double(p.done) / Double(max(p.total, 1)) }).frame(width: min(orbit, 176), height: min(orbit, 176))
            }
            // The section's name, from the mushaf itself: «قل هذه سبيلي أدعو إلى الله على بصيرة».
            if let m = model.mushaf, let words = m.passage("12:108", words: "1-8") {
                VStack(spacing: 3) {
                    Text(quizArabic(words, model.prefs, scripture: true)).font(DhikrFont.font(.naskh, 23)).foregroundStyle(palette.text).multilineTextAlignment(.center).minimumScaleFactor(0.6).padding(.vertical, -3)
                    Text(citation(m.surahs[11], 108)).font(.caption).foregroundStyle(palette.secondary)
                }
                .frame(maxWidth: .infinity).environment(\.layoutDirection, .rightToLeft).padding(.top, 10).accessibilityElement(children: .combine)
            }
            Rectangle().fill(accent.opacity(0.18)).frame(height: 1).padding(.vertical, 13)
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(done == 0 ? T("learn_begin_hint") : T("learn_read_of", model.number(done), model.number(library.order.count))).font(.footnote.weight(.medium)).foregroundStyle(palette.text)
                    Spacer(minLength: 8)
                    let today = learn.state.today(CivilDate(model.now, in: model.prefs.city.timeZone))
                    if today > 0 { Label { Text(T("learn_today", model.number(today))) } icon: { Image(systemName: "sparkles") }.font(.caption).foregroundStyle(accent) }
                }
                if done > 0 { LearnBar(value: Double(done) / Double(max(library.order.count, 1)), color: accent) }
            }
        }
        .multilineTextAlignment(.leading).padding(.horizontal, 20).padding(.vertical, 18).quizSky(.iqama, radius: 32)
    }
    private func following(_ l: Lesson, _ library: Library) -> some View {
        let begun = learn.state.last == l.id
        return GlassCard(tint: Madar.green) {
            VStack(alignment: .leading, spacing: 13) {
                HStack(spacing: 13) {
                    SoftBadge(symbol: library.door(of: l.id)?.symbol ?? "book", size: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: begun ? "learn_continue" : learn.state.done.isEmpty ? "learn_first" : "learn_next").font(.caption.weight(.semibold)).foregroundStyle(Ui.mint)
                        Text(quizArabic(l.title, model.prefs)).font(.headline).foregroundStyle(Ui.text)
                        Text([library.door(of: l.id)?.title, library.branch(of: l.id)?.title].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(Ui.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading)
                    Text(T("minutes_ios", model.number(l.minutes))).font(.caption).foregroundStyle(Ui.secondary)
                }.accessibilityElement(children: .combine)
                Button { learn.open(l.id) } label: { Text(t: begun ? "learn_go_on" : "learn_open").font(.headline).frame(maxWidth: .infinity, minHeight: 32) }.prominent().accessibilityIdentifier("learn.next")
            }.multilineTextAlignment(.leading)
        }
    }
    private var finished: some View {
        GlassCard(tint: Madar.gold) {
            Label { Text(t: "learn_all_done").font(.subheadline.weight(.semibold)) } icon: { Image(systemName: "checkmark.seal.fill").foregroundStyle(Ui.amber) }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private var kids: some View {
        GlassCard(padding: 14) {
            Toggle(isOn: $learn.state.kids) {
                HStack(spacing: 12) {
                    SoftBadge(symbol: "figure.and.child.holdinghands", color: Ui.amber)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(t: "learn_kids").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                        Text(t: "learn_kids_help").font(.caption).foregroundStyle(Ui.secondary)
                    }
                }
            }.tint(Ui.fill).accessibilityIdentifier("learn.kids")
        }
    }
    private func doors(_ all: [LearnDoor], _ library: Library) -> some View {
        let columns = type.isAccessibilitySize ? 1 : wide ? 3 : 2
        return Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(Array(stride(from: 0, to: all.count, by: columns)), id: \.self) { row in
                GridRow {
                    ForEach(all[row..<min(row + columns, all.count)]) { d in
                        let p = library.progress(d, learn.state)
                        Button { learn.path = [.door(d.id)] } label: { LearnDoorCard(door: d, done: p.done, total: p.total, prefs: model.prefs) }.buttonStyle(QuizPress()).accessibilityIdentifier("learn.door." + d.id)
                            // The last of a shelf takes the room that is left in its row.
                            .gridCellColumns(d.id == all.last?.id ? columns - (all.count - 1) % columns : 1)
                    }
                }
            }
        }
    }
    private func saved(_ library: Library) -> some View {
        Button { learn.path = [.saved] } label: {
            GlassCard(interactive: true) {
                HStack(spacing: 13) {
                    SoftBadge(symbol: "bookmark.fill")
                    Text(t: "learn_saved").font(.headline).foregroundStyle(Ui.text).frame(maxWidth: .infinity, alignment: .leading)
                    Text(model.number(learn.state.saved.compactMap(library.lesson).count)).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.secondary)
                    Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
                }
            }
        }.buttonStyle(QuizPress()).accessibilityIdentifier("learn.saved")
    }
    private var foot: some View {
        VStack(spacing: 8) {
            if Locale.current.language.languageCode?.identifier != "ar" { Text(t: "learn_arabic_note").font(.caption).foregroundStyle(Ui.secondary) }
            Button { about = true } label: { Label(T("learn_about"), systemImage: "checkmark.shield").font(.footnote.weight(.semibold)).foregroundStyle(Ui.mint).frame(minHeight: 44) }.buttonStyle(.plain).accessibilityIdentifier("learn.about")
        }.multilineTextAlignment(.center).padding(.top, 6)
    }
    @ViewBuilder private func found(_ list: [Lesson], _ library: Library) -> some View {
        if list.isEmpty { ContentUnavailableView(T("learn_none"), systemImage: "magnifyingglass", description: Text(t: "learn_none_help")).padding(.top, 40) }
        else { GlassCard(padding: 6) { LearnRows(lessons: list, library: library, showDoor: true) } }
    }
}

/// How much has been read, as a quiet bar.
struct LearnBar: View {
    let value: Double, color: Color
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(color.opacity(0.18))
                Capsule().fill(color).frame(width: value <= 0 ? 0 : max(g.size.width * min(value, 1), 6))
            }
        }.frame(height: 6).accessibilityHidden(true)
    }
}

struct LearnDoorCard: View {
    let door: LearnDoor, done: Int, total: Int, prefs: Preferences
    var body: some View {
        let whole = done == total
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                SoftBadge(symbol: door.symbol, color: whole ? Ui.amber : Ui.mint, size: 44)
                Spacer(minLength: 4)
                if whole { Image(systemName: "checkmark.seal.fill").foregroundStyle(Ui.amber).accessibilityHidden(true) }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(quizArabic(door.title, prefs)).font(.headline).foregroundStyle(Ui.text).fixedSize(horizontal: false, vertical: true)
                Text(quizArabic(door.line, prefs)).font(.caption).foregroundStyle(Ui.secondary).lineLimit(3).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            VStack(alignment: .leading, spacing: 5) {
                Text(done == 0 ? T("learn_lessons", NajwaFormat.number(total, prefs)) : T("day_of_five", NajwaFormat.number(done, prefs), NajwaFormat.number(total, prefs))).font(.caption2.weight(.medium)).foregroundStyle(Ui.secondary)
                LearnBar(value: Double(done) / Double(max(total, 1)), color: whole ? Ui.amber : Ui.mint)
            }
        }
        .multilineTextAlignment(.leading).padding(15).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .glassEffect(whole ? .regular.interactive().tint(Madar.gold.opacity(0.16)) : .regular.interactive(), in: .rect(cornerRadius: 24, style: .continuous))
        .contentShape(Rectangle()).accessibilityElement(children: .combine)
    }
}

/// Lessons, one under another, joined by a thread as they are walked through.
struct LearnRows: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var learn = LearnModel.shared
    let lessons: [Lesson], library: Library
    var showDoor = false
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(lessons.enumerated()), id: \.element.id) { i, l in
                let done = learn.state.done[l.id] != nil
                Button { if showDoor { learn.open(l.id) } else { learn.path.append(.lesson(l.id)) } } label: {
                    HStack(spacing: 13) {
                        ZStack {
                            if !showDoor {
                                VStack(spacing: 0) {
                                    Rectangle().fill(i == 0 ? .clear : Ui.border).frame(width: 1.5)
                                    Rectangle().fill(i == lessons.count - 1 ? .clear : Ui.border).frame(width: 1.5)
                                }
                            }
                            Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(done ? Ui.mint : Ui.secondary.opacity(0.7)).background(Circle().fill(Ui.surface).padding(1))
                        }.frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(quizArabic(l.title, model.prefs)).font(.body.weight(.medium)).foregroundStyle(Ui.text)
                            Text(showDoor ? [library.door(of: l.id)?.title, library.branch(of: l.id)?.title].compactMap { $0 }.joined(separator: " · ") : T("minutes_ios", model.number(l.minutes))).font(.caption).foregroundStyle(Ui.secondary)
                        }.multilineTextAlignment(.leading).padding(.vertical, 11).frame(maxWidth: .infinity, alignment: .leading)
                        if learn.state.saved.contains(l.id) { Image(systemName: "bookmark.fill").font(.caption).foregroundStyle(Ui.amber).accessibilityLabel(T("learn_saved")) }
                        Image(systemName: "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
                    }
                    .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 12).contentShape(Rectangle())
                }
                .buttonStyle(QuizPress()).accessibilityElement(children: .combine).accessibilityValue(done ? T("learn_done_label") : "").accessibilityIdentifier("learn.lesson." + l.id)
            }
        }
    }
}

/// A door: its branches, and the lessons inside each.
struct LearnDoorView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var learn = LearnModel.shared
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    let door: LearnDoor
    @State private var open: Set<String> = []
    var body: some View {
        let palette = WidgetPalette(light: scheme == .light), accent = palette.accent(.iqama)
        QuizPage {
            if let library = learn.library {
                let p = library.progress(door, learn.state)
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        Image(systemName: door.symbol).font(.system(size: 26, weight: .semibold)).foregroundStyle(accent).frame(width: 60, height: 60).background(accent.opacity(0.14), in: Circle()).overlay { Circle().strokeBorder(accent.opacity(0.35), lineWidth: 1) }.accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(quizArabic(door.title, model.prefs)).font(.title2.weight(.bold)).foregroundStyle(palette.text).accessibilityAddTraits(.isHeader)
                            Text(quizArabic(door.line, model.prefs)).font(.subheadline).foregroundStyle(palette.secondary)
                        }.frame(maxWidth: .infinity, alignment: .leading)
                    }
                    LearnBar(value: Double(p.done) / Double(max(p.total, 1)), color: accent)
                    Text(T("learn_read_of", model.number(p.done), model.number(p.total))).font(.caption).foregroundStyle(palette.secondary)
                }
                .multilineTextAlignment(.leading).padding(18).quizSky(.iqama, radius: 28)
                ForEach(Array(door.branches.enumerated()), id: \.element.id) { i, b in branch(i, b, library) }
            }
        }
        .navigationTitle(door.title).navigationBarTitleDisplayMode(.inline)
        .onAppear { if open.isEmpty { open = [(door.branches.first { $0.lessons.contains { learn.state.done[$0.id] == nil } } ?? door.branches[0]).id] } }
    }
    private func branch(_ i: Int, _ b: LearnBranch, _ library: Library) -> some View {
        let done = b.lessons.count { learn.state.done[$0.id] != nil }, shown = open.contains(b.id)
        return GlassCard(padding: 6) {
            VStack(spacing: 0) {
                Button { withAnimation(still ? nil : .snappy(duration: 0.28)) { if shown { open.remove(b.id) } else { open.insert(b.id) } } } label: {
                    HStack(spacing: 13) {
                        ZStack {
                            Ring(value: Double(done) / Double(max(b.lessons.count, 1)), color: done == b.lessons.count ? Ui.amber : Ui.mint, width: 3)
                            Text(model.number(i + 1)).font(.system(.subheadline, design: .rounded, weight: .bold)).foregroundStyle(Ui.text).minimumScaleFactor(0.5).padding(6)
                        }.frame(width: 40, height: 40).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(quizArabic(b.title, model.prefs)).font(.headline).foregroundStyle(Ui.text)
                            Text(quizArabic(b.line, model.prefs)).font(.caption).foregroundStyle(Ui.secondary)
                        }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                        Image(systemName: "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).rotationEffect(.degrees(shown ? 180 : 0)).accessibilityHidden(true)
                    }.padding(12).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityElement(children: .combine).accessibilityValue(T("learn_read_of", model.number(done), model.number(b.lessons.count))).accessibilityHint(T(shown ? "learn_fold" : "learn_unfold")).accessibilityIdentifier("learn.branch." + b.id)
                if shown {
                    Rectangle().fill(Ui.border.opacity(0.7)).frame(height: 1).padding(.horizontal, 12)
                    LearnRows(lessons: b.lessons, library: library).padding(.vertical, 4)
                }
            }
        }
    }
}

struct LearnSavedView: View {
    @ObservedObject private var learn = LearnModel.shared
    var body: some View {
        QuizPage {
            if let library = learn.library {
                let list = learn.state.saved.reversed().compactMap(library.lesson)
                if list.isEmpty { ContentUnavailableView(T("learn_saved_none"), systemImage: "bookmark").padding(.top, 60) }
                else { GlassCard(padding: 6) { LearnRows(lessons: list, library: library, showDoor: true) } }
            }
        }
        .navigationTitle(T("learn_saved")).navigationBarTitleDisplayMode(.inline)
    }
}

/// Where the lessons come from, said plainly.
struct LearnAbout: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach([("book.pages", "learn_about_quran"), ("text.quote", "learn_about_hadith"), ("books.vertical", "learn_about_books"), ("exclamationmark.bubble", "learn_about_honest"), ("person.fill.questionmark", "learn_about_ask")], id: \.1) { symbol, key in
                        HStack(alignment: .top, spacing: 14) {
                            SoftBadge(symbol: symbol)
                            Text(t: key).font(.callout).foregroundStyle(Ui.text).lineSpacing(4).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }.padding(20)
            }
            .background { BrandBackground() }
            .navigationTitle(T("learn_about")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
        }
        .presentationDetents([.medium, .large])
    }
}
