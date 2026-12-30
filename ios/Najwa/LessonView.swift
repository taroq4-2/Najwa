import SwiftUI
import NajwaCore

// A lesson: a child's words first, then the explanation, and under every statement where it comes from.

struct LessonView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var learn = LearnModel.shared
    @ObservedObject private var quiz = QuizModel.shared
    @Environment(\.accessibilityReduceMotion) private var still
    @Environment(\.openURL) private var openURL
    let lesson: Lesson
    /// The whole explanation, for a child who wants more.
    @State private var more = false
    @State private var justDone = false
    private var library: Library? { learn.library }
    private var done: Bool { learn.state.done[lesson.id] != nil }
    private var questions: Int { quiz.bank?.about(lesson.id).count ?? 0 }

    var body: some View {
        QuizPage {
            heading
            LessonKid(text: lesson.kid, large: learn.state.kids, prefs: model.prefs)
            if learn.state.kids {
                // A verse or a hadith a child can hear, then the thing to do; the rest is one touch away.
                if let b = lesson.body.first(where: { $0.verse != nil || $0.hadith != nil }) { block(b) }
                if !more { Button { withAnimation(still ? nil : .snappy) { more = true } } label: { Label(T("learn_more"), systemImage: "text.alignright").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 48).background(Ui.mint.opacity(0.11), in: RoundedRectangle(cornerRadius: 16, style: .continuous)).contentShape(Rectangle()) }.buttonStyle(.plain).accessibilityIdentifier("lesson.more") }
            }
            if !learn.state.kids || more { ForEach(Array(lesson.body.enumerated()), id: \.offset) { i, b in block(b, beside: [i - 1, i + 1].filter(lesson.body.indices.contains).flatMap { [lesson.body[$0].verse, lesson.body[$0].hadith].compactMap(\.self) }) } }
            LessonAct(text: lesson.act, prefs: model.prefs)
            sources
            ending
        }
        .navigationTitle(library?.door(of: lesson.id)?.title ?? "").navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                let kept = learn.state.saved.contains(lesson.id)
                Button { learn.state.toggleSaved(lesson.id); Haptic.tap(model.prefs.haptics) } label: { Image(systemName: kept ? "bookmark.fill" : "bookmark") }.accessibilityLabel(T(kept ? "learn_unsave" : "learn_save")).accessibilityIdentifier("lesson.save")
                ShareLink(item: shared) { Image(systemName: "square.and.arrow.up") }.accessibilityLabel(T("learn_share"))
            }
        }
        .task { await model.loadMushaf(); await quiz.load() }
        .onAppear { if learn.state.last != lesson.id { learn.state.last = lesson.id } }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(quizArabic(library?.branch(of: lesson.id)?.title ?? "", model.prefs)).font(.footnote.weight(.semibold)).foregroundStyle(Ui.goldInk)
                Spacer(minLength: 6)
                Label(T("minutes_ios", model.number(lesson.minutes)), systemImage: "clock").font(.caption).foregroundStyle(Ui.secondary)
                if done { Label(T("learn_done_label"), systemImage: "checkmark.circle.fill").font(.caption.weight(.semibold)).foregroundStyle(Ui.mint) }
            }
            Text(quizArabic(lesson.title, model.prefs)).font(.system(.largeTitle, weight: .bold)).foregroundStyle(Ui.text).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
        }
        .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft).padding(.top, 4)
    }

    @ViewBuilder private func block(_ b: LearnBlock, beside: [String] = []) -> some View {
        if let v = b.verse {
            VStack(spacing: 8) {
                if let words = model.mushaf?.passage(v, words: b.words) { QuizVerse(text: words, prefs: model.prefs) }
                else { ProgressView().frame(maxWidth: .infinity, minHeight: 90) }
                if let c = cite(v) { LessonRef(cite: c, prefs: model.prefs) { open(c) } }
            }
        } else if let h = b.hadith, let q = b.quote {
            LessonHadith(quote: q, narrator: b.narrator, cite: cite(h), prefs: model.prefs)
        } else if let q = b.saying, let who = b.narrator {
            LessonSaying(words: q, who: who, cite: b.refs?.first.flatMap(cite), prefs: model.prefs, open: open)
        } else {
            VStack(alignment: .leading, spacing: 10) {
                if let t = b.text { Text(quizArabic(t, model.prefs)).font(.body).foregroundStyle(Ui.text).lineSpacing(7).fixedSize(horizontal: false, vertical: true) }
                ForEach(b.points ?? [], id: \.self) { p in
                    HStack(alignment: .firstTextBaseline, spacing: 11) {
                        NajwaMark().fill(Ui.mint).frame(width: 9, height: 11).accessibilityHidden(true)
                        Text(quizArabic(p, model.prefs)).font(.body).foregroundStyle(Ui.text).lineSpacing(6).fixedSize(horizontal: false, vertical: true)
                    }.accessibilityElement(children: .combine)
                }
                LessonRefs(cites: (b.refs ?? []).filter { r in !beside.contains { $0.split(separator: "/")[0] == r.split(separator: "/")[0] } }.compactMap(cite), prefs: model.prefs, open: open)
            }
            .multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft).padding(.horizontal, 2)
        }
    }

    private var sources: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 4) {
                Label { Text(t: "learn_sources").font(.headline).foregroundStyle(Ui.text) } icon: { Image(systemName: "text.book.closed.fill").foregroundStyle(Ui.goldInk) }.padding(.bottom, 4).accessibilityAddTraits(.isHeader)
                ForEach(lesson.allRefs.compactMap(cite)) { c in
                    Button { open(c) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: c.symbol).font(.footnote).foregroundStyle(Ui.goldInk).frame(width: 20).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(c.words(c.title, model.prefs)).font(.subheadline.weight(.medium)).foregroundStyle(Ui.text)
                                if let d = c.detail { Text(c.words(d, model.prefs)).font(.caption).foregroundStyle(Ui.secondary) }
                            }.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                            if c.verse != nil || c.page != nil { Image(systemName: c.page != nil ? "arrow.up.forward.square" : "chevron.forward").font(.caption.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true) }
                        }.frame(minHeight: 44).contentShape(Rectangle())
                    }.buttonStyle(.plain).allowsHitTesting(c.verse != nil || c.page != nil).accessibilityElement(children: .combine).accessibilityHint(c.page != nil ? T("learn_open_page") : c.verse != nil ? T("quiz_open_verse") : "")
                        // What opens nothing is not announced as a button.
                        .accessibilityRemoveTraits(c.verse != nil || c.page != nil ? [] : .isButton)
                }
            }
        }
    }

    @ViewBuilder private var ending: some View {
        VStack(spacing: 12) {
            if !done {
                Button {
                    withAnimation(still ? nil : .snappy) { learn.finish(lesson.id, CivilDate(model.now, in: model.prefs.city.timeZone)); justDone = true }
                    Haptic.done(model.prefs.haptics)
                    UIAccessibility.post(notification: .announcement, argument: T("learn_done_label"))
                } label: { Label(T("learn_finish"), systemImage: "checkmark").font(.headline).frame(maxWidth: .infinity, minHeight: 34) }.prominent().accessibilityIdentifier("lesson.finish")
            } else {
                if justDone { Label(T("learn_done_kind"), systemImage: "sparkles").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).multilineTextAlignment(.center).padding(.vertical, 4).transition(.opacity) }
                if let n = library?.after(lesson.id) {
                    Button { learn.open(n.id) } label: {
                        GlassCard(tint: Madar.green, interactive: true) {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(t: "learn_after").font(.caption.weight(.semibold)).foregroundStyle(Ui.mint)
                                    Text(quizArabic(n.title, model.prefs)).font(.headline).foregroundStyle(Ui.text)
                                }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                                Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.mint).accessibilityHidden(true)
                            }
                        }
                    }.buttonStyle(QuizPress()).accessibilityIdentifier("lesson.after")
                }
            }
            if questions > 0 {
                Button { model.askAbout(lesson: lesson.id) } label: {
                    Label(T("learn_ask", model.number(min(questions, 10))), systemImage: "trophy").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.goldInk).frame(maxWidth: .infinity, minHeight: 48)
                        .background(Ui.goldTint.opacity(0.8), in: RoundedRectangle(cornerRadius: 16, style: .continuous)).contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityIdentifier("lesson.ask")
            }
            QuizReportButton(lesson: lesson, place: library?.door(of: lesson.id)?.title ?? "")
        }.padding(.top, 4)
    }

    private func cite(_ r: String) -> LearnCitation? { LearnCitation(r, lesson: lesson, library: library, mushaf: model.mushaf, prefs: model.prefs) }
    private func open(_ c: LearnCitation) {
        if let v = c.verse { model.readQuizVerse(v) } else if let p = c.page { openURL(p) }
    }
    /// Plain words with their sources, to send to someone.
    private var shared: String {
        let proof = lesson.body.first { $0.verse != nil || $0.hadith != nil }.flatMap { b -> String? in
            if let v = b.verse { return model.mushaf?.passage(v, words: b.words).map { "﴿" + $0 + "﴾ " + (cite(v)?.title ?? "") } }
            return b.quote.map { "«" + $0 + "» " + (b.hadith.flatMap(cite)?.title ?? "") }
        }
        return [lesson.title, lesson.kid, proof, T("learn_shared")].compactMap { $0 }.joined(separator: "\n\n")
    }
}

/// Told to a child: warm, short, on the page's own gold.
struct LessonKid: View {
    let text: String, large: Bool, prefs: Preferences
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label { Text(t: "learn_kid_title") } icon: { Image(systemName: "figure.and.child.holdinghands") }.font(.footnote.weight(.semibold)).foregroundStyle(Ui.goldInk)
            Text(quizArabic(text, prefs)).font(large ? .title2.weight(.medium) : .callout).foregroundStyle(Ui.text).lineSpacing(large ? 9 : 6).fixedSize(horizontal: false, vertical: true)
        }
        .multilineTextAlignment(.leading).padding(large ? 20 : 15).frame(maxWidth: .infinity, alignment: .leading)
        .background(Ui.goldTint.opacity(0.62), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(Ui.amber.opacity(0.28), lineWidth: 1) }
        .environment(\.layoutDirection, .rightToLeft).accessibilityElement(children: .combine)
    }
}

/// A hadith in its own card: who told it, its words, and the book.
struct LessonHadith: View {
    /// «عن أبي هريرة»: Arabic like the words it opens, and in the case that «عن» asks for.
    static func told(_ narrator: String) -> String { narrator.hasPrefix("من قول ") ? narrator : "عن " + (narrator.hasPrefix("أبو ") ? "أبي " + narrator.dropFirst(4) : narrator) }
    let quote: String, narrator: String?, cite: LearnCitation?, prefs: Preferences
    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Image(systemName: "quote.opening").font(.footnote).foregroundStyle(Ui.mint).accessibilityHidden(true)
                Text(narrator.map { quizArabic(Self.told($0), prefs) } ?? AttributedString(T("learn_hadith"))).font(.footnote.weight(.semibold)).foregroundStyle(Ui.mint)
            }
            Text(quizArabic("«" + quote + "»", prefs)).font(DhikrFont.font(.naskh, 22)).foregroundStyle(Ui.text).lineSpacing(7).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            if let cite {
                HStack(spacing: 8) {
                    Text(cite.words(cite.title, prefs)).font(.caption.weight(.semibold)).foregroundStyle(Ui.goldInk)
                    if let d = cite.detail { Text(cite.words(d, prefs)).font(.caption).foregroundStyle(Ui.secondary) }
                }
            }
        }
        .multilineTextAlignment(.leading).padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(Ui.mint.opacity(0.07), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(alignment: .leading) { Capsule().fill(Ui.mint.opacity(0.55)).frame(width: 3).padding(.vertical, 18) }
        .environment(\.layoutDirection, .rightToLeft).accessibilityElement(children: .combine)
    }
}

/// The words of a Companion or an imam, set apart from verse and hadith: gold, centred, under their own name and book.
struct LessonSaying: View {
    let words: String, who: String, cite: LearnCitation?, prefs: Preferences, open: (LearnCitation) -> Void
    var body: some View {
        VStack(spacing: 13) {
            HStack(spacing: 12) {
                Capsule().fill(Ui.goldInk.opacity(0.35)).frame(height: 1)
                NajwaMark().fill(Ui.goldInk).frame(width: 13, height: 16)
                Capsule().fill(Ui.goldInk.opacity(0.35)).frame(height: 1)
            }.frame(maxWidth: 190).accessibilityHidden(true)
            Text(quizArabic(words, prefs)).font(DhikrFont.font(.naskh, 23)).foregroundStyle(Ui.text).lineSpacing(9).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 2) {
                Text(quizArabic(who, prefs)).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.goldInk)
                if let cite {
                    Button { open(cite) } label: {
                        Text(quizArabic([cite.title, cite.detail].compactMap { $0 }.joined(separator: "، "), prefs)).font(.caption).foregroundStyle(Ui.secondary).fixedSize(horizontal: false, vertical: true).frame(minHeight: 30).contentShape(Rectangle())
                    }.buttonStyle(.plain).allowsHitTesting(cite.page != nil).accessibilityHint(cite.page != nil ? T("learn_open_page") : "")
                }
            }
        }
        .multilineTextAlignment(.center).padding(.horizontal, 20).padding(.vertical, 18).frame(maxWidth: .infinity)
        .background(Madar.gold.opacity(0.09), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Ui.goldInk.opacity(0.22), lineWidth: 1) }
        .environment(\.layoutDirection, .rightToLeft).accessibilityElement(children: .combine)
    }
}

struct LessonAct: View {
    let text: String, prefs: Preferences
    var body: some View {
        HStack(alignment: .top, spacing: 13) {
            SoftBadge(symbol: "leaf.fill")
            VStack(alignment: .leading, spacing: 3) {
                Text(t: "learn_act").font(.footnote.weight(.semibold)).foregroundStyle(Ui.mint)
                Text(quizArabic(text, prefs)).font(.callout.weight(.medium)).foregroundStyle(Ui.text).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
            }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(15).background(Ui.mint.opacity(0.09), in: RoundedRectangle(cornerRadius: 22, style: .continuous)).environment(\.layoutDirection, .rightToLeft).accessibilityElement(children: .combine)
    }
}

/// The source, small and near: touched, it opens.
struct LessonRef: View {
    let cite: LearnCitation, prefs: Preferences
    /// Its words, when its name alone does not tell it from the one beside it.
    var chip: String?
    let open: () -> Void
    var body: some View {
        let leads = cite.verse != nil || cite.page != nil
        Button(action: open) {
            HStack(spacing: 5) {
                Image(systemName: cite.symbol).font(.caption2).accessibilityHidden(true)
                Text(cite.words(chip ?? cite.title, prefs)).font(.caption.weight(.medium)).lineLimit(2).multilineTextAlignment(.leading)
                    .accessibilityLabel(Text(cite.words(cite.title + (chip == nil || chip == cite.title ? "" : cite.place.map { "، " + $0 } ?? ""), prefs)))
            }
            .foregroundStyle(Ui.goldInk).padding(.horizontal, 10).padding(.vertical, 6).background(Ui.goldTint.opacity(0.7), in: Capsule()).frame(minHeight: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).allowsHitTesting(leads).accessibilityHint(cite.page != nil ? T("learn_open_page") : cite.verse != nil ? T("quiz_open_verse") : "").accessibilityAddTraits(leads ? [] : .isStaticText).accessibilityRemoveTraits(leads ? [] : .isButton)
    }
}
struct LessonRefs: View {
    let cites: [LearnCitation], prefs: Preferences, open: (LearnCitation) -> Void
    var body: some View {
        let chips = cites.chips
        LessonFlow(spacing: 7) { ForEach(Array(cites.enumerated()), id: \.element.id) { i, c in LessonRef(cite: c, prefs: prefs, chip: chips[i]) { open(c) } } }
    }
}
/// Chips that go on to the next line when there is no more room.
struct LessonFlow: Layout {
    var spacing: CGFloat = 7
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? .infinity, subviews).size }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (s, p) in zip(subviews, place(bounds.width, subviews).points) { s.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(width: bounds.width, height: nil)) }
    }
    private func place(_ width: CGFloat, _ subviews: Subviews) -> (size: CGSize, points: [CGPoint]) {
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0, points = [CGPoint]()
        for s in subviews {
            let z = s.sizeThatFits(ProposedViewSize(width: width.isFinite ? width : nil, height: nil))
            if x > 0, x + z.width > width { x = 0; y += line; line = 0 }
            points.append(CGPoint(x: x, y: y)); x += z.width + spacing; line = max(line, z.height); widest = max(widest, x - spacing)
        }
        return (CGSize(width: widest, height: y + line), points)
    }
}
