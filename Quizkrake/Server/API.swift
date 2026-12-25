import Foundation

enum ServerError: LocalizedError, Equatable {
    case offline, wrongCode, tooManyRequests, signedOut, failed
    /// Der Server lehnt aus einem fachlichen Grund ab und nennt ein Kürzel.
    case rejected(String)

    /// Ohne begonnene Testphase oder nach ihrem Ende
    var needsPurchase: Bool { self == .rejected("kauf-noetig") || self == .rejected("testphase-noetig") }

    var errorDescription: String? {
        switch self {
        case .offline: String(localized: "Keine Verbindung. Bitte prüfe dein Internet.")
        case .wrongCode: String(localized: "Der Code stimmt nicht oder ist abgelaufen.")
        case .tooManyRequests: String(localized: "Zu viele Versuche. Bitte warte eine Minute.")
        case .signedOut: String(localized: "Bitte melde dich neu an.")
        case .failed: String(localized: "Das hat nicht geklappt. Bitte versuche es später noch einmal.")
        case .rejected(let reason):
            switch reason {
            case "beleidigend": String(localized: "Das verstößt gegen die Regeln. Bitte formuliere es anders.")
            case "kontaktdaten": String(localized: "Links, E-Mail-Adressen und Telefonnummern sind hier nicht erlaubt.")
            case "chat-gesperrt": String(localized: "Hier kannst du gerade nicht schreiben.")
            case "code-falsch": String(localized: "Diesen Code gibt es nicht, oder er ist abgelaufen.")
            case "eigener-code": String(localized: "Das ist dein eigener Code. Schick ihn einem Freund.")
            case "zu-viele-duelle": String(localized: "Du hast schon 10 offene Duelle. Spiel erst eins davon zu Ende.")
            case "gesperrt": String(localized: "Dein Konto ist für Duelle gesperrt. Bei Fragen hilft dir die Seite „Hilfe“ in den Einstellungen.")
            case "gegner-weg": String(localized: "Dieser Gegner ist nicht mehr verfügbar.")
            case "alter-gesperrt": String(localized: "Dein Alter kannst du hier nicht hochsetzen. Schreib uns über „Hilfe“ in den Einstellungen.")
            case "name-zeichen": String(localized: "Bitte nimm für den Namen nur lateinische oder nur arabische Buchstaben, dazu Ziffern.")
            case "name-vergeben": String(localized: "Dieser Name ist für uns reserviert. Bitte nimm einen anderen.")
            case "mail-grenze": String(localized: "Heute wollen sehr viele mitspielen, wir können gerade keine Codes mehr verschicken. Nimm „Mit Apple anmelden“ oder versuche es morgen noch einmal.")
            case "pause": String(localized: "Neue Duelle machen gerade Pause. Gegen den Kraken kannst du weiterspielen.")
            case "update-noetig": String(localized: "Für Duelle brauchst du die neue Version. Bitte aktualisiere Quizkrake im App Store.")
            case "beleg-ungueltig": String(localized: "Der Kauf ließ sich nicht bestätigen. Tippe auf „Kauf wiederherstellen“.")
            default: String(localized: "Das hat nicht geklappt. Bitte versuche es später noch einmal.")
            }
        }
    }
}

/// Verbindung zum Quizkrake-Server.
struct API: Sendable {
    struct Empty: Codable, Sendable {}
    private struct Reason: Decodable { let error: String }

    let baseURL: URL
    var token: String?

    /// Kommt beim Bauen aus der Einstellung `SERVER_URL`. Ohne sie gibt es weder Anmeldung noch Duelle.
    static let serverURL: URL? = (Bundle.main.object(forInfoDictionaryKey: "ServerURL") as? String)
        .flatMap { $0.isEmpty ? nil : URL(string: $0) }

    /// Damit der Server sehr alte Versionen um ein Update bitten kann.
    private static let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String

    /// Ohne Cookies und Zwischenspeicher: Die Sitzung liegt nur im Schlüsselbund.
    private static let session: URLSession = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieAcceptPolicy = .never
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 30
        return URLSession(configuration: configuration)
    }()

    func get<Answer: Decodable>(_ path: String) async throws -> Answer {
        try decode(await send("GET", path, nil as Empty?).0)
    }

    func post<Answer: Decodable>(_ path: String, _ body: some Encodable = Empty()) async throws -> Answer {
        try decode(await send("POST", path, body).0)
    }

    func perform(_ method: String, _ path: String, _ body: some Encodable = Empty()) async throws {
        _ = try await send(method, path, body)
    }

    /// Meldet an und liefert das neue Sitzungs-Token.
    func signIn(_ path: String, _ body: some Encodable) async throws -> String {
        guard let token = try await send("POST", path, body).1.value(forHTTPHeaderField: "set-auth-token") else {
            throw ServerError.failed
        }
        return token
    }

    private func decode<Answer: Decodable>(_ data: Data) throws -> Answer {
        do { return try JSONDecoder().decode(Answer.self, from: data) } catch { throw ServerError.failed }
    }

    private func send<Body: Encodable>(_ method: String, _ path: String, _ body: Body?) async throws -> (Data, HTTPURLResponse) {
        guard let url = URL(string: path, relativeTo: baseURL) else { throw ServerError.failed }
        var request = URLRequest(url: url)
        request.httpMethod = method
        if let body {
            request.httpBody = try JSONEncoder().encode(body)
            request.setValue("application/json", forHTTPHeaderField: "content-type")
        }
        request.setValue(Self.build, forHTTPHeaderField: "x-app-build")
        request.setValue(AppLanguage.current, forHTTPHeaderField: "x-app-language")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "authorization") }

        let data: Data, response: URLResponse
        do {
            (data, response) = try await Self.session.data(for: request)
        } catch {
            if Task.isCancelled { throw CancellationError() }
            throw ServerError.offline
        }
        guard let http = response as? HTTPURLResponse else { throw ServerError.failed }
        switch http.statusCode {
        case 200..<300: return (data, http)
        case 401: throw ServerError.signedOut
        case 400 where path.hasSuffix("email-otp"), 403 where path.hasSuffix("email-otp"): throw ServerError.wrongCode
        case 429: throw ServerError.tooManyRequests
        default:
            throw (try? JSONDecoder().decode(Reason.self, from: data)).map { ServerError.rejected($0.error) } ?? .failed
        }
    }
}
