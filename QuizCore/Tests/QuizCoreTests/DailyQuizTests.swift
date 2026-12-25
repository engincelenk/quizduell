import Foundation
import QuizCore
import Testing

@Suite struct DailyQuizTests {
    private func quiz() throws -> DailyQuiz {
        var rng = SeededGenerator(3)
        return DailyQuiz(day: "2026-12-25", questions: Array(try QuestionBank.bundled().questions.prefix(5)), using: &rng)
    }

    @Test func zaehltAntwortenUndEndetNachDerLetzten() throws {
        var quiz = try quiz()
        for (index, question) in quiz.questions.enumerated() {
            #expect(Set(quiz.answers[index]) == Set(question.wrongAnswers + [question.correctAnswer]))
            quiz.submit(index == 2 ? nil : question.correctAnswer)
        }
        #expect(quiz.isFinished)
        #expect(quiz.score == 4)
        #expect(quiz.dots == "🟢🟢🔴🟢🟢")
        quiz.submit(nil)
        #expect(quiz.results.count == 5)
        #expect(try JSONDecoder().decode(DailyQuiz.self, from: JSONEncoder().encode(quiz)) == quiz)
    }

    @Test func tagRichtetSichNachDerZeitzone() throws {
        let date = Date(timeIntervalSince1970: 1_798_239_600) // 25.12.2026, 23 Uhr UTC
        #expect(DailyQuiz.day(of: date, in: try #require(TimeZone(identifier: "UTC"))) == "2026-12-25")
        #expect(DailyQuiz.day(of: date, in: try #require(TimeZone(identifier: "Europe/Berlin"))) == "2026-12-26")
    }

    @Test func serieReisstNachEinemAusgelassenenTag() {
        var streak = DailyStreak()
        ["2026-12-30", "2026-12-31", "2027-01-01", "2027-01-01"].forEach { streak.record($0) }
        #expect(streak.count == 3)
        #expect(streak.current(on: "2027-01-02") == 3)
        #expect(streak.current(on: "2027-01-03") == 0)
        streak.record("2027-01-03")
        #expect(streak.count == 1)
    }

    @Test func kulturpassZaehltJedeFrageEinmal() {
        var stats = PlayerStats()
        let results = ["tr-1", "tr-1", "tr-2", "sport-leicht-1"].map { stats.know($0) }
        #expect(results == [true, false, true, false])
        #expect(stats.known(in: .tr) == 2)
        #expect(Stamp.earned(for: 9) == nil)
        #expect(Stamp.earned(for: 30) == .stammgast)
        #expect(Stamp.next(after: 150) == nil)
    }
}
