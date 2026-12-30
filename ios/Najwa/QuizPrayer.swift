import SwiftUI
import NajwaCore

// The challenge steps back for the prayer: from the adhan until the prayer ends it invites to nothing and no clock runs.
// Who wants to go on still can.

extension AppModel {
    /// The prayer whose time it is; none once it is recorded, nor for who is excused from it.
    var prayerNow: PrayerNow? { PrayerNow.at(now, prefs, events: days.flatMap(\.events), log: worship.log, calculator: calculator) }
}

/// Said at the top of the challenge, and over a question on the way.
struct QuizPrayerNote: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var type
    let prayer: PrayerNow
    /// Over a question: what is said is that its place is kept, and this puts it off.
    var later: (() -> Void)?
    var body: some View {
        let name = model.prefs.prayerName(prayer.event)
        let line = type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12)) : AnyLayout(HStackLayout(spacing: 13))
        GlassCard(padding: later == nil ? 18 : 14, tint: Madar.green) {
            line {
                SoftBadge(symbol: "building.columns.fill", size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(T("quiz_prayer_title", name)).font(.headline).foregroundStyle(Ui.text)
                    Text(t: later == nil ? "quiz_prayer_text" : "quiz_prayer_clock").font(.caption).foregroundStyle(Ui.secondary)
                }
                .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine).accessibilityIdentifier("quiz.prayer")
                if let later {
                    Button(action: later) { Text(t: "quiz_prayer_later").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(minHeight: 32) }.buttonStyle(.glass).accessibilityIdentifier("quiz.prayer.later")
                }
            }
        }
    }
}

/// The question of the day on the home page while it is time to pray: it waits, and asks nothing.
struct QuizPrayerLine: View {
    var body: some View {
        HStack(spacing: 13) {
            SoftBadge(symbol: "sun.horizon.fill", color: Ui.amber, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(t: "quiz_daily_title").font(.caption.weight(.semibold)).foregroundStyle(Ui.amber)
                Text(t: "quiz_prayer_home").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text)
            }
            .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
            Image(systemName: "chevron.forward").font(.footnote.weight(.semibold)).foregroundStyle(Ui.secondary).accessibilityHidden(true)
        }
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// The page's main button, or a quiet one while it is time to pray.
    @ViewBuilder func inviting(_ on: Bool) -> some View { if on { prominent() } else { foregroundStyle(Ui.mint).buttonStyle(.glass) } }
}
