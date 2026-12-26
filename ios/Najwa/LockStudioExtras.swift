import SwiftUI
import NajwaCore

// More of the Lock Screen studio: a design that changes with the day, one drawn by surprise, sharing one, and the way to the real Lock Screen.

// MARK: With the day

extension LockMoment {
    var title: String { T("studio_moment_" + rawValue.lowercased()) }
    var symbol: String { switch self { case .prayer: "timer"; case .adhkar: "sun.and.horizon.fill"; case .friday: "book.pages.fill"; case .night: "moon.stars.fill" } }
}
extension LockData {
    /// The phone as it will be the next time this moment comes.
    @MainActor static func later(_ m: LockMoment, _ d: LockDesign, _ model: AppModel) -> LockData? {
        LockDay.sample(m, on: d.moments, after: model.now, model.prefs).map { LockData.make(d, DayEntry.make(at: $0, prefs: model.prefs, state: model.worship, mushaf: model.mushaf)) }
    }
}

/// Now, and each moment the design changes at: a touch shows it above.
struct StudioMomentChips: View {
    let design: LockDesign
    /// The first chip's name: the moment there is, or the design itself while it is edited.
    let base: String
    @Binding var seen: LockMoment?
    var hidden = false
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                StudioChip(title: T(base), on: seen == nil) { seen = nil }
                ForEach(LockMoment.allCases.filter { design.moments.contains($0) && !(hidden && $0 == .friday) }) { m in
                    StudioChip(title: m.title, on: seen == m) { seen = m }.accessibilityIdentifier("studio.see." + m.rawValue)
                }
            }
        }
        .scrollClipDisabled()
    }
}

/// One switch for the whole; the times one by one, and how each will look, only once it is on.
struct StudioMoments: View {
    let design: LockDesign, hidden: Bool
    @Binding var seen: LockMoment?
    let edit: StudioEdit
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: Binding(get: { !design.moments.isEmpty }, set: { on in edit { $0.moments = on ? Set(LockMoment.allCases) : [] } })) {
                Text(t: "studio_moments_help").font(.footnote).foregroundStyle(Ui.secondary).fixedSize(horizontal: false, vertical: true)
            }
            .accessibilityLabel(T("studio_moments")).accessibilityHint(T("studio_moments_help")).accessibilityIdentifier("studio.moments")
            if !design.moments.isEmpty {
                Divider()
                ForEach(LockMoment.allCases) { m in
                    row(m)
                    if m == .prayer, design.turns { LockPrayerFaces(design: design) }
                }
                Divider()
                Text(t: "studio_moments_see").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                StudioMomentChips(design: design, base: "studio_moment_base", seen: $seen, hidden: hidden)
            }
        }
    }
    private func row(_ m: LockMoment) -> some View {
        let kept = hidden && m == .friday
        return Toggle(isOn: Binding(get: { design.moments.contains(m) }, set: { on in edit { if on { $0.moments.insert(m) } else { $0.moments.remove(m) } } })) {
            HStack(spacing: 12) {
                SoftBadge(symbol: m.symbol, size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.title).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                    Text(T("studio_moment_" + m.rawValue.lowercased() + (kept ? "_hidden" : "_help"))).font(.caption).foregroundStyle(Ui.secondary)
                }.fixedSize(horizontal: false, vertical: true)
            }
        }
        .disabled(kept).accessibilityIdentifier("studio.moment." + m.rawValue)
    }
}

/// «Surprise me», beside the shapes.
struct StudioSurprise: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var turns = 0
    let pick: () -> Void
    var body: some View {
        Button { turns += 1; pick() } label: {
            Label { Text(t: "studio_surprise") } icon: { Image(systemName: "shuffle").symbolEffect(.bounce, value: still ? 0 : turns) }.font(.subheadline.weight(.semibold)).lineLimit(1).fixedSize()
        }
        .buttonStyle(.glass).accessibilityHint(T("studio_surprise_hint")).accessibilityIdentifier("studio.surprise")
    }
}

// MARK: Sharing

/// The wide and the round shape on a piece of the Lock Screen, for a sheet.
private struct StudioPicture: View {
    let design: LockDesign, data: LockData
    var body: some View {
        StudioUnder(design: design, data: data).padding(.vertical, 22).frame(maxWidth: .infinity).foregroundStyle(.white).environment(\.colorScheme, .dark)
            .background { LockWallpaperView(.night) }.clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
            .accessibilityElement(children: .ignore).accessibilityLabel(studioSpoken(design, data))
    }
}

/// A design as a link and a QR code. The person's own words go with it only when they say so.
struct LockShareView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let design: LockDesign
    @State private var words = false
    @State private var base: LockData?
    @State private var code: UIImage?
    var body: some View {
        // As the one who receives it will see it.
        let sent = words ? design : { var d = design; d.text = ""; return d }(), link = design.link(words: words && design.showsWords)
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    if let base { StudioPicture(design: sent, data: base.wearing(sent)) }
                    if design.showsWords {
                        GlassCard {
                            Toggle(isOn: $words) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(t: "studio_share_words").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                                    Text(t: "studio_share_words_help").font(.caption).foregroundStyle(Ui.secondary)
                                }.fixedSize(horizontal: false, vertical: true)
                            }.accessibilityIdentifier("studio.share.words")
                        }
                    }
                    ShareLink(item: T("studio_share_text", design.studioTitle) + "\n" + link) { Label(T("share_link"), systemImage: "link").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
                        .prominent().accessibilityIdentifier("studio.share.link")
                    if let code {
                        Image(uiImage: code).interpolation(.none).resizable().scaledToFit().frame(width: 200, height: 200).padding(16).background(.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
                            .accessibilityLabel(T("share_qr"))
                        ShareImage(image: code) { Label(T("share_qr"), systemImage: "qrcode") }.buttonStyle(.glass)
                    }
                    Text(t: "studio_share_note").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
                }
                .padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .background(BrandBackground())
            .navigationTitle(design.studioTitle).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
        }
        .onAppear { base = LockData.make(design, DayEntry.make(at: model.now, prefs: model.prefs, state: model.worship, mushaf: model.mushaf)) }
        .task(id: link) { code = QRCode.image(link) }
    }
}

/// The design to bring to the front once the studio opens.
@MainActor enum StudioArrival { static var id: String? }

/// A design that came by link: seen on one's own Lock Screen first, and added only by a yes.
struct LockIncomingView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @AppStorage("najwa.studio.wallpaper") private var wallpaper = 0
    let design: LockDesign
    @State private var base: LockData?
    @State private var seen: LockMoment?
    @State private var later: LockData?
    private var full: Bool { model.prefs.lockDesigns.count >= LockDesign.most }
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    if let base {
                        let d = design.worn(seen, model.prefs), data = (seen == nil ? base : later ?? base).wearing(design)
                        LockPhonePreview(wallpaper: wallpaper, design: d, data: data) { StudioUnder(design: d, data: data) }.frame(maxWidth: 400)
                            .accessibilityElement(children: .ignore).accessibilityLabel(studioSpoken(d, data))
                        if !design.moments.isEmpty { StudioMomentChips(design: design, base: "studio_moment_base", seen: $seen, hidden: model.prefs.hideDetails) }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(design.studioTitle).font(.title2.weight(.bold)).foregroundStyle(Ui.text)
                        Text(t: "studio_incoming_help").font(.subheadline).foregroundStyle(Ui.secondary)
                    }.fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    if !design.text.isEmpty { StudioNote(symbol: "quote.opening", text: T("studio_incoming_words") + "\n" + design.text) }
                    else if StudioShape.allCases.contains(where: { design.shown($0).contains(.text) }) { StudioNote(symbol: "character.cursor.ibeam", text: T("studio_incoming_blank")) }
                    if model.prefs.hideDetails { StudioNote(symbol: "lock.fill", text: T("studio_hidden")) }
                    if full { Text(T("studio_full", NajwaFormat.number(LockDesign.most, model.prefs))).font(.footnote).foregroundStyle(Ui.amber).frame(maxWidth: .infinity, alignment: .leading) }
                    Button(action: add) { Label(T("studio_incoming_add"), systemImage: "plus").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
                        .prominent().disabled(full).accessibilityIdentifier("studio.incoming.add")
                    Button { dismiss() } label: { Text(t: "studio_incoming_no").frame(maxWidth: .infinity) }.buttonStyle(.glass)
                }
                .padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .background(BrandBackground())
            .navigationTitle(T("studio_incoming")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
        }
        .onAppear { base = LockData.make(design, DayEntry.make(at: model.now, prefs: model.prefs, state: model.worship, mushaf: model.mushaf)) }
        .onChange(of: seen) { later = seen.flatMap { LockData.later($0, design, model) } }
    }
    private func add() {
        guard !full else { return }
        var d = design.sanitized()
        d.id = UUID().uuidString; d.name = LockDesign.freeName(d.name.isEmpty ? T("studio_unnamed") : d.name, in: model.prefs.lockDesigns)
        StudioArrival.id = d.id
        model.prefs.lockDesigns.append(d)
        dismiss()
        if model.setupDone { model.openPath("studio", nil) }
    }
}

/// Messages whose link does not open at a touch are pasted here.
struct StudioPaste: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 14) {
                    IconBadge(symbol: "square.and.arrow.down", size: 42)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t: "studio_paste_title").font(.subheadline.weight(.bold)).foregroundStyle(Ui.text)
                        Text(t: "studio_paste_help").font(.footnote).foregroundStyle(Ui.secondary)
                    }.fixedSize(horizontal: false, vertical: true)
                }
                // The system's own button: nothing is read from the clipboard before it is pressed.
                PasteButton(payloadType: String.self) { texts in
                    Task { @MainActor in
                        if let d = texts.lazy.compactMap({ LockDesign.decode($0) }).first { model.pendingDesign = d } else { model.notice = T("studio_link_bad") }
                    }
                }.buttonBorderShape(.capsule).tint(Ui.solid)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: The way to the Lock Screen

/// Four drawn steps from the phone's Lock Screen to the person's design on it.
struct StudioWay: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var still
    let design: LockDesign
    @State private var step = 1
    @State private var base: LockData?
    private let last = 4
    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                TabView(selection: $step) { ForEach(1...last, id: \.self) { page($0).tag($0) } }.tabViewStyle(.page(indexDisplayMode: .never))
                HStack(spacing: 7) { ForEach(1...last, id: \.self) { i in Capsule().fill(i == step ? Ui.mint : Ui.track).frame(width: i == step ? 22 : 7, height: 7) } }
                    .animation(still ? nil : .snappy, value: step).accessibilityElement().accessibilityLabel(T("studio_way_step", model.number(step), model.number(last)))
                Button { if step < last { withAnimation(still ? nil : .snappy) { step += 1 } } else { dismiss() } } label: {
                    Text(t: step < last ? "studio_way_next" : "studio_way_done").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .prominent().accessibilityIdentifier("studio.way.next").padding(.horizontal, 20).padding(.top, 6)
            }
            .padding(.bottom, 14).frame(maxWidth: 560).frame(maxWidth: .infinity)
            .background(BrandBackground())
            .navigationTitle(T("studio_guide")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
        }
        .presentationDetents([.large])
        .onAppear { base = LockData.make(design, DayEntry.make(at: model.now, prefs: model.prefs, state: model.worship, mushaf: model.mushaf)) }
    }
    private func page(_ i: Int) -> some View {
        ScrollView {
            VStack(spacing: 22) {
                if let base { WayPhone(step: i, design: design, data: base.wearing(design), names: (model.prefs.lockDesigns.isEmpty ? LockDesign.ready : model.prefs.lockDesigns).map(\.studioTitle)) }
                VStack(spacing: 8) {
                    Text(T("studio_way\(i)_title")).font(.title2.weight(.bold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                    Text(i == last ? T("studio_way4", design.studioTitle) : T("studio_way\(i)")).font(.body).foregroundStyle(Ui.secondary)
                }.multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 24).padding(.vertical, 14).frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

/// The phone of the guide, with the person's own design on it, and in gold what to touch.
private struct WayPhone: View {
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var beats = false
    let step: Int
    let design: LockDesign, data: LockData
    let names: [String]
    private let size = CGSize(width: 252, height: 348)

    var body: some View {
        ZStack(alignment: .bottom) {
            screen.frame(width: size.width, height: size.height)
                .clipShape(RoundedRectangle(cornerRadius: 38, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 38, style: .continuous).strokeBorder(.white.opacity(0.2), lineWidth: 1) }
                .scaleEffect(step == 2 ? 0.76 : 1, anchor: .top).padding(.top, step == 2 ? 16 : 0)
            switch step {
            case 1: press.offset(y: -62)
            case 2: customise.padding(.bottom, 16)
            case 3: sheet { widgets }
            default: sheet { list }
            }
        }
        .frame(width: size.width, height: size.height)
        .background(Madar.night).clipShape(RoundedRectangle(cornerRadius: 38, style: .continuous))
        .padding(6).background(.black, in: RoundedRectangle(cornerRadius: 44, style: .continuous))
        .shadow(color: .black.opacity(0.2), radius: 18, y: 8)
        .dynamicTypeSize(.large).environment(\.colorScheme, .dark)
        .onAppear { if !still { withAnimation(.easeInOut(duration: 1.1).repeatForever(autoreverses: true)) { beats = true } } }
        .accessibilityHidden(true)
    }

    private var screen: some View {
        ZStack(alignment: .top) {
            LockWallpaperView(.night)
            VStack(spacing: 2) {
                LockInlineView(design: design, data: data).font(.system(size: 13, weight: .semibold)).frame(width: 200, height: 18).padding(.top, 26)
                Text(verbatim: NajwaFormat.render("9:41", DigitStyle.current)).font(.system(size: 66, weight: .semibold, design: .rounded)).frame(height: 66)
                ZStack {
                    if step == 3 { slots } else { StudioUnder(design: design, data: data).scaleEffect(0.86).frame(width: 212, height: 62) }
                    if step == 4 { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Madar.gold, lineWidth: 2.5).frame(width: 224, height: 76).opacity(beats || still ? 1 : 0.55) }
                }.padding(.top, 8)
            }
            .foregroundStyle(.white)
        }
    }
    /// The empty place under the clock.
    private var slots: some View {
        let dash = StrokeStyle(lineWidth: 2, dash: [6, 5])
        return RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Madar.gold, style: dash).frame(width: 216, height: 70)
            .overlay { Image(systemName: "plus").font(.title2.weight(.bold)).foregroundStyle(Madar.gold).scaleEffect(beats ? 1.12 : 1) }
    }
    private var press: some View {
        ZStack {
            Circle().stroke(Madar.gold.opacity(0.3), lineWidth: 2).frame(width: 112).scaleEffect(beats ? 1.12 : 0.9)
            Circle().stroke(Madar.gold.opacity(0.7), lineWidth: 2).frame(width: 76).scaleEffect(beats ? 1.06 : 0.94)
            Image(systemName: "hand.tap.fill").font(.system(size: 44)).foregroundStyle(Madar.gold).scaleEffect(beats ? 0.94 : 1)
        }
    }
    private var customise: some View {
        Text(t: "studio_way_customize").font(.system(size: 15, weight: .semibold)).foregroundStyle(Madar.ink).lineLimit(1).padding(.horizontal, 26).padding(.vertical, 11)
            .background(Madar.gold, in: Capsule()).overlay { Capsule().strokeBorder(Madar.gold.opacity(0.4), lineWidth: 2).padding(-6).scaleEffect(beats ? 1.05 : 1) }
    }
    private func sheet<V: View>(@ViewBuilder _ content: () -> V) -> some View {
        VStack(spacing: 12) { Capsule().fill(.white.opacity(0.35)).frame(width: 34, height: 4); content() }
            .padding(.top, 8).padding(.horizontal, 14).frame(maxWidth: .infinity).frame(height: 156, alignment: .top)
            .background(Madar.deep.mix(with: .white, by: 0.08), in: UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 38, bottomTrailingRadius: 38, topTrailingRadius: 24, style: .continuous))
            .foregroundStyle(.white)
    }
    /// Najwa's row in the list of iOS, and its two shapes.
    private var widgets: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                NajwaMark().fill(Madar.mint).frame(width: 14, height: 17).frame(width: 28, height: 28).background(Madar.heroGradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                Text(t: "system_brand").font(.system(size: 14, weight: .bold)); Spacer(minLength: 0)
            }
            HStack(spacing: 12) {
                LockRectView(design: design, data: data).frame(width: 160, height: 72).scaleEffect(0.74).frame(width: 128, height: 62).background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Madar.gold, lineWidth: 2).opacity(beats || still ? 1 : 0.55) }
                LockRoundView(design: design, data: data).frame(width: 72, height: 72).scaleEffect(0.74).frame(width: 62, height: 62).background(.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                Spacer(minLength: 0)
            }
        }
    }
    /// The names as the widget lists them, this design's with its mark.
    private var list: some View {
        let mine = design.studioTitle, rows = ([mine] + names.filter { $0 != mine }).prefix(3)
        return VStack(alignment: .leading, spacing: 0) {
            Text(t: "lock_design_title").font(.system(size: 12, weight: .semibold)).opacity(0.6).padding(.bottom, 4)
            ForEach(Array(rows.enumerated()), id: \.offset) { i, name in
                HStack {
                    Text(verbatim: name).font(.system(size: 14, weight: i == 0 ? .bold : .regular)).lineLimit(1); Spacer(minLength: 8)
                    if i == 0 { Image(systemName: "checkmark").font(.system(size: 13, weight: .bold)).foregroundStyle(Madar.gold) }
                }
                .frame(height: 32).padding(.horizontal, 10).background { if i == 0 { RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Madar.gold.opacity(0.18)) } }
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}
