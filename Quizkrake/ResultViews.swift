import QuizCore
import SwiftUI

struct RoundResultView: View {
    @Environment(GameModel.self) private var model
    @AccessibilityFocusState private var headlineFocused: Bool
    let game: SoloGame

    var body: some View {
        Page(header: { GameHeader(game: game, showsScore: false) }) {
            if let round = game.rounds.last {
                Text(headline(round))
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityFocused($headlineFocused)
                    .accessibilityLabel("\(headline(round)). In dieser Runde: Du \(round.playerScore), Krake \(round.computerScore)")
                ScoreBoard(mine: game.playerScore, theirs: game.computerScore, opponent: String(localized: "Krake"), mood: mood(round))
                RoundDots(game: game)
                RoundCard(round: round, isRevealing: true)
            }
        } footer: {
            if let hint { Text(hint).font(.subheadline.bold()).multilineTextAlignment(.center) }
            Button(game.rounds.count < SoloGame.roundCount ? "Nächste Runde" : "Zum Ergebnis") { model.advance() }
                .buttonStyle(MainButtonStyle())
        }
        .onAppear { headlineFocused = true }
    }

    private func headline(_ round: SoloGame.Round) -> String {
        if round.playerScore == round.computerScore { return String(localized: "Gleichstand in dieser Runde") }
        return round.playerScore > round.computerScore ? String(localized: "Runde gewonnen!") : String(localized: "Runde an den Kraken")
    }

    private func mood(_ round: SoloGame.Round) -> KrakeView.Mood {
        if round.playerScore == round.computerScore { return .neutral }
        return round.playerScore > round.computerScore ? .sad : .happy
    }

    private var hint: LocalizedStringKey? {
        guard game.rounds.count < SoloGame.roundCount else { return nil }
        switch game.playerScore - game.computerScore {
        case 1...: return "Du liegst vorn!"
        case 0: return "Alles offen!"
        case -1: return "Nur ein Punkt Rückstand!"
        default: return "Hol dir die nächste Runde!"
        }
    }
}

/// Alle Fragen einer Runde: je Zeile eine Frage, daneben Haken oder Kreuz für beide Spieler.
/// Antippen zeigt die Antworten und die Erklärung.
struct RoundCard: View {
    struct Entry: Identifiable {
        struct Answer { let text: String?; let isCorrect: Bool }

        let id: String
        let text: String
        let correctAnswer: String
        var explanation: String?
        let mine: Answer
        /// `nil`, solange der Gegner diese Frage noch nicht gespielt hat
        let theirs: Answer?
    }

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var opened: Set<String> = []

    let category: QuizCategory
    var isHome = false
    let opponent: String
    let entries: [Entry]
    /// Haken und Kreuze springen nacheinander auf.
    var isRevealing = false

    var hasPearl: Bool { entries.count == 3 && entries.allSatisfy(\.mine.isCorrect) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                CategoryLabel(category: category).font(.headline)
                Spacer(minLength: 8)
                if !typeSize.isAccessibilitySize {
                    Group {
                        Text("Du").frame(width: 46)
                        Text(verbatim: opponent).frame(width: 60)
                    }
                    .font(.footnote.bold())
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.center)
                    .accessibilityHidden(true)
                    Color.clear.frame(width: 16, height: 1)
                }
            }
            if hasPearl {
                Label("Ohne Fehler: Diese Perle gehört dir!", systemImage: "star.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(Theme.good)
                    .padding(.top, 6)
            }
            if isHome { Label("Heimspiel-Runde", systemImage: "house.fill").font(.subheadline).padding(.top, 6) }
            ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                if index > 0 { Divider().overlay(.white.opacity(0.2)) }
                row(index, entry)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .card()
    }

    private func row(_ index: Int, _ entry: Entry) -> some View {
        let isOpen = opened.contains(entry.id) || typeSize.isAccessibilitySize
        return Button {
            withAnimation(reduceMotion ? nil : .snappy) { opened.formSymmetricDifference([entry.id]) }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(entry.text).font(.subheadline.weight(.semibold))
                        Text("Richtig: \(entry.correctAnswer)").font(.subheadline).foregroundStyle(.white.opacity(0.85))
                    }
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    if !typeSize.isAccessibilitySize {
                        Mark(isCorrect: entry.mine.isCorrect)
                            .popIn(after: isRevealing ? 0.3 + Double(index) * 0.36 : nil)
                            .frame(width: 46)
                        Mark(isCorrect: entry.theirs?.isCorrect)
                            .popIn(after: isRevealing ? 0.48 + Double(index) * 0.36 : nil)
                            .frame(width: 60)
                        Image(systemName: "chevron.down")
                            .font(.footnote.bold())
                            .foregroundStyle(.white.opacity(0.7))
                            .rotationEffect(.degrees(isOpen ? 180 : 0))
                            .frame(width: 16)
                    }
                }
                .font(.title2)
                if isOpen { details(entry) }
            }
            .padding(.vertical, 8)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(CardButtonLook())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(spoken(entry))
        .accessibilityHint("Zeigt die Erklärung")
        .accessibilityIdentifier("runde-frage-\(index)")
    }

    private func details(_ entry: Entry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            line(Text("Du"), entry.mine)
            if let theirs = entry.theirs { line(Text(verbatim: opponent), theirs) }
            if let explanation = entry.explanation { Text(explanation).padding(.top, 2) }
        }
        .font(.subheadline)
        .multilineTextAlignment(.leading)
    }

    private func line(_ name: Text, _ answer: Entry.Answer) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Mark(isCorrect: answer.isCorrect)
            name.bold()
            if let text = answer.text { Text(text) } else { Text("keine Antwort") }
        }
    }

    /// Ein ganzer Satz je Spieler, damit VoiceOver Name, Antwort und Urteil zusammen liest.
    private func spoken(_ entry: Entry) -> String {
        func sentence(_ name: String, _ answer: Entry.Answer) -> String {
            let text = answer.text ?? String(localized: "keine Antwort")
            return answer.isCorrect ? String(localized: "\(name): \(text), richtig") : String(localized: "\(name): \(text), falsch")
        }
        var parts = [entry.text, String(localized: "Richtig: \(entry.correctAnswer)"), sentence(String(localized: "Du"), entry.mine)]
        if let theirs = entry.theirs { parts.append(sentence(opponent, theirs)) }
        if opened.contains(entry.id), let explanation = entry.explanation { parts.append(explanation) }
        return parts.joined(separator: "\n")
    }
}

extension RoundCard {
    init(round: SoloGame.Round, isRevealing: Bool = false) {
        self.init(category: round.category, opponent: String(localized: "Krake"), entries: round.turns.map { turn in
            Entry(
                id: turn.question.id, text: turn.question.text, correctAnswer: turn.question.correctAnswer,
                explanation: turn.question.explanation,
                mine: .init(text: turn.playerAnswer, isCorrect: turn.playerIsCorrect),
                theirs: .init(text: turn.computerAnswer, isCorrect: turn.computerIsCorrect)
            )
        }, isRevealing: isRevealing)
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

/// Eine Runde in einer Zeile. Antippen zeigt alle Fragen.
struct RoundFold: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false
    let card: RoundCard

    var body: some View {
        VStack(spacing: 8) {
            Button {
                withAnimation(reduceMotion ? nil : .snappy) { isOpen.toggle() }
            } label: {
                HStack(spacing: 10) {
                    CategoryLabel(category: card.category).font(.headline).multilineTextAlignment(.leading)
                    if card.hasPearl {
                        Pearl(category: card.category).frame(width: 22, height: 22).accessibilityLabel("Perle")
                    }
                    Spacer(minLength: 0)
                    ScoreLabel(
                        mine: card.entries.filter(\.mine.isCorrect).count,
                        theirs: card.entries.filter { $0.theirs?.isCorrect == true }.count,
                        opponent: card.opponent
                    )
                    .font(.title3.bold())
                    Image(systemName: "chevron.down")
                        .font(.footnote.bold())
                        .rotationEffect(.degrees(isOpen ? 180 : 0))
                        .accessibilityHidden(true)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .frame(minHeight: 52)
                .card()
                .contentShape(.rect)
            }
            .buttonStyle(CardButtonLook())
            .accessibilityHint("Zeigt alle Fragen der Runde")
            if isOpen { card }
        }
    }
}

struct ResultView: View {
    @Environment(GameModel.self) private var model
    @Environment(Store.self) private var store
    let game: SoloGame

    var body: some View {
        Page {
            Text(headline)
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            ScoreBoard(
                mine: game.playerScore, theirs: game.computerScore, opponent: String(localized: "Krake"),
                mood: game.outcome == .win ? .sad : game.outcome == .loss ? .happy : .neutral
            )
            ForEach(game.rounds, id: \.category) { RoundFold(card: RoundCard(round: $0)) }
        } footer: {
            Button("Revanche") { store.playKraken { model.startGame() } }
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
