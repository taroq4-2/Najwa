import Charts
import SwiftUI
import NajwaCore

/// How the tests of one level went, one after another, and how each subject has moved. Nothing is drawn from too little.
struct QuizProgressCard: View {
    @EnvironmentObject private var model: AppModel
    let results: [QuizResult]
    @State private var chosen: QuizLevel?
    /// The test under the finger.
    @State private var touched: Int?
    var body: some View {
        let levels = QuizProgress.levels(results), level = chosen ?? results.last?.level ?? .easy, progress = QuizProgress(results, level: level), topics = QuizProgress.topics(results, level: level)
        GlassCard {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t: "quiz_progress_title").font(.headline).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                    Text(t: "quiz_progress_text").font(.caption).foregroundStyle(Ui.secondary)
                }
                if levels.count > 1 {
                    QuizPills(title: "quiz_fact_level", values: levels.map { ($0, $0.title, $0.title) }, choice: Binding(get: { level }, set: { chosen = $0; touched = nil }))
                }
                if progress.isLine {
                    chart(progress, level.color)
                    if let c = progress.change { Text(T("quiz_progress_change", quizPercent(c.first, model.prefs), quizPercent(c.last, model.prefs))).font(.footnote).foregroundStyle(Ui.text) }
                    Divider()
                    subjects(topics, level.color)
                } else {
                    Label { Text(T("quiz_progress_few", model.number(progress.points.count))).foregroundStyle(Ui.text) } icon: { Image(systemName: "chart.xyaxis.line").foregroundStyle(level.color) }
                        .font(.footnote).accessibilityIdentifier("quiz.progress.few")
                }
            }
        }
        .animation(.smooth(duration: 0.3), value: level)
    }

    private func chart(_ p: QuizProgress, _ color: Color) -> some View {
        let shown = touched.flatMap { t in p.points.first { $0.turn == t } } ?? p.points.last
        return VStack(alignment: .leading, spacing: 8) {
            if let shown {
                HStack(alignment: .firstTextBaseline, spacing: 7) {
                    Text(quizPercent(shown.percent, model.prefs)).font(.system(.title2, design: .rounded, weight: .bold)).foregroundStyle(Ui.text).contentTransition(.numericText())
                    Text(NajwaFormat.weekdayDate(shown.day, zone: .current, digits: model.prefs.digits)).font(.caption).foregroundStyle(Ui.secondary)
                }.accessibilityHidden(true)
            }
            Chart {
                RuleMark(y: .value("pass", 60)).lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4])).foregroundStyle(Ui.secondary.opacity(0.55))
                    .accessibilityHidden(true)
                ForEach(p.points) { x in
                    LineMark(x: .value("test", x.turn), y: .value("percent", x.percent)).lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)).foregroundStyle(color).accessibilityHidden(true)
                }
                ForEach(p.points) { x in
                    PointMark(x: .value("test", x.turn), y: .value("percent", x.percent)).symbol {
                        let on = x.id == shown?.id
                        Circle().fill(color).overlay { Circle().strokeBorder(Ui.surface, lineWidth: 2) }.frame(width: on ? 16 : 11, height: on ? 16 : 11)
                    }
                    .accessibilityLabel(T("quiz_progress_test", model.number(x.turn)) + "، " + NajwaFormat.weekdayDate(x.day, zone: .current, digits: model.prefs.digits))
                    .accessibilityValue(quizPercent(x.percent, model.prefs))
                }
            }
            .chartYScale(domain: 0...108).chartXScale(domain: 0.5...Double(p.points.count) + 0.5)
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 60, 100]) { v in
                    if v.as(Int.self) != 60 { AxisGridLine(stroke: StrokeStyle(lineWidth: 0.6)).foregroundStyle(Ui.border) }
                    AxisValueLabel { if let n = v.as(Int.self) { Text(quizPercent(n, model.prefs)).font(.caption2).foregroundStyle(Ui.secondary) } }
                }
            }
            .chartOverlay { proxy in
                GeometryReader { g in
                    Color.clear.contentShape(Rectangle())
                        .gesture(DragGesture(minimumDistance: 0).onChanged { find($0.location, proxy, g, p) }.onEnded { find($0.location, proxy, g, p) }, including: .gesture)
                }
            }
            .frame(height: 170).accessibilityIdentifier("quiz.progress.chart")
            HStack(spacing: 7) {
                Path { $0.move(to: CGPoint(x: 0, y: 1)); $0.addLine(to: CGPoint(x: 20, y: 1)) }.stroke(Ui.secondary.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [4, 4])).frame(width: 20, height: 2).accessibilityHidden(true)
                Text(verbatim: T("quiz_progress_pass") + " " + quizPercent(60, model.prefs)).font(.caption).foregroundStyle(Ui.secondary)
            }
        }
    }
    private func find(_ at: CGPoint, _ proxy: ChartProxy, _ g: GeometryProxy, _ p: QuizProgress) {
        guard let frame = proxy.plotFrame, let x: Double = proxy.value(atX: at.x - g[frame].minX) else { return }
        let t = min(max(Int(x.rounded()), 1), p.points.count)
        if t != touched { touched = t; Haptic.tap(model.prefs.haptics) }
    }

    /// Each subject: a hollow mark where it stood, a full one where it stands.
    @ViewBuilder private func subjects(_ list: [QuizProgress.Topic], _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(t: "quiz_progress_topics").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                Text(t: list.isEmpty ? "quiz_progress_topics_few" : "quiz_progress_topics_text").font(.caption).foregroundStyle(Ui.secondary)
            }
            ForEach(list) { t in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(t.topic.title, systemImage: t.topic.symbol).font(.subheadline.weight(.medium)).foregroundStyle(Ui.text).labelIconToTitleSpacing(8)
                        Spacer(minLength: 6)
                        Text(T("quiz_progress_change_topic", quizPercent(t.before, model.prefs), quizPercent(t.lately, model.prefs))).font(.caption).foregroundStyle(Ui.secondary)
                    }
                    GeometryReader { g in
                        let w = g.size.width - 12, a = w * CGFloat(t.before) / 100, b = w * CGFloat(t.lately) / 100
                        ZStack(alignment: .leading) {
                            Capsule().fill(Ui.track).frame(height: 4)
                            Capsule().fill(color.opacity(0.45)).frame(width: abs(b - a) + 4, height: 4).offset(x: min(a, b) + 4)
                            Circle().fill(Ui.surface).overlay { Circle().strokeBorder(color, lineWidth: 2) }.frame(width: 12, height: 12).offset(x: a)
                            Circle().fill(color).frame(width: 12, height: 12).offset(x: b)
                        }.frame(maxHeight: .infinity)
                    }.frame(height: 12).accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
