import Foundation

public enum OpponentLevel: String, Codable, CaseIterable, Sendable, Identifiable {
    case leicht, mittel, schwer

    public var id: String { rawValue }

    /// Startwerte zum Testen, noch nicht mit echten Spielern abgeglichen.
    public func hitRate(for difficulty: Difficulty) -> Double {
        switch (self, difficulty) {
        case (.leicht, .leicht): 0.55
        case (.leicht, .mittel): 0.40
        case (.leicht, .schwer): 0.25
        case (.mittel, .leicht): 0.75
        case (.mittel, .mittel): 0.60
        case (.mittel, .schwer): 0.45
        case (.schwer, .leicht): 0.90
        case (.schwer, .mittel): 0.80
        case (.schwer, .schwer): 0.65
        }
    }

    public func answer<R: RandomNumberGenerator>(_ question: Question, using rng: inout R) -> String {
        if Double.random(in: 0..<1, using: &rng) < hitRate(for: question.difficulty) {
            return question.correctAnswer
        }
        return question.wrongAnswers.randomElement(using: &rng) ?? question.correctAnswer
    }
}
