import QuizCore
import SwiftUI

struct Solution: Equatable {
    let correctAnswer: String
    let explanation: String
    let isCorrect: Bool
    /// Wie viel Prozent aller Spieler richtig lagen, falls bekannt
    var share: Int?
    /// Die Antwort kam erst nach Ablauf der Zeit beim Server an.
    var isLate = false
}

struct KrakeAnswer {
    let text: String
    let isCorrect: Bool
}

/// Eine Frage mit Uhr, Antworten und Lösung. Für das Spiel gegen den Kraken und für Duelle.
struct QuestionPage<Header: View, Extra: View>: View {
    @Environment(GameModel.self) private var model
    @AccessibilityFocusState private var questionFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isInkGone = false
    /// Hält den Platz der Uhr frei, damit nach der Antwort nichts springt.
    @State private var firstCountdown: Countdown?

    let category: QuizCategory
    let position: Int
    var total = 3
    let text: String
    let answers: [String]
    let chosen: String?
    let solution: Solution?
    /// Die bisherigen Antworten dieser Runde, falls bekannt
    var results: [Bool]?
    /// Was der Krake geantwortet hat, nur im Spiel gegen ihn
    var krake: KrakeAnswer?
    let countdown: Countdown?
    var isWaiting = false
    /// Name des Gegners, der Tinte auf diese Frage gespritzt hat
    var inkedBy: String?
    var onReport: (() -> Void)?
    let onAnswer: (String?) -> Void
    let onNext: () -> Void
    @ViewBuilder let header: Header
    /// Steht unter der Erklärung
    @ViewBuilder let extra: Extra

    var body: some View {
        ScrollViewReader { reader in page(reader) }
    }

    private func page(_ reader: ScrollViewProxy) -> some View {
        Page(header: { header }) {
            QuestionProgress(position: position, total: total, results: results)
            questionCard
            // Erst die Uhr, dann das Urteil an derselben Stelle, damit nach der Antwort nichts springt.
            Group {
                if let solution {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { verdict(solution) }
                        VStack(spacing: 8) { verdict(solution) }
                    }
                } else if let shown = countdown ?? firstCountdown {
                    let isRunning = countdown != nil && !isWaiting
                    TimerBar(countdown: shown).opacity(isRunning ? 1 : 0).accessibilityHidden(!isRunning)
                }
            }
            .frame(minHeight: 40)
            VStack(spacing: 8) {
                ForEach(Array(answers.enumerated()), id: \.element) { index, answer in
                    AnswerButton(text: answer, state: state(of: answer), scores: answer == chosen && solution?.isCorrect == true) { onAnswer(answer) }
                        .disabled(solution != nil || isWaiting || isInked)
                        .accessibilityIdentifier("antwort-\(index)")
                        .riseIn(index)
                }
            }
            .opacity(isInked ? 0 : 1)
            .accessibilityHidden(isInked)
            .overlay {
                if isInked, let inkedBy { InkView(name: inkedBy).transition(.opacity) }
            }
            if let solution {
                VStack(spacing: 8) {
                    Text(solution.explanation).multilineTextAlignment(.center)
                    if let share = solution.share {
                        Text(share < 40 ? "Nur \(share) % wussten das." : "\(share) % wussten das.").font(.subheadline.bold())
                    }
                }
                .padding(.vertical, 6)
                .accessibilityElement(children: .combine)
                .id(Self.solutionID)
                extra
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
        .task(id: Clock(countdown: countdown, isStopped: isWaiting, isSolved: solution != nil)) { await watchClock() }
        .task { await waitForInk() }
        .task(id: solution != nil) {
            // Auf kleinen iPhones läge die Erklärung sonst unter dem Rand.
            guard solution != nil else { return }
            try? await Task.sleep(for: .milliseconds(150))
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { reader.scrollTo(Self.solutionID, anchor: .bottom) }
        }
        .onAppear {
            questionFocused = true
            if isInked { model.play(.tinte) }
            firstCountdown = countdown
            if isInked, let inkedBy {
                AccessibilityNotification.Announcement(String(localized: "Tinte von \(inkedBy)! Die Antworten erscheinen gleich.")).post()
            }
        }
        .sensoryFeedback(trigger: solution) { _, solution in
            guard let solution, model.isHapticOn else { return nil }
            return solution.isCorrect ? .success : .error
        }
    }

    @ViewBuilder private func verdict(_ solution: Solution) -> some View {
        Text(headline(solution))
            .font(.title3.bold())
            .foregroundStyle(solution.isCorrect ? Theme.good : Theme.bad)
        if let krake {
            Spacer(minLength: 0)
            HStack(spacing: 8) {
                KrakeView(mood: krake.isCorrect ? .happy : .sad).frame(width: 42, height: 36)
                Text("Krake").font(.headline)
                Mark(isCorrect: krake.isCorrect).font(.title2)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(krake.isCorrect
                ? Text("\(String(localized: "Krake")): \(krake.text), richtig")
                : Text("\(String(localized: "Krake")): \(krake.text), falsch"))
        }
    }

    private static var solutionID: String { "loesung" }

    /// Die Frage mit dem Bild ihrer Kategorie, das oben übersteht
    private var questionCard: some View {
        VStack(spacing: 8) {
            Text(category.title).font(.subheadline.bold()).accessibilityHidden(true)
            Text(text)
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityFocused($questionFocused)
                .accessibilityLabel("Frage \(position + 1) von \(total). \(text)")
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.top, 38)
        .padding(.bottom, 16)
        .background {
            LinearGradient(colors: [category.color.opacity(0.25), .clear], startPoint: .top, endPoint: .center)
                .clipShape(.rect(cornerRadius: 24))
        }
        .card(24)
        .overlay(alignment: .top) {
            Image(decorative: category.imageName).resizable().scaledToFit().frame(height: 64).offset(y: -30)
        }
        .padding(.top, 26)
    }

    private var isInked: Bool { inkedBy != nil && !isInkGone && solution == nil }

    /// Die Tinte verdeckt die ersten 5 Sekunden der Bedenkzeit.
    private func waitForInk() async {
        guard inkedBy != nil, let countdown else { return }
        let rest = countdown.remaining(at: .now) - (countdown.total - 5)
        if rest > 0 { try? await Task.sleep(for: .seconds(rest)) }
        withAnimation(.easeOut(duration: 0.4)) { isInkGone = true }
    }

    private struct Clock: Equatable { let countdown: Countdown?; let isStopped: Bool; let isSolved: Bool }

    private func headline(_ solution: Solution) -> LocalizedStringKey {
        if chosen == nil || solution.isLate { return "Zeit abgelaufen" }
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
        guard let countdown, countdown.isRunning, !isWaiting else { return }
        var announced: Set<Int> = []
        while !Task.isCancelled {
            let remaining = countdown.remaining(at: .now)
            if remaining <= 0 {
                onAnswer(nil)
                return
            }
            let seconds = Int(remaining.rounded(.up))
            if [10, 5].contains(seconds), announced.insert(seconds).inserted {
                AccessibilityNotification.Announcement(String(localized: "Noch \(seconds) Sekunden")).post()
            }
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    private func announcement(_ solution: Solution) -> String {
        if chosen == nil || solution.isLate { return String(localized: "Zeit abgelaufen. Richtig ist \(solution.correctAnswer).") }
        return solution.isCorrect
            ? String(localized: "Richtig!")
            : String(localized: "Leider falsch. Richtig ist \(solution.correctAnswer).")
    }
}

/// Tintenfleck über den Antworten, mit ausgefranstem Rand und Spritzern.
private struct InkView: View {
    let name: String
    private let ink = Color(red: 0.07, green: 0.04, blue: 0.15)
    private let shine = Color(red: 0.24, green: 0.17, blue: 0.41)

    var body: some View {
        Canvas { context, size in
            func drop(_ x: Double, _ y: Double, _ radius: Double, _ color: Color) {
                let area = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: area), with: .color(color))
            }
            /// Drückt den Kreis zu einem abgerundeten Rechteck auseinander.
            func squared(_ value: Double) -> Double {
                let stretched = pow(abs(value), 0.45)
                return value < 0 ? -stretched : stretched
            }
            let width = Double(size.width), height = Double(size.height)
            let core = CGRect(origin: .zero, size: size).insetBy(dx: 26, dy: 26)
            context.fill(Path(roundedRect: core, cornerRadius: 40), with: .color(ink))
            for index in 0..<30 {
                let seed = Double(index)
                let angle = seed / 30 * 2 * Double.pi
                let x: Double = width / 2 + squared(cos(angle)) * (width / 2 - 33)
                let y: Double = height / 2 + squared(sin(angle)) * (height / 2 - 33)
                drop(x, y, 12 + (seed * 7.3).truncatingRemainder(dividingBy: 20), ink)
            }
            for index in 0..<9 {
                let seed = Double(index)
                let x = width * (seed * 0.618).truncatingRemainder(dividingBy: 1)
                drop(x, index.isMultiple(of: 2) ? height - 6 : 6, 2 + (seed * 1.7).truncatingRemainder(dividingBy: 4), ink)
            }
            drop(width * 0.2, height * 0.2, 16, shine)
            drop(width * 0.29, height * 0.13, 6, shine)
            drop(width * 0.8, height * 0.82, 10, shine)
        }
        .padding(-18)
        .overlay {
            Label("Tinte von \(name)!", systemImage: "drop.fill")
                .font(.title2.bold())
                .multilineTextAlignment(.center)
                .padding()
        }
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
                    .scaleEffect(y: 3)
                    .frame(height: 12)
                    .clipShape(.capsule)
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
    /// Diese Antwort hat gerade einen Punkt gebracht.
    var scores = false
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
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, minHeight: 56)
            .raised(background, edge: edge)
            .overlay(alignment: .topTrailing) { if scores { PlusOne() } }
            .contentShape(.rect)
        }
        .buttonStyle(CardButtonLook())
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
        case .chosen: Theme.raised.mix(with: .white, by: 0.25)
        case .open: Theme.raised
        case .other: Theme.card
        }
    }

    private var edge: Color {
        switch state {
        case .correct, .wrong: background.mix(with: Theme.deep, by: 0.45)
        case .open, .chosen, .other: Theme.raisedEdge
        }
    }
}

/// Steigt von der richtigen Antwort auf und verschwindet.
private struct PlusOne: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isGone = false

    var body: some View {
        Text(verbatim: "+1")
            .font(.title.weight(.black))
            .foregroundStyle(Theme.good)
            .shadow(color: Theme.deep, radius: 3)
            .offset(x: -16, y: isGone ? -70 : -10)
            .opacity(isGone || reduceMotion ? 0 : 1)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .onAppear { withAnimation(.easeOut(duration: 0.9)) { isGone = true } }
    }
}
