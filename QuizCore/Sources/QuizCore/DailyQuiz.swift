import Foundation

/// Fünf Fragen am Tag, für alle Spieler dieselben. Der Server wählt sie aus.
public struct DailyQuiz: Codable, Equatable, Sendable {
    public let day: String
    public let questions: [Question]
    /// Antworten jeder Frage in gemischter Reihenfolge
    public let answers: [[String]]
    public private(set) var results: [Bool] = []

    public init(day: String, questions: [Question], using rng: inout some RandomNumberGenerator) {
        self.day = day
        self.questions = questions
        var answers: [[String]] = []
        for question in questions { answers.append(([question.correctAnswer] + question.wrongAnswers).shuffled(using: &rng)) }
        self.answers = answers
    }

    public var isFinished: Bool { results.count == questions.count }
    public var score: Int { results.count { $0 } }

    /// Wertet die Antwort auf die nächste offene Frage. `nil` heißt: Zeit abgelaufen.
    @discardableResult
    public mutating func submit(_ answer: String?) -> Bool {
        guard !isFinished else { return false }
        let isCorrect = answer == questions[results.count].correctAnswer
        results.append(isCorrect)
        return isCorrect
    }

    /// Das Ergebnis zum Teilen, ohne etwas zu verraten
    public var dots: String { results.map { $0 ? "🟢" : "🔴" }.joined() }

    /// Der Tag am Ort des Spielers, zum Beispiel `2026-12-25`. Immer im gregorianischen Kalender, auch wenn das iPhone einen anderen nutzt.
    public static func day(of date: Date, in timeZone: TimeZone = .current) -> String {
        date.formatted(Date.ISO8601FormatStyle(timeZone: timeZone).year().month().day())
    }
}

/// Wie viele Tage in Folge jemand das Tagesquiz beendet hat.
public struct DailyStreak: Codable, Equatable, Sendable {
    public private(set) var count = 0
    public private(set) var lastDay: String?

    public init() {}

    public mutating func record(_ day: String) {
        guard lastDay != day else { return }
        count = lastDay == Self.before(day) ? count + 1 : 1
        lastDay = day
    }

    /// Eine Serie lebt, solange heute oder gestern gespielt wurde.
    public func current(on day: String) -> Int { lastDay == day || lastDay == Self.before(day) ? count : 0 }

    private static func before(_ day: String) -> String? {
        let utc = TimeZone(secondsFromGMT: 0) ?? .current
        guard let date = try? Date(day, strategy: Date.ISO8601FormatStyle(timeZone: utc).year().month().day()) else { return nil }
        return DailyQuiz.day(of: date.addingTimeInterval(-86_400), in: utc)
    }
}
