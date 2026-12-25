import QuizCore
import SwiftUI

/// Spielstand in einer Zeile. Einzelne Felder statt eines Textes, damit er auch von rechts nach links stimmt.
struct ScoreLabel: View {
    let mine: Int
    let theirs: Int
    let opponent: String

    var body: some View {
        HStack(spacing: 5) {
            Text(mine, format: .number).contentTransition(.numericText())
            Text(verbatim: ":")
            Text(theirs, format: .number).contentTransition(.numericText())
        }
        .monospacedDigit()
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Du \(mine), \(opponent) \(theirs)")
    }
}

/// Punktetafel: Du gegen den Kraken oder einen Menschen.
struct ScoreBoard: View {
    let mine: Int
    let theirs: Int
    let opponent: String
    /// Gesetzt, wenn der Gegner der Krake ist
    var mood: KrakeView.Mood?

    var body: some View {
        HStack(spacing: 8) {
            player(Text("Du")) { portrait(.cyan) }
            VStack(spacing: 0) {
                Text("Gesamtstand").font(.footnote).foregroundStyle(.white.opacity(0.8))
                ScoreLabel(mine: mine, theirs: theirs, opponent: opponent)
                    .font(.system(size: 50, weight: .black))
            }
            .layoutPriority(1)
            player(Text(verbatim: opponent)) {
                if let mood { KrakeView(mood: mood) } else { portrait(Theme.coral) }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Du \(mine), \(opponent) \(theirs)")
    }

    private func player<Picture: View>(_ name: Text, @ViewBuilder picture: () -> Picture) -> some View {
        VStack(spacing: 4) {
            picture().frame(height: 72)
            name.font(.headline).lineLimit(2).minimumScaleFactor(0.7).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private func portrait(_ color: Color) -> some View {
        Image(systemName: "person.crop.circle.fill")
            .resizable()
            .scaledToFit()
            .symbolRenderingMode(.palette)
            .foregroundStyle(.white, Theme.raised)
            .overlay { Circle().strokeBorder(color, lineWidth: 2) }
            .frame(width: 64, height: 64)
    }
}

/// Die fünf Runden als Reihe: gespielte mit Ergebnis, offene mit Nummer.
struct RoundDots: View {
    let game: SoloGame

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<SoloGame.roundCount, id: \.self) { index in
                if index < game.rounds.count {
                    let round = game.rounds[index]
                    ScoreLabel(mine: round.playerScore, theirs: round.computerScore, opponent: "")
                        .foregroundStyle(Theme.deep)
                        .frame(width: 48, height: 26)
                        .background(color(round), in: .capsule)
                } else {
                    Text(index + 1, format: .number)
                        .foregroundStyle(.white.opacity(0.8))
                        .frame(width: 48, height: 26)
                        .overlay { Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1.5) }
                }
            }
        }
        .font(.footnote.bold())
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .accessibilityHidden(true)
    }

    private func color(_ round: SoloGame.Round) -> Color {
        if round.playerScore == round.computerScore { return .white.opacity(0.85) }
        return round.playerScore > round.computerScore ? Theme.good : Theme.bad
    }
}

/// Richtig, falsch oder noch offen. Gefüllt gegen Umriss, damit es auch ohne Farbe klar ist.
struct Mark: View {
    let isCorrect: Bool?

    var body: some View {
        Image(systemName: isCorrect == true ? "checkmark.circle.fill" : isCorrect == false ? "xmark.circle" : "circle.dotted")
            .foregroundStyle(isCorrect == true ? Theme.good : isCorrect == false ? Theme.bad : .white.opacity(0.6))
            .accessibilityHidden(true)
    }
}

/// „Frage 2 von 3“ mit den bisherigen Ergebnissen. VoiceOver hört das schon bei der Frage.
struct QuestionProgress: View {
    let position: Int
    let total: Int
    /// `nil`, wenn die Ergebnisse nicht bekannt sind
    let results: [Bool]?

    var body: some View {
        HStack(spacing: 6) {
            Text("Frage \(position + 1) von \(total)").padding(.trailing, 4)
            if let results {
                ForEach(0..<total, id: \.self) { index in
                    if index < results.count {
                        Mark(isCorrect: results[index])
                    } else {
                        Image(systemName: "circle").foregroundStyle(.white.opacity(index == position ? 0.9 : 0.4))
                    }
                }
            }
        }
        .font(.subheadline.bold())
        .accessibilityHidden(true)
    }
}
