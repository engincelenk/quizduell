import QuizCore
import SwiftUI

struct RoundResultView: View {
    @Environment(GameModel.self) private var model
    let game: SoloGame

    var body: some View {
        Page {
            GameHeader(game: game)
            if let round = game.rounds.last {
                KrakeView(mood: mood(round), active: Set(game.rounds.map(\.category)))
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
    let round: SoloGame.Round

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label(round.category.title, systemImage: round.category.symbol)
                .font(.headline)
                .foregroundStyle(round.category.color)
            ForEach(round.turns, id: \.question.id) { turn in
                VStack(alignment: .leading, spacing: 4) {
                    Text(turn.question.text).font(.subheadline.bold())
                    Text("Richtig: \(turn.question.correctAnswer)").font(.subheadline)
                    line("Du", turn.playerAnswer, turn.playerIsCorrect)
                    line("Krake", turn.computerAnswer, turn.computerIsCorrect)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(Theme.card, in: .rect(cornerRadius: 20))
    }

    private func line(_ name: LocalizedStringKey, _ answer: String?, _ correct: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                .foregroundStyle(correct ? Theme.good : Theme.bad)
                .accessibilityLabel(correct ? "richtig" : "falsch")
            Text(name).bold()
            if let answer { Text(answer) } else { Text("keine Antwort") }
        }
        .font(.subheadline)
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
