import QuizCore
import SwiftUI

struct HomeView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(GameModel.self) private var model
    @Environment(AccountModel.self) private var account
    @Environment(DuelModel.self) private var duels
    @Environment(QuestionReports.self) private var reports

    var body: some View {
        Page {
            HStack {
                Spacer()
                Button("Einstellungen", systemImage: "gearshape.fill") { model.showSettings() }
                .labelStyle(.iconOnly)
                .font(.title3)
                .frame(width: 44, height: 44)
            }
            ForEach(reports.answered) { ReportAnswerCard(report: $0) }
            Text("Quizkrake")
                .font(.system(.largeTitle, weight: .heavy))
                .accessibilityAddTraits(.isHeader)
            KrakeView(mood: .happy)
                .frame(height: typeSize.isAccessibilitySize ? 120 : 190)
            Text(model.stats.pearlCount == 0
                 ? "Acht Arme, tausende Fragen. Bist du schlauer als der Krake?"
                 : "Du hast \(model.stats.pearlCount) von \(QuizCategory.allCases.count) Perlen gesammelt.")
                .font(.title3)
                .multilineTextAlignment(.center)
            if account.status != .unavailable { DailyCard() }
            HomeCard(title: "Familienrunde", symbol: "person.3.fill") {
                Text("Zu mehreren an einem iPhone")
            } action: { model.showFamily() }
            .accessibilityIdentifier("familienrunde")
            Label("Ohne Werbung. Ohne Abo.", systemImage: "nosign")
                .font(.headline)
                .foregroundStyle(Theme.good)
        } footer: {
            if model.hasOpenGame {
                Button("Weiterspielen") { model.continueGame() }
                    .buttonStyle(MainButtonStyle())
            }
            Button("Neues Spiel gegen Computer") { model.showSetup() }
                        .accessibilityIdentifier("neues-spiel")
                .buttonStyle(MainButtonStyle(prominent: !model.hasOpenGame))
            if account.status != .unavailable {
                Button { model.showDuels() } label: {
                    if duels.myTurnCount > 0 {
                        Text("Duelle gegen Menschen (\(duels.myTurnCount))")
                            .accessibilityLabel("Duelle gegen Menschen, \(duels.myTurnCount) warten auf dich")
                    } else {
                        Text("Duelle gegen Menschen")
                    }
                }
                .buttonStyle(MainButtonStyle(prominent: false))
            }
            HStack(spacing: 12) {
                Button("Statistik") { model.showStats() }
                if account.status != .unavailable { Button("Mein Konto") { model.showAccount() } }
            }
            .buttonStyle(MainButtonStyle(prominent: false))
        }
        .task {
            await account.refresh()
            await duels.reload()
            await reports.refresh()
        }
    }
}

struct SetupView: View {
    @Environment(GameModel.self) private var model

    var body: some View {
        Page {
            BackHeader(title: "Neues Spiel") { model.showHome() }
            LandPicker()
            ChoiceSection(title: "Wie stark ist der Krake?", options: OpponentLevel.allCases, selection: model.level) {
                Text($0.title)
            } select: { model.level = $0 }
            ChoiceSection(title: "Zeit pro Frage", options: TimeMode.allCases, selection: model.timeMode) {
                Text($0.title)
            } select: { model.timeMode = $0 }
            FavoritePicker()
            if model.hasOpenGame {
                Label("Dein offenes Spiel wird dabei verworfen.", systemImage: "exclamationmark.triangle.fill")
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        } footer: {
            Button("Los geht’s") { model.startGame() }
                .accessibilityIdentifier("los")
                .buttonStyle(MainButtonStyle())
        }
    }
}

/// Lieblingsgebiete zum Antippen, beliebig viele.
struct FavoritePicker: View {
    @Environment(GameModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Deine Lieblingsgebiete").font(.headline).accessibilityAddTraits(.isHeader)
            Text("Sie stehen zuerst zur Wahl, auch in Duellen. Ohne Auswahl kommt alles gemischt.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                ForEach(QuizCategory.allCases) { category in
                    let isSelected = model.favorites.contains(category)
                    Button { model.favorites.formSymmetricDifference([category]) } label: {
                        CategoryLabel(category: category)
                            .font(.subheadline.bold())
                            .padding(10)
                            .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                            .background(isSelected ? category.color.opacity(0.3) : Theme.card, in: .rect(cornerRadius: 14))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14).stroke(isSelected ? category.color : .clear, lineWidth: 2)
                            }
                            .contentShape(.rect)
                    }
                    .buttonStyle(CardButtonStyle(sound: .auswahl))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct ChoiceSection<Option: Identifiable & Equatable, Label: View>: View {
    let title: LocalizedStringKey
    let options: [Option]
    let selection: Option
    @ViewBuilder let label: (Option) -> Label
    let select: (Option) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            ForEach(options) { option in
                let isSelected = option == selection
                Button { select(option) } label: {
                    HStack {
                        label(option).font(.title3)
                        Spacer()
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(isSelected ? Theme.coral : .white.opacity(0.6))
                    }
                    .padding(16)
                    .frame(minHeight: 56)
                    .background(Theme.card, in: .rect(cornerRadius: 16))
                    .overlay {
                        RoundedRectangle(cornerRadius: 16).stroke(isSelected ? Theme.coral : .clear, lineWidth: 2)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(CardButtonStyle(sound: .auswahl))
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

struct StatsView: View {
    @Environment(GameModel.self) private var model

    var body: some View {
        Page {
            BackHeader(title: "Statistik") { model.showHome() }
            PearlCollection(stats: model.stats)
            CulturePass(stats: model.stats)
            if model.stats.games == 0 {
                KrakeView().frame(height: 200)
                Text("Nach dem ersten Spiel siehst du hier deine Stärken.")
                    .font(.title3)
                    .multilineTextAlignment(.center)
            } else {
                ViewThatFits {
                    HStack(spacing: 12) { totals }
                    VStack(spacing: 12) { totals }
                }
                ForEach(QuizCategory.allCases) { category in
                    CategoryStat(category: category, tally: model.stats.tally(for: category))
                }
            }
        } footer: { EmptyView() }
    }

    @ViewBuilder private var totals: some View {
        total("Siege", model.stats.wins)
        total("Remis", model.stats.draws)
        total("Verloren", model.stats.losses)
    }

    private func total(_ title: LocalizedStringKey, _ value: Int) -> some View {
        VStack {
            Text(value, format: .number).font(.title.bold())
            Text(title)
        }
        .frame(maxWidth: .infinity)
        .padding(12)
        .background(Theme.card, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}

/// Je Kategorie eine Perle.
private struct PearlCollection: View {
    let stats: PlayerStats

    private var isComplete: Bool { stats.pearlCount == QuizCategory.allCases.count }

    var body: some View {
        VStack(spacing: 14) {
            Text(isComplete ? "Du bist Krakenmeister!" : "\(stats.pearlCount) von \(QuizCategory.allCases.count) Perlen gesammelt")
                .font(.title3.bold())
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                ForEach(QuizCategory.allCases) { category in
                    let isMine = stats.hasPearl(category)
                    Image(decorative: category.imageName)
                        .resizable()
                        .scaledToFit()
                        .padding(8)
                        .saturation(isMine ? 1 : 0)
                        .opacity(isMine ? 1 : 0.35)
                        .background(isMine ? category.color.opacity(0.35) : Theme.card, in: .circle)
                        .overlay { Circle().stroke(isMine ? category.color : .clear, lineWidth: 3) }
                        .accessibilityElement()
                        .accessibilityLabel(Text(category.title))
                        .accessibilityValue(isMine ? "gesammelt" : "fehlt noch")
                }
            }
            Text("Beantworte alle 3 Fragen einer Runde richtig, dann gehört dir die Perle dieser Kategorie.")
                .font(.subheadline)
                .multilineTextAlignment(.center)
        }
        .padding(16)
        .background(Theme.card, in: .rect(cornerRadius: 20))
    }
}

private struct CategoryStat: View {
    let category: QuizCategory
    let tally: PlayerStats.Tally

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                CategoryLabel(category: category)
                Spacer()
                if let share = tally.share {
                    Text(share, format: .percent.precision(.fractionLength(0))).bold()
                } else {
                    Text("Noch nichts")
                }
            }
            ProgressView(value: tally.share ?? 0)
                .tint(category.color)
                .accessibilityHidden(true)
        }
        .padding(14)
        .background(Theme.card, in: .rect(cornerRadius: 16))
        .accessibilityElement(children: .combine)
    }
}
