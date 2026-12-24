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

private struct CategoryCard: View {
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

struct QuestionView: View {
    @Environment(GameModel.self) private var model
    @AccessibilityFocusState private var questionFocused: Bool
    let game: SoloGame
    let turn: SoloGame.Turn

    private var isSolved: Bool { game.phase == .solution }

    var body: some View {
        Page {
            GameHeader(game: game)
            if let category = game.rounds.last?.category {
                CategoryLabel(category: category)
                    .font(.headline)
                    .foregroundStyle(category.color)
            }
            if !isSolved { TimerBar() }
            Text(turn.question.text)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 8)
                .accessibilityFocused($questionFocused)
                .accessibilityLabel("Frage \(game.turnIndex + 1) von 3. \(turn.question.text)")
            ForEach(Array(turn.answers.enumerated()), id: \.element) { index, answer in
                AnswerButton(text: answer, state: state(of: answer)) { model.answer(answer) }
                    .disabled(isSolved)
                    .accessibilityIdentifier("antwort-\(index)")
                    .riseIn(index)
            }
            if isSolved { solution }
        } footer: {
            if isSolved {
                Button("Weiter") { model.advance() }
                    .buttonStyle(MainButtonStyle())
            }
        }
        .task(id: isSolved) { await watchClock() }
        .onAppear { questionFocused = true }
        .sensoryFeedback(trigger: isSolved) { _, solved in
            guard solved else { return nil }
            return turn.playerIsCorrect ? .success : .error
        }
    }

    private var solution: some View {
        VStack(spacing: 8) {
            Text(headline).font(.title3.bold())
            Text(turn.question.explanation).multilineTextAlignment(.center)
        }
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
    }

    private var headline: LocalizedStringKey {
        if turn.playerAnswer == nil { return "Zeit abgelaufen" }
        return turn.playerIsCorrect ? "Richtig!" : "Leider falsch"
    }

    private func state(of answer: String) -> AnswerButton.State {
        guard isSolved else { return .open }
        if answer == turn.question.correctAnswer { return .correct }
        return answer == turn.playerAnswer ? .wrong : .other
    }

    /// Beendet die Frage bei Zeitablauf und sagt die Restzeit für VoiceOver an.
    private func watchClock() async {
        guard !isSolved else {
            AccessibilityNotification.Announcement(announcement).post()
            return
        }
        var announced: Set<Int> = []
        while !Task.isCancelled, let remaining = model.remaining(at: .now) {
            if remaining <= 0 {
                model.answer(nil)
                return
            }
            let seconds = Int(remaining.rounded(.up))
            if [10, 5, 4, 3, 2, 1].contains(seconds), announced.insert(seconds).inserted {
                if seconds <= 5 { model.tick() }
                if seconds >= 5 {
                    AccessibilityNotification.Announcement(String(localized: "Noch \(seconds) Sekunden")).post()
                }
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private var announcement: String {
        let correct = turn.question.correctAnswer
        if turn.playerAnswer == nil { return String(localized: "Zeit abgelaufen. Richtig ist \(correct).") }
        return turn.playerIsCorrect
            ? String(localized: "Richtig!")
            : String(localized: "Leider falsch. Richtig ist \(correct).")
    }
}

private struct TimerBar: View {
    @Environment(GameModel.self) private var model

    var body: some View {
        if let total = model.countdown?.total {
            TimelineView(.periodic(from: .now, by: 0.2)) { context in
                let remaining = model.remaining(at: context.date) ?? 0
                let seconds = Int(remaining.rounded(.up))
                HStack(spacing: 12) {
                    ProgressView(value: min(remaining, total), total: total)
                        .tint(seconds <= 5 ? Theme.bad : Theme.coral)
                    Text(seconds, format: .number)
                        .font(.title3.bold())
                        .monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Restzeit")
                .accessibilityValue("\(seconds) Sekunden")
            }
        }
    }
}

private struct AnswerButton: View {
    enum State { case open, correct, wrong, other }

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let text: String
    let state: State
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(text).font(.title3)
                    if let note { Text(note).font(.subheadline.bold()) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if let symbol { Image(systemName: symbol).font(.title2).accessibilityHidden(true) }
            }
            .foregroundStyle(foreground)
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(background, in: .rect(cornerRadius: 18))
            .contentShape(.rect)
        }
        .buttonStyle(CardButtonStyle())
        .phaseAnimator([0, 1, 2, 3, 4], trigger: state) { view, step in
            view
                .offset(x: state == .wrong && !reduceMotion ? [0, -9, 9, -5, 0][step] : 0)
                .scaleEffect(state == .correct && !reduceMotion ? [1, 1.05, 0.98, 1.02, 1][step] : 1)
        } animation: { _ in .easeInOut(duration: 0.08) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private var note: LocalizedStringKey? {
        switch state {
        case .correct: "Richtige Antwort"
        case .wrong: "Deine Antwort"
        case .open, .other: nil
        }
    }

    private var symbol: String? {
        switch state {
        case .correct: "checkmark.circle.fill"
        case .wrong: "xmark.circle.fill"
        case .open, .other: nil
        }
    }

    private var foreground: Color { state == .correct || state == .wrong ? Theme.deep : .white }

    private var background: Color {
        switch state {
        case .correct: Theme.good
        case .wrong: Theme.bad
        case .open, .other: Theme.card
        }
    }
}
