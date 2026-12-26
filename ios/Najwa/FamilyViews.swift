import SwiftUI
import NajwaCore

/// A shared khatma in a list: its name, how much is finished, and this phone's share.
struct FamilyRow: View {
    @EnvironmentObject private var model: AppModel
    let khatma: FamilyKhatma
    var body: some View {
        GlassCard(radius: 22, padding: 14, interactive: true) {
            HStack(spacing: 14) {
                ZStack {
                    Ring(value: Double(khatma.done.count) / 30, color: Ui.amber, width: 5)
                    Text(model.number(khatma.done.count)).font(.subheadline.weight(.bold))
                }.frame(width: 46, height: 46).dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(khatma.name).font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
                    Text(T("family_done_ios", model.number(khatma.done.count), model.number(30))).font(.caption).foregroundStyle(Ui.secondary)
                    if khatma.mine != nil && !khatma.complete { Text(khatma.left.isEmpty ? T("family_mine_done_ios") : T("family_pages_left_ios", model.number(khatma.left.count))).font(.caption).foregroundStyle(Ui.mint) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").font(.caption).foregroundStyle(.tertiary)
            }.multilineTextAlignment(.leading)
        }.accessibilityElement(children: .combine)
    }
}

/// Every shared khatma, how it works, and the ways to begin or join one.
struct FamilyListView: View {
    @EnvironmentObject private var model: AppModel
    @State private var create = false
    var body: some View {
        ToolPage(title: "family_title_ios") {
            GlassCard(tint: Madar.gold) {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t: "family_intro_ios").font(.subheadline)
                    step(1, "family_step1_ios"); step(2, "family_step2_ios"); step(3, "family_step3_ios")
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(model.worship.families) { k in NavigationLink { FamilyView(id: k.id) } label: { FamilyRow(khatma: k) }.buttonStyle(.plain) }
            Button { create = true } label: { Label(T("family_new_ios"), systemImage: "plus").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6) }
                .prominent().disabled(model.worship.families.count >= 20).accessibilityIdentifier("family.new")
            GlassCard {
                VStack(alignment: .leading, spacing: 10) {
                    Text(t: "family_join_ios").font(.headline)
                    Text(t: "family_join_help_ios").font(.caption).foregroundStyle(Ui.secondary)
                    // The system's own paste button: nothing is read from the clipboard before it is pressed.
                    PasteButton(payloadType: String.self) { texts in
                        Task { @MainActor in
                            if let k = texts.lazy.compactMap({ FamilyKhatma.decode($0) }).first { model.pendingFamily = k } else { model.notice = T("family_invalid_ios") }
                        }
                    }.buttonBorderShape(.capsule).tint(Ui.solid)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            Text(t: "family_privacy_ios").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
        }
        .sheet(isPresented: $create) { FamilyCreateView() }
        .onChange(of: model.arrivals) { _, _ in create = false }
    }
    private func step(_ n: Int, _ key: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(model.number(n)).font(.caption.weight(.bold)).foregroundStyle(.white).frame(width: 22, height: 22).background(Ui.solid, in: Circle())
            Text(t: key).font(.subheadline).foregroundStyle(Ui.secondary)
        }.accessibilityElement(children: .combine)
    }
}

/// Names the khatma and its people; the thirty juz divide among them in order.
struct FamilyCreateView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    private struct Person: Identifiable { let id = UUID(); var name = "" }
    @State private var name = ""
    @State private var people = [Person(), Person()]
    @State private var dated = false
    @State private var end = Date().addingTimeInterval(29 * 86_400)
    @FocusState private var focus: UUID?

    private var names: [(person: UUID, name: String)] { people.map { (person: $0.id, name: FamilyKhatma.plain($0.name, 40)) }.filter { !$0.name.isEmpty } }
    private var ready: Bool { !FamilyKhatma.plain(name, 60).isEmpty && names.first?.person == people.first?.id && names.count >= 2 }

    var body: some View {
        let shares = FamilyKhatma.split(names.map { $0.name })
        NavigationStack {
            Form {
                Section { TextField(T("family_name_hint_ios"), text: $name).accessibilityIdentifier("family.name") } header: { Text(t: "family_name_ios") }
                Section {
                    ForEach($people) { $p in
                        HStack {
                            TextField(T(p.id == people.first?.id ? "family_you_ios" : "family_person_ios"), text: $p.name).focused($focus, equals: p.id)
                                .accessibilityIdentifier("family.person.\(people.firstIndex { $0.id == p.id } ?? 0)")
                            if let i = names.firstIndex(where: { $0.person == p.id }), shares.indices.contains(i) { Text(juzText(shares[i].juz, model)).font(.caption).foregroundStyle(Ui.secondary) }
                        }
                        .deleteDisabled(p.id == people.first?.id || people.count <= 2)
                    }
                    .onDelete { people.remove(atOffsets: $0) }
                    if people.count < 30 { Button { let p = Person(); people.append(p); focus = p.id } label: { Label(T("family_add_ios"), systemImage: "person.badge.plus") }.accessibilityIdentifier("family.add") }
                } header: { Text(t: "family_people_ios") } footer: { Text(t: "family_split_ios") }
                Section {
                    Toggle(T("family_dated_ios"), isOn: $dated)
                    if dated { DatePicker(T("family_end_ios"), selection: $end, in: Date()..., displayedComponents: .date) }
                }
            }
            .navigationTitle(T("family_new_ios")).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(T("action_cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(T("action_save"), action: save).disabled(!ready) }
            }
        }
    }
    private func save() {
        let k = FamilyKhatma(name: FamilyKhatma.plain(name, 60), end: dated ? CivilDate(end, in: .current).description : nil, shares: FamilyKhatma.split(names.map { $0.name }), mine: 0)
        guard k.isValid else { return }
        model.record { $0.families.insert(k, at: 0) }
        Haptic.done(model.prefs.haptics)
        dismiss()
    }
}

/// «الأجزاء ١–١٠», or the juz one by one when they are not in a row.
/// The message sent to the family: how far the khatma is, what each one has left, then the link.
@MainActor func familyMessage(_ k: FamilyKhatma, _ model: AppModel) -> String {
    let left = k.shares.compactMap { s -> String? in
        let rest = s.juz.filter { !k.done.contains($0) }
        return rest.isEmpty ? nil : s.name + ": " + juzText(Array(rest), model)
    }
    return T("family_share_text_ios", k.name, model.number(k.done.count)) + (left.isEmpty ? "" : "\n\n" + T("family_left_header_ios") + "\n" + left.joined(separator: "\n") + "\n") + "\n" + k.link
}
@MainActor func juzText(_ list: [Int], _ model: AppModel) -> String {
    let l = list.sorted()
    guard let a = l.first, let b = l.last else { return "" }
    if a == b { return T("juz_ios", model.number(a)) }
    return T("family_juz_range_ios", b - a + 1 == l.count ? model.number(a) + "–" + model.number(b) : l.map { model.number($0) }.joined(separator: T("list_separator_ios")))
}

/// One shared khatma: this phone's share and the way to read it, then everyone's.
struct FamilyView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let id: String
    @State private var share = false
    @State private var remove = false
    private var khatma: FamilyKhatma? { model.worship.families.first { $0.id == id } }

    var body: some View {
        ToolPage(title: "family_title_ios", settings: .reading) {
            if let k = khatma {
                header(k)
                if k.complete { finished(k) } else { mine(k) }
                Button { share = true } label: { Label(T("family_share_ios"), systemImage: "square.and.arrow.up").font(.headline).foregroundStyle(Ui.mint).frame(maxWidth: .infinity).padding(.vertical, 6) }
                    .buttonStyle(.glass).accessibilityIdentifier("family.share")
                everyone(k)
                Button(role: .destructive) { remove = true } label: { Label(T("family_remove_ios"), systemImage: "trash").font(.subheadline).frame(minHeight: 44) }
                    .confirmationDialog(T("family_remove_ask_ios"), isPresented: $remove, titleVisibility: .visible) {
                        Button(T("family_remove_ios"), role: .destructive) { dismiss(); model.record { s in s.families.removeAll { $0.id == id } } }
                        Button(T("action_cancel"), role: .cancel) {}
                    }
                Text(t: "family_privacy_ios").font(.footnote).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
            }
        }
        .onChange(of: model.arrivals) { _, _ in share = false }
        .sheet(isPresented: $share) {
            if let k = khatma { QRSheet(title: k.name, text: familyMessage(k, model), url: k.link, note: T("family_share_note_ios")) }
        }
    }

    private func change(_ edit: @escaping (inout FamilyKhatma) -> Void) {
        model.record { s in if let i = s.families.firstIndex(where: { $0.id == id }) { edit(&s.families[i]) } }
        Haptic.tap(model.prefs.haptics)
    }
    private func daysLeft(_ k: FamilyKhatma) -> Int? { k.end.flatMap { CivilDate(iso: $0) }.map { $0.epochDay - model.day.epochDay + 1 } }

    private func header(_ k: FamilyKhatma) -> some View {
        GlassCard(radius: 30, tint: Madar.gold) {
            HStack(spacing: 18) {
                ZStack {
                    Ring(value: Double(k.done.count) / 30, color: Ui.amber, width: 9)
                    VStack(spacing: 0) { Text(model.number(k.done.count)).font(.title2.weight(.bold)); Text("/" + model.number(30)).font(.caption2).foregroundStyle(Ui.secondary) }
                }.frame(width: 84, height: 84).dynamicTypeSize(...DynamicTypeSize.xxxLarge).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(k.name).font(.title3.weight(.bold))
                    Text(T("family_done_ios", model.number(k.done.count), model.number(30))).font(.subheadline).foregroundStyle(Ui.secondary)
                    if let d = daysLeft(k), !k.complete { Text(d > 0 ? T("family_days_ios", model.number(d)) : T("family_late_ios")).font(.caption).foregroundStyle(d > 0 ? Ui.secondary : Ui.amber) }
                }
                Spacer(minLength: 0)
            }
        }.accessibilityElement(children: .combine)
    }

    @ViewBuilder private func mine(_ k: FamilyKhatma) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                if let i = k.mine, k.shares.indices.contains(i) {
                    let left = k.left, all = k.myPages.count
                    HStack {
                        Text(t: "family_mine_ios").font(.headline)
                        Spacer()
                        Text(juzText(k.shares[i].juz, model)).font(.subheadline).foregroundStyle(Ui.secondary)
                    }
                    StageBar(value: Double(all - left.count) / Double(max(all, 1)), color: Madar.green, height: 8, dot: false)
                    if let next = left.first {
                        Text(pace(k, left.count)).font(.caption).foregroundStyle(Ui.secondary)
                        Button { model.reader = ReaderTarget(page: next, family: k.id) } label: {
                            Label(T("family_read_ios", model.number(next)), systemImage: "book.fill").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                        }.prominent().accessibilityIdentifier("family.read")
                    } else { Label(T("family_mine_done_ios"), systemImage: "checkmark.seal.fill").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint) }
                    Text(t: "family_apart_ios").font(.caption).foregroundStyle(Ui.secondary)
                } else {
                    Text(t: "family_who_ios").font(.headline)
                    Text(t: "family_who_help_ios").font(.caption).foregroundStyle(Ui.secondary)
                }
                Menu {
                    ForEach(k.shares.indices, id: \.self) { i in
                        Button { change { $0.mine = i } } label: { if k.mine == i { Label(k.shares[i].name, systemImage: "checkmark") } else { Text(k.shares[i].name) } }
                    }
                    Button { change { $0.mine = nil } } label: { Text(t: "family_follow_ios") }
                } label: { Label(k.mine.flatMap { k.shares.indices.contains($0) ? k.shares[$0].name : nil } ?? T("family_who_ios"), systemImage: "person.crop.circle").font(.subheadline).foregroundStyle(Ui.mint).frame(minHeight: 44) }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func pace(_ k: FamilyKhatma, _ left: Int) -> String {
        let text = T("family_pages_left_ios", model.number(left))
        guard let d = daysLeft(k), d > 1 else { return text }
        return text + " · " + T("family_pace_ios", model.number((left + d - 1) / d))
    }

    private func finished(_ k: FamilyKhatma) -> some View {
        GlassCard {
            VStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill").font(.largeTitle).foregroundStyle(Ui.amber)
                Text(t: "family_complete_ios").font(.title3.weight(.bold)).multilineTextAlignment(.center)
                Button { model.record { s in s.families.insert(k.nextRound(), at: 0) }; Haptic.done(model.prefs.haptics); dismiss() } label: {
                    Label(T("family_again_ios"), systemImage: "arrow.clockwise").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 4)
                }.prominent().disabled(model.worship.families.count >= 20)
                Text(t: "family_again_help_ios").font(.caption).foregroundStyle(Ui.secondary).multilineTextAlignment(.center)
            }.frame(maxWidth: .infinity)
        }
    }

    private func everyone(_ k: FamilyKhatma) -> some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(t: "family_people_ios").font(.headline)
                    Text(t: "family_tap_juz_ios").font(.caption).foregroundStyle(Ui.secondary)
                }
                ForEach(k.shares.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            Text(k.shares[i].name).font(.subheadline.weight(k.mine == i ? .bold : .medium))
                            if k.isDone(i) { Image(systemName: "checkmark.seal.fill").foregroundStyle(Ui.amber).accessibilityHidden(true) }
                            Spacer()
                            Text(model.number(k.shares[i].juz.filter { k.done.contains($0) }.count) + "/" + model.number(k.shares[i].juz.count)).font(.caption).foregroundStyle(Ui.secondary)
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) { ForEach(k.shares[i].juz, id: \.self) { juz($0, k.done.contains($0)) } }
                    }
                    if i < k.shares.count - 1 { Divider() }
                }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
    private func juz(_ j: Int, _ on: Bool) -> some View {
        Button { change { $0.set(j, done: !on) } } label: {
            Text(model.number(j)).font(.subheadline.weight(.semibold)).foregroundStyle(on ? Color.white : Ui.text).frame(maxWidth: .infinity, minHeight: 44)
                .background(on ? Ui.solid : Color.primary.opacity(0.07), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }.buttonStyle(.plain).accessibilityLabel(T("juz_ios", model.number(j))).accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("family.juz.\(j)")
    }
}

/// A shared khatma that came by link: nothing is kept before a yes.
struct FamilyIncomingView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let incoming: FamilyKhatma
    var body: some View {
        let known = model.worship.families.first { $0.id == incoming.id }
        NavigationStack {
            Form {
                Section {
                    LabeledContent(T("family_people_ios"), value: model.number(incoming.shares.count))
                    LabeledContent(T("family_finished_ios"), value: model.number(incoming.done.count) + "/" + model.number(30))
                } footer: { Text(t: known == nil ? "family_incoming_ios" : "family_update_ios") }
                if let known {
                    let news = incoming.done.subtracting(known.done).sorted()
                    Section {
                        Text(news.isEmpty ? T("family_nothing_new_ios") : T("family_news_ios", news.map { model.number($0) }.joined(separator: T("list_separator_ios"))))
                        if incoming.name != known.name || incoming.end != known.end || incoming.shares != known.shares { Label(T("family_changes_ios"), systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(Ui.coral) }
                        Button(T("family_update_do_ios")) {
                            model.record { s in if let i = s.families.firstIndex(where: { $0.id == incoming.id }) { s.families[i].merge(incoming) } }
                            leave()
                        }.accessibilityIdentifier("family.update")
                    }
                } else if model.worship.families.count >= 20 {
                    Section { Text(t: "family_full_ios") }
                } else {
                    Section {
                        ForEach(incoming.shares.indices, id: \.self) { i in
                            Button { join(i) } label: {
                                HStack { Text(incoming.shares[i].name).foregroundStyle(Ui.text); Spacer(); Text(juzText(incoming.shares[i].juz, model)).font(.caption).foregroundStyle(Ui.secondary) }
                            }.accessibilityIdentifier("family.join.\(i)")
                        }
                        Button(T("family_follow_ios")) { join(nil) }
                    } header: { Text(t: "family_who_ios") }
                }
            }
            .navigationTitle(incoming.name).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
        }
    }
    private func join(_ i: Int?) {
        var k = incoming
        k.mine = i
        model.record { $0.families.insert(k, at: 0) }
        leave()
    }
    private func leave() { Haptic.done(model.prefs.haptics); model.tab = .mushaf; dismiss() }
}
