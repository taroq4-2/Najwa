import SwiftUI
import NajwaCore

// What the challenge keeps while it is played: the questions under way, and one state for the tab and the home page.

/// Questions being answered. A test, a review, a practice and a family's challenge each wait on the phone until they are finished or ended.
struct QuizRun: Codable, Equatable {
    enum Kind: String, Codable, Hashable { case test, review, daily, practice, family, mushaf, lesson, children }
    let kind: Kind, level: QuizLevel, questions: [QuizQuestion]
    /// Seconds for each question; 0 for none.
    let seconds: Int
    /// The day of a question of the day.
    var day: String?
    /// Who answers in turn, for a family's challenge.
    var players: [String]?
    /// The surah asked about; nil in `mushaf` for the pages being memorised.
    var surah: Int?
    /// The lesson of «بصيرة» asked about.
    var lesson: String?
    /// The subjects chosen for a test: its certificate names them.
    var topics: [String]?
    var at = 0
    var answers: [QuizAnswer] = []
    /// Seconds spent answering; reading a source is never counted.
    var spent = 0.0
    /// What was left for this question when it was put aside.
    var left: Double?
    var question: QuizQuestion { questions[at] }
    var answer: QuizAnswer? { answers.indices.contains(at) ? answers[at] : nil }
    var isLast: Bool { at >= questions.count - 1 }
    var isValid: Bool { questions.indices.contains(at) && questions.count <= 40 && (at...at + 1).contains(answers.count) && spent.isFinite && spent >= 0 && questions.allSatisfy(\.isValid) && (kind == .family) == (players != nil) && (players.map { QuizFamily.people ~= $0.count && questions.count % $0.count == 0 } ?? true) }
    /// Whose turn it is, by place.
    var player: Int? { players.map { at % $0.count } }

    private static let key = "najwa.quiz.runs.v1"
    /// One that cannot be read (from a newer version, say) does not take the others with it.
    private struct Kept: Decodable { let run: QuizRun?; init(from d: Decoder) { run = try? QuizRun(from: d) } }
    static func load() -> [Kind: QuizRun] {
        guard let d = SettingsStore.defaults.data(forKey: key), let list = try? JSONDecoder().decode([Kept].self, from: d).compactMap(\.run) else { return [:] }
        return Dictionary(list.filter(\.isValid).map { ($0.kind, $0) }, uniquingKeysWith: { $1 })
    }
    static func save(_ runs: [Kind: QuizRun]) {
        // The question of the day is the same whenever it is opened: it needs no keeping.
        let list = runs.values.filter { $0.kind != .daily }
        if list.isEmpty { SettingsStore.defaults.removeObject(forKey: key) }
        else if let d = try? JSONEncoder().encode(list) { SettingsStore.defaults.set(d, forKey: key) }
    }
}

enum QuizRoute: Hashable { case run(QuizRun.Kind), result(QuizResult), practice(QuizResult), answers(QuizResult), history
    /// Questions about a surah, or the pages being memorised, once answered.
    case mushaf(QuizResult, Int?)
    /// Questions about a lesson, or a child's own (nil), once answered.
    case learnt(QuizResult, String?)
    /// The certificates kept, and one of them.
    case shelf, paper(String)
    /// A subject and what is known of it, with the practice just finished; and the end of a family's challenge.
    case topic(QuizTopic, QuizResult?), family(QuizFamilyEnd)
}

extension QuizBank {
    /// Najwa's own questions, packed in the app.
    static func inNajwa() -> QuizBank? { Bundle.main.resourceURL.flatMap { QuizBank(file: $0.appendingPathComponent("quiz.json")) } }
}

/// The challenge's state, one for the tab and the home page.
@MainActor final class QuizModel: ObservableObject {
    static let shared = QuizModel()
    @Published var state: QuizState { didSet { if state != oldValue { QuizStore.save(state) } } }
    @Published private(set) var runs: [QuizRun.Kind: QuizRun] { didSet { if runs != oldValue { QuizRun.save(runs) } } }
    @Published var path: [QuizRoute] = []
    @Published private(set) var bank: QuizBank?
    /// When the time of the question on screen ends.
    @Published private(set) var deadline: Date?
    @Published private(set) var preparing = false
    /// The question on screen, being thought about since then.
    private var open: (kind: QuizRun.Kind, since: Date)?
    private var today: (day: CivilDate, question: QuizQuestion?)?

    private init() { state = QuizStore.load(); runs = QuizRun.load() }

    /// The questions are read once, away from the page.
    func load() async {
        guard bank == nil else { return }
        let b = await Task.detached(priority: .userInitiated) { QuizBank.inNajwa() }.value
        if bank == nil { bank = b; renew() }
    }
    /// A question corrected or taken out by an update is not kept as it was among what was missed.
    private func renew() {
        guard let bank else { return }
        let now = state.missed.compactMap(bank.current)
        if now != state.missed { state.missed = now }
    }
    /// A backup brought back, or everything erased (an empty state): nothing of before stays on the way.
    func restore(_ s: QuizState) {
        open = nil; deadline = nil; runs = [:]; path = []
        state = s.sanitized()
        renew()
        QuizStore.save(state)
    }

    // MARK: Beginning

    /// How many questions the chosen subjects hold; nil when the mushaf gives as many as wanted.
    func available(_ level: QuizLevel, mushaf: Bool) -> Int? {
        if mushaf, state.topics.contains(.quran) { return nil }
        return bank?.questions.count { $0.level == level && state.topics.contains($0.topic) }
    }
    /// Picks a new test away from the page, since the mushaf is searched for its questions. False when there is nothing to ask.
    func begin(_ level: QuizLevel, mushaf: Mushaf?) async -> Bool {
        guard !preparing else { return false }
        preparing = true
        defer { preparing = false }
        await load()
        var now = state
        // What was answered in a test left on the way counts already.
        runs[.test]?.answers.forEach { now.note($0) }
        let s = now, b = bank ?? QuizBank([])
        let picked = await Task.detached(priority: .userInitiated) { () -> [QuizQuestion] in
            var random = SystemRandomNumberGenerator()
            // Surahs being memorised come up a little more often.
            let held = mushaf.map { MushafQuiz.surahs(on: Set(WorshipFile.load().quran.memo.keys), $0) } ?? []
            return b.pick(s, level: level, mushaf: mushaf, favour: held, using: &random)
        }.value
        guard !picked.isEmpty else { return false }
        end(.test)
        runs[.test] = QuizRun(kind: .test, level: level, questions: picked, seconds: state.seconds, topics: s.topics.map(\.rawValue))
        path = [.run(.test)]
        return true
    }
    /// Ten questions of one subject, without time or grade: what was missed in it first, then what is new.
    func practise(_ topic: QuizTopic, _ level: QuizLevel, mushaf: Mushaf?) async -> Bool {
        var s = state
        // What was answered in a practice left on the way counts already.
        runs[.practice]?.answers.forEach { s.note($0) }
        s.topics = [topic]; s.count = 10
        let asked = s
        return await ready(.practice, level) { $0.pick(asked, level: level, mushaf: mushaf, again: 5, using: &$1) }
    }
    /// The same number of questions for each person, in turn; an empty name is shown by its place.
    func play(_ family: QuizFamily, mushaf: Mushaf?) async -> Bool {
        let f = family.sanitized()
        if state.family != f { state.family = f }
        var now = state
        now.saw(runs[.family]?.answers.map(\.question.id) ?? [])
        let s = now
        return await ready(.family, f.level, players: f.names) { $0.family(s, players: f.names.count, each: f.each, level: f.level, mushaf: mushaf, using: &$1) }
    }
    private func ready(_ kind: QuizRun.Kind, _ level: QuizLevel, players: [String]? = nil, _ pick: @escaping @Sendable (QuizBank, inout SystemRandomNumberGenerator) -> [QuizQuestion]) async -> Bool {
        guard !preparing else { return false }
        preparing = true
        defer { preparing = false }
        await load()
        let b = bank ?? QuizBank([])
        let picked = await Task.detached(priority: .userInitiated) { () -> [QuizQuestion] in
            var random = SystemRandomNumberGenerator()
            return pick(b, &random)
        }.value
        let run = QuizRun(kind: kind, level: level, questions: picked, seconds: 0, players: players)
        guard run.isValid else { return false }
        end(kind)
        runs[kind] = run
        path = [.run(kind)]
        return true
    }
    /// What was missed, asked again in another order, without a grade.
    func review() {
        var random = SystemRandomNumberGenerator()
        let list = state.missed.shuffled(using: &random).prefix(20).map { $0.mixed(using: &random) }
        guard let first = list.first else { return }
        end(.review)
        runs[.review] = QuizRun(kind: .review, level: first.level, questions: list, seconds: 0)
        path = [.run(.review)]
    }
    /// Questions begun from the mushaf, without a grade: about a surah, or the pages being memorised.
    func begin(_ picked: [QuizQuestion], surah: Int?) {
        guard let first = picked.first else { return }
        end(.mushaf)
        runs[.mushaf] = QuizRun(kind: .mushaf, level: first.level, questions: picked, seconds: 0, surah: surah)
        path = [.run(.mushaf)]
    }
    /// Questions about a lesson just read, without a grade; nil for a child's own.
    func learn(_ lesson: String?) async -> Bool {
        guard !preparing else { return false }
        preparing = true
        defer { preparing = false }
        await load()
        let kind: QuizRun.Kind = lesson == nil ? .children : .lesson, b = bank ?? QuizBank([])
        var now = state
        // What was answered in one left on the way counts already.
        runs[kind]?.answers.forEach { now.note($0) }
        let s = now
        let picked = await Task.detached(priority: .userInitiated) { () -> [QuizQuestion] in
            var random = SystemRandomNumberGenerator()
            return lesson.map { b.ask(about: $0, s, using: &random) } ?? b.forChildren(s, using: &random)
        }.value
        guard let first = picked.first else { return false }
        end(kind)
        runs[kind] = QuizRun(kind: kind, level: first.level, questions: picked, seconds: 0, lesson: lesson)
        path = [.run(kind)]
        return true
    }
    /// The same question for everyone that day.
    func question(of day: CivilDate) -> QuizQuestion? {
        if let t = today, t.day == day, t.question != nil || bank == nil { return t.question }
        let q = bank?.daily(day)
        today = (day, q)
        return q
    }
    func openDaily(_ day: CivilDate) {
        guard state.daily[day.description] == nil, let q = question(of: day) else { return }
        runs[.daily] = QuizRun(kind: .daily, level: q.level, questions: [q], seconds: 0, day: day.description)
        path = [.run(.daily)]
    }

    // MARK: Answering

    /// The question is in front of the person: its time runs, if one was asked for.
    func resume(_ kind: QuizRun.Kind, limited: Bool) {
        if let o = open { if o.kind == kind { return }; pause(o.kind) }
        guard let r = runs[kind], r.answer == nil else { return }
        open = (kind, Date())
        deadline = limited && r.seconds > 0 ? Date().addingTimeInterval(r.left ?? Double(r.seconds)) : nil
    }
    /// Out of sight, no time runs.
    func pause(_ kind: QuizRun.Kind) {
        guard let o = open, o.kind == kind else { return }
        let left = deadline.map { max($0.timeIntervalSinceNow, 1) }
        open = nil; deadline = nil
        guard var r = runs[kind], r.answer == nil else { return }
        r.spent += min(max(Date().timeIntervalSince(o.since), 0), 3600)
        if let left { r.left = min(left, Double(r.seconds)) }
        runs[kind] = r
    }
    /// The choice, or nil when the time ran out.
    func answer(_ kind: QuizRun.Kind, _ chosen: Int?) {
        pause(kind)
        guard var r = runs[kind], r.answer == nil else { return }
        let a = QuizAnswer(question: r.question, chosen: chosen)
        r.answers.append(a); r.left = nil
        runs[kind] = r
        if kind == .daily, let d = r.day { var s = state; s.daily[d] = a.right; s.note(a); state = s }
    }
    /// The next question, or the result after the last one.
    func next(_ kind: QuizRun.Kind) {
        guard var r = runs[kind], r.answer != nil else { return }
        guard r.isLast else { r.at += 1; runs[kind] = r; return }
        guard kind != .daily else { runs[kind] = nil; path = []; return }
        var result = QuizResult(date: Date(), level: r.level, name: state.name, answers: r.answers, seconds: Int(r.spent.rounded()), topics: r.topics.map { Set($0.compactMap(QuizTopic.init)) })
        result.look = state.look
        if kind == .family, let players = r.players { state.saw(r.questions.map(\.id)); path = [.family(QuizFamilyEnd(players: players, result: result))] }
        else if kind == .practice { note(r.answers); path = [.topic(r.question.topic, result)] }
        else if kind == .mushaf { note(r.answers); path = [.mushaf(result, r.surah)] }
        else if kind == .lesson || kind == .children { note(r.answers); path = [.learnt(result, r.lesson)] }
        else if kind == .test { var s = state; s.record(result); state = s; path = [.result(result)] }
        else { note(r.answers); path = [.practice(result)] }
        runs[kind] = nil
    }
    /// Left for good: what was answered is still remembered, so it is not asked again soon and what was missed can be gone over.
    func end(_ kind: QuizRun.Kind) {
        if open?.kind == kind { open = nil; deadline = nil }
        guard let r = runs[kind] else { return }
        if kind == .family { state.saw(r.answers.map(\.question.id)) } else if kind != .daily { note(r.answers) }
        runs[kind] = nil
    }
    private func note(_ answers: [QuizAnswer]) { guard !answers.isEmpty else { return }; var s = state; answers.forEach { s.note($0) }; state = s.sanitized() }
    /// The name for this certificate. The one written on the latest test is kept for the next ones; an older one renamed, for a
    /// child perhaps, changes itself alone.
    func sign(_ id: String, _ name: String) {
        var s = state
        let clean = String(String.UnicodeScalarView(name.trimmingCharacters(in: .whitespacesAndNewlines).unicodeScalars.prefix(60)))
        if s.results.contains(where: { $0.id == id }) {
            if s.results.last?.id == id { s.name = clean }
            s.sign(id, clean, at: Date())
        } else if let i = s.completions.firstIndex(where: { $0.id == id }) { s.completions[i].name = clean }
        state = s
    }
    /// The template of this certificate, and the one the next begin with.
    func dress(_ id: String, _ look: QuizLook) {
        var s = state
        if let i = s.results.firstIndex(where: { $0.id == id }) { s.results[i].look = look.rawValue }
        if let i = s.completions.firstIndex(where: { $0.id == id }) { s.completions[i].look = look.rawValue }
        s.look = look.rawValue
        state = s
    }
    func document(_ id: String) -> QuizDocument? { state.completions.first { $0.id == id }.map { .all($0) } ?? state.results.first { $0.id == id }.map { .test($0) } }
    /// For whoever had passed all four levels before Najwa gave a certificate for them.
    func settle() { var s = state; s.issueCompletions(at: Date()); if s != state { state = s } }
    /// Another certificate for all four levels, with what was reached since.
    func issueBetter(_ c: QuizCompletion) -> String? {
        guard let n = state.better(than: c, at: Date()) else { return nil }
        state.completions = (state.completions + [n]).suffix(12)
        return n.id
    }
}
