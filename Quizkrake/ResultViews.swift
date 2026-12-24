import QuizCore
import SwiftUI

struct RoundResultView: View {
    @Environment(GameModel.self) private var model
    let game: SoloGame

    var body: some View {
        Page {
            GameHeader(game: game)
            if let round = game.rounds.last {
                KrakeView(mood: mood(round))
                    .frame(height: 190)
                Text(headline(round))
                    .font(.title2.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                RoundCard(round: round)
            }
        } footer: {
            Button(game.rounds.count < SoloGame.roundCount ? "Nächste Runde" : "Zum Ergebnis") { model.advance() }
                .buttonStyle(MainButtonStyle())
        }
    }

    private func headline(_ round: SoloGame.Round) -> LocalizedStringKey {
        if round.playerScore == round.computerScore { return "Gleichstand in dieser Runde" }
        return round.playerScore > round.computerScore ? "Runde gewonnen!" : "Runde an den Kraken"
    }

    private func mood(_ round: SoloGame.Round) -> KrakeView.Mood {
        if round.playerScore == round.computerScore { return .neutral }
        return round.playerScore > round.computerScore ? .sad : .happy
    }
}

/// Alle Fragen einer Runde mit den Antworten beider Spieler.
struct RoundCard: View {
    struct Entry: Identifiable {
        struct Answer { let text: String?; let isCorrect: Bool }

        let id: String
        let text: String
        let correctAnswer: String
        let mine: Answer
        let theirs: Answer?
    }

    let category: QuizCategory
    var isHome = false
    let opponent: String
    let entries: [Entry]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            CategoryLabel(category: category)
                .font(.headline)
                .foregroundStyle(category.color)
            if entries.count == 3, entries.allSatisfy(\.mine.isCorrect) {
                Label("Ohne Fehler: Dieser Krakenarm gehört dir!", systemImage: "star.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(Theme.good)
            }
            if isHome { Label("Heimspiel-Runde", systemImage: "house.fill").font(.subheadline) }
            ForEach(entries) { entry in
                VStack(alignment: .leading, spacing: 4) {
                    Text(entry.text).font(.subheadline.bold())
                    Text("Richtig: \(entry.correctAnswer)").font(.subheadline)
                    line(Text("Du"), entry.mine)
                    if let theirs = entry.theirs { line(Text(verbatim: opponent), theirs) }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.card, in: .rect(cornerRadius: 20))
    }

    private func line(_ name: Text, _ answer: Entry.Answer) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: answer.isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(answer.isCorrect ? Theme.good : Theme.bad)
                .accessibilityLabel(answer.isCorrect ? "richtig" : "falsch")
            name.bold()
            if let text = answer.text { Text(text) } else { Text("keine Antwort") }
        }
        .font(.subheadline)
    }
}

extension RoundCard {
    init(round: SoloGame.Round) {
        self.init(category: round.category, opponent: String(localized: "Krake"), entries: round.turns.map { turn in
            Entry(
                id: turn.question.id, text: turn.question.text, correctAnswer: turn.question.correctAnswer,
                mine: .init(text: turn.playerAnswer, isCorrect: turn.playerIsCorrect),
                theirs: .init(text: turn.computerAnswer, isCorrect: turn.computerIsCorrect)
            )
        })
    }

    init(round: Duel.Round, opponent: String) {
        self.init(category: round.category, isHome: round.home, opponent: opponent, entries: round.turns.map { turn in
            Entry(
                id: turn.questionId, text: turn.text, correctAnswer: turn.correctAnswer,
                mine: .init(text: turn.myAnswer, isCorrect: turn.myCorrect),
                theirs: turn.theirAnswered ? .init(text: turn.theirAnswer, isCorrect: turn.theirCorrect) : nil
            )
        })
    }
}

struct ResultView: View {
    @Environment(GameModel.self) private var model
    let game: SoloGame

    var body: some View {
        Page {
            KrakeView(mood: game.outcome == .win ? .sad : game.outcome == .loss ? .happy : .neutral)
                .frame(height: 220)
            Text(headline)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: "\(game.playerScore) : \(game.computerScore)")
                .font(.system(.largeTitle, weight: .heavy))
                .monospacedDigit()
                .accessibilityLabel("Du \(game.playerScore), Krake \(game.computerScore)")
            ForEach(game.rounds, id: \.category) { RoundCard(round: $0) }
        } footer: {
            Button("Revanche") { model.startGame() }
                .buttonStyle(MainButtonStyle())
            Button("Zum Start") { model.showHome() }
                .buttonStyle(MainButtonStyle(prominent: false))
        }
        .overlay { if game.outcome == .win { ConfettiView() } }
    }

    private var headline: LocalizedStringKey {
        switch game.outcome {
        case .win: "Du hast gewonnen!"
        case .loss: "Der Krake gewinnt"
        case .draw, nil: "Unentschieden"
        }
    }
}
