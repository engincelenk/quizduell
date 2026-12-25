import Foundation

/// Ein Spiel gegen den Computer: 5 Runden mit je 3 Fragen.
///
/// Der Spieler wählt die Kategorie in Runde 1, 3 und 5, der Computer in Runde 2 und 4.
public struct SoloGame: Codable, Equatable, Sendable {
    public static let roundCount = 5
    public static let optionCount = 3

    public enum Phase: String, Codable, Sendable {
        case chooseCategory, question, solution, roundResult, finished
    }

    public enum Outcome: String, Codable, Sendable {
        case win, draw, loss
    }

    public struct Turn: Codable, Equatable, Sendable {
        public let question: Question
        /// Antworten in der Reihenfolge, in der der Spieler sie sieht.
        public let answers: [String]
        public let computerAnswer: String
        /// `nil`, solange die Frage offen ist oder wenn die Zeit abgelaufen ist.
        public internal(set) var playerAnswer: String?

        public var playerIsCorrect: Bool { playerAnswer == question.correctAnswer }
        public var computerIsCorrect: Bool { computerAnswer == question.correctAnswer }
    }

    public struct Round: Codable, Equatable, Sendable {
        public let category: QuizCategory
        public internal(set) var turns: [Turn]

        public var playerScore: Int { turns.filter(\.playerIsCorrect).count }
        public var computerScore: Int { turns.filter(\.computerIsCorrect).count }
    }

    public let level: OpponentLevel
    /// Fragen nur zu diesem Land. Ohne Land sind es allgemeine.
    public let land: Land?
    /// Kommen bei der Auswahl zuerst. Optional, damit ältere Spielstände lesbar bleiben.
    private let favorites: Set<QuizCategory>?
    public private(set) var phase: Phase = .chooseCategory
    public private(set) var rounds: [Round] = []
    public private(set) var options: [QuizCategory] = []
    /// Gesetzt, wenn der Computer diese Runde wählt.
    public private(set) var computerChoice: QuizCategory?
    public private(set) var turnIndex = 0

    public init<R: RandomNumberGenerator>(
        level: OpponentLevel, land: Land? = nil, favorites: Set<QuizCategory> = [], using rng: inout R
    ) {
        self.favorites = favorites
        self.level = level
        self.land = land
        drawOptions(using: &rng)
    }

    /// Nummer der laufenden Runde, beginnend bei 1.
    public var roundNumber: Int { phase == .chooseCategory ? rounds.count + 1 : rounds.count }
    public var currentTurn: Turn? {
        guard phase == .question || phase == .solution else { return nil }
        return rounds.last?.turns[turnIndex]
    }

    /// Punkte aus bereits beantworteten Fragen. Der Computer deckt seine Antwort nach jeder Frage auf.
    public var playerScore: Int { rounds.reduce(0) { $0 + $1.playerScore } }
    public var computerScore: Int {
        var hidden = 0
        if let round = rounds.last, phase == .question || phase == .solution {
            hidden = round.turns.dropFirst(phase == .solution ? turnIndex + 1 : turnIndex).filter(\.computerIsCorrect).count
        }
        return rounds.reduce(0) { $0 + $1.computerScore } - hidden
    }

    public var outcome: Outcome? {
        guard phase == .finished else { return nil }
        if playerScore == computerScore { return .draw }
        return playerScore > computerScore ? .win : .loss
    }

    /// Startet die Runde. Unzulässige Kategorien werden abgewiesen.
    @discardableResult
    public mutating func start<R: RandomNumberGenerator>(
        _ category: QuizCategory, from bank: QuestionBank, seen: [String], using rng: inout R
    ) -> Bool {
        guard phase == .chooseCategory, options.contains(category) else { return false }
        if let computerChoice, computerChoice != category { return false }
        let questions = bank.questions(for: category, seen: seen, using: &rng)
        guard questions.count == Difficulty.allCases.count else { return false }

        var turns: [Turn] = []
        for question in questions {
            turns.append(Turn(
                question: question,
                answers: ([question.correctAnswer] + question.wrongAnswers).shuffled(using: &rng),
                computerAnswer: level.answer(question, using: &rng)
            ))
        }
        rounds.append(Round(category: category, turns: turns))
        turnIndex = 0
        phase = .question
        return true
    }

    /// Nimmt genau eine Antwort je Frage an. `nil` bedeutet: Zeit abgelaufen.
    @discardableResult
    public mutating func submit(_ answer: String?) -> Bool {
        guard phase == .question else { return false }
        if let answer, !rounds[rounds.count - 1].turns[turnIndex].answers.contains(answer) { return false }
        rounds[rounds.count - 1].turns[turnIndex].playerAnswer = answer
        phase = .solution
        return true
    }

    /// Weiter von der Lösung oder vom Rundenstand.
    public mutating func advance<R: RandomNumberGenerator>(using rng: inout R) {
        switch phase {
        case .solution where turnIndex + 1 < rounds[rounds.count - 1].turns.count:
            turnIndex += 1
            phase = .question
        case .solution:
            phase = .roundResult
        case .roundResult where rounds.count < Self.roundCount:
            phase = .chooseCategory
            drawOptions(using: &rng)
        case .roundResult:
            phase = .finished
        case .chooseCategory, .question, .finished:
            break
        }
    }

    private mutating func drawOptions<R: RandomNumberGenerator>(using rng: inout R) {
        let played = Set(rounds.map(\.category))
        let free = (land == nil ? QuizCategory.allCases : Land.categories).filter { !played.contains($0) }.shuffled(using: &rng)
        let first = favorites ?? []
        options = Array((free.filter { first.contains($0) } + free.filter { !first.contains($0) }).prefix(Self.optionCount))
        computerChoice = rounds.count % 2 == 1 ? options.randomElement(using: &rng) : nil
    }
}
