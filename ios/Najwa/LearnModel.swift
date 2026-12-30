import SwiftUI
import NajwaCore

// «بصيرة»: the lessons, what has been read of them, and where the person is among them.

enum LearnRoute: Hashable { case door(String), lesson(String), saved }

@MainActor final class LearnModel: ObservableObject {
    static let shared = LearnModel()
    @Published var state: LearnState { didSet { if state != oldValue { LearnStore.save(state) } } }
    @Published var path: [LearnRoute] = []
    @Published private(set) var library: Library?
    private init() { state = LearnStore.load() }

    /// The lessons are read once, away from the page.
    func load() async {
        guard library == nil, let url = Bundle.main.resourceURL?.appendingPathComponent("learn.json") else { return }
        let l = await Task.detached(priority: .userInitiated) { Library(file: url) }.value
        if library == nil { library = l }
    }
    /// A backup brought back, or everything erased (an empty state).
    func restore(_ s: LearnState) {
        path = []
        state = s.sanitized()
        LearnStore.save(state)
    }
    /// Opens a lesson with its door behind it, so that going back leads through the door.
    func open(_ id: String) {
        guard let d = library?.door(of: id) else { return }
        path = [.door(d.id), .lesson(id)]
    }
    func finish(_ id: String, _ day: CivilDate) { state.finish(id, day) }
}

/// How a source is named under the words that rest on it.
struct LearnCitation: Identifiable, Hashable {
    let id: String, title: String
    var detail: String?
    /// "sura:aya", to open in the mushaf.
    var verse: String?
    var page: URL?
    let symbol: String
    /// A book is named in Arabic everywhere; a verse and a hadith are cited in the language of the app.
    private(set) var arabic = false
    /// Where in the book.
    private(set) var place: String?
    private static let grades = ["صحيح": "learn_grade_sahih", "حسن": "learn_grade_hasan", "حسن صحيح": "learn_grade_hasan_sahih"]
    /// Its words, for the eye and for VoiceOver.
    func words(_ text: String, _ prefs: Preferences) -> AttributedString { arabic ? quizArabic(text, prefs) : AttributedString(text) }

    init?(_ ref: String, lesson: Lesson, library: Library?, mushaf: Mushaf?, prefs: Preferences) {
        id = ref
        switch LearnRef(ref) {
        case .verse(let s, let a, let b):
            guard let m = mushaf, m.surahs.indices.contains(s - 1) else { return nil }
            title = citation(m.surahs[s - 1], a, to: b)
            verse = "\(s):\(a)"; symbol = "book.pages"
        case .hadith(let book, let n):
            title = T("hadith_book_" + book) + " " + NajwaFormat.render(String(n), prefs.digits)
            // The two Sahihs need no grade beside them.
            detail = library?.grades[ref].map { g in T("learn_grade", Self.grades[g].map { T($0) } ?? g) }
            symbol = "text.quote"
        case .source(let n):
            guard let b = lesson.books, b.indices.contains(n) else { return nil }
            title = b[n].book; detail = b[n].author + "، " + b[n].place; page = b[n].page; symbol = "books.vertical"; arabic = true; place = b[n].place
        case nil: return nil
        }
    }
}
extension [LearnCitation] {
    /// What each says under one paragraph: a book cited more than once there says where, and is not named again right after itself.
    var chips: [String] {
        let named = Dictionary(grouping: self, by: \.title)
        return indices.map { i in
            guard let place = self[i].place, named[self[i].title]!.count > 1 else { return self[i].title }
            return i > 0 && self[i - 1].title == self[i].title ? place : self[i].title + "، " + place
        }
    }
}
extension Lesson {
    /// Every reference of the lesson, once, in the order it is met.
    var allRefs: [String] {
        var seen = Set<String>(), out: [String] = []
        for b in body {
            for r in [b.verse, b.hadith].compactMap(\.self) + (b.refs ?? []) where seen.insert(String(r.split(separator: "/")[0])).inserted { out.append(r) }
        }
        for i in (books ?? []).indices where seen.insert("s\(i)").inserted { out.append("s\(i)") }
        return out
    }
}
