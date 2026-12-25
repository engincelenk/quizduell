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
            Text(verbatim: "\(game.playerScore) : \(game.computerScore)")
                .font(.title3.bold())
                .monospacedDigit()
                .contentTransition(.numericText())
                .animation(.snappy, value: game.playerScore)
                .accessibilityLabel("Du \(game.playerScore), Krake \(game.computerScore)")
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

struct CategoryView: View {
    @Environment(GameModel.self) private var model
    let game: SoloGame

    var body: some View {
        Page {
            GameHeader(game: game)
            KrakeView(mood: game.computerChoice == nil ? .thinking : .neutral)
                .frame(height: 170)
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
            .background(dimmed ? Theme.card : category.color, in: .rect(cornerRadius: 20))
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
            countdown: model.countdown,
            onTick: { model.tick() },
            onAnswer: { model.answer($0) },
            onNext: { model.advance() }
        ) {
            GameHeader(game: game)
        } extra: { ReportQuestionButton(question: turn.question) }
    }
}
