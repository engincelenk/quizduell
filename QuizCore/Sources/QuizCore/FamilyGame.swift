import Foundation

/// Mehrere Spieler an einem iPhone. Reihum beantwortet jeder fünf eigene Fragen, Kinder nur leichte.
public struct FamilyGame: Codable, Sendable {
    public struct Player: Codable, Equatable, Sendable, Identifiable {
        public var id = UUID()
        public var name: String
        public var isChild: Bool

        public init(name: String = "", isChild: Bool = false) {
            self.name = name
            self.isChild = isChild
        }
    }

    public enum Phase: String, Codable, Sendable { case handover, question, solution, finished }

    private struct Turn: Codable, Sendable {
        let question: Question
        let answers: [String]
    }

    public static let playerCount = 2...6
    public static let questionsPerPlayer = 5

    public let players: [Player]
    public private(set) var phase = Phase.handover
    public private(set) var answer: String?
    /// Fragen in der Reihenfolge des Spiels
    private var turns: [Turn] = []
    private var results: [Bool] = []
    private var index = 0

    public init(players: [Player], from bank: QuestionBank, seen: [String], using rng: inout some RandomNumberGenerator) {
        self.players = players
        let age = Dictionary(seen.enumerated().map { ($1, $0) }) { $1 }
        var used: Set<String> = []
        var categories = players.map { _ in Set<QuizCategory>() }
        for round in 0..<Self.questionsPerPlayer {
            for (number, player) in players.enumerated() {
                let difficulty: Difficulty = player.isChild ? .leicht : [.leicht, .mittel, .mittel, .schwer, .mittel][round]
                // Möglichst eine neue Kategorie, dann eine ungesehene oder die am längsten zurückliegende Frage
                let pick = bank.questions
                    .filter { $0.difficulty == difficulty && !used.contains($0.id) }
                    .shuffled(using: &rng)
                    .min { one, two in
                        let (isOld, isOlder) = (categories[number].contains(one.category), categories[number].contains(two.category))
                        return isOld == isOlder ? (age[one.id] ?? -1) < (age[two.id] ?? -1) : !isOld
                    }
                guard let pick else { continue }
                used.insert(pick.id)
                categories[number].insert(pick.category)
                turns.append(Turn(question: pick, answers: ([pick.correctAnswer] + pick.wrongAnswers).shuffled(using: &rng)))
            }
        }
    }

    public var player: Player { players[index % players.count] }
    public var question: Question { turns[index].question }
    public var answers: [String] { turns[index].answers }
    /// Runde ab 1
    public var round: Int { index / players.count + 1 }
    public var isCorrect: Bool { results.last ?? false }

    public func score(of player: Player) -> Int {
        results(of: player).count { $0 }
    }

    /// Richtig oder falsch für jede Frage, die dieser Spieler schon beantwortet hat
    public func results(of player: Player) -> [Bool] {
        guard let number = players.firstIndex(of: player) else { return [] }
        return results.enumerated().filter { $0.offset % players.count == number }.map(\.element)
    }

    /// Beste zuerst, bei Gleichstand in der Reihenfolge des Spiels
    public var ranking: [Player] {
        players.enumerated().sorted {
            let (one, two) = (score(of: $0.element), score(of: $1.element))
            return one == two ? $0.offset < $1.offset : one > two
        }.map(\.element)
    }

    public var winners: [Player] {
        let best = players.map(score(of:)).max() ?? 0
        return players.filter { score(of: $0) == best }
    }

    public mutating func begin() { if phase == .handover { phase = .question } }

    /// `nil` heißt: Zeit abgelaufen.
    @discardableResult
    public mutating func submit(_ answer: String?) -> Bool {
        guard phase == .question else { return false }
        self.answer = answer
        results.append(answer == question.correctAnswer)
        phase = .solution
        return true
    }

    public mutating func advance() {
        guard phase == .solution else { return }
        answer = nil
        if index + 1 < turns.count {
            index += 1
            phase = .handover
        } else {
            phase = .finished
        }
    }
}
