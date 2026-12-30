import SwiftUI
import UIKit
import NajwaCore

// What was earned, kept: the certificate of a test with its name and template, «شهاداتي» with all of them, and the
// certificate for all four levels. Each is drawn anew from what the phone holds, with the number it was issued with.

/// A card that leads on to another page of the challenge.
struct QuizLinkCard: View {
    let route: QuizRoute, symbol: String, title: String, detail: String
    var color: Color = Ui.mint, tint: Color?
    var body: some View {
        NavigationLink(value: route) {
            GlassCard(tint: tint, interactive: true) {
                HStack(spacing: 13) {
                    SoftBadge(symbol: symbol, color: color, size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.headline).foregroundStyle(Ui.text)
                        Text(detail).font(.caption).foregroundStyle(Ui.secondary)
                    }.multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
                }
            }
        }.buttonStyle(QuizPress())
    }
}

/// A certificate to look at, sign, dress and share. The same card after a test and, at any later time, in «شهاداتي».
struct QuizCertificateCard: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    let given: QuizDocument
    @State private var name = ""
    @State private var picture: UIImage?
    @State private var drawn: QuizLook?
    @State private var asked = false
    @FocusState private var typing: Bool
    /// As kept, with the name and the template chosen since.
    private var document: QuizDocument { quiz.document(given.id) ?? given }
    private var look: QuizLook { document.look ?? .woven }
    private var written: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var latest: Bool { quiz.state.results.last?.id == given.id }

    var body: some View {
        let d = document, share = d.passed ? "quiz_cert_share" : "quiz_part_share"
        GlassCard(tint: d.passed ? Madar.gold : nil) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 11) {
                    SoftBadge(symbol: d.passed ? "rosette" : "doc.text", color: Ui.goldInk, size: 42)
                    Text(t: title).font(.headline).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                }
                // Its room is held from the start, so nothing jumps when it is drawn.
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Ui.surface.opacity(0.6))
                    if let picture { Image(uiImage: picture).resizable().scaledToFit().transition(.opacity) }
                }
                .aspectRatio(842 / 595, contentMode: .fit).frame(maxHeight: 420).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Ui.border, lineWidth: 1) }
                .shadow(color: .black.opacity(0.14), radius: 12, y: 6).frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore).accessibilityAddTraits(.isImage).accessibilityLabel(d.spoken(model.prefs)).accessibilityIdentifier("quiz.cert.picture")
                field
                VStack(alignment: .leading, spacing: 6) {
                    QuizPills(title: "quiz_look_title", values: QuizLook.allCases.map { let t = T("quiz_look_" + $0.rawValue); return ($0, t, t) }, choice: Binding(get: { look }, set: { quiz.dress(given.id, $0); Haptic.tap(model.prefs.haptics) }))
                    Text(t: "quiz_look_note").font(.caption).foregroundStyle(Ui.secondary)
                }
                if written.isEmpty {
                    Button { asked = true; typing = true } label: { shareLabel(share, "square.and.arrow.up") }.prominent().accessibilityIdentifier("quiz.share.pdf")
                } else {
                    ShareImage(file: signed { QuizPDF.file($0, prefs: model.prefs) }) { shareLabel(share, "square.and.arrow.up") }.prominent().accessibilityIdentifier("quiz.share.pdf")
                    ShareImage(file: signed { QuizPDF.picture($0, prefs: model.prefs) }) { shareLabel("quiz_image_share", "photo").foregroundStyle(Ui.mint) }.buttonStyle(.glass).accessibilityIdentifier("quiz.share.image")
                }
            }
        }
        .animation(.smooth, value: picture)
        .onAppear {
            name = d.name
            // The name kept from before is offered on the test just taken, never put on an older one.
            if name.isEmpty, latest { name = quiz.state.name; sign() }
        }
        .onDisappear(perform: sign)
        .onChange(of: typing) { _, on in if !on { sign() } }
        // Drawn again a moment after the last letter, and at once in another template.
        .task(id: look.rawValue + written) {
            try? await Task.sleep(for: .milliseconds(picture == nil || drawn != look ? 60 : 500))
            guard !Task.isCancelled else { return }
            var shown = document
            if !written.isEmpty { shown.name = written }
            picture = QuizPDF.image(shown, prefs: model.prefs, width: 1300); drawn = look
        }
    }
    private var title: String { if case .all = given { "quiz_all_title" } else { given.passed ? "quiz_cert_title" : "quiz_part_title" } }
    private var field: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(t: "quiz_name_label").font(.caption.weight(.semibold)).foregroundStyle(Ui.secondary)
            TextField(T("quiz_name_hint"), text: $name).font(.body.weight(.medium)).textContentType(.name).autocorrectionDisabled().submitLabel(.done).focused($typing).onSubmit(sign)
                .padding(.horizontal, 14).frame(minHeight: 48).background(Ui.surface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(asked && written.isEmpty ? Ui.amber : Ui.border, lineWidth: asked && written.isEmpty ? 1.8 : 1) }
                .onChange(of: name) { _, n in if n.unicodeScalars.count > 60 { name = String(String.UnicodeScalarView(n.unicodeScalars.prefix(60))) } }
                .accessibilityLabel(T("quiz_name_label")).accessibilityIdentifier("quiz.name")
            Text(t: "quiz_name_child").font(.caption).foregroundStyle(asked && written.isEmpty ? Ui.amber : Ui.secondary)
        }
    }
    /// Kept on this certificate; a name already there is never wiped by an empty field.
    private func sign() { if !written.isEmpty, written != document.name { quiz.sign(given.id, written) } }
    /// The name in the field is the one that goes out, even before the keyboard is put away.
    private func signed<V>(_ make: (QuizDocument) -> V?) -> V? {
        typing = false
        // A keyboard still rising when "done" was pressed stays without focus, and would cover the share sheet.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        sign(); return make(document)
    }
    private func shareLabel(_ key: String, _ symbol: String) -> some View {
        Label(T(key), systemImage: symbol).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 34)
    }
}

/// One certificate opened again.
struct QuizPaperView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    let id: String
    /// Only the number itself in even letters: Arabic words are stretched by them.
    private func serial(_ n: String) -> AttributedString {
        var number = AttributedString("\u{2066}" + n + "\u{2069}")
        number.font = .footnote.monospaced()
        return AttributedString(T("cert_serial") + " ") + number
    }
    var body: some View {
        QuizPage {
            if let d = quiz.document(id) {
                QuizCertificateCard(given: d)
                switch d {
                case .test(let r):
                    QuizLinkCard(route: .answers(r), symbol: "text.book.closed.fill", title: T("quiz_answers"), detail: T("quiz_right_count", model.number(r.right), model.number(r.total))).accessibilityIdentifier("quiz.answers")
                case .all(let c):
                    if quiz.state.better(than: c, at: model.now) != nil {
                        GlassCard {
                            VStack(alignment: .leading, spacing: 12) {
                                Text(t: "quiz_all_better_text").font(.subheadline).foregroundStyle(Ui.text)
                                Button { if let n = quiz.issueBetter(c) { quiz.path = quiz.path.dropLast() + [.paper(n)] } } label: { Text(t: "quiz_all_better").font(.headline).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 36) }.buttonStyle(.glass).accessibilityIdentifier("quiz.better")
                            }
                        }
                    }
                }
                Text(serial(d.serial)).font(.footnote).foregroundStyle(Ui.secondary).textSelection(.enabled).accessibilityIdentifier("quiz.serial")
                Text(t: "cert_honest").font(.caption).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).padding(.horizontal, 12)
            } else { Text(t: "quiz_shelf_empty").font(.callout).foregroundStyle(Ui.secondary).padding(.top, 40) }
        }
        .navigationTitle(quiz.document(id).map { if case .test(let r) = $0 { r.level.title } else { T("cert_all_levels") } } ?? T("quiz_shelf_title")).navigationBarTitleDisplayMode(.inline)
    }
}

/// The way to «شهاداتي», on the challenge's own page.
struct QuizShelfLink: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    var body: some View {
        QuizLinkCard(route: .shelf, symbol: "rosette", title: T("quiz_shelf_title"), detail: T("quiz_shelf_count", model.number(quiz.state.certificates.count + quiz.state.completions.count)), color: Ui.goldInk).accessibilityIdentifier("quiz.shelf")
    }
}

/// «شهاداتي»: every certificate earned, by person when there are several.
struct QuizShelfView: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var quiz = QuizModel.shared
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let s = quiz.state, people = groups(s.certificates)
        QuizPage {
            ForEach(s.completions.reversed()) { c in
                NavigationLink(value: QuizRoute.paper(c.id)) { QuizPaperFace(document: .all(c), prefs: model.prefs, large: true) }.buttonStyle(QuizPress()).accessibilityIdentifier("quiz.paper.all")
            }
            if !s.completions.contains(where: { $0.owner == QuizState.key(s.name) }) { waiting(s) }
            if people.isEmpty { Text(t: "quiz_shelf_empty").font(.callout).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).padding(.top, 20) }
            ForEach(people, id: \.key) { p in
                VStack(spacing: 10) {
                    if people.count > 1 { Text(verbatim: p.name.isEmpty ? T("quiz_no_name") : p.name).font(.title3.weight(.bold)).foregroundStyle(Ui.text).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader) }
                    LazyVGrid(columns: type.isAccessibilitySize ? [GridItem(.flexible())] : [GridItem(.adaptive(minimum: 150), spacing: 12, alignment: .top)], spacing: 12) {
                        ForEach(p.list) { r in
                            NavigationLink(value: QuizRoute.paper(r.id)) { QuizPaperFace(document: .test(r), prefs: model.prefs) }.buttonStyle(QuizPress()).accessibilityIdentifier("quiz.paper.\(r.level.rawValue)")
                        }
                    }
                }.padding(.top, 4)
            }
            if !people.isEmpty { Text(t: "quiz_shelf_help").font(.caption).foregroundStyle(Ui.secondary).multilineTextAlignment(.center).padding(.horizontal, 12).padding(.top, 4) }
        }
        .navigationTitle(T("quiz_shelf_title")).navigationBarTitleDisplayMode(.inline)
        .onAppear { quiz.settle() }
    }
    /// How far the certificate for all four levels still is.
    private func waiting(_ s: QuizState) -> some View {
        let lit = Set(s.passed(by: s.name).keys)
        return GlassCard {
            HStack(spacing: 15) {
                QuizOrbits(lit: lit).frame(width: 84, height: 84)
                VStack(alignment: .leading, spacing: 4) {
                    Text(t: "quiz_all_title").font(.headline).foregroundStyle(Ui.text)
                    Text(T("cert_all_passed", model.number(lit.count), model.number(QuizLevel.allCases.count))).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.goldInk)
                    // Lit under several names: said, or the count would seem wrong.
                    Text(t: lit.count < QuizLevel.allCases.count(where: { (s.best($0) ?? 0) >= 60 }) ? "quiz_all_one_name" : "quiz_all_waiting").font(.caption).foregroundStyle(Ui.secondary)
                }.multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .accessibilityElement(children: .combine).accessibilityIdentifier("quiz.all.waiting")
    }
    private func groups(_ list: [QuizResult]) -> [(key: String, name: String, list: [QuizResult])] {
        var out: [(key: String, name: String, list: [QuizResult])] = []
        for r in list {
            let k = QuizState.key(r.name)
            if let i = out.firstIndex(where: { $0.key == k }) { out[i].list.append(r) } else { out.append((k, r.name, [r])) }
        }
        return out
    }
}

/// A certificate on the shelf: its picture, whose it is, and what for.
private struct QuizPaperFace: View {
    let document: QuizDocument, prefs: Preferences
    var large = false
    @State private var picture: UIImage?
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Ui.surface
                if let picture { Image(uiImage: picture).resizable().scaledToFit().transition(.opacity) }
            }
            .aspectRatio(842 / 595, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: large ? 14 : 10, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: large ? 14 : 10, style: .continuous).strokeBorder(Ui.border, lineWidth: 1) }
            .shadow(color: .black.opacity(0.10), radius: 6, y: 3)
            Text(verbatim: large ? T("quiz_all_title") : document.name.isEmpty ? T("quiz_no_name") : document.name).font(large ? .headline : .subheadline.weight(.semibold)).foregroundStyle(Ui.text).lineLimit(large ? 2 : 1).padding(.top, 10)
            Text(verbatim: detail).font(.caption).foregroundStyle(Ui.secondary).lineLimit(2).padding(.top, 2)
            Text(NajwaFormat.weekdayDate(document.day, zone: .current, digits: prefs.digits)).font(.caption2).foregroundStyle(Ui.secondary).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 1)
        }
        .multilineTextAlignment(.leading).padding(large ? 16 : 11).frame(maxWidth: .infinity, maxHeight: large ? nil : .infinity, alignment: .topLeading)
        .glassEffect(.regular.tint(large ? Madar.gold.opacity(0.22) : .clear).interactive(), in: .rect(cornerRadius: large ? 26 : 20, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: large ? 26 : 20, style: .continuous))
        .accessibilityElement(children: .combine)
        .task(id: QuizThumbs.key(document)) {
            let p = await QuizThumbs.picture(document, prefs, width: large ? 1000 : 520)
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.2)) { picture = p } }
        }
    }
    private var detail: String {
        switch document {
        case .test(let r): r.level.title + " · " + quizPercent(r.percent, prefs) + " · " + r.grade.title
        // The name by itself, or one in the other direction would turn the percentage round.
        case .all(let c): ["\u{2068}" + (c.name.isEmpty ? T("quiz_no_name") : c.name) + "\u{2069}", quizPercent(c.percent, prefs), c.grade.title].joined(separator: " · ")
        }
    }
}

/// Small pictures for the shelf, drawn one after another so that scrolling stays smooth, and kept while the app is open.
@MainActor private enum QuizThumbs {
    private static let kept: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 60; return c }()
    private static var last: Task<Void, Never>?
    static func key(_ d: QuizDocument) -> String { d.id + "|" + d.name + "|" + (d.look?.rawValue ?? "") }
    static func picture(_ d: QuizDocument, _ prefs: Preferences, width: CGFloat) async -> UIImage? {
        let k = (key(d) + "|\(Int(width))|" + prefs.digits.rawValue) as NSString
        if let p = kept.object(forKey: k) { return p }
        let before = last
        let turn = Task { @MainActor in
            await before?.value
            try? await Task.sleep(for: .milliseconds(24))
            guard kept.object(forKey: k) == nil, let p = QuizPDF.image(d, prefs: prefs, width: width) else { return }
            kept.setObject(p, forKey: k)
        }
        last = turn
        await turn.value
        return kept.object(forKey: k)
    }
}
