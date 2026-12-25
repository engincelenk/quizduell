import Foundation

public struct PlayerStats: Codable, Equatable, Sendable {
    public struct Tally: Codable, Equatable, Sendable {
        public var correct = 0
        public var total = 0

        public init() {}
        public var share: Double? { total == 0 ? nil : Double(correct) / Double(total) }
    }

    public private(set) var wins = 0
    public private(set) var draws = 0
    public private(set) var losses = 0
    private var categories: [String: Tally] = [:]
    /// Die Perlen. Früher hießen sie Arme, und in ganz alten Statistiken fehlen sie.
    private var arms: Set<String>?

    public init() {}

    public var games: Int { wins + draws + losses }

    public func tally(for category: QuizCategory) -> Tally {
        categories[category.rawValue] ?? Tally()
    }

    /// Je Kategorie gibt es eine Perle für eine Runde ohne Fehler.
    public func hasPearl(_ category: QuizCategory) -> Bool { arms?.contains(category.rawValue) ?? false }
    public var pearlCount: Int { QuizCategory.allCases.filter(hasPearl).count }
    public mutating func earnPearl(_ category: QuizCategory) { arms = (arms ?? []).union([category.rawValue]) }

    public mutating func record(_ game: SoloGame) {
        guard let outcome = game.outcome else { return }
        switch outcome {
        case .win: wins += 1
        case .draw: draws += 1
        case .loss: losses += 1
        }
        for round in game.rounds {
            if round.playerScore == round.turns.count { earnPearl(round.category) }
            categories[round.category.rawValue, default: Tally()].correct += round.playerScore
            categories[round.category.rawValue, default: Tally()].total += round.turns.count
        }
    }
}
