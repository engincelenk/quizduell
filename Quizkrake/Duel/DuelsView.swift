import QuizCore
import SwiftUI

/// Führt über Anmeldung, Profil und Regeln zu den Duellen.
struct DuelsRootView: View {
    @Environment(GameModel.self) private var model
    @Environment(AccountModel.self) private var account
    @Environment(DuelModel.self) private var duels

    var body: some View {
        @Bindable var duels = duels
        Group {
            if !account.isReady {
                AccountView { model.showHome() }
            } else if !model.acceptsRules {
                RulesView()
            } else if let duel = duels.open {
                if let play = duels.play {
                    DuelQuestionView(duel: duel, play: play).id(play.question.id)
                } else if duels.isChatOpen {
                    ChatView(duel: duel)
                } else {
                    DuelView(duel: duel)
                }
            } else if duels.isCreating {
                NewDuelView()
            } else {
                DuelListView()
            }
        }
        .onChange(of: duels.open) { _, duel in
            for round in duel?.rounds ?? [] where round.turns.count == 3 && round.turns.allSatisfy(\.myCorrect) {
                model.earnPearl(round.category, after: 1.1)
            }
            let turns = (duel?.rounds ?? []).flatMap(\.turns)
            model.markSeen(turns.map(\.questionId))
            model.know(turns.filter(\.myCorrect).map(\.questionId))
        }
        .onChange(of: duels.open?.id) { model.resetStreak() }
        .sheet(isPresented: $duels.needsPurchase) { PaywallView() }
        .onChange(of: account.isReady) { _, isReady in if !isReady { duels.close() } }
    }
}

private struct RulesView: View {
    @Environment(GameModel.self) private var model
    @Environment(AccountModel.self) private var account

    var body: some View {
        Page {
            BackHeader(title: "Faires Spiel") { model.showHome() }
            KrakeView(mood: .neutral).frame(height: 160)
            VStack(alignment: .leading, spacing: 14) {
                Label("Keine Beleidigungen, Drohungen oder Hetze", systemImage: "hand.raised.fill")
                Label("Keine sexuellen Inhalte und keine Belästigung", systemImage: "person.fill.xmark")
                Label("Keine Werbung, Links oder privaten Daten", systemImage: "link")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.card, in: .rect(cornerRadius: 20))
            Text("Beleidigende Inhalte und Belästigung dulden wir nicht. Du kannst jeden Spieler melden und blockieren. Ein Mensch prüft Meldungen, in der Regel innerhalb von 24 Stunden, und sperrt bei Verstößen.")
            Text("Mit „Einverstanden“ nimmst du die Regeln und die Nutzungsbedingungen an.")
            ServerLink("Alle Regeln lesen", path: "regeln")
            ServerLink("Nutzungsbedingungen", path: "nutzungsbedingungen")
            ServerLink("Datenschutz", path: "datenschutz")
        } footer: {
            Button("Einverstanden") {
                model.acceptRules()
                Task { await account.sync(terms: GameModel.currentTerms) }
            }
                .buttonStyle(MainButtonStyle())
        }
    }
}

struct ServerLink: View {
    let title: LocalizedStringKey
    let path: String

    init(_ title: LocalizedStringKey, path: String) {
        self.title = title
        self.path = path
    }

    var body: some View {
        if let url = API.serverURL?.appending(path: path).appending(queryItems: [URLQueryItem(name: "lang", value: AppLanguage.current)]) {
            Link(destination: url) {
                HStack {
                    Text(title)
                    Spacer()
                    Image(systemName: "arrow.up.forward").accessibilityHidden(true)
                }
                .frame(minHeight: 44)
                .contentShape(.rect)
            }
        }
    }
}

private struct DuelListView: View {
    @Environment(GameModel.self) private var model
    @Environment(AccountModel.self) private var account
    @Environment(DuelModel.self) private var duels

    var body: some View {
        Page {
            BackHeader(title: "Duelle") { model.showHome() }
            if let notice = account.info?.notice {
                Label { Text(verbatim: notice) } icon: { Image(systemName: "info.circle.fill") }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Theme.card, in: .rect(cornerRadius: 18))
            }
            ErrorNote(text: duels.errorText)
            if !duels.hasLoaded {
                if duels.errorText == nil { ProgressView("Einen Moment …") }
            } else if duels.duels.isEmpty {
                KrakeView(mood: .thinking).frame(height: 200)
                Text("Noch kein Duell. Fordere jemanden heraus!")
                    .font(.title3)
                    .multilineTextAlignment(.center)
            }
            section("Du bist dran", duels.duels.filter(\.isMyTurn))
            section("Warten auf den Gegner", duels.duels.filter { $0.step == .warten })
            section("Beendet", duels.duels.filter { $0.step == .ende })
        } footer: {
            Button("Neues Duell") {
                duels.errorText = nil
                duels.isCreating = true
            }
            .buttonStyle(MainButtonStyle())
        }
        .task {
            while !Task.isCancelled {
                await duels.reload()
                try? await Task.sleep(for: .seconds(20))
            }
        }
    }

    @ViewBuilder private func section(_ title: LocalizedStringKey, _ list: [Duel]) -> some View {
        if !list.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text(title).font(.headline).accessibilityAddTraits(.isHeader)
                ForEach(list) { duel in
                    Button { duels.show(duel) } label: { DuelRow(duel: duel) }
                        .buttonStyle(CardButtonStyle())
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct DuelRow: View {
    let duel: Duel

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(duel.opponentName).font(.title3.bold())
                if let land = duel.quizLand { Text(verbatim: "\(land.flag) \(land.name)").font(.subheadline.bold()) }
                note.font(.subheadline).foregroundStyle(.white.opacity(0.8))
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if duel.unread > 0 {
                Label("\(duel.unread) ungelesen", systemImage: "bubble.left.fill")
                    .labelStyle(.iconOnly)
                    .foregroundStyle(Theme.coral)
            }
            Text(verbatim: "\(duel.myScore) : \(duel.theirScore)").font(.title3.bold()).monospacedDigit()
        }
        .padding(16)
        .frame(minHeight: 64)
        .background(Theme.card, in: .rect(cornerRadius: 18))
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var note: Text {
        switch duel.step {
        case .frage where duel.isInvitation: Text("Will eine Revanche")
        case .kategorie, .frage: Text("Noch \(Text(duel.deadlineDate, style: .relative))")
        case .warten: duel.state == .sucht ? Text("Wartet auf Mitspieler") : Text("Runde \(duel.round) von 5")
        case .ende: Text(duel.outcomeTitle)
        }
    }
}

extension Duel {
    var opponentName: String {
        if let opponent { return opponent.nickname }
        return state == .sucht || state == .abgebrochen ? String(localized: "Noch niemand") : String(localized: "Gelöschtes Konto")
    }

    var outcomeTitle: LocalizedStringKey {
        switch result {
        case .sieg: "Gewonnen"
        case .niederlage: "Verloren"
        case .remis: "Unentschieden"
        case nil: "Abgebrochen"
        }
    }
}

private struct NewDuelView: View {
    @Environment(Store.self) private var store
    @Environment(AccountModel.self) private var account
    @Environment(DuelModel.self) private var duels
    @Environment(GameModel.self) private var model
    @State private var code = ""

    private var hasCode: Bool { code.trimmingCharacters(in: .whitespaces).count == 6 }

    var body: some View {
        Page {
            BackHeader(title: "Neues Duell") {
                duels.errorText = nil
                duels.isCreating = false
            }
            if let info = account.info, !info.unlocked {
                VStack(alignment: .leading, spacing: 4) {
                    Text(info.freeDuelsLeft > 0
                         ? "Du hast noch \(info.freeDuelsLeft) von 3 Gratis-Duellen."
                         : "Deine 3 Gratis-Duelle sind gespielt. Für weitere brauchst du die Vollversion.")
                    if let price = store.product?.displayPrice {
                        Text("Danach einmalig \(price), kein Abo.").font(.subheadline)
                    }
                    Button("Vollversion ansehen") { duels.needsPurchase = true }.bold().frame(minHeight: 44)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            ErrorNote(text: duels.errorText)
            LandPicker()
            choice("Zufallsgegner", "Du spielst sofort los, der Gegner kommt dazu.", "shuffle", .zufall)
            choice("Freund einladen", "Du bekommst einen Code zum Verschicken.", "person.2.fill", .freund)
            if account.info?.testDuels == true {
                choice("Testgegner (Computer)", "Antwortet sofort. Nur zum Testen.", "cpu", .test)
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Du hast einen Code?").font(.headline)
                TextField("Code eingeben", text: $code, prompt: placeholder("Code eingeben"))
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit(join)
                    .fieldStyle()
                Button("Beitreten", action: join)
                    .buttonStyle(MainButtonStyle(prominent: hasCode))
                    .disabled(!hasCode || duels.isBusy)
            }
        } footer: { EmptyView() }
        .task { await store.load(isQuiet: true) }
        .scrollDismissesKeyboard(.interactively)
    }

    private func join() {
        guard hasCode else { return }
        Task { await duels.join(code: code) }
    }

    private func choice(_ title: LocalizedStringKey, _ note: LocalizedStringKey, _ symbol: String, _ kind: Duel.Kind) -> some View {
        Button { Task { await duels.start(kind, land: model.land) } } label: {
            HStack(spacing: 16) {
                Image(systemName: symbol).font(.title2).frame(width: 36).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title3.bold())
                    Text(note).font(.subheadline)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(16)
            .background(Theme.card, in: .rect(cornerRadius: 18))
            .contentShape(.rect)
        }
        .buttonStyle(CardButtonStyle())
        .disabled(duels.isBusy)
        .accessibilityLabel(title)
        .accessibilityHint(note)
    }
}
