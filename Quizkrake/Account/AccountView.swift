import AuthenticationServices
import QuizCore
import SwiftUI

struct AccountView: View {
    @Environment(AccountModel.self) private var account
    let close: () -> Void
    @State private var isEditing = false

    var body: some View {
        Group {
            switch account.status {
            case .unavailable: EmptyView()
            case .signedOut: SignInView(close: close)
            case .enterCode(let email): CodeView(email: email)
            case .loading: LoadingView(close: close)
            case .needsProfile: ProfileForm(profile: nil, close: close)
            case .ready(let profile):
                if isEditing {
                    ProfileForm(profile: profile) { isEditing = false }
                } else {
                    ProfileSummary(profile: profile, close: close) { isEditing = true }
                }
            }
        }
        .onChange(of: account.status) { isEditing = false }
        .task { await account.refresh() }
    }
}

struct ErrorNote: View {
    let text: String?

    var body: some View {
        if let text {
            Label(text, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(Theme.bad)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onAppear { AccessibilityNotification.Announcement(text).post() }
        }
    }
}

private struct LoadingView: View {
    @Environment(AccountModel.self) private var account
    let close: () -> Void

    var body: some View {
        Page {
            BackHeader(title: "Mein Konto", action: close)
            if account.errorText == nil { ProgressView("Einen Moment …") }
            ErrorNote(text: account.errorText)
        } footer: {
            if account.errorText != nil {
                Button("Noch einmal versuchen") { Task { await account.refresh() } }
                    .buttonStyle(MainButtonStyle())
            }
        }
    }
}

private struct SignInView: View {
    @Environment(AccountModel.self) private var account
    let close: () -> Void
    @State private var email = ""

    private var isPlausible: Bool { email.contains(#/^\s*[^\s@]+@[^\s@]+\.[^\s@]{2,}\s*$/#) }

    var body: some View {
        Page {
            BackHeader(title: "Anmelden", action: close)
            KrakeView(mood: .happy).frame(height: 160)
            Text("Für Duelle und Chat gegen echte Menschen brauchst du ein Konto. Gegen den Kraken spielst du ohne.")
                .multilineTextAlignment(.center)
            SignInWithAppleButton(.continue) { account.prepare($0) } onCompletion: { result in
                Task { await account.finish(result) }
            }
            .signInWithAppleButtonStyle(.white)
            .frame(height: 56)
            .clipShape(.rect(cornerRadius: 20))
            Text("oder mit E-Mail").foregroundStyle(.white.opacity(0.8))
            TextField("E-Mail-Adresse", text: $email, prompt: placeholder("E-Mail-Adresse"))
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.send)
                .onSubmit(send)
                .fieldStyle()
            ErrorNote(text: account.errorText)
            ServerLink("Nutzungsbedingungen", path: "nutzungsbedingungen")
            ServerLink("Datenschutz", path: "datenschutz")
        } footer: {
            Button("Code zusenden", action: send)
                .buttonStyle(MainButtonStyle(isWorking: account.isBusy))
                .disabled(!isPlausible || account.isBusy)
        }
    }

    private func send() {
        guard isPlausible else { return }
        Task { await account.requestCode(for: email) }
    }
}

private struct CodeView: View {
    @Environment(AccountModel.self) private var account
    @FocusState private var isFocused: Bool
    let email: String
    @State private var code = ""

    private var isComplete: Bool { code.filter(\.isNumber).count == 6 }

    var body: some View {
        Page {
            BackHeader(title: "Code eingeben") { account.changeEmail() }
            Text("Wir haben einen Code mit 6 Ziffern an \(email) geschickt. Er gilt 10 Minuten.")
                .frame(maxWidth: .infinity, alignment: .leading)
            TextField("Code", text: $code, prompt: placeholder("Code"))
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .font(.title.monospacedDigit().bold())
                .multilineTextAlignment(.center)
                .focused($isFocused)
                .fieldStyle()
            ErrorNote(text: account.errorText)
            if account.hasResentCode {
                Label("Ein neuer Code ist unterwegs. Der alte gilt nicht mehr.", systemImage: "paperplane.fill")
                    .foregroundStyle(Theme.good)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Text("Nichts angekommen? Schau auch im Spam-Ordner nach.").font(.subheadline)
            Button("Neuen Code senden") { Task { await account.requestCode(for: email) } }
                .disabled(account.isBusy)
        } footer: {
            Button("Anmelden") {
                Task {
                    await account.signIn(code: code)
                    if account.isCodeWrong { code = "" }
                }
            }
                .buttonStyle(MainButtonStyle(isWorking: account.isBusy))
                .disabled(!isComplete || account.isBusy)
        }
        .onAppear { isFocused = true }
    }
}

private struct ProfileSummary: View {
    @Environment(AccountModel.self) private var account
    @State private var confirmsDeletion = false
    let profile: Profile
    let close: () -> Void
    let edit: () -> Void

    var body: some View {
        Page {
            BackHeader(title: "Mein Konto", action: close)
            KrakeView(mood: .happy).frame(height: 160)
            Text(profile.nickname).font(.title.bold())
            if profile.ageGroup == .from16 { VStack(alignment: .leading, spacing: 12) {
                line("Beruf", Text(profile.job.title), isShared: profile.shareJob)
                line("Geschlecht", Text(profile.gender.title), isShared: profile.shareGender)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.card, in: .rect(cornerRadius: 20)) }
            if let info = account.info {
                Text(info.login == "apple" ? "Angemeldet mit Apple" : "Angemeldet mit \(info.email)")
                    .font(.subheadline)
                    .multilineTextAlignment(.center)
            }
            ErrorNote(text: account.errorText)
            Button("Konto löschen", role: .destructive) { confirmsDeletion = true }
                .foregroundStyle(Theme.bad)
                .frame(minHeight: 44)
        } footer: {
            Button("Profil ändern", action: edit).buttonStyle(MainButtonStyle())
            Button("Abmelden") { Task { await account.signOut() } }.buttonStyle(MainButtonStyle(prominent: false))
        }
        .confirmationDialog("Konto endgültig löschen?", isPresented: $confirmsDeletion, titleVisibility: .visible) {
            Button("Endgültig löschen", role: .destructive) { Task { await account.deleteAccount() } }
            Button("Abbrechen", role: .cancel) {}
        } message: {
            Text("Dein Konto, dein Profil und deine Nachrichten werden sofort gelöscht. Offene Duelle gewinnt dein Gegner. Das lässt sich nicht rückgängig machen.")
        }
    }

    private func line(_ title: LocalizedStringKey, _ value: Text, isShared: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline).foregroundStyle(.white.opacity(0.8))
            value.font(.headline)
            Text(isShared ? "Dein Gegner sieht das" : "Nur für dich sichtbar").font(.footnote)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Der Platzhalter von iOS ist auf dunklem Grund kaum zu lesen.
func placeholder(_ text: LocalizedStringKey) -> Text { Text(text).foregroundStyle(.white.opacity(0.75)) }

extension View {
    func fieldStyle() -> some View {
        padding(16).frame(minHeight: 56).background(Theme.card, in: .rect(cornerRadius: 16))
    }
}
