import Observation
import QuizCore
import SwiftUI

/// Gemeldete Fragen. Die App merkt sich die Meldungen und erzählt später, was daraus wurde.
@MainActor
@Observable
final class QuestionReports {
    struct Report: Codable, Equatable, Identifiable {
        /// Nummer der Meldung auf dem Server
        let id: String
        let questionId: String
        let text: String
        /// `nil`, solange niemand die Frage geprüft hat
        var wasFixed: Bool?
    }

    private(set) var reports: [Report] = []
    private(set) var sending: String?
    private(set) var failed: String?

    private struct Sent: Decodable { let id: String }
    private struct States: Decodable {
        struct State: Decodable { let id: String; let state: String }
        let reports: [State]
    }

    private static let key = "gemeldeteFragen"

    init() {
        if ProcessInfo.processInfo.arguments.contains("-frischerStart") { UserDefaults.standard.removeObject(forKey: Self.key) }
        reports = UserDefaults.standard.data(forKey: Self.key).flatMap { try? JSONDecoder().decode([Report].self, from: $0) } ?? []
    }

    /// Meldungen mit Ergebnis, die noch niemand weggetippt hat
    var answered: [Report] { reports.filter { $0.wasFixed != nil } }

    func hasReported(_ question: Question) -> Bool { reports.contains { $0.questionId == question.id } }

    func send(_ question: Question) async {
        guard let url = API.serverURL, sending == nil, !hasReported(question) else { return }
        sending = question.id
        failed = nil
        defer { sending = nil }
        do {
            let sent: Sent = try await API(baseURL: url).post("api/fragen/melden", ["questionId": question.id])
            reports.append(Report(id: sent.id, questionId: question.id, text: question.text))
            save()
            SoundPlayer.shared.play(.gesendet)
        } catch {
            failed = question.id
        }
    }

    /// Fragt nach Ergebnissen. Klappt es nicht, dann beim nächsten Start.
    func refresh() async {
        let open = reports.filter { $0.wasFixed == nil }.suffix(50).map(\.id)
        guard let url = API.serverURL, !open.isEmpty,
              let answer: States = try? await API(baseURL: url).post("api/fragen/meldungen", ["ids": open]) else { return }
        for state in answer.reports where state.state != "offen" {
            guard let index = reports.firstIndex(where: { $0.id == state.id }) else { continue }
            reports[index].wasFixed = state.state == "korrigiert"
        }
        save()
    }

    func dismiss(_ report: Report) {
        reports.removeAll { $0.id == report.id }
        save()
    }

    private func save() { UserDefaults.standard.set(try? JSONEncoder().encode(reports), forKey: Self.key) }
}

/// Meldet die Frage mit einem Tipp. Steht unter der Erklärung.
struct ReportQuestionButton: View {
    @Environment(QuestionReports.self) private var reports
    let question: Question

    var body: some View {
        if API.serverURL != nil {
            if reports.hasReported(question) {
                Label("Danke! Wir prüfen die Frage und sagen dir Bescheid.", systemImage: "checkmark")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
                    .frame(minHeight: 44)
            } else {
                VStack(spacing: 0) {
                    Button("Stimmt etwas nicht? Frage melden", systemImage: "flag") { Task { await reports.send(question) } }
                        .font(.subheadline)
                        .frame(minHeight: 44)
                        .disabled(reports.sending != nil)
                        .accessibilityIdentifier("frage-melden")
                    if reports.failed == question.id { ErrorNote(text: String(localized: "Keine Verbindung. Bitte prüfe dein Internet.")) }
                }
            }
        }
    }
}

/// Ergebnis einer Meldung auf der Startseite
struct ReportAnswerCard: View {
    @Environment(QuestionReports.self) private var reports
    let report: QuestionReports.Report

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(report.wasFixed == true
                     ? "Danke für deine Meldung! Diese Frage ist korrigiert:"
                     : "Danke für deine Meldung! Wir haben diese Frage geprüft, sie stimmt so:")
                    .font(.subheadline.bold())
                Text(report.text).font(.subheadline)
            }
            Spacer(minLength: 0)
            Button("Schließen", systemImage: "xmark") { reports.dismiss(report) }
                .labelStyle(.iconOnly)
                .frame(width: 44, height: 44)
        }
        .padding(16)
        .background(Theme.card, in: .rect(cornerRadius: 20))
    }
}
