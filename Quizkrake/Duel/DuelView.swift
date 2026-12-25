import QuizCore
import SwiftUI

/// Stand eines Duells mit der nächsten Handlung.
struct DuelView: View {
    @Environment(DuelModel.self) private var duels
    @Environment(GameModel.self) private var model
    @Environment(AccountModel.self) private var account
    @State private var confirmsResignation = false
    let duel: Duel

    var body: some View {
        Page(onBack: goBack, header: { header }) {
            // Beim Wählen zählen die Kategorien, da bleibt der Krake weg.
            if duel.step == .warten || duel.step == .ende { KrakeView(mood: mood).frame(height: 120) }
            Text(headline)
                .font(.title.bold())
                .multilineTextAlignment(.center)
                .accessibilityAddTraits(.isHeader)
            ScoreBoard(mine: duel.myScore, theirs: duel.theirScore, opponent: duel.opponentName)
            if let land = duel.quizLand { Text(verbatim: "\(land.flag) \(land.name)").font(.subheadline.bold()) }
            if duel.step != .kategorie { opponentDetails }
            status
            ErrorNote(text: duels.errorText)
            if duel.step == .kategorie {
                ForEach(Array(duel.options.enumerated()), id: \.element) { index, category in
                    CategoryCard(category: category, dimmed: false) {
                        Task { await duels.choose(category) }
                    }
                    .disabled(duels.isBusy)
                    .accessibilityIdentifier("kategorie-\(index)")
                    .riseIn(index)
                }
            }
            let played = Array(duel.rounds.filter { !$0.turns.isEmpty }.reversed())
            ForEach(played) { round in
                // Nur die neueste Runde ist offen, ältere klappen auf Antippen auf.
                if round.id == played.first?.id, duel.step != .ende {
                    RoundCard(round: round, opponent: duel.opponentName)
                } else {
                    RoundFold(card: RoundCard(round: round, opponent: duel.opponentName))
                }
            }
        } footer: {
            if duel.step == .frage {
                Button("Runde \(duel.round) spielen") {
                    Task {
                        await duels.playRound()
                        if duels.play?.question.inked == false { model.play(.los) }
                    }
                }
                    .buttonStyle(MainButtonStyle(isWorking: duels.isBusy))
                    .disabled(duels.isBusy)
            }
            if duel.step == .warten {
                Button("Solange gegen den Kraken spielen") {
                    duels.close()
                    model.showSetup()
                }
                .buttonStyle(MainButtonStyle())
            }
            if duel.step == .ende, duel.state == .beendet, duel.opponent != nil {
                Button("Revanche") { Task { await duels.rematch() } }
                    .buttonStyle(MainButtonStyle(isWorking: duels.isBusy))
                    .disabled(duels.isBusy)
            }
            if duel.opponent != nil {
                Button(duel.unread > 0 ? "Chat (\(duel.unread) neu)" : "Chat") {
                    duels.errorText = nil
                    duels.isChatOpen = true
                }
                .buttonStyle(MainButtonStyle(prominent: false))
            }
        }
        .overlay { if duel.result == .sieg { ConfettiView() } }
        .confirmationDialog(duel.isInvitation ? "Revanche ablehnen?" : "Duell aufgeben?", isPresented: $confirmsResignation, titleVisibility: .visible) {
            Button(duel.isInvitation ? "Ja, ablehnen" : "Ja, aufgeben", role: .destructive) { Task { await duels.resign() } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text(duel.state == .sucht ? "Die Suche wird beendet." : duel.isInvitation ? "Niemand verliert, und dein Gratis-Duell bleibt dir." : "Dein Gegner gewinnt dann.")
        }
        .onChange(of: duel.step) { old, step in
            if old == .warten, step == .kategorie || step == .frage { model.play(.dran) }
        }
        .task(id: duel.step) {
            if duel.step == .warten { await PushCenter.shared.checkPermission() }
            if duel.step == .ende, duel.endReason == .gespielt { model.playResult(of: duel) }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(10))
                if !Task.isCancelled { await duels.refreshOpen() }
            }
        }
    }

    private var header: some View {
        HStack {
            Button("Zurück", systemImage: "chevron.backward", action: goBack)
                .labelStyle(.iconOnly)
                .font(.title3.bold())
                .frame(width: 44, height: 44)
            Spacer()
            if duel.step != .ende || duel.opponent != nil {
                SafetyMenu(duel: duel) {
                    if duel.step != .ende {
                        Button(duel.isInvitation ? "Revanche ablehnen" : "Aufgeben", systemImage: "flag.fill", role: .destructive) {
                            confirmsResignation = true
                        }
                    }
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityAction(.escape, goBack)
    }

    private func goBack() {
        model.play(.zurueck)
        duels.close()
    }

    @ViewBuilder private var opponentDetails: some View {
        if let job = duel.opponent?.job, job != .keineAngabe { Text(job.title).font(.subheadline) }
        if let gender = duel.opponent?.gender, gender != .keineAngabe { Text(gender.title).font(.subheadline) }
    }

    @ViewBuilder private var status: some View {
        switch duel.step {
        case .kategorie, .frage:
            Text("Dir bleiben \(Text(duel.deadlineDate, style: .relative))").font(.subheadline)
        case .warten where duel.state == .laeuft:
            Text("Dein Gegner hat noch \(Text(duel.deadlineDate, style: .relative))").font(.subheadline)
        case .warten where duel.kind == .zufall:
            Text("Wir suchen jemanden. Sobald der Gegner gespielt hat, geht es hier weiter.")
                .multilineTextAlignment(.center)
            if case .ready(let profile) = account.status, profile.opponentGender != .egal {
                Text("Tipp: Mit „Egal“ bei der Gegnerwahl im Profil findest du schneller jemanden.")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
        case .ende:
            if let reason { Text(reason).multilineTextAlignment(.center) }
        case .warten: EmptyView()
        }
        if duel.isInvitation {
            Text("\(duel.opponentName) will eine Revanche. Du kannst sie oben im Menü ablehnen, ohne zu verlieren.")
                .multilineTextAlignment(.center)
        }
        if duel.step == .warten, PushCenter.shared.canAsk {
            VStack(spacing: 12) {
                Text("Sollen wir dir Bescheid geben, wenn du wieder dran bist?").multilineTextAlignment(.center)
                Button("Ja, bitte") { Task { await PushCenter.shared.askForPermission() } }.bold().frame(minHeight: 44)
            }
            .frame(maxWidth: .infinity)
            .padding(16)
            .card()
        }
        if let code = duel.code, duel.state == .sucht {
            VStack(spacing: 12) {
                Text("Dein Einladungscode")
                Text(verbatim: code)
                    .font(.system(.largeTitle, design: .monospaced, weight: .bold))
                    .accessibilityLabel(code.map(String.init).joined(separator: " "))
                ShareLink(item: String(localized: "Ich fordere dich zu einem Duell in der App Quizkrake heraus! Dein Code: \(code)")) {
                    Label("Code verschicken", systemImage: "square.and.arrow.up").frame(minHeight: 44)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(16)
            .card()
        }
    }

    private var headline: LocalizedStringKey {
        switch duel.step {
        case .kategorie: "Runde \(duel.round): Du wählst"
        case .frage: "Du bist dran"
        case .warten: duel.state == .sucht ? "Warten auf Mitspieler" : "Der Gegner ist dran"
        case .ende:
            switch duel.result {
            case .sieg: "Du hast gewonnen!"
            case .niederlage: "Diesmal verloren"
            case .remis: "Unentschieden"
            case nil: duel.opponent == nil ? "Kein Gegner gefunden" : "Keine Revanche"
            }
        }
    }

    private var reason: LocalizedStringKey? {
        switch (duel.endReason, duel.result) {
        case (.frist, nil): "Niemand hat verloren. Die Revanche blieb 48 Stunden liegen."
        case (.aufgabe, nil): duel.opponent == nil ? nil : "Niemand hat verloren. Die Revanche wurde abgelehnt."
        case (.frist, .sieg): "Dein Gegner hat 48 Stunden nicht gespielt."
        case (.frist, _): "Deine 48 Stunden sind abgelaufen."
        case (.aufgabe, .sieg): "Dein Gegner hat aufgegeben."
        case (.aufgabe, _): "Du hast aufgegeben."
        case (.konto, _): "Dein Gegner hat sein Konto gelöscht."
        default: nil
        }
    }

    private var mood: KrakeView.Mood {
        switch duel.step {
        case .kategorie: .thinking
        case .frage, .warten: .neutral
        case .ende: duel.result == .sieg ? .happy : duel.result == .niederlage ? .sad : .neutral
        }
    }
}

struct DuelHeader: View {
    @Environment(DuelModel.self) private var duels
    @State private var confirmsLeaving = false
    let duel: Duel
    let question: DuelQuestion

    var body: some View {
        HStack {
            Button("Frage verlassen", systemImage: "xmark") {
                if duels.play?.solution == nil { confirmsLeaving = true } else { duels.leaveQuestion() }
            }
                .labelStyle(.iconOnly)
                .font(.title3.bold())
                .frame(width: 44, height: 44)
                .accessibilityHint("Die Zeit läuft dabei weiter.")
            Spacer()
            VStack(spacing: 2) {
                Text("Runde \(question.round) von 5").font(.headline)
                if question.home { Text("Heimspiel-Runde").font(.subheadline) }
            }
            Spacer()
            ScoreLabel(mine: duel.myScore, theirs: duel.theirScore, opponent: duel.opponentName).font(.title3.bold())
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .confirmationDialog("Frage verlassen?", isPresented: $confirmsLeaving, titleVisibility: .visible) {
            Button("Verlassen", role: .destructive) { duels.leaveQuestion() }
            Button("Weiterspielen", role: .cancel) {}
        } message: {
            Text("Die Zeit läuft weiter. Ohne Antwort zählt die Frage als falsch.")
        }
    }
}

struct DuelQuestionView: View {
    @Environment(GameModel.self) private var model
    @Environment(DuelModel.self) private var duels
    @State private var isReporting = false
    let duel: Duel
    let play: DuelModel.Play

    var body: some View {
        QuestionPage(
            category: play.question.category,
            position: play.question.position,
            text: play.question.text,
            answers: play.question.answers,
            chosen: play.chosen,
            solution: play.solution,
            countdown: play.countdown,
            isWaiting: play.isWaiting,
            inkedBy: play.question.inked ? duel.opponentName : nil,
            onReport: { isReporting = true },
            onTick: { model.tick() },
            onAnswer: { answer in
                // Die Lösung kommt erst vom Server.
                if answer != nil { model.play(.auswahl) }
                Task { await duels.answer(answer) }
            },
            onNext: {
                Task {
                    await duels.next()
                    // Das Ende des Duells hat einen eigenen Ton.
                    if duels.play == nil, duels.errorText == nil, duels.open?.step != .ende { model.play(.runde) }
                }
            }
        ) {
            DuelHeader(duel: duel, question: play.question)
            ErrorNote(text: duels.errorText)
        } extra: {
            switch play.ink {
            case .none: EmptyView()
            case .available:
                VStack(spacing: 8) {
                    Button { Task { await duels.spillInk() } } label: {
                        Label("Tinte auf diese Frage spritzen", systemImage: "drop.fill")
                            .bold()
                            .padding(.horizontal, 16)
                            .frame(minHeight: 44)
                            .background(Theme.card, in: .capsule)
                    }
                    .disabled(duels.isBusy)
                    Text("Verdeckt deinem Gegner 5 Sekunden lang die Antworten. Einmal je Duell.")
                        .font(.footnote)
                        .multilineTextAlignment(.center)
                }
            case .spilled:
                Label("Die Tinte sitzt!", systemImage: "drop.fill").font(.headline)
            }
        }
        .onChange(of: play.solution) { _, solution in
            guard let solution else { return }
            model.playAnswer(isCorrect: solution.isCorrect, isTimeout: play.chosen == nil || solution.isLate)
        }
        .onChange(of: play.ink) { _, ink in
            if ink == .spilled { model.play(.tinte) }
        }
        .reportDialog(isPresented: $isReporting, subject: .question(play.question.id))
    }
}
