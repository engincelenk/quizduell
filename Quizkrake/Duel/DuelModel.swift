import Foundation
import Observation
import QuizCore

/// Duelle gegen Menschen. Regeln, Uhr und Punkte liegen beim Server, hier steht nur der letzte Stand.
@MainActor
@Observable
final class DuelModel {
    struct Play: Equatable {
        let question: DuelQuestion
        let countdown: Countdown
        var chosen: String?
        var solution: Solution?
        var isWaiting = false
        var ink: Ink = .none
    }

    enum Ink { case none, available, spilled }
    enum ReportSubject: Equatable { case player, message(Int), question(String) }

    private(set) var duels: [Duel] = []
    private(set) var hasLoaded = false
    private(set) var open: Duel?
    private(set) var play: Play?
    private(set) var messages: [ChatMessage] = []
    private(set) var chat: ChatState?
    private(set) var isBusy = false
    var isChatOpen = false
    var isCreating = false
    var needsPurchase = false
    var errorText: String?

    private let account: AccountModel

    init(account: AccountModel) { self.account = account }

    var myTurnCount: Int { account.isReady ? duels.filter(\.isMyTurn).count : 0 }

    // MARK: Liste

    private struct ListAnswer: Decodable { let duels: [Duel] }

    /// Lädt still neu. Ein Fehler erscheint nur, wenn noch gar nichts da ist.
    func reload() async {
        guard account.isReady else {
            duels = []
            hasLoaded = false
            return
        }
        do {
            let answer: ListAnswer = try await account.request { try await $0.get("api/duels") }
            duels = answer.duels
            if !hasLoaded { errorText = nil }
            hasLoaded = true
        } catch {
            if !hasLoaded { errorText = error.localizedDescription }
        }
    }

    func show(_ duel: Duel) {
        errorText = nil
        isCreating = false
        open = duel
    }

    func close() {
        open = nil
        play = nil
        isChatOpen = false
        errorText = nil
        messages = []
        chat = nil
    }

    // MARK: Beginnen

    func start(_ kind: Duel.Kind, land: Land?) async {
        var body = ["kind": kind.rawValue]
        body["land"] = land?.rawValue
        await begin("api/duels", body)
    }

    func join(code: String) async { await begin("api/duels/join", ["code": code]) }

    func rematch() async {
        guard let open else { return }
        await begin("api/duels", ["kind": "revanche", "duelId": open.id])
    }

    private func begin(_ path: String, _ body: [String: String]) async {
        await run {
            let duel: Duel = try await self.account.request { try await $0.post(path, body) }
            self.close()
            self.show(duel)
            await self.account.refreshInfo()
        }
    }

    // MARK: Spielen

    private struct QuestionAnswer: Decodable { let question: DuelQuestion?; let duel: Duel }
    private struct SolutionAnswer: Decodable { let correct: Bool; let correctAnswer: String; let explanation: String; let share: Int?; let canInk: Bool; let late: Bool; let duel: Duel }
    private struct AnswerBody: Encodable {
        let questionId: String
        let answer: String?
        enum CodingKeys: CodingKey { case questionId, answer }

        /// Auch „keine Antwort“ ausdrücklich senden.
        func encode(to encoder: any Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            try container.encode(questionId, forKey: .questionId)
            try container.encode(answer, forKey: .answer)
        }
    }

    func refreshOpen() async {
        guard let id = open?.id, play == nil,
              let duel: Duel = try? await account.request({ try await $0.get("api/duels/\(id)") }),
              open?.id == id, play == nil else { return }
        open = duel
    }

    func choose(_ category: QuizCategory) async {
        guard let id = open?.id else { return }
        await run {
            let duel: Duel = try await self.account.request { try await $0.post("api/duels/\(id)/category", ["category": category.rawValue]) }
            guard self.open?.id == id else { return }
            self.open = duel
            try await self.loadQuestion(id)
        }
    }

    func playRound() async {
        guard let id = open?.id else { return }
        await run { try await self.loadQuestion(id) }
    }

    func answer(_ answer: String?) async {
        guard let id = open?.id, let current = play, current.solution == nil, !current.isWaiting else { return }
        play?.chosen = answer
        play?.isWaiting = true
        let body = AnswerBody(questionId: current.question.id, answer: answer)
        await run {
            do {
                let result: SolutionAnswer = try await self.account.request { try await $0.post("api/duels/\(id)/answer", body) }
                guard self.open?.id == id else { return }
                self.play?.solution = Solution(
                    correctAnswer: result.correctAnswer, explanation: result.explanation, isCorrect: result.correct, share: result.share, isLate: result.late
                )
                self.play?.ink = result.canInk ? .available : .none
                self.open = result.duel
            } catch {
                // Der Server kennt den Stand. Zurück zur Übersicht, dort geht es weiter.
                self.play = nil
                throw error
            }
        }
        if play == nil { await refreshOpen() }
    }

    func next() async {
        guard let open, let played = play else { return }
        if open.step == .frage, open.round == played.question.round {
            await playRound()
            if errorText != nil { play = nil }
        } else {
            play = nil
        }
    }

    /// Einmal je Duell: verdeckt dem Gegner bei dieser Frage kurz die Antworten.
    func spillInk() async {
        guard let id = open?.id, let play else { return }
        await run {
            try await self.account.request {
                try await $0.perform("POST", "api/duels/\(id)/ink", ["questionId": play.question.id])
            }
            self.play?.ink = .spilled
        }
    }

    /// Öffnet ein Duell aus einer Mitteilung. Eine laufende Frage geht vor, ihre Zeit läuft schließlich.
    func openFromNotification(_ id: String) async {
        guard play == nil || play?.solution != nil else { return }
        await reload()
        close()
        if let duel = duels.first(where: { $0.id == id }) { show(duel) }
    }

    func leaveQuestion() {
        play = nil
        Task { await refreshOpen() }
    }

    func resign() async {
        guard let id = open?.id else { return }
        await run {
            let duel: Duel = try await self.account.request { try await $0.post("api/duels/\(id)/resign") }
            if self.open?.id == id { self.open = duel }
        }
    }

    private func loadQuestion(_ id: String) async throws {
        let answer: QuestionAnswer = try await account.request { try await $0.post("api/duels/\(id)/question") }
        guard open?.id == id else { return }
        open = answer.duel
        play = answer.question.map { question in
            var countdown = Countdown(total: 20, remaining: question.remaining)
            countdown.resume(at: .now)
            return Play(question: question, countdown: countdown)
        }
    }

    // MARK: Chat und Schutz

    private struct MessagesAnswer: Decodable { let messages: [ChatMessage]; let chat: ChatState }
    private struct ReportBody: Encodable { var messageId: Int?; var questionId: String?; let reason: String; let note: String? }

    func loadMessages() async {
        guard let id = open?.id else { return }
        do {
            let answer: MessagesAnswer = try await account.request { try await $0.get("api/duels/\(id)/messages") }
            guard open?.id == id else { return }
            if messages != answer.messages { messages = answer.messages }
            if chat != answer.chat { chat = answer.chat }
        } catch {
            if chat == nil, !(error is CancellationError) { errorText = error.localizedDescription }
        }
    }

    /// Meldet, ob die Nachricht angekommen ist. Sonst bleibt der Text im Feld stehen.
    func send(text: String? = nil, quick: String? = nil, questionId: String? = nil) async -> Bool {
        guard let id = open?.id else { return false }
        var body: [String: String] = [:]
        body["text"] = text
        body["quick"] = quick
        body["questionId"] = questionId
        let isSent = await run {
            try await self.account.request { try await $0.perform("POST", "api/duels/\(id)/messages", body) }
        }
        await loadMessages()
        return isSent
    }

    func allowChat(_ allow: Bool) async {
        guard let id = open?.id else { return }
        await run { try await self.account.request { try await $0.perform("POST", "api/duels/\(id)/chat", ["allow": allow]) } }
        await loadMessages()
    }

    func block() async -> Bool {
        guard let id = open?.id else { return false }
        let isBlocked = await run { try await self.account.request { try await $0.perform("POST", "api/duels/\(id)/block") } }
        await loadMessages()
        return isBlocked
    }

    func report(_ subject: ReportSubject, reason: String, note: String? = nil) async -> Bool {
        guard let id = open?.id else { return false }
        var body = ReportBody(reason: reason, note: note)
        switch subject {
        case .player: break
        case .message(let messageId): body.messageId = messageId
        case .question(let questionId): body.questionId = questionId
        }
        let report = body
        return await run { try await self.account.request { try await $0.perform("POST", "api/duels/\(id)/report", report) } }
    }

    @discardableResult
    private func run(_ work: @MainActor () async throws -> Void) async -> Bool {
        guard !isBusy else { return false }
        isBusy = true
        errorText = nil
        defer { isBusy = false }
        do {
            try await work()
            return true
        } catch let error as ServerError where error == .needsPurchase {
            needsPurchase = true
            return false
        } catch {
            errorText = error.localizedDescription
            return false
        }
    }
}
