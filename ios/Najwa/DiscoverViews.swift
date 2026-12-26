import SwiftUI
import NajwaCore

// What Najwa gained lately, met once: a small card on the home page for whoever has not found it, then only «What's new».

enum NewFeature: String, CaseIterable, Identifiable {
    case learn, quiz, studio, dhikr
    var id: String { rawValue }
    var title: String { T(self == .learn ? "tab_learn" : self == .quiz ? "tab_quiz" : self == .studio ? "studio_title" : "dhikr_title") }
    var text: String { T("new_\(rawValue)_text") }
    var symbol: String { self == .learn ? "graduationcap.fill" : self == .quiz ? "trophy.fill" : self == .studio ? SettingsPage.lockScreen.symbol : SettingsPage.dhikr.symbol }
    var color: Color { self == .learn ? Madar.gold : self == .quiz ? Madar.green : self == .studio ? SettingsPage.lockScreen.color : SettingsPage.dhikr.color }
    /// Used already, on this phone or in a copy brought back to it.
    func used(_ p: Preferences, _ q: QuizState) -> Bool {
        switch self { case .learn: LearnStore.load() != LearnState(); case .quiz: q != QuizState(); case .studio: !p.lockDesigns.isEmpty; case .dhikr: p.dhikr != DhikrPlan() }
    }
}

@MainActor final class Discover: ObservableObject {
    static let shared = Discover()
    static let closedKey = "najwa.new.closed"
    private static let metKey = "najwa.new.met", sinceKey = "najwa.new.since", week = 7 * 86_400.0
    private let saved: UserDefaults
    @Published private(set) var met: Set<String>
    @Published private(set) var closed: Bool
    /// When the card was first offered; zero before that.
    private var since: Double { didSet { saved.set(since, forKey: Self.sinceKey) } }
    init(_ d: UserDefaults = SettingsStore.defaults) { saved = d; met = Set(d.stringArray(forKey: Self.metKey) ?? []); closed = d.bool(forKey: Self.closedKey); since = d.double(forKey: Self.sinceKey) }

    /// Its page was opened, from here or from anywhere.
    func meet(_ f: NewFeature) { guard met.insert(f.rawValue).inserted else { return }; saved.set(met.sorted(), forKey: Self.metKey) }
    func close() { closed = true; saved.set(true, forKey: Self.closedKey) }
    func offered(_ now: Date) { if since == 0 { since = now.timeIntervalSince1970 } }
    /// Someone new to Najwa has enough to meet on the first day.
    func later(_ now: Date = Date()) { if since == 0 { since = now.timeIntervalSince1970 + 86_400 } }
    /// What to offer: nothing once put away, or a week after it was first seen.
    func left(_ p: Preferences, _ q: QuizState, now: Date) -> [NewFeature] {
        let t = now.timeIntervalSince1970
        guard !closed, !p.simpleMode, since == 0 || (since...since + Self.week).contains(t) else { return [] }
        return NewFeature.allCases.filter { !met.contains($0.rawValue) && !$0.used(p, q) }
    }
}

struct DiscoverCard: View {
    @EnvironmentObject private var model: AppModel
    @ObservedObject private var discover = Discover.shared
    @ObservedObject private var quiz = QuizModel.shared
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        let left = model.setupDone && !model.demo ? discover.left(model.prefs, quiz.state, now: model.now) : []
        if !left.isEmpty {
            GlassCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label { Text(t: "new_title").font(.headline) } icon: { Image(systemName: "sparkles").foregroundStyle(Ui.amber) }.accessibilityAddTraits(.isHeader)
                        Spacer()
                        Button { withAnimation(.snappy) { discover.close() } } label: { Image(systemName: "xmark").font(.footnote.weight(.bold)).frame(width: 22, height: 26) }
                            .buttonStyle(.glass).buttonBorderShape(.circle).accessibilityLabel(T("common_close")).accessibilityIdentifier("new.close")
                    }
                    let row = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10)) : AnyLayout(HStackLayout(alignment: .top, spacing: 8))
                    row { ForEach(left.prefix(3)) { tile($0) } }
                }
            }
            .onAppear { discover.offered(model.now) }
        }
    }
    private func tile(_ f: NewFeature) -> some View {
        Button { switch f { case .learn: model.open(.learn); case .quiz: model.open(.quiz); case .studio: model.open(.studio); case .dhikr: model.open(.dhikr) } } label: {
            let inner = type.isAccessibilitySize ? AnyLayout(HStackLayout(spacing: 12)) : AnyLayout(VStackLayout(spacing: 8))
            inner {
                IconBadge(symbol: f.symbol, color: f.color, size: 42)
                Text(f.title).font(.footnote.weight(.semibold)).foregroundStyle(Ui.text).multilineTextAlignment(type.isAccessibilitySize ? .leading : .center).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, minHeight: 44, alignment: type.isAccessibilitySize ? .leading : .top).contentShape(Rectangle())
        }
        .buttonStyle(.plain).accessibilityHint(f.text).accessibilityIdentifier("new." + f.rawValue)
    }
}

/// All of it in «What's new», for good.
struct NewFeatureRows: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        Section(T("new_title")) {
            Button { model.open(.learn) } label: { row(.learn) }.buttonStyle(.plain).accessibilityIdentifier("whatsnew.learn")
            Button { model.open(.quiz) } label: { row(.quiz) }.buttonStyle(.plain).accessibilityIdentifier("whatsnew.quiz")
            PageLink(.lockScreen) { row(.studio) }
            PageLink(.dhikr) { row(.dhikr) }
        }
    }
    private func row(_ f: NewFeature) -> some View {
        HStack(spacing: 14) {
            IconBadge(symbol: f.symbol, color: f.color, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(f.title).font(.body.weight(.medium)).foregroundStyle(Ui.text)
                Text(f.text).font(.caption).foregroundStyle(Ui.secondary)
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.vertical, 2).contentShape(Rectangle())
    }
}
