import Foundation
import QuizCore

enum AccountError: LocalizedError {
    case offline, wrongCode, tooManyRequests, signedOut, server

    var errorDescription: String? {
        switch self {
        case .offline: String(localized: "Keine Verbindung. Bitte prüfe dein Internet.")
        case .wrongCode: String(localized: "Der Code stimmt nicht oder ist abgelaufen.")
        case .tooManyRequests: String(localized: "Zu viele Versuche. Bitte warte eine Minute.")
        case .signedOut: String(localized: "Bitte melde dich neu an.")
        case .server: String(localized: "Das hat nicht geklappt. Bitte versuche es später noch einmal.")
        }
    }
}

/// Anmeldung und Profil. Liefert bei der Anmeldung das Sitzungs-Token.
protocol AccountService: Sendable {
    func requestCode(email: String) async throws
    func signIn(email: String, code: String) async throws -> String
    func signInWithApple(idToken: String, nonce: String) async throws -> String
    func loadProfile(token: String) async throws -> Profile?
    func save(_ profile: Profile, token: String) async throws
    func signOut(token: String) async throws
    func deleteAccount(token: String) async throws
}

enum AccountServices {
    /// Kommt beim Bauen aus der Einstellung `SERVER_URL`. Ohne sie gibt es keine Anmeldung.
    static let serverURL: URL? = (Bundle.main.object(forInfoDictionaryKey: "ServerURL") as? String)
        .flatMap { $0.isEmpty ? nil : URL(string: $0) }

    static var current: (any AccountService)? {
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-demoKonto") { return DemoAccountService() }
        #endif
        return serverURL.map(LiveAccountService.init(baseURL:))
    }
}

struct LiveAccountService: AccountService {
    let baseURL: URL

    /// Ohne Cookies und Zwischenspeicher: Die Sitzung liegt nur im Schlüsselbund.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 20
        return URLSession(configuration: configuration)
    }()

    private struct ProfileAnswer: Decodable { let profile: Profile? }
    private struct Empty: Encodable {}

    init(baseURL: URL) { self.baseURL = baseURL }

    func requestCode(email: String) async throws {
        _ = try await send("POST", "api/auth/email-otp/send-verification-otp", ["email": email, "type": "sign-in"])
    }

    func signIn(email: String, code: String) async throws -> String {
        try await token(from: send("POST", "api/auth/sign-in/email-otp", ["email": email, "otp": code]))
    }

    func signInWithApple(idToken: String, nonce: String) async throws -> String {
        struct Body: Encodable { let provider = "apple"; let idToken: [String: String] }
        return try await token(from: send("POST", "api/auth/sign-in/social", Body(idToken: ["token": idToken, "nonce": nonce])))
    }

    func loadProfile(token: String) async throws -> Profile? {
        let (data, _) = try await send("GET", "api/profile", nil as Empty?, token: token)
        do { return try JSONDecoder().decode(ProfileAnswer.self, from: data).profile } catch { throw AccountError.server }
    }

    func save(_ profile: Profile, token: String) async throws {
        _ = try await send("PUT", "api/profile", profile, token: token)
    }

    func signOut(token: String) async throws { _ = try await send("POST", "api/auth/sign-out", Empty(), token: token) }

    func deleteAccount(token: String) async throws { _ = try await send("POST", "api/auth/delete-user", Empty(), token: token) }

    private func token(from answer: (Data, HTTPURLResponse)) throws -> String {
        guard let token = answer.1.value(forHTTPHeaderField: "set-auth-token") else { throw AccountError.server }
        return token
    }

    private func send<Body: Encodable>(
        _ method: String, _ path: String, _ body: Body?, token: String? = nil
    ) async throws -> (Data, HTTPURLResponse) {
        var request = URLRequest(url: baseURL.appending(path: path))
        request.httpMethod = method
        if let body {
            request.httpBody = try JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "content-type")
        }
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "authorization") }

        let data: Data, response: URLResponse
        do { (data, response) = try await Self.session.data(for: request) } catch { throw AccountError.offline }
        guard let http = response as? HTTPURLResponse else { throw AccountError.server }
        switch http.statusCode {
        case 200..<300: return (data, http)
        case 401: throw AccountError.signedOut
        case 400 where path.hasSuffix("email-otp"), 403 where path.hasSuffix("email-otp"): throw AccountError.wrongCode
        case 429: throw AccountError.tooManyRequests
        default: throw AccountError.server
        }
    }
}

#if DEBUG
/// Ersatz für Bedientests ohne Server. Der richtige Code ist 123456.
actor DemoAccountService: AccountService {
    private var profile: Profile?

    func requestCode(email: String) {}
    func signIn(email: String, code: String) throws -> String {
        guard code == "123456" else { throw AccountError.wrongCode }
        return "demo"
    }
    func signInWithApple(idToken: String, nonce: String) -> String { "demo" }
    func loadProfile(token: String) -> Profile? { profile }
    func save(_ profile: Profile, token: String) { self.profile = profile }
    func signOut(token: String) {}
    func deleteAccount(token: String) { profile = nil }
}
#endif
