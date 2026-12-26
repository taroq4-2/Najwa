import SwiftUI
import UIKit
import NajwaCore

// A mistake in a question, told by the person's own message to the address on the contact page. Nothing goes out by itself.

/// What a mistake is told about: a question, or a lesson.
struct QuizReportItem: Equatable {
    let id: String, title: String, source: String
    /// The whole of it, as Najwa holds it.
    let whole: String
    var lesson = false
    init(_ q: QuizQuestion) {
        id = q.id; title = q.text; source = q.source
        whole = [([q.text] + (q.quote.map { [$0] } ?? []) + q.options.map { "• " + $0 }).joined(separator: "\n"),
                 [T("quiz_option_right") + ": " + q.options[q.answer], T("quiz_source") + ": " + q.source].joined(separator: "\n")].joined(separator: "\n\n")
    }
    init(_ l: Lesson, place: String) { id = l.id; title = l.title; source = T("tab_learn") + " · " + place; whole = place + " · " + l.title; lesson = true }
}

enum QuizReport {
    enum Place: String, CaseIterable, Identifiable {
        case answer, source, wording, other
        var id: String { rawValue }
        var title: String { T("quiz_report_" + rawValue) }
    }
    static let limit = 600
    /// The question as Najwa holds it, and what the person wrote: never what they had answered, nor who they are.
    static func text(_ q: QuizQuestion, place: Place?, details: String) -> String { text(QuizReportItem(q), place: place, details: details) }
    static func text(_ q: QuizReportItem, place: Place?, details: String) -> String {
        let said = String(details.trimmingCharacters(in: .whitespacesAndNewlines).prefix(limit))
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        return [[T("quiz_report_title") + (place.map { " · " + $0.title } ?? ""), T(q.lesson ? "learn_report_id" : "quiz_report_id") + ": " + q.id].joined(separator: "\n"),
                said, q.whole,
                "Najwa iOS " + version].filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
    static func mail(_ text: String, _ q: QuizQuestion) -> URL? { mail(text, q.id) }
    static func mail(_ text: String, _ id: String) -> URL? {
        var c = URLComponents()
        c.scheme = "mailto"; c.path = ContactView.address
        c.queryItems = [URLQueryItem(name: "subject", value: "Najwa · " + id), URLQueryItem(name: "body", value: text)]
        return c.url
    }
}

/// Under the source of an answered question, and at the end of a lesson.
struct QuizReportButton: View {
    @EnvironmentObject private var model: AppModel
    let item: QuizReportItem
    init(question: QuizQuestion, prefs: Preferences) { item = QuizReportItem(question) }
    init(lesson: Lesson, place: String) { item = QuizReportItem(lesson, place: place) }
    @State private var open = false
    var body: some View {
        Button { open = true } label: {
            Label(T(item.lesson ? "learn_report" : "quiz_report"), systemImage: "exclamationmark.bubble").font(.footnote.weight(.medium)).foregroundStyle(Ui.secondary)
                .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain).padding(.vertical, -6).accessibilityIdentifier("quiz.report")
        .sheet(isPresented: $open) { QuizReportSheet(item: item, prefs: model.prefs) }
    }
}

private struct QuizReportSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    let item: QuizReportItem, prefs: Preferences
    @State private var place: QuizReport.Place?
    @State private var details = ""
    @State private var noMail = false
    @State private var copied = false
    @FocusState private var typing: Bool
    var body: some View {
        let text = QuizReport.text(item, place: place, details: details)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text(t: item.lesson ? "learn_report_text" : "quiz_report_text").font(.subheadline).foregroundStyle(Ui.secondary).lineSpacing(3)
                    GlassCard(padding: 15) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(quizArabic(item.title, prefs)).font(.headline).foregroundStyle(Ui.text).lineSpacing(4).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
                            Text(quizArabic(item.source, prefs)).font(.caption).foregroundStyle(Ui.goldInk).frame(maxWidth: .infinity, alignment: .leading).environment(\.layoutDirection, .rightToLeft)
                        }
                    }
                    VStack(alignment: .leading, spacing: 9) {
                        Text(t: "quiz_report_where").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text).accessibilityAddTraits(.isHeader)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: type.isAccessibilitySize ? 1 : 2), spacing: 6) {
                            ForEach(QuizReport.Place.allCases.filter { !item.lesson || $0 != .answer }) { p in
                                Button { place = place == p ? nil : p; Haptic.tap(prefs.haptics) } label: { QuizChip(text: p.title, on: place == p) }.buttonStyle(.plain).accessibilityAddTraits(place == p ? .isSelected : []).accessibilityIdentifier("quiz.report." + p.rawValue)
                            }
                        }
                        TextField(T("quiz_report_details"), text: $details, axis: .vertical).lineLimit(3...8).focused($typing)
                            .padding(.horizontal, 14).padding(.vertical, 12).background(Ui.surface, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Ui.border, lineWidth: 1) }
                            .onChange(of: details) { _, d in if d.count > QuizReport.limit { details = String(d.prefix(QuizReport.limit)) } }
                            .accessibilityIdentifier("quiz.report.details")
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        DisclosureGroup {
                            Text(verbatim: text).font(.footnote).foregroundStyle(Ui.text).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8).accessibilityIdentifier("quiz.report.message")
                        } label: { Text(t: "quiz_report_message").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.text).frame(minHeight: 44) }.tint(Ui.mint)
                        Text(t: "quiz_report_only").font(.caption).foregroundStyle(Ui.secondary)
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, 22).padding(.vertical, 12).frame(maxWidth: 620).frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background { BrandBackground() }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    // Beside the buttons, where it is seen as soon as it is true.
                    if noMail {
                        VStack(alignment: .leading, spacing: 0) {
                            Label(T("contact_no_email_app"), systemImage: "envelope").font(.footnote).foregroundStyle(Ui.amber).fixedSize(horizontal: false, vertical: true)
                            Button { UIPasteboard.general.string = ContactView.address; withAnimation { copied = true } } label: {
                                Label { Text(verbatim: ContactView.address) } icon: { Image(systemName: copied ? "checkmark" : "doc.on.doc") }.font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(minHeight: 44).contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityValue(copied ? T("contact_email_copied") : "")
                        }
                        .frame(maxWidth: .infinity, alignment: .leading).transition(.opacity)
                    }
                    Button { send(text) } label: { Label(T("contact_send_ios"), systemImage: "paperplane").font(.headline).frame(maxWidth: .infinity, minHeight: 38) }.prominent().accessibilityIdentifier("quiz.report.send")
                    ShareLink(item: text) { Label(T("quiz_report_share"), systemImage: "square.and.arrow.up").font(.subheadline.weight(.semibold)).foregroundStyle(Ui.mint).frame(maxWidth: .infinity, minHeight: 34) }.buttonStyle(.glass).accessibilityIdentifier("quiz.report.share")
                }
                .dynamicTypeSize(...DynamicTypeSize.accessibility1).quizFoot()
            }
            .navigationTitle(T("quiz_report_title")).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button { dismiss() } label: { Image(systemName: "xmark") }.accessibilityLabel(T("common_close")) } }
        }
        .presentationDetents([.large]).presentationDragIndicator(.visible)
    }
    private func send(_ text: String) {
        typing = false
        guard let url = QuizReport.mail(text, item.id) else { noMail = true; return }
        UIApplication.shared.open(url) { ok in if !ok { withAnimation { noMail = true } } }
    }
}
