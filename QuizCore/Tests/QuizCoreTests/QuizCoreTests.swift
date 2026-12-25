import Foundation
import Testing
@testable import QuizCore

struct SeededGenerator: RandomNumberGenerator {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

private func play(
    _ level: OpponentLevel, seed: UInt64, answer: (SoloGame.Turn) -> String?
) throws -> SoloGame {
    let bank = try QuestionBank.bundled()
    var rng = SeededGenerator(seed)
    var game = SoloGame(level: level, using: &rng)
    while game.phase != .finished {
        switch game.phase {
        case .chooseCategory:
            let category = try #require(game.computerChoice ?? game.options.first)
            let accepted = game.start(category, from: bank, seen: [], using: &rng)
            #expect(accepted)
        case .question:
            let turn = try #require(game.currentTurn)
            let accepted = game.submit(answer(turn))
            #expect(accepted)
        default:
            game.advance(using: &rng)
        }
    }
    return game
}

@Suite struct QuestionBankTests {
    @Test func jedeKategorieUndStufeIstBesetzt() throws {
        let bank = try QuestionBank.bundled()
        for category in QuizCategory.allCases {
            for difficulty in Difficulty.allCases {
                #expect(bank.questions.filter { $0.category == category && $0.difficulty == difficulty }.count >= 2)
            }
        }
    }

    @Test(arguments: ["en", "es", "tr", "ar"])
    func jedeSpracheHatGenugFragen(language: String) throws {
        let bank = try QuestionBank.bundled(language: language)
        for category in QuizCategory.allCases {
            for difficulty in Difficulty.allCases {
                #expect(bank.questions.filter { $0.category == category && $0.difficulty == difficulty }.count >= 8)
            }
        }
    }

    @Test(arguments: ["de", "en", "es", "tr", "ar"])
    func fragenSindWohlgeformt(language: String) throws {
        let questions = try QuestionBank.bundled(language: language).questions
        #expect(Set(questions.map(\.id)).count == questions.count)
        #expect(Set(questions.map(\.text)).count == questions.count)
        for question in questions {
            #expect(question.wrongAnswers.count == 3, "\(question.id)")
            #expect(Set(question.wrongAnswers + [question.correctAnswer]).count == 4, "\(question.id)")
            #expect(!question.explanation.isEmpty, "\(question.id)")
        }
    }

    @Test(arguments: Land.allCases, ["de", "en", "es", "tr", "ar"])
    func jedesLandHatGenugFragen(land: Land, language: String) throws {
        let questions = try QuestionBank.bundled(language: language, land: land).questions
        for category in Land.categories {
            for difficulty in Difficulty.allCases {
                #expect(questions.filter { $0.category == category && $0.difficulty == difficulty }.count >= 5)
            }
        }
        #expect(questions.allSatisfy { $0.id.hasPrefix("\(land.rawValue)-") })
        #expect(questions.allSatisfy { Set($0.wrongAnswers + [$0.correctAnswer]).count == 4 })
    }

    @Test func ungeseheneFragenKommenZuerst() throws {
        let bank = try QuestionBank.bundled()
        var rng = SeededGenerator(1)
        let perDifficulty = Difficulty.allCases.map { difficulty in
            bank.questions.filter { $0.category == .natur && $0.difficulty == difficulty }.count
        }
        var seen: [String] = []
        for _ in 0..<(perDifficulty.min() ?? 0) {
            let next = bank.questions(for: .natur, seen: seen, using: &rng).map(\.id)
            #expect(Set(next).isDisjoint(with: seen))
            seen += next
        }
        // Sind alle verbraucht, kommen die am längsten zurückliegenden wieder.
        #expect(Set(perDifficulty).count == 1)
        #expect(bank.questions(for: .natur, seen: seen, using: &rng).map(\.id) == Array(seen.prefix(3)))
    }
}

@Suite struct SoloGameTests {
    @Test(arguments: UInt64(0)..<50) func spielHatFuenfVerschiedeneKategorienUndFuenfzehnFragen(seed: UInt64) throws {
        let game = try play(.mittel, seed: seed) { $0.question.correctAnswer }
        #expect(game.rounds.count == 5)
        #expect(Set(game.rounds.map(\.category)).count == 5)
        #expect(game.rounds.flatMap(\.turns).count == 15)
        #expect(game.rounds.allSatisfy { $0.turns.map(\.question.difficulty) == [.leicht, .mittel, .schwer] })
        #expect(game.playerScore == 15)
    }

    @Test func lieblingsgebieteStehenZuerstZurWahl() {
        var rng = SeededGenerator(3)
        let favorites: Set<QuizCategory> = [.sport, .natur, .alltag]
        let game = SoloGame(level: .leicht, favorites: favorites, using: &rng)
        #expect(Set(game.options) == favorites)
    }

    @Test(arguments: UInt64(0)..<20) func laenderspielStelltNurFragenZumLand(seed: UInt64) throws {
        let bank = try QuestionBank.bundled(land: .tr)
        var rng = SeededGenerator(seed)
        var game = SoloGame(level: .leicht, land: .tr, using: &rng)
        while game.phase != .finished {
            if game.phase == .chooseCategory {
                let category = try #require(game.computerChoice ?? game.options.first)
                let accepted = game.start(category, from: bank, seen: [], using: &rng)
                #expect(accepted)
            } else if game.phase == .question {
                game.submit(nil)
            } else {
                game.advance(using: &rng)
            }
        }
        #expect(game.rounds.flatMap(\.turns).allSatisfy { $0.question.id.hasPrefix("tr-") })
    }

    @Test func zeitablaufGibtKeinenPunkt() throws {
        let game = try play(.leicht, seed: 3) { _ in nil }
        #expect(game.playerScore == 0)
        #expect(game.outcome == (game.computerScore == 0 ? .draw : .loss))
    }

    @Test func gleichstandIstUnentschieden() throws {
        let game = try play(.mittel, seed: 4) { $0.computerAnswer }
        #expect(game.outcome == .draw)
    }

    @Test func zweiteAntwortIstWirkungslos() throws {
        let bank = try QuestionBank.bundled()
        var rng = SeededGenerator(5)
        var game = SoloGame(level: .mittel, using: &rng)
        game.start(game.options[0], from: bank, seen: [], using: &rng)
        let turn = try #require(game.currentTurn)
        let accepted = game.submit(turn.question.wrongAnswers[0])
        #expect(accepted)
        let acceptedAgain = game.submit(turn.question.correctAnswer)
        #expect(!acceptedAgain)
        #expect(game.playerScore == 0)
    }

    @Test func computerWaehltRundeZweiUndVier() throws {
        let bank = try QuestionBank.bundled()
        var rng = SeededGenerator(6)
        var game = SoloGame(level: .mittel, using: &rng)
        var chosenByComputer: [Bool] = []
        while game.phase != .finished {
            switch game.phase {
            case .chooseCategory:
                chosenByComputer.append(game.computerChoice != nil)
                if let choice = game.computerChoice, let other = game.options.first(where: { $0 != choice }) {
                    let acceptedAgain = game.start(other, from: bank, seen: [], using: &rng)
                    #expect(!acceptedAgain)
                }
                game.start(game.computerChoice ?? game.options[0], from: bank, seen: [], using: &rng)
            case .question: game.submit(nil)
            default: game.advance(using: &rng)
            }
        }
        #expect(chosenByComputer == [false, true, false, true, false])
    }

    @Test func computerDecktNachJederFrageAuf() throws {
        let bank = try QuestionBank.bundled()
        var rng = SeededGenerator(7)
        var game = SoloGame(level: .schwer, using: &rng)
        game.start(game.options[0], from: bank, seen: [], using: &rng)
        let turns = game.rounds[0].turns
        #expect(turns.filter(\.computerIsCorrect).count > 0)
        for index in 0..<3 {
            #expect(game.computerScore == turns.prefix(index).filter(\.computerIsCorrect).count)
            game.submit(nil)
            #expect(game.computerScore == turns.prefix(index + 1).filter(\.computerIsCorrect).count)
            game.advance(using: &rng)
        }
        #expect(game.phase == .roundResult)
        #expect(game.computerScore == game.rounds[0].computerScore)
    }

    @Test func spielstandUeberlebtSpeichern() throws {
        let game = try play(.schwer, seed: 8) { $0.answers.first }
        let copy = try JSONDecoder().decode(SoloGame.self, from: JSONEncoder().encode(game))
        #expect(copy == game)
    }
}

@Suite struct ComputerOpponentTests {
    @Test func trefferquotenStimmen() throws {
        let bank = try QuestionBank.bundled()
        var rng = SeededGenerator(9)
        for level in OpponentLevel.allCases {
            for difficulty in Difficulty.allCases {
                let question = try #require(bank.questions.first { $0.difficulty == difficulty })
                let runs = 10_000
                let hits = (0..<runs).filter { _ in level.answer(question, using: &rng) == question.correctAnswer }.count
                #expect(abs(Double(hits) / Double(runs) - level.hitRate(for: difficulty)) < 0.02)
            }
        }
    }
}

@Suite struct CountdownTests {
    @Test func pauseHaeltDieUhrAn() {
        let start = Date(timeIntervalSince1970: 1_000)
        var clock = Countdown(total: 20)
        clock.resume(at: start)
        #expect(clock.remaining(at: start + 5) == 15)
        clock.pause(at: start + 5)
        #expect(clock.remaining(at: start + 500) == 15)
        clock.resume(at: start + 500)
        #expect(clock.remaining(at: start + 510) == 5)
        #expect(clock.remaining(at: start + 600) == 0)
    }

    @Test func zurueckgestellteGeraeteuhrVerlaengertDieZeitNicht() {
        let start = Date(timeIntervalSince1970: 1_000)
        var clock = Countdown(total: 20)
        clock.resume(at: start)
        #expect(clock.remaining(at: start - 100) == 20)
    }
}

@Suite struct PlayerStatsTests {
    @Test func beendetesSpielWirdGezaehlt() throws {
        let game = try play(.leicht, seed: 10) { $0.question.correctAnswer }
        var stats = PlayerStats()
        stats.record(game)
        #expect(stats.games == 1)
        #expect(QuizCategory.allCases.reduce(0) { $0 + stats.tally(for: $1).total } == 15)
        #expect(stats.tally(for: game.rounds[0].category).share == 1)
        #expect(stats.pearlCount == 5)
        #expect(stats.hasPearl(game.rounds[0].category))
    }

    @Test func alteStatistikBleibtLesbar() throws {
        let old = Data(#"{"wins":2,"draws":0,"losses":1,"categories":{}}"#.utf8)
        let stats = try JSONDecoder().decode(PlayerStats.self, from: old)
        #expect(stats.wins == 2)
        #expect(stats.pearlCount == 0)
    }

    @Test func rundeMitFehlerBringtKeinePerle() throws {
        let game = try play(.leicht, seed: 12) { $0.question.wrongAnswers[0] }
        var stats = PlayerStats()
        stats.record(game)
        #expect(stats.pearlCount == 0)
    }

    @Test func offenesSpielZaehltNicht() {
        var rng = SeededGenerator(11)
        var stats = PlayerStats()
        stats.record(SoloGame(level: .leicht, using: &rng))
        #expect(stats.games == 0)
    }
}
