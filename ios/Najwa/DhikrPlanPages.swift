import SwiftUI
import NajwaCore

// The changing adhkar, one touch deeper: what they are, when they change and how they look.

// MARK: Ready plans

/// What to show, at one touch; the chosen one is framed.
struct DhikrReadyGrid: View {
    @ScaledMetric(relativeTo: .subheadline) private var least: CGFloat = 150
    @Binding var plan: DhikrPlan
    let prefs: Preferences
    var body: some View {
        let now = DhikrReady.current(plan)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: min(least, 300)), spacing: 8)], spacing: 8) {
            ForEach(DhikrReady.allCases) { r in
                let on = r == now, n = r.count(plan), none = r == .loved && n == 0
                Button { plan = r.applied(to: plan) } label: {
                    HStack(spacing: 10) {
                        Image(systemName: symbol(r)).font(.body.weight(.semibold)).foregroundStyle(Ui.mint).frame(minWidth: 24).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t: "dhikr_ready_" + r.rawValue).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                            Text(none ? T("dhikr_loved_none") : r == .hours ? T("dhikr_ready_hours_what") : DhikrSay.count(n, prefs)).font(.caption).foregroundStyle(Ui.secondary)
                        }
                        .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, minHeight: 58, maxHeight: .infinity)
                    .background(on ? AnyShapeStyle(Ui.selected) : AnyShapeStyle(Ui.surface), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Ui.mint : Ui.border.opacity(0.6), lineWidth: on ? 2 : 1) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain).disabled(none).opacity(none ? 0.6 : 1)
                .accessibilityElement(children: .combine).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("dhikr.ready." + r.rawValue)
            }
        }
        .padding(.horizontal, 1)
    }
    private func symbol(_ r: DhikrReady) -> String {
        switch r { case .mixed: "square.stack.fill"; case .tasbih: "sparkle"; case .quran: "book.closed.fill"; case .sunnah: "text.book.closed.fill"; case .hours: "sun.horizon.fill"; case .loved: "heart.fill" }
    }
}

// MARK: What they are

struct DhikrContentsPage: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var writing: DhikrDraft?
    @State private var mixed = false
    private var plan: DhikrPlan { model.prefs.dhikr }
    var body: some View {
        Form {
            Section {
                DhikrSourceRows(plan: $model.prefs.dhikr, prefs: model.prefs)
                NavigationLink { DhikrListView().readableForm() } label: {
                    LabeledContent { Text(DhikrSay.share(plan, model.prefs)) } label: { Label(T("dhikr_list_title"), systemImage: "checklist") }
                }.accessibilityIdentifier("dhikr.list")
                DhikrPickedRow()
            } header: { Text(t: "dhikr_sources_title") } footer: { if DhikrSay.empty(plan) { Text(t: "dhikr_sources_none").foregroundStyle(Ui.amber) } }
            Section {
                toggle("dhikr_moment", $model.prefs.dhikr.moment)
                if plan.moment { toggle("dhikr_moment_alone", $model.prefs.dhikr.momentAlone) }
                toggle("dhikr_around", $model.prefs.dhikr.aroundPrayer, "dhikr.around")
            }
            Section {
                NavigationLink { DhikrLovedPage().readableForm() } label: {
                    LabeledContent { Text(model.number(plan.lovedAdhkar.count)) } label: { Label(T("dhikr_source_loved"), systemImage: "heart") }
                }.accessibilityIdentifier("dhikr.loved")
            }
            own
            Section {
                Button { mix() } label: { Label(T(mixed ? "dhikr_mix_done" : "dhikr_mix"), systemImage: mixed ? "checkmark" : "shuffle").contentTransition(.symbolEffect(.replace)) }.accessibilityIdentifier("dhikr.mix")
            } footer: { Text(t: "dhikr_mix_help") }
        }
        .navigationTitle(T("dhikr_contents_title")).navigationBarTitleDisplayMode(.inline)
        .animation(still ? nil : .snappy, value: plan)
        .sheet(item: $writing) { DhikrEditor(draft: $0).environmentObject(model) }
    }
    private func toggle(_ key: String, _ on: Binding<Bool>, _ id: String? = nil) -> some View {
        Toggle(isOn: on) { VStack(alignment: .leading, spacing: 2) { Text(t: key); Text(t: key + "_help").font(.caption).foregroundStyle(Ui.secondary) } }.accessibilityIdentifier(id ?? key)
    }
    /// A new order from today; what the person chose stays.
    private func mix() {
        var p = plan
        p.seed = UInt64.random(in: 1...UInt64(UInt32.max)); p.start = CivilDate(model.now, in: model.prefs.city.timeZone).epochDay
        model.prefs.dhikr = p
        withAnimation(still ? nil : .smooth) { mixed = true }
        Task { try? await Task.sleep(for: .seconds(2.5)); withAnimation(still ? nil : .smooth) { mixed = false } }
    }
    private var own: some View {
        Section {
            ForEach(plan.own, id: \.self) { words in
                Button { writing = DhikrDraft(old: words) } label: {
                    HStack(spacing: 12) {
                        Text(words).lineLimit(2).multilineTextAlignment(.leading).foregroundStyle(Ui.text)
                            .frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, DhikrFace.direction(words))
                        Image(systemName: "pencil").foregroundStyle(Ui.mint).accessibilityHidden(true)
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).accessibilityHint(T("dhikr_own_edit"))
            }
            .onDelete { at in at.map { plan.own[$0] }.forEach { model.prefs.dhikr.forget($0) } }
            Button { writing = DhikrDraft(old: nil) } label: { Label(T("dhikr_own_add"), systemImage: "plus.circle.fill") }
                .disabled(plan.own.count >= DhikrPlan.maxOwn).accessibilityIdentifier("dhikr.add")
        } header: { Text(t: "dhikr_source_own") } footer: {
            if plan.own.count >= DhikrPlan.maxOwn { Text(T("dhikr_own_full", model.number(DhikrPlan.maxOwn))).foregroundStyle(Ui.amber) } else { Text(t: "dhikr_own_note") }
        }
    }
}

/// The loved ones, each to read again, send or let go.
struct DhikrLovedPage: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        let plan = model.prefs.dhikr, all = plan.lovedAdhkar
        Form {
            if all.isEmpty { ContentUnavailableView(T("dhikr_source_loved"), systemImage: "heart", description: Text(t: "dhikr_loved_empty")).listRowBackground(Color.clear) } else {
                Section {
                    ForEach(all) { d in DhikrLovedRow(plan: $model.prefs.dhikr, dhikr: d) }
                        .onDelete { at in at.map { all[$0].text }.forEach { model.prefs.dhikr.love($0, false) } }
                } footer: { Text(t: "dhikr_loved_help") }
                if DhikrReady.current(plan) != .loved {
                    Section { Button { model.prefs.dhikr = DhikrReady.loved.applied(to: plan) } label: { Label(T("dhikr_loved_only"), systemImage: "heart.fill") }.accessibilityIdentifier("dhikr.loved.only") }
                }
            }
        }
        .navigationTitle(T("dhikr_source_loved")).navigationBarTitleDisplayMode(.inline)
        .animation(UIAccessibility.isReduceMotionEnabled ? nil : .snappy, value: plan.loved)
    }
}
private struct DhikrLovedRow: View {
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 17
    @Binding var plan: DhikrPlan
    let dhikr: Dhikr
    var body: some View {
        let script = DhikrScript(font: plan.font, for: dhikr.text)
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                script.text(dhikr.text, size).lineHeight(.exact(points: script.line(size))).padding(script.edges(size)).foregroundStyle(Ui.text).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if !dhikr.source.isEmpty { Text(dhikr.source).font(.caption).foregroundStyle(Ui.secondary) }
            }
            .frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, DhikrFace.direction(dhikr.text)).accessibilityElement(children: .combine)
            Button { plan.love(dhikr.text, false) } label: { Image(systemName: "heart.fill").foregroundStyle(Ui.mint).frame(width: 44, height: 44).contentShape(Rectangle()) }
                .buttonStyle(.borderless).accessibilityLabel(T("dhikr_unlove"))
        }
        .modifier(DhikrRowMenu(plan: $plan, dhikr: dhikr))
    }
}

/// Held down, a dhikr of a list can be kept or sent.
struct DhikrRowMenu: ViewModifier {
    @EnvironmentObject private var model: AppModel
    @State private var picture = false
    @Binding var plan: DhikrPlan
    let dhikr: Dhikr
    func body(content: Content) -> some View {
        let on = plan.loves(dhikr)
        content.contextMenu {
            Button { plan.love(dhikr.text, !on) } label: { Label(T(on ? "dhikr_unlove" : "dhikr_love"), systemImage: on ? "heart.slash" : "heart") }
            Button { picture = true } label: { Label(T("dhikr_picture"), systemImage: "photo") }
        }
        .sheet(isPresented: $picture) { DhikrPictureSheet(dhikr: dhikr).environmentObject(model) }
    }
}

// MARK: When they change

struct DhikrTimePage: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still
    var body: some View {
        let plan = model.prefs.dhikr
        Form {
            Section {
                DhikrChips(items: DhikrPlan.minuteChoices.map { ($0, DhikrSay.wait($0, model.prefs)) }, value: $model.prefs.dhikr.minutes, least: 74).padding(.vertical, 4)
            } header: { Text(t: "dhikr_every_title") } footer: { Text(t: "dhikr_every_note") }
            Section {
                Picker(T("dhikr_tap_title"), selection: $model.prefs.dhikr.tap) {
                    Text(t: "dhikr_next").tag(DhikrTap.next); Text(t: "dhikr_tap_count").tag(DhikrTap.count); Text(t: "dhikr_tap_open").tag(DhikrTap.open)
                }
                .pickerStyle(.inline).labelsHidden()
                if plan.tap == .count {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(t: "dhikr_target_title").font(.subheadline).foregroundStyle(Ui.secondary)
                        DhikrChips(items: DhikrPlan.targetChoices.map { ($0, model.number($0)) }, value: $model.prefs.dhikr.target, least: 56)
                    }.padding(.vertical, 4)
                }
            } header: { Text(t: "dhikr_tap_title") } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    if plan.tap == .count {
                        Text(T("dhikr_count_note") + " " + T("dhikr_tap_lock"))
                        if model.prefs.hideDetails { Text(t: "dhikr_count_hidden").foregroundStyle(Ui.amber) }
                    }
                    if plan.tap == .next { Text(t: "dhikr_tap_note") }
                }
            }
            Section { DhikrCycleRows(plan: $model.prefs.dhikr, prefs: model.prefs) } header: { Text(t: "dhikr_cycle_title") }
        }
        .navigationTitle(T("dhikr_time_title")).navigationBarTitleDisplayMode(.inline)
        .animation(still ? nil : .snappy, value: plan)
    }
}

// MARK: How they look

/// Every choice of the look under the widget itself, which stays in sight.
struct DhikrLookPage: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.accessibilityReduceMotion) private var still
    let skip: Int
    var body: some View {
        let plan = model.prefs.dhikr
        Form {
            Section {
                DhikrChoice(title: "dhikr_paper_title") { DhikrPapers(plan: $model.prefs.dhikr, prefs: model.prefs) }
                DhikrChoice(title: "dhikr_color_title") { DhikrAccents(plan: $model.prefs.dhikr, prefs: model.prefs) }
                if plan.paper == .glass { PageLink(.widgets) { Text(t: "dhikr_glass_note") } }
            } footer: { Text(t: "dhikr_lock_white") }
            Section {
                DhikrChoice(title: "arabic_font_ios") { DhikrFonts(plan: $model.prefs.dhikr) }
                VStack(alignment: .leading) {
                    LabeledContent(T("mushaf_text_size"), value: NajwaFormat.render("\(Int((plan.scale * 100).rounded()))%", model.prefs.digits))
                    HStack {
                        Image(systemName: "textformat.size.smaller")
                        Slider(value: $model.prefs.dhikr.scale, in: 0.8...1.4, step: 0.05) { Text(t: "mushaf_text_size") }.accessibilityIdentifier("dhikr.size")
                        Image(systemName: "textformat.size.larger")
                    }.foregroundStyle(Ui.secondary)
                }
                DhikrChoice(title: "dhikr_align_title") {
                    Picker(T("dhikr_align_title"), selection: $model.prefs.dhikr.align) { Text(t: "dhikr_align_center").tag(LockAlign.center); Text(t: "dhikr_align_leading").tag(LockAlign.leading) }.pickerStyle(.segmented).labelsHidden()
                }
                Toggle(T("adhkar_source_ios"), isOn: $model.prefs.dhikr.showSource)
                Toggle(T("dhikr_show_mark"), isOn: $model.prefs.dhikr.showMark)
            }
        }
        .safeAreaInset(edge: .top, spacing: 0) {
            DhikrHomePiece(prefs: model.prefs, date: model.now, skip: skip, family: .systemMedium)
                .padding(.horizontal, 24).padding(.vertical, 10).frame(maxWidth: .infinity)
        }
        .navigationTitle(T("dhikr_look_title")).navigationBarTitleDisplayMode(.inline)
        .animation(still ? nil : .snappy, value: plan)
    }
}
