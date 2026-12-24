import QuizCore
import SwiftUI

struct Solution: Equatable {
    let correctAnswer: String
    let explanation: String
    let isCorrect: Bool
}

/// Eine Frage mit Uhr, Antworten und Lösung. Für das Spiel gegen den Kraken und für Duelle.
struct QuestionPage<Header: View>: View {
    @Environment(GameModel.self) private var model
    @AccessibilityFocusState private var questionFocused: Bool

    let category: QuizCategory
    let position: Int
    let text: String
    let answers: [String]
    let chosen: String?
    let solution: Solution?
    let countdown: Countdown?
    var isWaiting = false
    var onReport: (() -> Void)?
    let onTick: () -> Void
    let onAnswer: (String?) -> Void
    let onNext: () -> Void
    @ViewBuilder let header: Header

    var body: some View {
        Page {
            header
            CategoryLabel(category: category)
                .font(.headline)
                .foregroundStyle(category.color)
            if solution == nil, let countdown { TimerBar(countdown: countdown) }
            Text(text)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 8)
                .accessibilityFocused($questionFocused)
                .accessibilityLabel("Frage \(position + 1) von 3. \(text)")
            ForEach(Array(answers.enumerated()), id: \.element) { index, answer in
                AnswerButton(text: answer, state: state(of: answer)) { onAnswer(answer) }
                    .disabled(solution != nil || isWaiting)
                    .accessibilityIdentifier("antwort-\(index)")
                    .riseIn(index)
            }
            if let solution {
                VStack(spacing: 8) {
                    Text(headline(solution)).font(.title3.bold())
                    Text(solution.explanation).multilineTextAlignment(.center)
                }
                .padding(.top, 4)
                .accessibilityElement(children: .combine)
                if let onReport {
                    Button("Frage melden", systemImage: "flag", action: onReport)
                        .font(.subheadline)
                        .frame(minHeight: 44)
                }
            }
        } footer: {
            if solution != nil {
                Button("Weiter", action: onNext).buttonStyle(MainButtonStyle())
            }
        }
        .task(id: Clock(countdown: countdown, isSolved: solution != nil)) { await watchClock() }
        .onAppear { questionFocused = true }
        .sensoryFeedback(trigger: solution) { _, solution in
            guard let solution, model.isHapticOn else { return nil }
            return solution.isCorrect ? .success : .error
        }
    }

    private struct Clock: Equatable { let countdown: Countdown?; let isSolved: Bool }

    private func headline(_ solution: Solution) -> LocalizedStringKey {
        if chosen == nil { return "Zeit abgelaufen" }
        return solution.isCorrect ? "Richtig!" : "Leider falsch"
    }

    private func state(of answer: String) -> AnswerButton.State {
        guard let solution else { return answer == chosen ? .chosen : .open }
        if answer == solution.correctAnswer { return .correct }
        return answer == chosen ? .wrong : .other
    }

    /// Beendet die Frage bei Zeitablauf und sagt die Restzeit für VoiceOver an.
    private func watchClock() async {
        if let solution {
            AccessibilityNotification.Announcement(announcement(solution)).post()
            return
        }
        guard let countdown, countdown.isRunning else { return }
        var announced: Set<Int> = []
        while !Task.isCancelled {
            let remaining = countdown.remaining(at: .now)
            if remaining <= 0 {
                onAnswer(nil)
                return
            }
            let seconds = Int(remaining.rounded(.up))
            if [10, 5, 4, 3, 2, 1].contains(seconds), announced.insert(seconds).inserted {
                if seconds <= 5 { onTick() }
                if seconds >= 5 {
                    AccessibilityNotification.Announcement(String(localized: "Noch \(seconds) Sekunden")).post()
                }
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func announcement(_ solution: Solution) -> String {
        if chosen == nil { return String(localized: "Zeit abgelaufen. Richtig ist \(solution.correctAnswer).") }
        return solution.isCorrect
            ? String(localized: "Richtig!")
            : String(localized: "Leider falsch. Richtig ist \(solution.correctAnswer).")
    }
}

private struct TimerBar: View {
    let countdown: Countdown

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.2)) { context in
            let remaining = countdown.remaining(at: context.date)
            let seconds = Int(remaining.rounded(.up))
            HStack(spacing: 12) {
                ProgressView(value: min(remaining, countdown.total), total: countdown.total)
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

struct AnswerButton: View {
    enum State { case open, chosen, correct, wrong, other }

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
        case .open, .chosen, .other: nil
        }
    }

    private var symbol: String? {
        switch state {
        case .correct: "checkmark.circle.fill"
        case .wrong: "xmark.circle.fill"
        case .open, .chosen, .other: nil
        }
    }

    private var foreground: Color { state == .correct || state == .wrong ? Theme.deep : .white }

    private var background: Color {
        switch state {
        case .correct: Theme.good
        case .wrong: Theme.bad
        case .chosen: .white.opacity(0.25)
        case .open, .other: Theme.card
        }
    }
}
