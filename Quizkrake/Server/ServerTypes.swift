import Foundation
import QuizCore

// Antworten des Servers. Die Felder müssen zu `server/src` passen.

struct AccountInfo: Decodable, Equatable, Sendable {
    let login: String
    let email: String
    let chatEnabled: Bool
    let freeDuelsLeft: Int
    let unlocked: Bool
    /// Ende der Testphase in Millisekunden seit 1970, wenn der Server ihren Beginn kennt
    let trialEndsAt: Double?
    let testDuels: Bool
    /// Fehlt, solange der Server nur Deutsch kann
    let anyLanguage: Bool?
    /// Hinweis des Betreibers, zum Beispiel auf eine Wartung
    let notice: String?
}

struct Duel: Decodable, Identifiable, Equatable, Sendable {
    enum State: String, Decodable, Sendable { case sucht, laeuft, beendet, abgebrochen }
    enum Kind: String, Decodable, Sendable { case zufall, freund, test }
    enum Step: String, Decodable, Sendable { case kategorie, frage, warten, ende }
    enum Result: String, Decodable, Sendable { case sieg, niederlage, remis }
    enum EndReason: String, Decodable, Sendable { case gespielt, frist, aufgabe, konto }

    struct Opponent: Decodable, Equatable, Sendable {
        let nickname: String
        let job: Job?
        let gender: Gender?
    }

    struct Round: Decodable, Equatable, Sendable, Identifiable {
        let no: Int
        let category: QuizCategory
        let home: Bool
        let turns: [Turn]
        var id: Int { no }
    }

    struct Turn: Decodable, Equatable, Sendable, Identifiable {
        let questionId: String
        let text: String
        let correctAnswer: String
        let myAnswer: String?
        let myCorrect: Bool
        let theirAnswered: Bool
        let theirAnswer: String?
        let theirCorrect: Bool
        var id: String { questionId }
    }

    let id: String
    let kind: Kind
    let state: State
    let code: String?
    /// Fragen nur zu diesem Land. Kann eins sein, das diese Version der App noch nicht kennt.
    let land: String?
    var quizLand: Land? { land.flatMap(Land.init(rawValue:)) }
    let opponent: Opponent?
    let step: Step
    let round: Int
    let options: [QuizCategory]
    let myScore: Int
    let theirScore: Int
    /// Millisekunden seit 1970
    let deadline: Double
    let result: Result?
    let endReason: EndReason?
    /// Eine Revanche, die ich noch ablehnen kann, ohne zu verlieren
    let isInvitation: Bool
    let unread: Int
    let rounds: [Round]

    var isMyTurn: Bool { step == .kategorie || step == .frage }
    var deadlineDate: Date { Date(timeIntervalSince1970: deadline / 1000) }
}

struct DuelQuestion: Decodable, Equatable, Sendable {
    let id: String
    let text: String
    let category: QuizCategory
    let round: Int
    let position: Int
    let home: Bool
    let answers: [String]
    let inked: Bool
    let remaining: Double
}

struct ChatState: Decodable, Equatable, Sendable {
    let quick: Bool
    let free: Bool
    let canAllow: Bool
    let iAllowed: Bool
    let blocked: Bool
    let enabled: Bool
}

struct ChatMessage: Decodable, Identifiable, Equatable, Sendable {
    let id: Int
    let mine: Bool
    let quick: Bool
    let text: String
    let question: String?
    let sentAt: Double
}
