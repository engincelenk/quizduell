import AuthenticationServices
import CryptoKit
import Foundation
import Observation
import QuizCore
import Security

/// Anmeldung, Profil und Sitzung. Alle Anfragen an den Server laufen über `request`.
@MainActor
@Observable
final class AccountModel {
    enum Status: Equatable { case unavailable, signedOut, enterCode(email: String), loading, needsProfile, ready(Profile) }

    private(set) var status: Status
    private(set) var info: AccountInfo?
    private(set) var isBusy = false
    var errorText: String?
    /// Nach „Neuen Code senden“
    private(set) var hasResentCode = false
    private(set) var isCodeWrong = false

    private var api: API?
    private var appleNonce = ""

    private struct ProfileAnswer: Decodable { let profile: Profile?; let account: AccountInfo }

    init() {
        if ProcessInfo.processInfo.arguments.contains("-frischerStart") { TokenStore.delete() }
        let api = API.serverURL.map { API(baseURL: $0, token: TokenStore.load()) }
        self.api = api
        status = api == nil ? .unavailable : api?.token == nil ? .signedOut : .loading
    }

    var isReady: Bool { if case .ready = status { true } else { false } }

    /// Führt eine Anfrage aus. Ist die Sitzung abgelaufen, führt der Weg zurück zur Anmeldung.
    func request<Answer>(_ work: @MainActor (API) async throws -> Answer) async throws -> Answer {
        guard let api, let token = api.token else { throw ServerError.signedOut }
        do {
            return try await work(api)
        } catch ServerError.signedOut {
            if self.api?.token == token { forget() }
            throw ServerError.signedOut
        }
    }

    func refresh() async {
        guard status == .loading else { return }
        await run { _ in try await self.loadProfile() }
    }

    /// Holt Kontostand und Einstellungen neu, ohne die Ansicht zu wechseln.
    func refreshInfo() async {
        guard isReady, let answer: ProfileAnswer = try? await request({ try await $0.get("api/profile") }) else { return }
        info = answer.account
    }

    func requestCode(for email: String) async {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let isAgain = status == .enterCode(email: email)
        hasResentCode = false
        await run { api in
            try await api.perform("POST", "api/auth/email-otp/send-verification-otp", ["email": email, "type": "sign-in"])
            self.status = .enterCode(email: email)
            self.hasResentCode = isAgain
        }
    }

    func signIn(code: String) async {
        guard case .enterCode(let email) = status else { return }
        isCodeWrong = false
        hasResentCode = false
        await run { api in
            do {
                self.keep(try await api.signIn("api/auth/sign-in/email-otp", ["email": email, "otp": code.filter(\.isNumber)]))
            } catch let error as ServerError where error == .wrongCode {
                self.isCodeWrong = true
                throw error
            }
            // Der Code ist verbraucht. Klappt das Laden nicht, geht es dort mit „Noch einmal versuchen“ weiter.
            self.status = .loading
            try await self.loadProfile()
        }
    }

    func changeEmail() {
        errorText = nil
        status = .signedOut
    }

    // MARK: Apple

    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        appleNonce = UUID().uuidString + UUID().uuidString
        request.requestedScopes = [.email]
        request.nonce = SHA256.hash(data: Data(appleNonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func finish(_ result: Result<ASAuthorization, any Error>) async {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled { errorText = ServerError.failed.localizedDescription }
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let idToken = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
                errorText = ServerError.failed.localizedDescription
                return
            }
            struct Body: Encodable { let provider = "apple"; let idToken: [String: String] }
            let body = Body(idToken: ["token": idToken, "nonce": appleNonce])
            let code = credential.authorizationCode.flatMap { String(data: $0, encoding: .utf8) }
            await run { api in
                self.keep(try await api.signIn("api/auth/sign-in/social", body))
                self.status = .loading
                // Damit trennt der Server beim Löschen des Kontos auch die Verbindung zu Apple.
                if let code { try? await self.request { try await $0.perform("POST", "api/apple-code", ["code": code]) } }
                try await self.loadProfile()
            }
        }
    }

    // MARK: Profil und Konto

    func save(_ profile: Profile, quickChatOnly: Bool?) async {
        await run { _ in
            // Zuerst die Einschränkung, damit es kein Profil ohne sie gibt.
            if let quickChatOnly {
                try await self.request { try await $0.perform("PUT", "api/settings", ["quickChatOnly": quickChatOnly]) }
            }
            try await self.request { try await $0.perform("PUT", "api/profile", profile) }
            try await self.loadProfile()
        }
    }

    func setChatEnabled(_ isEnabled: Bool) async {
        await run { _ in
            try await self.request { try await $0.perform("PUT", "api/settings", ["chatEnabled": isEnabled]) }
            await self.refreshInfo()
        }
    }

    func setAnyLanguage(_ isEnabled: Bool) async {
        await run { _ in
            try await self.request { try await $0.perform("PUT", "api/settings", ["anyLanguage": isEnabled]) }
            await self.refreshInfo()
        }
    }

    func register(device: String) async {
        guard isReady else { return }
        try? await request { try await $0.perform("POST", "api/device", ["token": device]) }
    }

    /// Damit die Lieblingsgebiete auch in Duellen gelten. Wird bei der nächsten Anmeldung nachgeholt, falls es nicht klappt.
    func sync(favorites: Set<QuizCategory>) async {
        guard isReady else { return }
        let body = ["favorites": favorites.map(\.rawValue).sorted()]
        try? await request { try await $0.perform("PUT", "api/settings", body) }
    }

    /// Hält auf dem Server fest, welcher Fassung der Nutzungsbedingungen das Konto zugestimmt hat.
    func sync(terms: String) async {
        guard isReady else { return }
        try? await request { try await $0.perform("PUT", "api/settings", ["terms": terms]) }
    }

    /// Danach richten sich Mitteilungen, E-Mails und Zufallsgegner.
    func syncLanguage() async {
        guard isReady else { return }
        try? await request { try await $0.perform("PUT", "api/settings", ["language": AppLanguage.current]) }
    }

    func unblockAll() async {
        await run { _ in try await self.request { try await $0.perform("DELETE", "api/blocks") } }
    }

    func signOut() async {
        if let device = PushCenter.shared.deviceToken {
            try? await request { try await $0.perform("DELETE", "api/device", ["token": device]) }
        }
        // Auf diesem Gerät abmelden, auch wenn der Server gerade nicht erreichbar ist.
        try? await request { try await $0.perform("POST", "api/auth/sign-out") }
        forget()
    }

    func deleteAccount() async {
        await run { _ in
            try await self.request { try await $0.perform("POST", "api/auth/delete-user") }
            self.forget()
        }
    }

    // MARK: Hilfen

    private func run(_ work: @MainActor (API) async throws -> Void) async {
        guard let api, !isBusy else { return }
        isBusy = true
        errorText = nil
        do {
            try await work(api)
        } catch {
            errorText = error.localizedDescription
        }
        isBusy = false
    }

    private func loadProfile() async throws {
        let answer: ProfileAnswer = try await request { try await $0.get("api/profile") }
        info = answer.account
        status = answer.profile.map(Status.ready) ?? .needsProfile
        PushCenter.shared.refreshRegistration()
    }

    private func keep(_ newToken: String) {
        api?.token = newToken
        TokenStore.save(newToken)
    }

    private func forget() {
        api?.token = nil
        PushCenter.shared.stop()
        TokenStore.delete()
        info = nil
        status = .signedOut
    }
}

/// Bewahrt das Sitzungs-Token im Schlüsselbund dieses Geräts auf.
private enum TokenStore {
    private static let query: [CFString: Any] = [
        kSecClass: kSecClassGenericPassword, kSecAttrService: "quizkrake.sitzung", kSecAttrAccount: "token",
    ]

    static func load() -> String? {
        var result: CFTypeRef?
        let search = query.merging([kSecReturnData: true]) { $1 }
        guard SecItemCopyMatching(search as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func save(_ token: String) {
        delete()
        let item = query.merging([
            kSecValueData: Data(token.utf8), kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]) { $1 }
        SecItemAdd(item as CFDictionary, nil)
    }

    static func delete() { SecItemDelete(query as CFDictionary) }
}
