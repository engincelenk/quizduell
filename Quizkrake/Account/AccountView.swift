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
            case .unavailable:
                Page {
                    BackHeader(title: "Mein Konto", action: close)
                    KrakeView().frame(height: 200)
                    Text("Die Anmeldung kommt bald. Gegen den Kraken spielst du auch ohne Konto.")
                        .font(.title3)
                        .multilineTextAlignment(.center)
                } footer: { EmptyView() }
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
    @Environment(AccountModel.self) private var account

    var body: some View {
        if let text = account.errorText {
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
            ErrorNote()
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
            TextField("E-Mail-Adresse", text: $email)
                .textContentType(.emailAddress)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.send)
                .onSubmit(send)
                .fieldStyle()
            ErrorNote()
        } footer: {
            Button("Code zusenden", action: send)
                .buttonStyle(MainButtonStyle())
                .disabled(!isPlausible || account.isBusy)
                .opacity(isPlausible ? 1 : 0.5)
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
            TextField("Code", text: $code)
                .textContentType(.oneTimeCode)
                .keyboardType(.numberPad)
                .font(.title.monospacedDigit().bold())
                .multilineTextAlignment(.center)
                .focused($isFocused)
                .fieldStyle()
            ErrorNote()
            Button("Neuen Code senden") { Task { await account.requestCode(for: email) } }
                .disabled(account.isBusy)
        } footer: {
            Button("Anmelden") {
                Task {
                    await account.signIn(code: code)
                    if account.errorText != nil { code = "" }
                }
            }
                .buttonStyle(MainButtonStyle())
                .disabled(!isComplete || account.isBusy)
                .opacity(isComplete ? 1 : 0.5)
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
            VStack(alignment: .leading, spacing: 12) {
                line("Beruf", Text(profile.job.title), isShared: profile.shareJob)
                line("Geschlecht", Text(profile.gender.title), isShared: profile.shareGender)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.card, in: .rect(cornerRadius: 20))
            Text("Duelle gegen Menschen kommen als Nächstes.")
                .multilineTextAlignment(.center)
            ErrorNote()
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
            Text("Dein Konto und dein Profil werden sofort gelöscht. Das lässt sich nicht rückgängig machen.")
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

extension View {
    func fieldStyle() -> some View {
        padding(16).frame(minHeight: 56).background(Theme.card, in: .rect(cornerRadius: 16))
    }
}
