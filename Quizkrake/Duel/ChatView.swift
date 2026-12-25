import QuizCore
import SwiftUI

struct ChatView: View {
    @Environment(GameModel.self) private var model
    @Environment(DuelModel.self) private var duels
    let duel: Duel
    @State private var text = ""
    @State private var reference: Duel.Turn?
    @State private var reported: Int?
    @State private var isReporting = false

    /// Nur Fragen, die beide schon gespielt haben. Der Server prüft das ebenfalls.
    private var sharedTurns: [Duel.Turn] { duel.rounds.flatMap(\.turns).filter(\.theirAnswered) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                backHeader
                SafetyMenu(duel: duel) {}
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            messages
            composer
                .frame(maxWidth: 560)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
        }
        .swipeBack(backHeader.goBack)
        .reportDialog(isPresented: $isReporting, subject: .message(reported ?? 0))
        .task {
            // Was beim Öffnen schon da ist, bleibt still.
            var isLoaded = false
            while !Task.isCancelled {
                let known = duels.messages.last?.id
                await duels.loadMessages()
                if isLoaded, let last = duels.messages.last, last.id != known, !last.mine { model.play(.empfangen) }
                if duels.chat != nil { isLoaded = true }
                try? await Task.sleep(for: .seconds(4))
            }
        }
    }

    private var backHeader: BackHeader {
        BackHeader(title: "Chat") {
            duels.errorText = nil
            duels.isChatOpen = false
        }
    }

    private var messages: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                Text("gegen \(duel.opponentName)").font(.subheadline)
                ForEach(duels.messages) { message in
                    Bubble(message: message)
                        .contextMenu {
                            if !message.mine {
                                Button("Nachricht melden", systemImage: "flag") {
                                    reported = message.id
                                    isReporting = true
                                }
                            }
                        }
                }
                if duels.chat == nil, duels.errorText == nil { ProgressView() }
            }
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
            .padding(16)
        }
        .defaultScrollAnchor(.bottom)
        .scrollDismissesKeyboard(.interactively)
    }

    @ViewBuilder private var composer: some View {
        VStack(alignment: .leading, spacing: 10) {
            ErrorNote(text: duels.errorText)
            if let chat = duels.chat {
                if chat.blocked {
                    Text("Du hast diesen Spieler blockiert, oder er dich. Hier geht keine Nachricht mehr.")
                } else if !chat.enabled {
                    Text("Du hast den Chat in den Einstellungen ausgeschaltet.")
                } else if !chat.quick {
                    Text("Hier kannst du gerade nicht schreiben.")
                } else {
                    if chat.canAllow, !chat.free { permission(chat) }
                    if chat.free { freeText } else { quickTexts }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private func permission(_ chat: ChatState) -> some View {
        if chat.iAllowed {
            Text("Du bist einverstanden. Sobald dein Gegner zustimmt, könnt ihr frei schreiben.").font(.subheadline)
            Button("Zustimmung zurücknehmen") { Task { await duels.allowChat(false) } }.frame(minHeight: 44)
        } else {
            Text("Freies Schreiben geht, wenn ihr beide zustimmt.").font(.subheadline)
            Button("Freien Chat erlauben") { Task { await duels.allowChat(true) } }
                .buttonStyle(MainButtonStyle())
                .disabled(duels.isBusy)
        }
    }

    private var quickTexts: some View {
        chips(QuickMessage.allCases.map { quick in
            Chip(title: quick.text) {
                Task { if await duels.send(quick: quick.rawValue) { model.play(.gesendet) } }
            }
        })
    }

    @ViewBuilder private var freeText: some View {
        if duels.messages.count < 3, text.isEmpty {
            chips(starters.map { starter in Chip(title: starter) { text = starter } })
        }
        if let reference {
            HStack {
                Text("Zu: \(reference.text)").font(.footnote).lineLimit(2)
                Spacer()
                Button("Bezug entfernen", systemImage: "xmark.circle.fill") { self.reference = nil }
                    .labelStyle(.iconOnly)
                    .frame(width: 44, height: 44)
            }
        }
        HStack(alignment: .bottom, spacing: 8) {
            if !sharedTurns.isEmpty {
                Menu {
                    ForEach(sharedTurns.reversed()) { turn in
                        Button(turn.text) { reference = turn }
                    }
                } label: {
                    Label("Über eine Frage schreiben", systemImage: "questionmark.bubble")
                        .labelStyle(.iconOnly)
                        .font(.title2)
                        .frame(width: 44, height: 56)
                }
            }
            TextField("Nachricht", text: $text, prompt: placeholder("Nachricht"), axis: .vertical)
                .lineLimit(1...4)
                .fieldStyle()
                .onChange(of: text) { if text.count > 300 { text = String(text.prefix(300)) } }
            Button("Senden", systemImage: "paperplane.fill", action: send)
                .labelStyle(.iconOnly)
                .font(.title2)
                .frame(width: 48, height: 56)
                .disabled(isEmpty || duels.isBusy)
        }
    }

    private var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func send() {
        let message = text
        Task {
            if await duels.send(text: message, questionId: reference?.questionId) {
                model.play(.gesendet)
                if text == message { text = "" }
                reference = nil
            }
        }
    }

    private var starters: [String] {
        var list = [
            String(localized: "Welche Frage war für dich die schwerste?"),
            String(localized: "Welches Thema kannst du richtig gut?"),
            String(localized: "Wusstest du das, oder war es geraten?"),
        ]
        if let job = duel.opponent?.job, job != .keineAngabe, job != .ohneBeruf {
            list.insert(String(localized: "Frage an den Profi: Was glauben alle falsch über deinen Beruf?"), at: 0)
        }
        return list
    }

    private struct Chip: Identifiable {
        let title: String
        let action: () -> Void
        var id: String { title }
    }

    private func chips(_ list: [Chip]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(list) { chip in
                    Button(chip.title, action: chip.action)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 44)
                        .background(Theme.card, in: .capsule)
                        .disabled(duels.isBusy)
                }
            }
        }
        .scrollIndicators(.hidden)
    }
}

enum QuickMessage: String, CaseIterable {
    case vielGlueck = "viel-glueck", gutGespielt = "gut-gespielt", knapp, schwereFrage = "schwere-frage"
    case wusstestDu = "wusstest-du", revanche

    var text: String {
        switch self {
        case .vielGlueck: String(localized: "Viel Glück!")
        case .gutGespielt: String(localized: "Gut gespielt!")
        case .knapp: String(localized: "Das war knapp!")
        case .schwereFrage: String(localized: "Puh, schwere Fragen!")
        case .wusstestDu: String(localized: "Gewusst oder geraten?")
        case .revanche: String(localized: "Ich will eine Revanche!")
        }
    }
}

private struct Bubble: View {
    let message: ChatMessage

    private var text: String { message.quick ? QuickMessage(rawValue: message.text)?.text ?? message.text : message.text }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let question = message.question {
                Text("Zu: \(question)").font(.footnote).italic()
            }
            // Ohne Markdown, damit niemand Links verstecken kann
            Text(verbatim: text)
            Text(Date(timeIntervalSince1970: message.sentAt / 1000), format: .dateTime.day().month().hour().minute())
                .font(.caption2)
        }
        .foregroundStyle(message.mine ? Theme.deep : .white)
        .padding(12)
        .background(message.mine ? Theme.coral : Theme.sea, in: .rect(cornerRadius: 18))
        .contentShape(.contextMenuPreview, .rect(cornerRadius: 18))
        .frame(maxWidth: .infinity, alignment: message.mine ? .trailing : .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(message.mine ? Text("Du: \(text)") : Text("Gegner: \(text)"))
    }
}

// MARK: Melden und Blockieren

/// Drei-Punkte-Menü mit Melden und Blockieren, in jedem Duell und Chat erreichbar.
struct SafetyMenu<Extra: View>: View {
    @Environment(DuelModel.self) private var duels
    @State private var isReporting = false
    @State private var confirmsBlock = false
    let duel: Duel
    @ViewBuilder let extra: Extra

    var body: some View {
        Menu {
            if duel.opponent != nil {
                Button("Spieler melden", systemImage: "flag") { isReporting = true }
                Button("Spieler blockieren", systemImage: "hand.raised", role: .destructive) { confirmsBlock = true }
            }
            extra
        } label: {
            Label("Mehr", systemImage: "ellipsis.circle")
                .labelStyle(.iconOnly)
                .font(.title2)
                .frame(width: 44, height: 44)
        }
        .reportDialog(isPresented: $isReporting, subject: .player)
        .confirmationDialog("Spieler blockieren?", isPresented: $confirmsBlock, titleVisibility: .visible) {
            Button("Blockieren", role: .destructive) { Task { _ = await duels.block() } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Ihr könnt euch nicht mehr schreiben und trefft in neuen Duellen nicht mehr aufeinander.")
        }
    }
}

private struct ReportDialog: ViewModifier {
    @Environment(DuelModel.self) private var duels
    @Binding var isPresented: Bool
    @State private var isThanking = false
    @State private var asksNote = false
    @State private var note = ""
    let subject: DuelModel.ReportSubject

    private var isQuestion: Bool { if case .question = subject { true } else { false } }

    func body(content: Content) -> some View {
        content
            .confirmationDialog("Was stimmt nicht?", isPresented: $isPresented, titleVisibility: .visible) {
                if isQuestion {
                    reason("Frage oder Antwort ist falsch", "frage-falsch")
                    Button("Etwas anderes") { asksNote = true }
                } else {
                    reason("Beleidigung oder Hetze", "beleidigung")
                    reason("Belästigung", "belaestigung")
                    reason("Sexuelle Inhalte", "sexuell")
                    reason("Drohung oder Gewalt", "gewalt")
                    reason("Werbung", "werbung")
                    Button("Etwas anderes") { asksNote = true }
                }
                Button("Abbrechen", role: .cancel) {}
            }
            .alert("Was ist passiert?", isPresented: $asksNote) {
                TextField("Kurze Beschreibung", text: $note)
                Button("Melden") { send("sonstiges", note: String(note.prefix(500))) }
                Button("Abbrechen", role: .cancel) {}
            }
            .alert("Danke für deine Meldung", isPresented: $isThanking) {
                if !isQuestion { Button("Spieler blockieren", role: .destructive) { Task { _ = await duels.block() } } }
                Button("Fertig", role: .cancel) {}
            } message: {
                Text(isQuestion ? "Wir prüfen die Frage." : "Ein Mensch prüft sie, in der Regel innerhalb von 24 Stunden. Das Ergebnis bekommst du per E-Mail.")
            }
    }

    private func reason(_ title: LocalizedStringKey, _ code: String) -> some View {
        Button(title) { send(code) }
    }

    private func send(_ code: String, note: String? = nil) {
        Task { isThanking = await duels.report(subject, reason: code, note: note) }
    }
}

extension View {
    func reportDialog(isPresented: Binding<Bool>, subject: DuelModel.ReportSubject) -> some View {
        modifier(ReportDialog(isPresented: isPresented, subject: subject))
    }
}
