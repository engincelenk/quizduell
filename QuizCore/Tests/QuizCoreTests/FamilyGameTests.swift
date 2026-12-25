import Foundation
import QuizCore
import Testing

@Suite struct FamilyGameTests {
    @Test(arguments: 2...6) func jederBekommtFuenfEigeneFragenUndKinderNurLeichte(count: Int) throws {
        let players = (0..<count).map { FamilyGame.Player(name: "Spieler \($0)", isChild: $0 == 0) }
        var rng = SeededGenerator(UInt64(count))
        var game = FamilyGame(players: players, from: try QuestionBank.bundled(), seen: [], using: &rng)
        var questions: [String: [Question]] = [:]
        while game.phase != .finished {
            game.begin()
            questions[game.player.name, default: []].append(game.question)
            #expect(Set(game.answers) == Set(game.question.wrongAnswers + [game.question.correctAnswer]))
            game.submit(game.player == players[1] ? game.question.correctAnswer : nil)
            game.advance()
        }
        #expect(questions.values.allSatisfy { $0.count == 5 && Set($0.map(\.category)).count == 5 })
        #expect(Set(questions.values.joined().map(\.id)).count == count * 5)
        #expect(questions["Spieler 0"]?.allSatisfy { $0.difficulty == .leicht } == true)
        #expect(game.score(of: players[1]) == 5)
        #expect(game.winners == [players[1]])
        #expect(game.ranking.first == players[1])
    }

    @Test func ungeseheneFragenKommenZuerst() throws {
        let bank = try QuestionBank.bundled()
        let seen = bank.questions.filter { $0.category != .sport }.map(\.id)
        var rng = SeededGenerator(9)
        var game = FamilyGame(players: [.init(name: "A", isChild: true), .init(name: "B")], from: bank, seen: seen, using: &rng)
        game.begin()
        #expect(game.question.category == .sport)
    }

    @Test func spielstandUeberlebtSpeichern() throws {
        var rng = SeededGenerator(3)
        let players = [FamilyGame.Player(name: "A"), FamilyGame.Player(name: "B")]
        var game = FamilyGame(players: players, from: try QuestionBank.bundled(), seen: [], using: &rng)
        game.begin()
        game.submit(game.question.correctAnswer)
        game.advance()
        var copy = try JSONDecoder().decode(FamilyGame.self, from: JSONEncoder().encode(game))
        #expect(copy.results(of: players[0]) == [true])
        #expect(copy.results(of: players[1]).isEmpty)
        #expect(copy.player == players[1])
        #expect(copy.question == game.question)
        copy.begin()
        #expect(copy.phase == .question)
    }
}
