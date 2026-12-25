import Foundation
import Observation
import QuizCore

/// Hält das laufende Spiel, die Uhr und die lokal gespeicherten Daten.
@MainActor
@Observable
final class GameModel {
    enum Screen { case home, setup, stats, game, account, duels, settings }

    private struct SavedGame: Codable {
        var game: SoloGame
        var timeMode: TimeMode
        var countdown: Countdown?
    }

    private(set) var screen: Screen = .home
    private(set) var game: SoloGame?
    private(set) var countdown: Countdown?
    private(set) var stats = PlayerStats()

    var level = UserDefaults.standard.string(forKey: Key.level).flatMap(OpponentLevel.init(rawValue:)) ?? .mittel {
        didSet { defaults.set(level.rawValue, forKey: Key.level) }
    }

    var timeMode = UserDefaults.standard.string(forKey: Key.timeMode).flatMap(TimeMode.init(rawValue:)) ?? .normal {
        didSet { defaults.set(timeMode.rawValue, forKey: Key.timeMode) }
    }

    var isSoundOn = !UserDefaults.standard.bool(forKey: Key.muted) {
        didSet {
            sounds.isEnabled = isSoundOn
            defaults.set(!isSoundOn, forKey: Key.muted)
        }
    }

    var isHapticOn = !UserDefaults.standard.bool(forKey: Key.noHaptics) {
        didSet { defaults.set(!isHapticOn, forKey: Key.noHaptics) }
    }

    /// Lieblingsgebiete stehen bei der Kategoriewahl zuerst zur Auswahl. Leer heißt: alles gemischt.
    var favorites = Set((UserDefaults.standard.stringArray(forKey: Key.favorites) ?? []).compactMap(QuizCategory.init(rawValue:))) {
        didSet { defaults.set(favorites.map(\.rawValue), forKey: Key.favorites) }
    }

    /// Fassung der Nutzungsbedingungen auf dem Server, siehe `termsVersion` in `server/src/pages.ts`.
    static let currentTerms = "2026-12-25"

    /// Zuletzt angenommene Fassung
    private(set) var acceptedTerms = UserDefaults.standard.string(forKey: Key.terms) {
        didSet { defaults.set(acceptedTerms, forKey: Key.terms) }
    }

    /// Ohne Zustimmung zu Regeln und Nutzungsbedingungen gibt es weder Duelle noch Chat.
    var acceptsRules: Bool { acceptedTerms == Self.currentTerms }

    func acceptRules() { acceptedTerms = Self.currentTerms }

    private let sounds = SoundPlayer()
    private let bank: QuestionBank
    private var seen: [String] = []
    private var rng = SystemRandomNumberGenerator()
    private let defaults: UserDefaults

    private enum Key {
        static let game = "spielstand", stats = "statistik", seen = "gesehen", muted = "stumm"
        static let noHaptics = "ohneVibration", terms = "nutzungsbedingungen", favorites = "lieblingsgebiete"
        static let level = "staerke", timeMode = "bedenkzeit"
    }

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        defaults = .standard
        if arguments.contains("-frischerStart") {
            [Key.game, Key.stats, Key.seen].forEach(defaults.removeObject(forKey:))
        }
        do {
            bank = try QuestionBank.bundled(language: AppLanguage.current)
        } catch {
            fatalError("Fragenbestand fehlt oder ist beschädigt: \(error)")
        }
        if arguments.contains("-frischerStart") {
            acceptedTerms = nil
            favorites = []
            level = .mittel
            timeMode = .normal
        }
        sounds.isEnabled = isSoundOn
        stats = load(PlayerStats.self, Key.stats) ?? PlayerStats()
        seen = defaults.stringArray(forKey: Key.seen) ?? []
        if let saved = load(SavedGame.self, Key.game) {
            game = saved.game
            timeMode = saved.timeMode
            countdown = saved.countdown
        }
    }

    var hasOpenGame: Bool {
        guard let game else { return false }
        return game.phase != .finished
    }

    // MARK: Navigation

    func showHome() {
        pauseClock()
        if game?.phase == .finished { game = nil; save() }
        screen = .home
    }

    func showSetup() { screen = .setup }
    func showStats() { screen = .stats }
    func showAccount() { screen = .account }
    func showDuels() { screen = .duels }
    func showSettings() { screen = .settings }

    func continueGame() {
        guard hasOpenGame else { return }
        screen = .game
        resumeClock()
    }

    // MARK: Spiel

    func startGame() {
        game = SoloGame(level: level, favorites: favorites, using: &rng)
        countdown = nil
        screen = .game
        save()
    }

    func choose(_ category: QuizCategory) {
        guard var game, game.start(category, from: bank, seen: seen, using: &rng) else { return }
        sounds.play(.auswahl)
        self.game = game
        beginQuestion()
    }

    func answer(_ answer: String?) {
        guard var game, game.submit(answer) else { return }
        sounds.play(answer == nil ? .zeitUm : game.currentTurn?.playerIsCorrect == true ? .richtig : .falsch)
        self.game = game
        countdown = nil
        save()
    }

    func advance() {
        guard var game else { return }
        game.advance(using: &rng)
        self.game = game
        if game.phase == .question {
            beginQuestion()
        } else if game.phase == .roundResult {
            sounds.play(.runde)
            if let round = game.rounds.last, round.playerScore == round.turns.count { earnArm(round.category) }
        } else if game.phase == .finished {
            sounds.play(game.outcome == .win ? .sieg : game.outcome == .loss ? .niederlage : .runde)
            stats.record(game)
            store(stats, Key.stats)
        }
        save()
    }

    /// Arme zählen auch in Duellen.
    func earnArm(_ category: QuizCategory) {
        guard !stats.hasArm(category) else { return }
        stats.earnArm(category)
        store(stats, Key.stats)
    }

    // MARK: Uhr

    func remaining(at date: Date) -> TimeInterval? { countdown?.remaining(at: date) }

    func tick() { sounds.play(.tick) }

    func play(_ effect: SoundPlayer.Effect) { sounds.play(effect) }

    func pauseClock() {
        guard countdown?.isRunning == true else { return }
        countdown?.pause(at: .now)
        save()
    }

    func resumeClock() {
        guard screen == .game, game?.phase == .question else { return }
        countdown?.resume(at: .now)
    }

    private func beginQuestion() {
        if let id = game?.currentTurn?.question.id {
            seen.removeAll { $0 == id }
            seen.append(id)
            defaults.set(seen, forKey: Key.seen)
        }
        countdown = timeMode.seconds.map { Countdown(total: $0) }
        countdown?.resume(at: .now)
        save()
    }

    // MARK: Speicher

    private func save() {
        guard let game, game.phase != .finished else {
            defaults.removeObject(forKey: Key.game)
            return
        }
        var clock = countdown
        clock?.pause(at: .now)
        store(SavedGame(game: game, timeMode: timeMode, countdown: clock), Key.game)
    }

    private func store<T: Encodable>(_ value: T, _ key: String) {
        defaults.set(try? JSONEncoder().encode(value), forKey: key)
    }

    private func load<T: Decodable>(_ type: T.Type, _ key: String) -> T? {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(type, from: $0) }
    }
}
