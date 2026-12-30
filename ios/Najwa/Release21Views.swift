import SwiftUI
import NajwaCore

// Najwa 1.11: the family hifz circle, renewed. Its own tab in the Quran section, ayah links (the teacher's test), a
// finishing forecast from the child's real pace, a four-week calendar, and a badge for every surah and juz with a
// certificate to share. The same screens as Android's TahfizScreens.kt.

/// The page ranges of each juz and each surah, worked out once.
@MainActor enum TahfizRanges {
    struct Ranges { let juz: [ClosedRange<Int>]; let surahs: [ClosedRange<Int>] }
    private static var cached: (count: Int, value: Ranges)?
    static func of(_ m: Mushaf) -> Ranges {
        if let c = cached, c.count == m.verses.count { return c.value }
        var first = Array(repeating: -1, count: m.surahs.count), last = Array(repeating: 0, count: m.surahs.count)
        for (i, v) in m.verses.enumerated() { if first[v.sura - 1] < 0 { first[v.sura - 1] = i }; last[v.sura - 1] = i }
        let r = Ranges(juz: (1...30).map { Mushaf.juzPages($0) },
                       surahs: m.surahs.indices.map { m.page(ofVerse: max(first[$0], 0))...m.page(ofVerse: last[$0]) })
        cached = (m.verses.count, r)
        return r
    }
}

@MainActor enum HifzText {
    static func badge(_ b: Milestone, _ m: Mushaf, _ model: AppModel) -> String {
        switch b.kind {
        case .firstPage: T("h21_m_first")
        case .surah: T("h21_m_surah", m.surahs[b.value - 1].name)
        case .juz: T("h21_m_juz", model.number(b.value))
        case .pages50: T("h21_m_pages", b.value)
        case .half: T("h21_m_half")
        case .khatm: T("h21_m_khatm")
        case .streak7, .streak30: T("h21_m_streak", b.value)
        case .excellent10: T("h21_m_excellent", b.value)
        }
    }
    static func symbol(_ b: Milestone) -> String {
        switch b.kind {
        case .firstPage: "sparkles"; case .surah: "book.closed.fill"; case .juz: "books.vertical.fill"; case .pages50: "chart.bar.fill"
        case .half, .khatm: "star.fill"; case .streak7, .streak30: "flame.fill"; case .excellent10: "checkmark.seal.fill"
        }
    }
    /// A surah, a juz, half or the whole: worth a certificate.
    static func certified(_ b: Milestone) -> Bool { [.surah, .juz, .half, .khatm].contains(b.kind) }
    /// A day with its year, for what lasts.
    static func date(_ d: CivilDate) -> String {
        var style = Date.FormatStyle.dateTime.day().month(.wide).year()
        style.timeZone = TimeZone(identifier: "UTC")!
        return d.utcStart.addingTimeInterval(43_200).formatted(style)
    }
    static func certificate(_ name: String, _ what: String, _ day: CivilDate) -> String { T("h21_cert", name, what, date(day)) }
}

// MARK: The Hifz part of the Quran tab

/// Before the circle is turned on: what it is and one button to start. After: each child, one touch from their page.
struct HifzPart: View {
    @EnvironmentObject private var model: AppModel
    @AppStorage(TahfizKeys.enabled) private var on = false
    @StateObject private var circle = TahfizModel.shared
    private let violet = Color(hex: 0x8A5CD0)
    var body: some View {
        VStack(spacing: 14) {
            let due = model.worship.memoDue(model.day)
            if !model.worship.quran.memo.isEmpty {
                Button { if let p = due.first { model.prefs.mushafFlow = false; model.reader = ReaderTarget(page: p, memorise: true) } } label: {
                    GlassCard(radius: 22, padding: 14, interactive: !due.isEmpty) {
                        HStack(spacing: 12) {
                            IconBadge(symbol: "brain.head.profile", color: violet, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(t: "memo_title_ios").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                                Text(due.isEmpty ? T("memo_none_ios", model.number(model.worship.quran.memo.count)) : T("memo_reminder_text_ios", model.number(due.count))).font(.caption).foregroundStyle(Ui.secondary)
                            }
                            Spacer(minLength: 0)
                            if !due.isEmpty { Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary) }
                        }.multilineTextAlignment(.leading)
                    }
                }.buttonStyle(.plain).disabled(due.isEmpty).accessibilityIdentifier("hifz.memo")
                if let m = model.mushaf { NavigationLink { MemoPagesView(mushaf: m) } label: { MemoAllRow(count: model.worship.quran.memo.count).padding(.horizontal, 6) }.buttonStyle(.plain).accessibilityIdentifier("hifz.memo.all") }
                QuizHifzCard()
            }
            if !on { landing }
            else if circle.students.isEmpty {
                GlassCard {
                    VStack(spacing: 12) {
                        IconBadge(symbol: "person.2.fill", color: violet)
                        Text(t: "t20_entry_empty").font(.subheadline).multilineTextAlignment(.center)
                        NavigationLink { TahfizHomeView() } label: {
                            Text(t: "h21_add_first").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
                        }.prominent().accessibilityIdentifier("quran.tahfiz")
                    }.frame(maxWidth: .infinity)
                }
            } else {
                ForEach(circle.students) { s in
                    NavigationLink { TahfizStudentView(id: s.id) } label: { card(s) }.buttonStyle(.plain)
                }
                NavigationLink { TahfizHomeView() } label: {
                    Label(T("h21_open"), systemImage: "person.2.badge.gearshape").frame(maxWidth: .infinity).padding(.vertical, 6)
                }.buttonStyle(.glass).accessibilityIdentifier("quran.tahfiz")
            }
        }
        .task(id: Set(model.worship.quran.memo.keys)) { await QuizLinks.shared.weigh(Set(model.worship.quran.memo.keys), model.mushaf) }
    }
    private var landing: some View {
        GlassCard(tint: violet) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 14) {
                    IconBadge(symbol: "person.2.wave.2.fill", color: violet)
                    Text(t: "h21_landing_title").font(.title3.weight(.bold))
                }
                Text(t: "h21_landing_text").font(.subheadline).foregroundStyle(Ui.secondary)
                feature("eye.slash.fill", Madar.green, "h21_f_veil", "h21_f_veil_help")
                feature("link", violet, "h21_f_links", "h21_f_links_help")
                feature("rosette", Ui.goldInk, "h21_f_badges", "h21_f_badges_help")
                feature("calendar", Color(hex: 0x2F7BD6), "h21_f_forecast", "h21_f_forecast_help")
                // Starting opens the circle at once; it stays on from then.
                NavigationLink { TahfizHomeView().onAppear { on = true } } label: {
                    Text(t: "h21_start").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 8)
                }.prominent().accessibilityIdentifier("hifz.start")
            }
        }
    }
    private func feature(_ symbol: String, _ color: Color, _ title: String, _ help: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IconBadge(symbol: symbol, color: color)
            VStack(alignment: .leading, spacing: 2) { Text(t: title).font(.headline); Text(t: help).font(.caption).foregroundStyle(Ui.secondary) }
        }
    }
    private func card(_ s: Student) -> some View {
        let tasks = s.due(model.day).count + (s.wantsNew(model.day) ? 1 : 0)
        return GlassCard(tint: TahfizLook.color(s.color), interactive: true) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    Text(String(s.name.prefix(1))).font(.title2.weight(.bold)).foregroundStyle(.white)
                        .frame(width: 46, height: 46).background(TahfizLook.color(s.color).gradient, in: Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s.name).font(.headline)
                        Text(T("t20_memorized_of", s.memorized, s.mastered)).font(.caption).foregroundStyle(Ui.secondary)
                    }
                    Spacer(minLength: 4)
                    if tasks > 0 {
                        Text(T("t20_today_tasks", tasks)).font(.caption.weight(.bold)).foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 5).background(Color(hex: 0xB4471B), in: Capsule())
                    } else { Image(systemName: "checkmark.circle.fill").foregroundStyle(Ui.mint) }
                }
                PathBar(student: s)
            }
        }
    }
}

// MARK: Forecast, calendar, badges

/// When the current juz and the whole mushaf will be done, at the child's own pace.
struct HifzForecast: View {
    @EnvironmentObject private var model: AppModel
    let student: Student
    let mushaf: Mushaf
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(key: "h21_forecast")
            GlassCard {
                if let next = student.nextNew() {
                    let juz = Mushaf.juz(page: next)
                    let juzLeft = Mushaf.juzPages(juz).filter { student.pages[$0]?.memorized != true }.count
                    let pace = student.pace(model.day)
                    VStack(alignment: .leading, spacing: 10) {
                        Text(T("h21_pace", NajwaFormat.render(String(format: "%.1f", pace).replacingOccurrences(of: ".0", with: ""), model.prefs.digits)))
                            .font(.caption).foregroundStyle(Ui.secondary)
                        HStack(spacing: 10) {
                            cell(T("h21_finish_juz", model.number(juz)), student.finishBy(model.day, left: juzLeft), TahfizLook.color(student.color))
                            cell(T("h21_finish_all"), student.finishBy(model.day, left: Tahfiz.pages - student.memorized), Ui.text)
                        }
                    }
                } else {
                    Label(T("h21_finish_done"), systemImage: "star.fill").font(.headline).foregroundStyle(Ui.goldInk)
                }
            }
        }
    }
    private func cell(_ label: String, _ date: CivilDate?, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.caption).foregroundStyle(Ui.secondary)
            Text(date.map(HifzText.date) ?? "—").font(.headline).foregroundStyle(color).minimumScaleFactor(0.7).lineLimit(1)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
            .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

/// Four weeks, one square a day, filled by the best recitation of the day.
struct HifzCalendar: View {
    @EnvironmentObject private var model: AppModel
    let student: Student
    var body: some View {
        let days = student.calendar(model.day)
        if days.contains(where: { $0 != nil }) {
            VStack(alignment: .leading, spacing: 10) {
                SectionTitle(key: "h21_calendar")
                GlassCard {
                    VStack(alignment: .leading, spacing: 8) {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                            ForEach(Array(days.enumerated()), id: \.offset) { pair in
                                RoundedRectangle(cornerRadius: 7, style: .continuous).fill(fill(pair.element)).aspectRatio(1, contentMode: .fit)
                            }
                        }.accessibilityHidden(true)
                        Text(T("h21_calendar_days", days.compactMap { $0 }.count)).font(.caption).foregroundStyle(Ui.secondary)
                    }
                }
            }
        }
    }
    private func fill(_ score: Int?) -> Color {
        guard let score else { return Ui.track }
        let c = TahfizLook.color(student.color)
        return score >= Tahfiz.excellent ? c : score >= Tahfiz.pass ? c.opacity(0.55) : Madar.coral.opacity(0.6)
    }
}

/// Every badge reached, the latest first; a surah or juz badge shares its certificate.
struct HifzBadges: View {
    @EnvironmentObject private var model: AppModel
    let student: Student
    let mushaf: Mushaf
    var body: some View {
        let r = TahfizRanges.of(mushaf)
        let all = Array(TahfizMilestones.of(student, juzPages: r.juz, surahPages: r.surahs).reversed())
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(key: "h21_badges")
            GlassCard(padding: 12) {
                if all.isEmpty {
                    Text(t: "h21_badges_empty").font(.subheadline).foregroundStyle(Ui.secondary).frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) { ForEach(all, id: \.self) { b in badge(b) } }
                        }
                        if all.contains(where: HifzText.certified) { Text(t: "h21_badges_help").font(.caption2).foregroundStyle(Ui.secondary) }
                    }
                }
            }
        }
    }
    @MainActor private func certificate(_ what: String) -> UIImage? {
        let view = VStack(spacing: 26) {
            NajwaMark().fill(Madar.mint).frame(width: 44, height: 52)
            Text(HifzText.certificate(student.name, what, model.day)).font(.system(size: 30, weight: .medium)).lineSpacing(12).multilineTextAlignment(.center).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
        }
        .padding(56).frame(width: 720)
        .overlay { RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Madar.gold.opacity(0.7), lineWidth: 2).padding(20) }
        .background(Madar.heroGradient)
        .environment(\.layoutDirection, Locale.Language(identifier: Bundle.main.preferredLocalizations.first ?? "ar").characterDirection == .rightToLeft ? .rightToLeft : .leftToRight)
        let r = ImageRenderer(content: view)
        r.scale = 1.5
        return r.uiImage
    }
    @ViewBuilder private func badge(_ b: Milestone) -> some View {
        let label = HifzText.badge(b, mushaf, model)
        let tone = HifzText.certified(b) ? Ui.goldInk : Ui.mint
        let face = VStack(spacing: 6) {
            Image(systemName: HifzText.symbol(b)).font(.title3).foregroundStyle(Ui.bg).frame(width: 44, height: 44).background(tone.gradient, in: Circle())
            Text(label).font(.caption.weight(.bold)).foregroundStyle(tone).multilineTextAlignment(.center).lineLimit(2)
        }.frame(width: 92).padding(.vertical, 10).background(tone.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        if HifzText.certified(b) {
            ShareImage(image: certificate(b.kind == .khatm ? T("h21_cert_khatm_ios") : label)) { face }.buttonStyle(.plain)
                .accessibilityLabel(label + " · " + T("h21_share_cert"))
        } else { face.accessibilityElement(children: .combine) }
    }
}

// MARK: Ayah links

/// The teacher's test: the end of one memorized ayah is read out, the child carries on with the next. Five joins, the
/// ones the child slips on first; the answer stays veiled until the parent reveals it, then one touch marks it.
struct TahfizLinksView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @StateObject private var circle = TahfizModel.shared
    let id: String
    @State private var unlocked = false
    @State private var code = ""
    @State private var wrong = false
    @State private var questions: [LinkQuestion] = []
    @State private var at = 0
    @State private var revealed = false
    @State private var marks: [Int: AyahMark] = [:]
    @State private var started = Date()
    @State private var result: (before: Student, after: Student)?
    private let violet = Color(hex: 0x8A5CD0)
    var body: some View {
        Group {
            if circle.hasCode && !unlocked { gate }
            else if let m = model.mushaf, let s = circle.student(id) { test(m, s) }
            else { ProgressView() }
        }
        .background { BrandBackground() }
        .navigationTitle(T("h21_f_links"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(T("h21_links_done"), isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil; dismiss() } })) {
            Button(T("mushaf_done")) { result = nil; dismiss() }
        } message: { Text(resultText) }
    }
    private var gate: some View {
        VStack(spacing: 16) {
            Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(Ui.mint)
            Text(t: "t20_code_enter").font(.title2.weight(.bold))
            SecureField(T("t20_code"), text: $code).keyboardType(.numberPad).textFieldStyle(.roundedBorder).frame(maxWidth: 220).multilineTextAlignment(.center)
            if wrong { Text(t: "t20_code_wrong").font(.footnote).foregroundStyle(Ui.coral) }
            Button(T("setup.next")) { if circle.check(code) { unlocked = true; started = Date() } else { wrong = true; code = "" } }.prominent()
        }.padding(30).frame(maxWidth: .infinity, maxHeight: .infinity)
    }
    private func test(_ m: Mushaf, _ s: Student) -> some View {
        ScrollView {
            VStack(spacing: 14) {
                Text(T("h21_links_help", s.name)).font(.subheadline).foregroundStyle(Ui.secondary).frame(maxWidth: .infinity, alignment: .leading)
                if questions.isEmpty {
                    Text(t: "h21_links_none").foregroundStyle(Ui.secondary)
                } else {
                    let q = questions[min(at, questions.count - 1)]
                    let cue = m.verses[q.cue], answer = m.verses[q.answer]
                    HStack(spacing: 6) {
                        Text(T("h21_question", at + 1, questions.count)).font(.headline)
                        Spacer()
                        ForEach(Array(questions.enumerated()), id: \.offset) { pair in
                            let k = marks[pair.element.answer]
                            Circle().fill(dot(pair.offset, pair.element)).frame(width: 15, height: 15)
                                .overlay { if let k { Image(systemName: k == .clean ? "checkmark" : "xmark").font(.system(size: 8, weight: .black)).foregroundStyle(Madar.night) } }
                                .accessibilityElement().accessibilityLabel(T("h21_question", pair.offset + 1, questions.count) + (k.map { " · " + T("t20_mark_" + $0.rawValue.lowercased()) } ?? ""))
                        }
                    }
                    GlassCard {
                        VStack(alignment: .trailing, spacing: 8) {
                            Text(T("h21_cue") + " · " + m.surahs[cue.sura - 1].name + " " + Mushaf.arabicDigits(cue.aya))
                                .font(.caption.weight(.bold)).foregroundStyle(violet).frame(maxWidth: .infinity, alignment: .leading)
                            let words = cue.text.split(separator: " ")
                            Text((words.count > 6 ? "… " : "") + words.suffix(6).joined(separator: " "))
                                .font(.custom(MushafFont.name, size: 24)).lineSpacing(8).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                                .environment(\.layoutDirection, .rightToLeft)
                        }
                    }
                    GlassCard(tint: revealed ? nil : violet) {
                        VStack(alignment: .trailing, spacing: 10) {
                            Text(T("h21_answer") + " · " + Mushaf.arabicDigits(answer.aya)).font(.caption.weight(.bold)).foregroundStyle(Ui.secondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if revealed {
                                // Inside a right-to-left frame "leading" is the right edge, whatever the app's own language.
                                Text(answer.text).font(.custom(MushafFont.name, size: 22)).lineSpacing(8).multilineTextAlignment(.leading)
                                    .frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
                            } else {
                                Button { withAnimation { revealed = true } } label: {
                                    Text(t: "h21_show_answer").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                                        .background(Ui.track, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                                }.buttonStyle(.plain).accessibilityIdentifier("links.reveal")
                            }
                        }
                    }
                    if revealed {
                        HStack(spacing: 6) {
                            ForEach(AyahMark.allCases, id: \.self) { k in
                                Button { mark(k, q, m, s) } label: {
                                    Text(t: "t20_mark_" + k.rawValue.lowercased()).font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                                        .foregroundStyle(.white).frame(maxWidth: .infinity, minHeight: 46).background(color(k), in: Capsule())
                                }.buttonStyle(.plain).accessibilityIdentifier("links.mark." + k.rawValue)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 18).padding(.vertical, 12).frame(maxWidth: 720).frame(maxWidth: .infinity)
        }
        .onAppear {
            if questions.isEmpty {
                questions = TahfizLinks.pick(s, versesOf: { p in m.firstIndex(p) ..< m.firstIndex(p) + m.page(p).count }, surahOf: { m.verses[$0].sura })
                started = Date()
            }
        }
    }
    private func dot(_ i: Int, _ x: LinkQuestion) -> Color {
        guard let k = marks[x.answer] else { return i == at ? violet : Ui.track }
        return k == .clean ? Madar.green : Madar.coral
    }
    private func color(_ k: AyahMark) -> Color { TahfizLook.markColor(k) }
    private func mark(_ k: AyahMark, _ q: LinkQuestion, _ m: Mushaf, _ s: Student) {
        marks[q.answer] = k
        Haptic.tap(model.prefs.haptics)
        if at < questions.count - 1 { at += 1; revealed = false; return }
        let after = s.reciteLinks(marks, page: m.page(ofVerse: questions[0].answer), today: model.day, seconds: Int(Date().timeIntervalSince(started)))
        circle.put(after)
        Haptic.done(model.prefs.haptics)
        result = (s, after)
    }
    private var resultText: String {
        guard let r = result else { return "" }
        let clean = marks.values.filter { $0 == .clean }.count
        let healed = marks.filter { $0.value == .clean && (r.before.slips[$0.key] ?? 0) > 0 }.count
        var lines = [T(TahfizLook.gradeKey(TahfizScore.of(Array(marks.values)))), T("h21_links_result", clean, marks.count)]
        if healed > 0 { lines.append(T("h21_links_healed", healed)) }
        lines.append(T("t20_result_praise", r.after.name))
        return lines.joined(separator: "\n")
    }
}
