import Foundation

/// Eine der acht Kategorien, je Krakenarm eine.
public enum QuizCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case geschichte, erdkunde, natur, wissenschaft, sport, filmMusik, kunstLiteratur, alltag

    public var id: String { rawValue }
}

public enum Difficulty: String, Codable, CaseIterable, Sendable {
    case leicht, mittel, schwer
}

public struct Question: Codable, Hashable, Identifiable, Sendable {
    public let id: String
    public let category: QuizCategory
    public let difficulty: Difficulty
    public let text: String
    public let correctAnswer: String
    public let wrongAnswers: [String]
    public let explanation: String

    public init(
        id: String, category: QuizCategory, difficulty: Difficulty, text: String,
        correctAnswer: String, wrongAnswers: [String], explanation: String
    ) {
        self.id = id
        self.category = category
        self.difficulty = difficulty
        self.text = text
        self.correctAnswer = correctAnswer
        self.wrongAnswers = wrongAnswers
        self.explanation = explanation
    }
}

public struct QuestionBank: Sendable {
    public let questions: [Question]

    public init(questions: [Question]) {
        self.questions = questions
    }

    public static func bundled() throws -> QuestionBank {
        guard let url = Bundle.module.url(forResource: "testfragen", withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return QuestionBank(questions: try JSONDecoder().decode([Question].self, from: Data(contentsOf: url)))
    }

    /// Eine leichte, eine mittlere und eine schwere Frage. Ungesehene Fragen kommen zuerst,
    /// danach die am längsten zurückliegenden. `seen` ist von alt nach neu sortiert.
    public func questions<R: RandomNumberGenerator>(
        for category: QuizCategory, seen: [String], using rng: inout R
    ) -> [Question] {
        var lastSeen: [String: Int] = [:]
        for (index, id) in seen.enumerated() { lastSeen[id] = index }
        return Difficulty.allCases.compactMap { difficulty in
            questions
                .filter { $0.category == category && $0.difficulty == difficulty }
                .shuffled(using: &rng)
                .min { (lastSeen[$0.id] ?? -1) < (lastSeen[$1.id] ?? -1) }
        }
    }
}
