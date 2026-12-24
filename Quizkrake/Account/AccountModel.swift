import AuthenticationServices
import CryptoKit
import Foundation
import Observation
import QuizCore
import Security

@MainActor
@Observable
final class AccountModel {
    enum Status: Equatable { case unavailable, signedOut, enterCode(email: String), loading, needsProfile, ready(Profile) }

    private(set) var status: Status
    private(set) var isBusy = false
    var errorText: String?

    private let service: (any AccountService)?
    private var token: String?
    private var appleNonce = ""

    init(service: (any AccountService)? = AccountServices.current) {
        self.service = service
        let savedToken = service is LiveAccountService ? TokenStore.load() : nil
        token = savedToken
        status = service == nil ? .unavailable : savedToken == nil ? .signedOut : .loading
    }

    func refresh() async {
        guard status == .loading else { return }
        await run { service in try await self.loadProfile(from: service) }
    }

    func requestCode(for email: String) async {
        let email = email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        await run { service in
            try await service.requestCode(email: email)
            self.status = .enterCode(email: email)
        }
    }

    func signIn(code: String) async {
        guard case .enterCode(let email) = status else { return }
        await run { service in
            self.keep(try await service.signIn(email: email, code: code.filter(\.isNumber)))
            try await self.loadProfile(from: service)
        }
    }

    func changeEmail() { status = .signedOut }

    // MARK: Apple

    func prepare(_ request: ASAuthorizationAppleIDRequest) {
        appleNonce = UUID().uuidString + UUID().uuidString
        request.requestedScopes = [.email]
        request.nonce = SHA256.hash(data: Data(appleNonce.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    func finish(_ result: Result<ASAuthorization, any Error>) async {
        switch result {
        case .failure(let error):
            if (error as? ASAuthorizationError)?.code != .canceled { errorText = AccountError.server.localizedDescription }
        case .success(let authorization):
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let idToken = credential.identityToken.flatMap({ String(data: $0, encoding: .utf8) }) else {
                errorText = AccountError.server.localizedDescription
                return
            }
            let nonce = appleNonce
            await run { service in
                self.keep(try await service.signInWithApple(idToken: idToken, nonce: nonce))
                try await self.loadProfile(from: service)
            }
        }
    }

    // MARK: Profil und Konto

    func save(_ profile: Profile) async {
        await run { service in
            try await service.save(profile, token: self.requireToken())
            self.status = .ready(profile)
        }
    }

    func signOut() async {
        // Auf diesem Gerät abmelden, auch wenn der Server gerade nicht erreichbar ist.
        if let token { try? await service?.signOut(token: token) }
        forget()
    }

    func deleteAccount() async {
        await run { service in
            try await service.deleteAccount(token: self.requireToken())
            self.forget()
        }
    }

    // MARK: Hilfen

    private func run(_ work: @MainActor (any AccountService) async throws -> Void) async {
        guard let service, !isBusy else { return }
        isBusy = true
        errorText = nil
        do {
            try await work(service)
        } catch AccountError.signedOut {
            forget()
            errorText = AccountError.signedOut.localizedDescription
        } catch {
            errorText = error.localizedDescription
        }
        isBusy = false
    }

    private func loadProfile(from service: any AccountService) async throws {
        status = .loading
        status = try await service.loadProfile(token: requireToken()).map(Status.ready) ?? .needsProfile
    }

    private func requireToken() throws -> String {
        guard let token else { throw AccountError.signedOut }
        return token
    }

    private func keep(_ newToken: String) {
        token = newToken
        if service is LiveAccountService { TokenStore.save(newToken) }
    }

    private func forget() {
        token = nil
        if service is LiveAccountService { TokenStore.delete() }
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
