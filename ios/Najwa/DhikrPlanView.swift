import SwiftUI
import WidgetKit
import NajwaCore

/// The changing adhkar: the widget in sight, what it shows and how many a day. Everything else waits one touch away.
struct DhikrPlanView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.dynamicTypeSize) private var type
    /// «Another one», here only: the widget itself goes on as it was.
    @State private var skip = 0
    @State private var picture: Dhikr?
    private var plan: DhikrPlan { model.prefs.dhikr }

    var body: some View {
        let shown = DhikrStage.shown(model.prefs, model.now, skip)
        Form {
            Section {
                VStack(spacing: 12) {
                    DhikrStage(prefs: model.prefs, date: model.now, skip: skip)
                    actions(shown)
                    DhikrNowButton(skip: skip)
                }
                // Room for the shadows, which a row would cut.
                .padding(.horizontal, 4).padding(.top, 6).padding(.bottom, 4)
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            }
            Section {
                DhikrReadyGrid(plan: $model.prefs.dhikr, prefs: model.prefs)
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            } header: { Text(t: "dhikr_ready_title") } footer: { Text(DhikrSay.ready(plan)).contentTransition(.opacity) }
            Section { DhikrPerDay(plan: $model.prefs.dhikr, prefs: model.prefs) } header: { Text(t: "dhikr_per_day_title") }
            Section {
                row("dhikr_contents_title", "checklist", DhikrSay.share(plan, model.prefs), "dhikr.contents") { DhikrContentsPage() }
                row("dhikr_time_title", "clock.arrow.trianglehead.counterclockwise.rotate.90", DhikrSay.wait(plan.minutes, model.prefs), "dhikr.time") { DhikrTimePage() }
                row("dhikr_look_title", "paintpalette", T("dhikr_paper_" + plan.paper.rawValue.lowercased()), "dhikr.look") { DhikrLookPage(skip: skip) }
            }
            Section {
                DisclosureGroup {
                    Label(T("widget_step3"), systemImage: "lock.display")
                    Label(T("widget_step1"), systemImage: "square.grid.2x2")
                    Label(T("dhikr_add_choose", T("dhikr_widget_name")), systemImage: "checkmark.circle")
                } label: { Label(T("widgets_add_ios"), systemImage: "plus.circle").foregroundStyle(Ui.text) }.accessibilityIdentifier("dhikr.how")
            }
        }
        // A large title has one line, and would be cut with the largest words.
        .navigationTitle(T("dhikr_title")).navigationBarTitleDisplayMode(type.isAccessibilitySize ? .inline : .automatic)
        .animation(still ? nil : .snappy, value: plan)
        .onChange(of: DhikrTurn(plan)) { model.prefs.dhikr.start = CivilDate(model.now, in: model.prefs.city.timeZone).epochDay }
        .sensoryFeedback(trigger: skip) { _, _ in model.prefs.haptics ? .selection : nil }
        .sensoryFeedback(trigger: plan.loved) { _, _ in model.prefs.haptics ? .impact(weight: .light) : nil }
        .sheet(item: $picture) { DhikrPictureSheet(dhikr: $0).environmentObject(model) }
    }

    /// For the dhikr now in the preview: another one, keep it, send it.
    private func actions(_ d: Dhikr) -> some View {
        let on = plan.loves(d)
        // With the largest words «another one» has the line for itself.
        let large = type.isAccessibilitySize, row = large ? AnyLayout(LessonFlow(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return row {
            Button { withAnimation(still ? nil : .smooth) { skip += 1 } } label: {
                Label(T("dhikr_next"), systemImage: "arrow.trianglehead.2.clockwise").font(.headline).lineLimit(large ? 2 : 1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(.glass).padding(.bottom, large ? 10 : 0).accessibilityIdentifier("dhikr.next")
            Button { model.prefs.dhikr.love(d.text, !on) } label: {
                Image(systemName: on ? "heart.fill" : "heart").font(.headline).dynamicTypeSize(...DynamicTypeSize.xxxLarge).foregroundStyle(Ui.mint).contentTransition(.symbolEffect(.replace)).frame(width: 32, height: 32)
            }
            .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T(on ? "dhikr_unlove" : "dhikr_love")).accessibilityIdentifier("dhikr.love")
            Button { picture = d } label: { Image(systemName: "square.and.arrow.up").font(.headline).dynamicTypeSize(...DynamicTypeSize.xxxLarge).foregroundStyle(Ui.mint).frame(width: 32, height: 32) }
                .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("dhikr_picture")).accessibilityIdentifier("dhikr.picture")
        }
    }
    private func row<V: View>(_ title: String, _ symbol: String, _ value: String, _ id: String, @ViewBuilder _ page: @escaping () -> V) -> some View {
        NavigationLink { page().readableForm() } label: { LabeledContent { Text(value) } label: { Label(T(title), systemImage: symbol).foregroundStyle(Ui.text) } }.accessibilityIdentifier(id)
    }
}

/// What the day's choice hangs on. When any of it changes, the plan begins again from today.
struct DhikrTurn: Equatable {
    var perDay: Int, cycle: DhikrCycle, days: Int, sources: Set<DhikrSource>
    init(_ p: DhikrPlan) { perDay = p.perDay; cycle = p.cycle; days = p.customDays; sources = p.sources }
}

extension DhikrPlan {
    /// Takes one of the person's own out, and what was remembered of it.
    mutating func forget(_ words: String) {
        own.removeAll { $0 == words }; hidden.remove(words); love(words, false)
        if own.isEmpty { sources.remove(.own) }
    }
    /// Keeps new words, or puts them in the place of the old; they join the widget at once.
    mutating func keep(_ words: String, for old: String?) {
        let clean = words.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return }
        if let old, let i = own.firstIndex(of: old) { own[i] = clean; hidden.remove(old); if let l = loved.firstIndex(of: old) { loved[l] = clean } } else { own.append(clean) }
        var seen = Set<String>()
        own = own.filter { seen.insert($0).inserted }
        sources.insert(.own)
    }
}

// MARK: In words

/// The choices, said as a person would.
enum DhikrSay {
    static func list(_ s: DhikrSource, _ plan: DhikrPlan) -> [Dhikr] {
        switch s { case .quran: Adhkar.quranDuas; case .sunnah: Adhkar.sunnahDuas; case .short: Adhkar.shortDhikr; case .own: plan.own.map { Dhikr($0, 1, "") }; case .loved: plan.lovedAdhkar }
    }
    /// What the plan in use holds, in one sentence.
    static func ready(_ plan: DhikrPlan) -> String { T("dhikr_ready_" + (DhikrReady.current(plan)?.rawValue ?? "custom") + "_help") }
    static func title(_ s: DhikrSource) -> String { T("dhikr_source_" + s.rawValue.lowercased()) }
    /// Loved and from a book at once, it is one dhikr.
    private static func chosen(_ plan: DhikrPlan) -> [Dhikr] {
        var seen = Set<String>()
        return DhikrSource.allCases.filter(plan.sources.contains).flatMap { list($0, plan) }.filter { seen.insert($0.text).inserted }
    }
    static func empty(_ plan: DhikrPlan) -> Bool { plan.picks.isEmpty && !chosen(plan).contains { !plan.hidden.contains($0.text) } }
    /// «٦٠ من ٦٢», or the number alone when none is left out.
    static func share(_ all: [Dhikr], _ plan: DhikrPlan, _ p: Preferences) -> String {
        let on = all.filter { !plan.hidden.contains($0.text) }.count, n = { NajwaFormat.number($0, p) }
        return on == all.count ? n(on) : T("day_of_five", n(on), n(all.count))
    }
    static func share(_ plan: DhikrPlan, _ p: Preferences) -> String { share(chosen(plan), plan, p) }

    static func count(_ n: Int, _ p: Preferences) -> String { n == 1 ? T("dhikr_one") : n == 2 ? T("dhikr_two") : T("dhikr_many", NajwaFormat.number(n, p)) }
    static func days(_ n: Int, _ p: Preferences) -> String { n == 1 ? T("dhikr_day_one") : n == 2 ? T("dhikr_day_two") : T("count_days", NajwaFormat.number(n, p)) }
    static func wait(_ minutes: Int, _ p: Preferences) -> String {
        minutes < 60 ? T("minutes_ios", NajwaFormat.number(minutes, p)) : minutes == 60 ? T("dhikr_hour") : T("dhikr_hours", NajwaFormat.number(minutes / 60, p))
    }
    /// The whole plan in one sentence.
    static func plan(_ plan: DhikrPlan, _ p: Preferences) -> String {
        let all = DhikrDeck.pool(plan).count, a = count(min(plan.perDay, all), p)
        if plan.perDay >= all { return T("dhikr_say_all", count(all, p)) }
        switch plan.cycle {
        case .day: return T("dhikr_say_day", a)
        case .week: return T("dhikr_say_week", a)
        case .month, .custom: return T("dhikr_say_after", a, days(plan.length ?? 30, p))
        case .through: return T("dhikr_say_through", a, days(Int((Double(all) / Double(max(plan.perDay, 1))).rounded(.up)), p))
        }
    }
}

// MARK: Preview

/// The dhikr that a widget of this size would show at this moment.
@MainActor private func shownDhikr(_ p: Preferences, _ date: Date, _ skip: Int, _ family: WidgetFamily) -> Dhikr {
    DhikrFace.pick(date, p, family, skip: DhikrSkip.today(p, date) + skip, moment: DhikrDeck.moment(date, p))
}

/// Draws at a widget's true measures, then fits the room there is.
private struct DhikrScaled<Content: View>: View {
    let size: CGSize
    @ViewBuilder let content: Content
    var body: some View {
        Color.clear.aspectRatio(size.width / size.height, contentMode: .fit).fixedSize(horizontal: false, vertical: true).overlay {
            GeometryReader { g in content.frame(width: size.width, height: size.height).scaleEffect(g.size.width / size.width).frame(width: g.size.width, height: g.size.height) }
        }
    }
}

/// The widget as it stands on the Home Screen.
struct DhikrHomePiece: View {
    let prefs: Preferences, date: Date, skip: Int, family: WidgetFamily
    /// Given, these words are shown instead of the plan's.
    var words: Dhikr?
    var body: some View {
        let small = family == .systemSmall, d = words ?? shownDhikr(prefs, date, skip, family)
        DhikrScaled(size: CGSize(width: small ? 158 : 338, height: 158)) {
            DhikrFace(plan: prefs.dhikr, dhikr: d, prefs: prefs, family: family, next: AnyView(DhikrNextLabel(plan: prefs.dhikr, prefs: prefs)), said: DhikrStage.said(d, prefs, date))
                .id(d.id).transition(.blurReplace)
                .padding(16).frame(width: small ? 158 : 338, height: 158)
                .background { DhikrPaperView(plan: prefs.dhikr, prefs: prefs, family: family) }
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .containerShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
        .shadow(color: .black.opacity(0.16), radius: 9, y: 4)
        .allowsHitTesting(false).frame(maxWidth: small ? 190 : 400).frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore).accessibilityLabel(T("dhikr_preview_home") + ": " + DhikrFace.spoken(d, prefs.dhikr))
    }
}

/// The two places side by side: under the clock, and on the Home Screen.
struct DhikrStage: View {
    @Environment(\.dynamicTypeSize) private var type
    let prefs: Preferences, date: Date, skip: Int
    /// One dhikr for both places, whole in each: the one that the buttons under them mean.
    static func shown(_ p: Preferences, _ date: Date, _ skip: Int) -> Dhikr {
        DhikrDeck.at(date, plan: p.dhikr, zone: p.city.timeZone, skip: DhikrSkip.today(p, date) + skip, moment: DhikrDeck.moment(date, p)) {
            DhikrFace.fits($0, .accessoryRectangular, plan: p.dhikr) && DhikrFace.fits($0, .systemSmall, plan: p.dhikr)
        }
    }
    /// An example of the ring while the widget counts; nothing is counted here.
    static func said(_ d: Dhikr, _ p: Preferences, _ date: Date) -> DhikrSaid? {
        guard p.dhikrTap == .count, var s = DhikrSaid.of(d, WorshipState(), p, date, moment: DhikrDeck.moment(date, p)) else { return nil }
        s.count = s.target / 3
        return s
    }
    var body: some View {
        let accent = prefs.dhikr.accent ?? prefs.accent
        HStack(alignment: .top, spacing: 12) {
            place("dhikr_preview_lock") { lock(accent) }
            place("dhikr_preview_home") { home(accent) }
        }
        .frame(maxWidth: 520).frame(maxWidth: .infinity)
    }
    private func place<V: View>(_ title: String, @ViewBuilder _ v: () -> V) -> some View {
        VStack(spacing: 8) {
            v().clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 30, style: .continuous).strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .white.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 1) }
                .shadow(color: .black.opacity(0.14), radius: 12, y: 6)
            Text(t: title).font(type.isAccessibilitySize ? .caption2 : .footnote).foregroundStyle(Ui.secondary).lineLimit(1).minimumScaleFactor(0.6).accessibilityHidden(true)
        }
        .frame(maxWidth: .infinity)
    }
    /// 12-hour clocks on the Lock Screen carry no «am» or «pm».
    private var clock: String { NajwaFormat.time(date, prefs).filter { $0.isNumber || $0 == ":" } }

    private func lock(_ accent: Accent) -> some View {
        let d = Self.shown(prefs, date, skip)
        return DhikrScaled(size: CGSize(width: 176, height: 206)) {
            VStack(spacing: 0) {
                Text(NajwaFormat.weekdayDate(date, zone: prefs.city.timeZone, digits: prefs.digits)).font(.system(size: 11.5, weight: .semibold)).opacity(0.85).lineLimit(1).minimumScaleFactor(0.7)
                Text(clock).font(.system(size: 56, weight: .semibold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6).frame(height: 62).environment(\.layoutDirection, .leftToRight)
                Spacer(minLength: 0)
                DhikrFace(plan: prefs.dhikr, dhikr: d, prefs: prefs, family: .accessoryRectangular, said: Self.said(d, prefs, date)).frame(width: 160, height: 72).id(d.id).transition(.blurReplace)
            }
            .foregroundStyle(.white).padding(.horizontal, 8).padding(.top, 20).padding(.bottom, 18)
            .frame(width: 176, height: 206)
            .background {
                LinearGradient(colors: [Color(hex: accent.nightStart), Color(hex: accent.nightMid), Color(hex: accent.nightEnd)], startPoint: .top, endPoint: .bottom)
                    .overlay { OrbitBands(accent: Color(hex: accent.dark), light: false) }
            }
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(T("dhikr_preview_lock") + ": " + DhikrFace.spoken(d, prefs.dhikr))
    }
    private func home(_ accent: Accent) -> some View {
        DhikrScaled(size: CGSize(width: 176, height: 206)) {
            VStack(spacing: 14) {
                DhikrHomePiece(prefs: prefs, date: date, skip: skip, family: .systemSmall, words: Self.shown(prefs, date, skip)).frame(width: 144)
                // The person's own apps, in outline.
                HStack(spacing: 11) { ForEach(0..<4, id: \.self) { _ in RoundedRectangle(cornerRadius: 8, style: .continuous).fill(.white.opacity(0.34)).frame(width: 27.5, height: 27.5) } }
            }
            .frame(width: 176, height: 206)
            .background { LinearGradient(colors: [Color(hex: accent.dayStart), Color(hex: accent.dark), Color(hex: accent.fill)], startPoint: .topLeading, endPoint: .bottomTrailing) }
        }
    }
}

// MARK: Pieces

/// Quick choices in capsules, as many to a line as there is room for.
struct DhikrChips<V: Hashable>: View {
    let items: [(value: V, title: String)]
    @Binding var value: V
    @ScaledMetric private var width: CGFloat
    init(items: [(V, String)], value: Binding<V>, least: CGFloat) {
        self.items = items.map { (value: $0.0, title: $0.1) }; _value = value; _width = ScaledMetric(wrappedValue: least, relativeTo: .subheadline)
    }
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: width), spacing: 8)], spacing: 8) {
            ForEach(items, id: \.value) { item in
                let on = value == item.value
                Button { value = item.value } label: {
                    Text(item.title).font(.subheadline.weight(on ? .semibold : .regular)).foregroundStyle(on ? .white : Ui.text).lineLimit(1).minimumScaleFactor(0.6)
                        .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44)
                        .background(on ? AnyShapeStyle(Ui.solid) : AnyShapeStyle(Color.primary.opacity(0.07)), in: Capsule())
                }
                .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}

struct DhikrPerDay: View {
    @Binding var plan: DhikrPlan
    let prefs: Preferences
    var body: some View {
        let all = DhikrDeck.pool(plan).count
        VStack(alignment: .leading, spacing: 12) {
            Stepper(value: $plan.perDay, in: 1...60) {
                Text(DhikrSay.count(plan.perDay, prefs)).font(.title2.weight(.bold)).foregroundStyle(Ui.mint).contentTransition(.numericText(value: Double(plan.perDay)))
            }
            .accessibilityLabel(T("dhikr_per_day_title")).accessibilityValue(DhikrSay.count(plan.perDay, prefs)).accessibilityIdentifier("dhikr.perDay")
            DhikrChips(items: [3, 5, 10, 20, 40].map { ($0, NajwaFormat.number($0, prefs)) }, value: $plan.perDay, least: 50)
            if plan.perDay > all, !plan.momentAlone { Text(T("dhikr_say_all", DhikrSay.count(all, prefs))).font(.footnote).foregroundStyle(Ui.amber) }
        }
        .padding(.vertical, 4)
    }
}

/// When the same adhkar come round, and the choice said in one sentence.
struct DhikrCycleRows: View {
    @Binding var plan: DhikrPlan
    let prefs: Preferences
    var body: some View {
        ForEach([DhikrCycle.through, .day, .week, .month, .custom]) { c in
            let on = plan.cycle == c
            Button { plan.cycle = c } label: {
                HStack(spacing: 12) {
                    Image(systemName: symbol(c)).foregroundStyle(Ui.mint).frame(minWidth: 28)
                    Text(t: "dhikr_cycle_" + c.rawValue.lowercased()).foregroundStyle(Ui.text).fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if on { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Ui.mint) }
                }
                .frame(minHeight: 28).fixedSize(horizontal: false, vertical: true).contentShape(Rectangle())
            }
            .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("dhikr.cycle." + c.rawValue)
        }
        if plan.cycle == .custom {
            Stepper(value: $plan.customDays, in: 2...365) { LabeledContent(T("dhikr_custom_days"), value: DhikrSay.days(plan.customDays, prefs)) }
            DhikrChips(items: [3, 10, 15, 60, 90].map { ($0, NajwaFormat.number($0, prefs)) }, value: $plan.customDays, least: 50)
        }
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            NajwaMark().fill(Ui.mint).frame(width: 11, height: 13).accessibilityHidden(true)
            Text(DhikrSay.plan(plan, prefs)).font(.subheadline).foregroundStyle(Ui.text).fixedSize(horizontal: false, vertical: true).contentTransition(.opacity)
        }
        .padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading).listRowBackground(Ui.selected).accessibilityElement(children: .combine)
    }
    private func symbol(_ c: DhikrCycle) -> String { switch c { case .through: "infinity"; case .day: "sun.max"; case .week: "calendar.day.timeline.leading"; case .month: "calendar"; case .custom: "slider.horizontal.3" } }
}

struct DhikrSourceRows: View {
    @Environment(\.dynamicTypeSize) private var type
    @Binding var plan: DhikrPlan
    let prefs: Preferences
    var body: some View {
        // The person's own and the loved have their switch once there are any.
        ForEach(DhikrSource.allCases.filter { $0 == .own ? !plan.own.isEmpty : $0 == .loved ? !plan.loved.isEmpty : true }) { s in
            Toggle(isOn: Binding(get: { plan.sources.contains(s) }, set: { if $0 { plan.sources.insert(s) } else { plan.sources.remove(s) } })) {
                // With large words the number goes under the name.
                let large = type.isAccessibilitySize, row = large ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(spacing: 8))
                HStack(spacing: 12) {
                    if !large { SoftBadge(symbol: symbol(s), size: 34) }
                    row {
                        Text(DhikrSay.title(s)).foregroundStyle(Ui.text).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                        Text(DhikrSay.share(DhikrSay.list(s, plan), plan, prefs)).font(.subheadline).foregroundStyle(Ui.secondary).lineLimit(1).fixedSize()
                    }
                }
            }
            .accessibilityIdentifier("dhikr.source." + s.rawValue)
        }
    }
    private func symbol(_ s: DhikrSource) -> String { switch s { case .quran: "book.closed.fill"; case .sunnah: "text.book.closed.fill"; case .short: "sparkle"; case .own: "pencil.line"; case .loved: "heart.fill" } }
}

/// A choice shown by pictures, under its name.
struct DhikrChoice<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 10) { Text(t: title).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityAddTraits(.isHeader); content }.padding(.vertical, 4)
    }
}

struct DhikrPapers: View {
    @ScaledMetric(relativeTo: .caption) private var least: CGFloat = 70
    @Environment(\.colorScheme) private var scheme
    @Binding var plan: DhikrPlan
    let prefs: Preferences
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: min(least, 130)), spacing: 10)], spacing: 12) {
            ForEach(DhikrPaper.allCases) { paper in
                let on = plan.paper == paper, shown = with(paper), ink = DhikrInk.resolve(shown, prefs, scheme)
                Button { plan.paper = paper } label: {
                    VStack(spacing: 7) {
                        DhikrScript(font: plan.font).text("سُبْحَانَ اللَّهِ", 12).foregroundStyle(ink.text).fixedSize()
                            .frame(maxWidth: .infinity).frame(height: 76)
                            .background { DhikrPaperView(plan: shown, prefs: prefs, family: .systemSmall) }
                            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous)).containerShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 21, style: .continuous).strokeBorder(on ? Ui.mint : Ui.border, lineWidth: on ? 2.5 : 1).padding(on ? -4 : 0) }
                        dhikrName("dhikr_paper_" + paper.rawValue.lowercased(), on)
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(T("dhikr_paper_" + paper.rawValue.lowercased())).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }.padding(.horizontal, 3)
    }
    private func with(_ paper: DhikrPaper) -> DhikrPlan { var p = plan; p.paper = paper; return p }
}
private func dhikrName(_ key: String, _ on: Bool) -> some View {
    Text(t: key).font(.caption.weight(on ? .semibold : .regular)).foregroundStyle(on ? Ui.text : Ui.secondary).lineLimit(1).minimumScaleFactor(0.6)
}

/// Najwa's own colour, which follows it wherever it changes, or one for the adhkar alone.
struct DhikrAccents: View {
    @ScaledMetric(relativeTo: .caption) private var least: CGFloat = 46
    @Binding var plan: DhikrPlan
    let prefs: Preferences
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: min(least, 100)), spacing: 6)], spacing: 12) {
            ForEach([Accent?.none] + Accent.allCases.map { $0 }, id: \.self) { a in
                let on = plan.accent == a, shade = a ?? prefs.accent, key = a.map { "accent_" + $0.rawValue.lowercased() } ?? "accent_ios"
                Button { plan.accent = a } label: {
                    VStack(spacing: 6) {
                        Circle().fill(LinearGradient(colors: [Color(hex: shade.dark), Color(hex: shade.fill), Color(hex: shade.nightStart)], startPoint: .topLeading, endPoint: .bottomTrailing)).frame(width: 38, height: 38)
                            .overlay { if a == nil { NajwaMark().fill(.white).frame(width: 15, height: 18) } }
                            .overlay { if on { Circle().strokeBorder(Ui.mint, lineWidth: 2.5).padding(-4.5) } }
                        dhikrName(a == nil ? "system_brand" : key, on)
                    }.frame(maxWidth: .infinity, minHeight: 60).contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(T(key)).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

struct DhikrFonts: View {
    @ScaledMetric(relativeTo: .caption) private var least: CGFloat = 94
    @Binding var plan: DhikrPlan
    /// «Classic» is written in Arabic as the system's own face: offered only to whoever already has it.
    private var faces: [LockFont] { [.naskh, .geeza, .damascus, .nile, .rounded, .plain] + (plan.font == .serif ? [.serif] : []) }
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: min(least, 150)), spacing: 8)], spacing: 8) {
            ForEach(faces) { f in
                let on = plan.font == f, script = DhikrScript(font: f)
                Button { plan.font = f } label: {
                    VStack(spacing: 2) {
                        script.text("الْحَمْدُ لِلَّهِ", 17).lineHeight(.exact(points: 34)).foregroundStyle(Ui.text).fixedSize().frame(height: 38)
                        dhikrName("lock_font_" + f.rawValue.lowercased(), on)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 8).padding(.horizontal, 4)
                    .background(on ? AnyShapeStyle(Ui.selected) : AnyShapeStyle(Color.primary.opacity(0.05)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .overlay { if on { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Ui.mint, lineWidth: 2) } }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityElement(children: .ignore).accessibilityLabel(f.title).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

// MARK: The person's own words

struct DhikrDraft: Identifiable {
    let id = UUID()
    /// The words being changed; nil when new ones are written.
    let old: String?
}

/// Writes a dhikr or a dua, and shows it as the widget will.
struct DhikrEditor: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool
    let draft: DhikrDraft
    @State private var words = ""
    private static let most = 300
    private var clean: String { words.trimmingCharacters(in: .whitespacesAndNewlines) }
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(T("dhikr_own_hint"), text: $words, axis: .vertical).font(.title3).lineLimit(4...10).focused($focused).accessibilityIdentifier("dhikr.words")
                        .onChange(of: words) { _, new in if new.unicodeScalars.count > Self.most { words = String(String.UnicodeScalarView(new.unicodeScalars.prefix(Self.most))) } }
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        // Marks are counted too, as the limit does.
                        Text(T("day_of_five", model.number(words.unicodeScalars.count), model.number(Self.most))).monospacedDigit().foregroundStyle(words.unicodeScalars.count >= Self.most ? Ui.amber : Ui.secondary)
                        Text(t: "dhikr_own_note")
                    }
                }
                if !clean.isEmpty {
                    Section {
                        DhikrHomePiece(prefs: model.prefs, date: model.now, skip: 0, family: .systemMedium, words: Dhikr(clean, 1, "")).padding(.vertical, 6)
                    } footer: { if !DhikrFace.fits(Dhikr(clean, 1, ""), .systemSmall, plan: model.prefs.dhikr) { Text(t: "dhikr_own_long") } }
                }
                if let old = draft.old { Section { Button(T("mosque_delete"), role: .destructive) { model.prefs.dhikr.forget(old); dismiss() } } }
            }
            .readableForm()
            .navigationTitle(T(draft.old == nil ? "dhikr_own_add" : "dhikr_own_edit")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("action_cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(T("action_save")) { model.prefs.dhikr.keep(clean, for: draft.old); dismiss() }.disabled(clean.isEmpty) }
            }
        }
        .onAppear { words = draft.old ?? ""; focused = draft.old == nil }
        .interactiveDismissDisabled(clean != (draft.old ?? ""))
    }
}

// MARK: The full list

/// Every dhikr of the chosen sources, each with its switch.
struct DhikrListView: View {
    @EnvironmentObject private var model: AppModel
    @State private var query = ""
    var body: some View {
        let plan = model.prefs.dhikr, key = NajwaFormat.searchKey(query)
        let groups = DhikrSource.allCases.filter(plan.sources.contains).map { s in (source: s, items: DhikrSay.list(s, plan).filter { key.isEmpty || NajwaFormat.searchKey($0.text + " " + $0.source).contains(key) }) }.filter { !$0.items.isEmpty }
        Form {
            if key.isEmpty {
                Section {
                    Text(t: "dhikr_list_help").font(.subheadline).foregroundStyle(Ui.secondary)
                    if !plan.hidden.isEmpty { Button { model.prefs.dhikr.hidden = [] } label: { Label(T("dhikr_list_all"), systemImage: "eye") } }
                }
            }
            ForEach(groups, id: \.source) { g in
                Section { ForEach(g.items) { DhikrRow(plan: $model.prefs.dhikr, dhikr: $0) } } header: {
                    HStack { Text(DhikrSay.title(g.source)); Spacer(); Text(DhikrSay.share(DhikrSay.list(g.source, plan), plan, model.prefs)) }
                }
            }
            if groups.isEmpty { Text(t: key.isEmpty ? "dhikr_sources_none" : "mushaf_search_none").foregroundStyle(Ui.secondary) }
        }
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: T("dhikr_list_search"))
        .navigationTitle(T("dhikr_list_title")).navigationBarTitleDisplayMode(.inline)
        .animation(.snappy, value: plan.hidden)
    }
}

struct DhikrRow: View {
    @Binding var plan: DhikrPlan
    let dhikr: Dhikr
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 16
    var body: some View {
        let script = DhikrScript(font: plan.font, for: dhikr.text), on = !plan.hidden.contains(dhikr.text)
        Toggle(isOn: Binding(get: { on }, set: { if $0 { plan.hidden.remove(dhikr.text) } else { plan.hidden.insert(dhikr.text) } })) {
            VStack(alignment: .leading, spacing: 3) {
                script.text(dhikr.text, size).lineHeight(.exact(points: script.line(size))).padding(script.edges(size)).foregroundStyle(Ui.text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 6) {
                    if plan.loves(dhikr) { Image(systemName: "heart.fill").font(.caption).foregroundStyle(Ui.mint).accessibilityLabel(T("dhikr_source_loved")) }
                    if !dhikr.source.isEmpty { Text(dhikr.source).font(.caption).foregroundStyle(Ui.secondary) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).opacity(on ? 1 : 0.5)
            .environment(\.layoutDirection, DhikrFace.direction(dhikr.text))
        }
        .accessibilityLabel(DhikrFace.spoken(dhikr, plan))
        .modifier(DhikrRowMenu(plan: $plan, dhikr: dhikr))
    }
}
