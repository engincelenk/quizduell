import Foundation

public enum QuizCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case geschichte, erdkunde, natur, wissenschaft, sport, filmTv, musik, kunstLiteratur, alltag
    case essen, technik, mythen

    public var id: String { rawValue }
}

/// Ein Land oder eine Kultur mit eigenem Fragenkatalog. Muss zu `lands` in `server/src/questions.ts` passen.
public enum Land: String, Codable, CaseIterable, Sendable, Identifiable {
    case tr

    public var id: String { rawValue }

    /// Länderfragen beginnen mit dem Kürzel des Landes: `tr-12`.
    public init?(questionId: String) {
        guard let land = Self.allCases.first(where: { questionId.hasPrefix("\($0.rawValue)-") }) else { return nil }
        self = land
    }

    /// Wissenschaft und Technik fehlen, dafür gäbe es nicht in jedem Land genug Fragen.
    public static let categories = QuizCategory.allCases.filter { $0 != .wissenschaft && $0 != .technik }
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

    /// Fragen in einer Sprache, allgemeine oder nur zu einem Land. Was nur auf Deutsch Sinn ergibt, hat keine Übersetzung und fehlt in den anderen.
    public static func bundled(language: String = "de", land: Land? = nil) throws -> QuestionBank {
        let german = try load([Question].self, land.map { "land-\($0.rawValue)" } ?? "testfragen")
        guard language != "de" else { return QuestionBank(questions: german) }
        // Text, richtige Antwort, drei falsche, Erklärung
        let translations = try load([String: [String]].self, land.map { "land-\($0.rawValue)-\(language)" } ?? "fragen-\(language)")
        return QuestionBank(questions: german.compactMap { question in
            guard let parts = translations[question.id], parts.count == 6 else { return nil }
            return Question(
                id: question.id, category: question.category, difficulty: question.difficulty,
                text: parts[0], correctAnswer: parts[1], wrongAnswers: Array(parts[2...4]), explanation: parts[5]
            )
        })
    }

    private static func load<Content: Decodable>(_ type: Content.Type, _ name: String) throws -> Content {
        guard let url = Bundle.module.url(forResource: name, withExtension: "json") else {
            throw CocoaError(.fileNoSuchFile)
        }
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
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
