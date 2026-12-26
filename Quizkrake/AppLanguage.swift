import Foundation

/// Sprache, in der die App gerade läuft. iOS wählt sie nach den Einstellungen des iPhones, sonst Englisch.
enum AppLanguage {
    static let current = Bundle.main.preferredLocalizations.first.map { String($0.prefix(2)) } ?? "en"

    /// Name in der Sprache selbst, zum Beispiel „Türkçe“
    static var name: String {
        let locale = Locale(identifier: current)
        return locale.localizedString(forLanguageCode: current)?.capitalized(with: locale) ?? current
    }
}
