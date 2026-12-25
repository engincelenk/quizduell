import QuizCore
import SwiftUI

/// Familienrunde: mehrere Spieler reichen ein iPhone herum.
struct FamilyView: View {
    @Environment(GameModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var players = FamilyView.savedPlayers()
    @State private var game: FamilyGame?
    @State private var countdown: Countdown?

    private static let key = "familie"

    var body: some View {
        Group {
            if let game {
                switch game.phase {
                case .handover: handover(game)
                case .question, .solution: question(game).id(game.question.id)
                case .finished: result(game)
                }
            } else {
                setup
            }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active, game?.phase == .question { countdown?.resume(at: .now) } else { countdown?.pause(at: .now) }
        }
    }

    // MARK: Spieler

    private static func savedPlayers() -> [FamilyGame.Player] {
        UserDefaults.standard.data(forKey: key).flatMap { try? JSONDecoder().decode([FamilyGame.Player].self, from: $0) }
            ?? [FamilyGame.Player(), FamilyGame.Player()]
    }

    private var setup: some View {
        Page {
            BackHeader(title: "Familienrunde") { model.showHome() }
            Text("Reicht das iPhone herum. Jeder bekommt fünf eigene Fragen, Kinder nur leichte.")
                .frame(maxWidth: .infinity, alignment: .leading)
            LandPicker()
            ForEach($players) { $player in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        TextField("Name", text: $player.name, prompt: Text(name(player)).foregroundStyle(.white.opacity(0.6)))
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .fieldStyle()
                        if players.count > FamilyGame.playerCount.lowerBound {
                            Button("Spieler entfernen", systemImage: "minus.circle.fill") {
                                model.play(.zurueck)
                                players.removeAll { $0.id == player.id }
                            }
                                .labelStyle(.iconOnly)
                                .font(.title2)
                                .frame(width: 44, height: 44)
                        }
                    }
                    Toggle("Kind, bekommt leichte Fragen", isOn: $player.isChild)
                        .font(.subheadline)
                        .onChange(of: player.isChild) { model.play(.auswahl) }
                }
                .padding(16)
                .background(Theme.card, in: .rect(cornerRadius: 20))
            }
            if players.count < FamilyGame.playerCount.upperBound {
                Button("Spieler hinzufügen", systemImage: "plus.circle.fill") {
                    model.play(.tippen)
                    players.append(FamilyGame.Player())
                }
                    .font(.headline)
                    .frame(minHeight: 44)
            }
        } footer: {
            Button("Los geht’s") { start() }
                .buttonStyle(MainButtonStyle())
                .accessibilityIdentifier("familie-los")
        }
        .scrollDismissesKeyboard(.interactively)
    }

    private func name(_ player: FamilyGame.Player) -> String {
        let name = player.name.trimmingCharacters(in: .whitespaces)
        guard name.isEmpty else { return String(name.prefix(20)) }
        return String(localized: "Spieler \((players.firstIndex { $0.id == player.id } ?? 0) + 1)")
    }

    private func start() {
        UserDefaults.standard.set(try? JSONEncoder().encode(players), forKey: Self.key)
        game = model.familyGame(players)
        model.play(.los)
    }

    // MARK: Spiel

    private func leave() {
        model.play(.zurueck)
        game = nil
        countdown = nil
    }

    private func header(_ game: FamilyGame) -> some View {
        HStack {
            Button("Familienrunde verlassen", systemImage: "xmark", action: leave)
                .labelStyle(.iconOnly)
                .font(.title3.bold())
                .frame(width: 44, height: 44)
            Spacer()
            Text("Runde \(game.round) von \(FamilyGame.questionsPerPlayer)").font(.headline)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private func handover(_ game: FamilyGame) -> some View {
        Page {
            header(game)
            KrakeView(mood: .neutral).frame(height: 190)
            Text("\(name(game.player)) ist dran")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            if game.round > 1 { ScoreList(game: game, name: name) }
        } footer: {
            Button("Ich bin bereit") {
                self.game?.begin()
                countdown = (game.player.isChild && model.timeMode == .normal ? TimeMode.mehrZeit : model.timeMode).seconds.map { Countdown(total: $0) }
                countdown?.resume(at: .now)
                model.markSeen([game.question.id])
            }
            .buttonStyle(MainButtonStyle())
            .accessibilityIdentifier("bereit")
        }
    }

    private func question(_ game: FamilyGame) -> some View {
        QuestionPage(
            category: game.question.category,
            position: game.round - 1,
            total: FamilyGame.questionsPerPlayer,
            text: game.question.text,
            answers: game.answers,
            chosen: game.answer,
            solution: game.phase == .solution
                ? Solution(correctAnswer: game.question.correctAnswer, explanation: game.question.explanation, isCorrect: game.isCorrect)
                : nil,
            countdown: countdown,
            onTick: { model.tick() },
            onAnswer: { answer in
                guard self.game?.submit(answer) == true else { return }
                countdown = nil
                model.play(answer == nil ? .zeitUm : self.game?.isCorrect == true ? .richtig : .falsch)
            },
            onNext: {
                self.game?.advance()
                model.play(self.game?.phase == .finished ? .sieg : .dran)
            }
        ) {
            header(game)
            Text(verbatim: name(game.player)).font(.title3.bold())
        } extra: { ReportQuestionButton(question: game.question) }
    }

    private func result(_ game: FamilyGame) -> some View {
        Page {
            KrakeView(mood: .happy).frame(height: 200)
            Text(game.winners.count == 1 ? "\(name(game.winners[0])) gewinnt!" : "Gleichstand: \(game.winners.map(name).formatted(.list(type: .and)))")
                .font(.largeTitle.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            ScoreList(game: game, name: name)
        } footer: {
            Button("Noch eine Runde") { start() }.buttonStyle(MainButtonStyle())
            Button("Zum Start") {
                leave()
                model.showHome()
            }
            .buttonStyle(MainButtonStyle(prominent: false))
        }
        .overlay { ConfettiView() }
    }
}

private struct ScoreList: View {
    let game: FamilyGame
    let name: (FamilyGame.Player) -> String

    var body: some View {
        VStack(spacing: 12) {
            ForEach(game.ranking) { player in
                HStack {
                    Text(verbatim: name(player)).font(.title3)
                    Spacer()
                    Text(game.score(of: player), format: .number).font(.title3.bold()).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .background(Theme.card, in: .rect(cornerRadius: 20))
    }
}
