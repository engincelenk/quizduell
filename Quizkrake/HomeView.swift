import QuizCore
import SwiftUI

struct HomeView: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(GameModel.self) private var model
    @Environment(AccountModel.self) private var account
    @Environment(DuelModel.self) private var duels
    @Environment(QuestionReports.self) private var reports

    var body: some View {
        Page(header: { header }) {
            ForEach(reports.answered) { ReportAnswerCard(report: $0) }
            KrakeView(mood: .happy)
                .frame(height: typeSize.isAccessibilitySize ? 120 : 160)
            pearls
            if account.status != .unavailable { DailyCard() }
            if typeSize.isAccessibilitySize {
                tiles
            } else {
                HStack(spacing: 12) { tiles }.fixedSize(horizontal: false, vertical: true)
            }
            Label("Ohne Werbung. Ohne Abo.", systemImage: "nosign")
                .font(.subheadline.bold())
                .foregroundStyle(Theme.good)
        } footer: {
            if model.hasOpenGame {
                Button("Weiterspielen") { model.continueGame() }
                    .buttonStyle(MainButtonStyle())
                Button("Neues Spiel") { model.showSetup() }
                    .accessibilityIdentifier("neues-spiel")
                    .buttonStyle(MainButtonStyle(prominent: false))
            } else {
                Button("Spielen") { model.showSetup() }
                    .accessibilityIdentifier("neues-spiel")
                    .buttonStyle(MainButtonStyle())
            }
        }
        .task {
            await account.refresh()
            await duels.reload()
            await reports.refresh()
        }
    }

    private var header: some View {
        HStack {
            Button("Einstellungen", systemImage: "gearshape.fill") { model.showSettings() }
                .frame(width: 44, height: 44)
            Spacer()
            Text("Quizkrake")
                .font(.title.weight(.black))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if account.status == .unavailable {
                Color.clear.frame(width: 44, height: 44)
            } else {
                Button("Mein Konto", systemImage: "person.crop.circle.fill") { model.showAccount() }
                    .frame(width: 44, height: 44)
            }
        }
        .labelStyle(.iconOnly)
        .font(.title2)
        .tint(.white)
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    /// Alle Perlen auf einen Blick. Antippen führt zur Statistik.
    private var pearls: some View {
        Button { model.showStats() } label: {
            VStack(spacing: 8) {
                HStack(spacing: 5) {
                    ForEach(QuizCategory.allCases) { Pearl(category: $0, isMine: model.stats.hasPearl($0)).frame(maxWidth: 22) }
                }
                Text(model.stats.pearlCount == 0
                     ? "Acht Arme, tausende Fragen. Bist du schlauer als der Krake?"
                     : "Du hast \(model.stats.pearlCount) von \(QuizCategory.allCases.count) Perlen gesammelt.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                Label("Statistik", systemImage: "chart.bar.fill").font(.subheadline.bold())
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(CardButtonStyle())
        .accessibilityLabel("Statistik")
        .accessibilityValue("\(model.stats.pearlCount) von \(QuizCategory.allCases.count) Perlen gesammelt")
    }

    @ViewBuilder private var tiles: some View {
        if account.status != .unavailable {
            HomeTile(title: "Duelle", note: "Gegen Menschen", image: "kategorie-sport", badge: duels.myTurnCount) { model.showDuels() }
                .accessibilityLabel(duels.myTurnCount > 0
                    ? "Duelle gegen Menschen, \(duels.myTurnCount) warten auf dich"
                    : "Duelle gegen Menschen")
        }
        HomeTile(title: "Familienrunde", note: "Zu mehreren an einem iPhone", image: "kategorie-technik") { model.showFamily() }
            .accessibilityIdentifier("familienrunde")
    }
}

/// Kachel auf der Startseite
private struct HomeTile: View {
    let title: LocalizedStringKey
    let note: LocalizedStringKey
    let image: String
    var badge = 0
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .top) {
                    Image(decorative: image).resizable().scaledToFit().frame(height: 48)
                    Spacer(minLength: 0)
                    if badge > 0 {
                        Text(badge, format: .number)
                            .font(.headline)
                            .foregroundStyle(Theme.deep)
                            .frame(minWidth: 28, minHeight: 28)
                            .background(Theme.coral, in: .capsule)
                    }
                }
                Text(title).font(.headline).minimumScaleFactor(0.8)
                Text(note).font(.footnote).foregroundStyle(.white.opacity(0.8))
            }
            .multilineTextAlignment(.leading)
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .card()
            .contentShape(.rect)
        }
        .buttonStyle(CardButtonStyle())
    }
}

struct SetupView: View {
    @Environment(GameModel.self) private var model
    @Environment(Store.self) private var store

    var body: some View {
        Page("Neues Spiel", back: { model.showHome() }) {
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
            Button("Los geht’s") { store.playKraken { model.startGame() } }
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
                            .background(isSelected ? category.color.opacity(0.3) : Theme.raised, in: .rect(cornerRadius: 14))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14).stroke(isSelected ? category.color : .clear, lineWidth: 2)
                            }
                            .contentShape(.rect)
                    }
                    .buttonStyle(CardButtonLook())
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
                    .card()
                    .overlay {
                        RoundedRectangle(cornerRadius: 16).stroke(isSelected ? Theme.coral : .clear, lineWidth: 2)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(CardButtonLook())
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
    }
}

struct StatsView: View {
    @Environment(GameModel.self) private var model

    var body: some View {
        Page("Statistik", back: { model.showHome() }) {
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
        .card()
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
        .card()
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
        .card()
        .accessibilityElement(children: .combine)
    }
}
