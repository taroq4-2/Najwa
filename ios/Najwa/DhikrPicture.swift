import SwiftUI
import NajwaCore

// A dhikr as a picture to send: whole, in Najwa's papers, with where it is from.

/// The two shapes people send: a square for a chat, a tall one for a story.
enum DhikrFrame: String, CaseIterable, Identifiable {
    case square, tall
    var id: String { rawValue }
    var size: CGSize { switch self { case .square: CGSize(width: 360, height: 360); case .tall: CGSize(width: 360, height: 640) } }
    var edge: CGFloat { 34 }
    /// The room left for the words between the mark above and the source below.
    var room: CGSize { CGSize(width: size.width - 2 * edge, height: size.height - (self == .square ? 150 : 250)) }
    var most: CGFloat { self == .square ? 34 : 40 }
}

struct DhikrPictureView: View {
    let dhikr: Dhikr, prefs: Preferences, frame: DhikrFrame
    /// The person's own Home Screen picture never leaves with it.
    static func clean(_ p: Preferences) -> Preferences { var q = p; q.widgetGlass = false; q.widgetOpacity = 100; return q }
    static func fit(_ d: Dhikr, _ plan: DhikrPlan, _ f: DhikrFrame) -> DhikrScript.Fit? { DhikrScript(font: plan.font, for: d.text).fit(d.text, in: f.room, least: 14, most: f.most) }
    /// A long dua is sent tall.
    static func frame(_ d: Dhikr, _ plan: DhikrPlan, _ wanted: DhikrFrame) -> DhikrFrame { fit(d, plan, wanted) == nil ? .tall : wanted }

    var body: some View {
        let plan = prefs.dhikr, ink = DhikrInk.resolve(plan, prefs, .light), script = DhikrScript(font: plan.font, for: dhikr.text), room = frame.room
        let f = Self.fit(dhikr, plan, frame) ?? script.fit(dhikr.text, in: room, least: 5, most: 14) ?? script.laid(dhikr.text, 6, room.width)
        VStack(spacing: 0) {
            NajwaMark().fill(ink.mark).frame(width: 20, height: 24)
            Spacer(minLength: 0)
            script.text(dhikr.text, f.size).lineHeight(.exact(points: script.line(f.size))).multilineTextAlignment(.center)
                .frame(width: f.width).fixedSize(horizontal: false, vertical: true).padding(script.edges(f.size))
                .foregroundStyle(ink.text).environment(\.layoutDirection, DhikrFace.direction(dhikr.text))
            Spacer(minLength: 0)
            VStack(spacing: 6) {
                if !dhikr.source.isEmpty { Text(dhikr.source).font(.system(size: 14, weight: .semibold)).foregroundStyle(ink.text) }
                Text(t: "system_brand").font(.system(size: 11.5, weight: .medium)).foregroundStyle(ink.soft)
            }
            .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8).typesettingLanguage(DhikrScript.arabic)
        }
        .padding(.horizontal, frame.edge).padding(.vertical, frame == .square ? 30 : 60)
        .frame(width: frame.size.width, height: frame.size.height)
        .background { DhikrPaperView(plan: plan, prefs: prefs, family: .systemLarge) }
        .containerShape(Rectangle()).clipped()
        // The same picture whoever sends it, whatever the size of letters or the hour on their phone.
        .environment(\.colorScheme, .light).environment(\.dynamicTypeSize, .large).environment(\.legibilityWeight, .regular)
        .accessibilityElement(children: .ignore).accessibilityLabel(DhikrFace.spoken(dhikr, plan))
    }
    @MainActor static func image(_ d: Dhikr, _ p: Preferences, _ frame: DhikrFrame) -> UIImage? {
        let r = ImageRenderer(content: DhikrPictureView(dhikr: d, prefs: clean(p), frame: frame))
        r.scale = 3; r.isOpaque = true
        return r.uiImage
    }
}

/// The picture, its paper and its shape, and one button that sends it.
struct DhikrPictureSheet: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let dhikr: Dhikr
    /// The paper of the widget to begin with; what is chosen here is for the picture alone.
    @State private var prefs: Preferences?
    @State private var wanted = DhikrFrame.square
    var body: some View {
        let p = DhikrPictureView.clean(prefs ?? model.prefs), frame = DhikrPictureView.frame(dhikr, p.dhikr, wanted), only = DhikrPictureView.fit(dhikr, p.dhikr, .square) == nil
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    Color.clear.aspectRatio(frame.size.width / frame.size.height, contentMode: .fit).overlay {
                        GeometryReader { g in DhikrPictureView(dhikr: dhikr, prefs: p, frame: frame).scaleEffect(g.size.width / frame.size.width).frame(width: g.size.width, height: g.size.height) }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous)).shadow(color: .black.opacity(0.16), radius: 12, y: 6)
                    .frame(maxWidth: frame == .square ? 360 : 230).frame(maxWidth: .infinity)
                    if !only {
                        Picker(T("dhikr_frame_title"), selection: $wanted.animation(.snappy)) { ForEach(DhikrFrame.allCases) { Text(t: "dhikr_frame_" + $0.rawValue).tag($0) } }.pickerStyle(.segmented).labelsHidden().accessibilityIdentifier("dhikr.frame")
                    }
                    DhikrPapers(plan: Binding(get: { p.dhikr }, set: { var q = p; q.dhikr = $0; prefs = q }), prefs: p)
                }
                .padding(20).frame(maxWidth: 560).frame(maxWidth: .infinity)
            }
            .background { BrandBackground() }
            .safeAreaInset(edge: .bottom) {
                ShareImage(image: DhikrPictureView.image(dhikr, p, frame)) { Label(T("dhikr_picture_send"), systemImage: "square.and.arrow.up").font(.headline).frame(maxWidth: .infinity, minHeight: 34) }
                    .prominent().padding(.horizontal, 20).padding(.bottom, 8).frame(maxWidth: 560).accessibilityIdentifier("dhikr.picture.send")
            }
            .navigationTitle(T("dhikr_picture")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button(T("close")) { dismiss() } } }
        }
    }
}
