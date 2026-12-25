import QuizCore
import SwiftUI

struct GameView: View {
    @Environment(GameModel.self) private var model

    var body: some View {
        if let game = model.game {
            switch game.phase {
            case .chooseCategory: CategoryView(game: game)
            case .question, .solution:
                if let turn = game.currentTurn {
                    QuestionView(game: game, turn: turn).id(turn.question.id)
                }
            case .roundResult: RoundResultView(game: game)
            case .finished: ResultView(game: game)
            }
        }
    }
}

/// Runde, Spielstand und Ausgang zum Start.
struct GameHeader: View {
    @Environment(GameModel.self) private var model
    let game: SoloGame
    /// Am Rundenende steht der Stand groß auf der Punktetafel.
    var showsScore = true

    var body: some View {
        HStack {
            Button("Spiel verlassen", systemImage: "xmark") { model.showHome() }
                .labelStyle(.iconOnly)
                .font(.title3.bold())
                .frame(width: 44, height: 44)
                .accessibilityHint("Dein Spielstand bleibt gespeichert.")
            Spacer()
            Text("Runde \(game.roundNumber) von \(SoloGame.roundCount)").font(.headline)
            Spacer()
            if showsScore {
                ScoreLabel(mine: game.playerScore, theirs: game.computerScore, opponent: String(localized: "Krake"))
                    .font(.title3.bold())
                    .animation(.snappy, value: game.playerScore + game.computerScore)
                    .frame(minWidth: 44)
            } else {
                Color.clear.frame(width: 44, height: 44)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

struct CategoryView: View {
    @Environment(GameModel.self) private var model
    let game: SoloGame

    var body: some View {
        Page(header: { GameHeader(game: game) }) {
            KrakeView(mood: game.computerChoice == nil ? .thinking : .neutral)
                .frame(height: 150)
            if let land = game.land { Text(verbatim: "\(land.flag) \(land.name)").font(.headline) }
            Text(game.computerChoice == nil ? "Du wählst die Kategorie" : "Der Krake hat gewählt")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            ForEach(Array(game.options.enumerated()), id: \.element) { index, category in
                CategoryCard(category: category, dimmed: isDimmed(category)) { model.choose(category) }
                    .disabled(game.computerChoice != nil)
                    .accessibilityIdentifier("kategorie-\(index)")
                    .riseIn(index)
            }
        } footer: {
            if let choice = game.computerChoice {
                Button("Weiter") { model.choose(choice) }
                    .buttonStyle(MainButtonStyle())
            }
        }
    }

    private func isDimmed(_ category: QuizCategory) -> Bool {
        game.computerChoice.map { $0 != category } ?? false
    }
}

struct CategoryCard: View {
    let category: QuizCategory
    let dimmed: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                // Dunkle Kachel, weil Bild und Karte dieselbe Grundfarbe haben
                Image(decorative: category.imageName)
                    .resizable()
                    .scaledToFit()
                    .padding(5)
                    .frame(width: 56, height: 56)
                    .background(Theme.deep, in: .rect(cornerRadius: 14))
                    .opacity(dimmed ? 0.5 : 1)
                Text(category.title)
                    .font(.title3.bold())
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .foregroundStyle(dimmed ? .white.opacity(0.7) : Theme.deep)
            .padding(12)
            .frame(minHeight: 64)
            .raised(dimmed ? Theme.card : category.color, edge: dimmed ? Theme.deep : category.color.mix(with: Theme.deep, by: 0.4))
            .contentShape(.rect)
        }
        .buttonStyle(CardButtonStyle())
        .accessibilityHidden(dimmed)
    }
}

private struct QuestionView: View {
    @Environment(GameModel.self) private var model
    let game: SoloGame
    let turn: SoloGame.Turn

    var body: some View {
        QuestionPage(
            category: game.rounds.last?.category ?? turn.question.category,
            position: game.turnIndex,
            text: turn.question.text,
            answers: turn.answers,
            chosen: turn.playerAnswer,
            solution: game.phase == .solution
                ? Solution(correctAnswer: turn.question.correctAnswer, explanation: turn.question.explanation, isCorrect: turn.playerIsCorrect)
                : nil,
            results: game.rounds.last?.turns.prefix(game.phase == .solution ? game.turnIndex + 1 : game.turnIndex).map(\.playerIsCorrect),
            countdown: model.countdown,
            onTick: { model.tick() },
            onAnswer: { model.answer($0) },
            onNext: { model.advance() }
        ) {
            GameHeader(game: game)
        } extra: {
            KrakeReveal(turn: turn)
            ReportQuestionButton(question: turn.question)
        }
    }
}

/// Der Krake zeigt, was er geantwortet hat.
private struct KrakeReveal: View {
    let turn: SoloGame.Turn

    var body: some View {
        HStack(spacing: 12) {
            KrakeView(mood: turn.computerIsCorrect ? .happy : .sad).frame(width: 48, height: 44)
            Text(turn.computerIsCorrect ? "Der Krake wusste es auch" : "Der Krake sagt: \(turn.computerAnswer)")
                .font(.headline)
                .frame(maxWidth: .infinity, alignment: .leading)
            Mark(isCorrect: turn.computerIsCorrect).font(.title2)
        }
        .padding(12)
        .card()
        .accessibilityElement(children: .combine)
    }
}
