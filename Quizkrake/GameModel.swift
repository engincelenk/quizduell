import Foundation
import Observation
import QuizCore

/// Hält das laufende Spiel, die Uhr und die lokal gespeicherten Daten.
@MainActor
@Observable
final class GameModel {
    enum Screen { case home, setup, stats, game, account, duels, settings, daily, family }

    private struct SavedGame: Codable {
        var game: SoloGame
        var timeMode: TimeMode
        var countdown: Countdown?
    }

    private(set) var screen: Screen = .home {
        didSet {
            guard screen != oldValue else { return }
            correctInARow = 0
            // Der Spielbeginn hat einen eigenen Ton.
            if screen != .game { sounds.play(screen == .home ? .zurueck : .wischen) }
        }
    }
    private(set) var game: SoloGame?
    private(set) var countdown: Countdown?
    private(set) var stats = PlayerStats()
    /// Gerade gewonnen, wird groß gefeiert
    private(set) var newPearl: QuizCategory?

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
            sounds.play(.auswahl)
        }
    }

    var isHapticOn = !UserDefaults.standard.bool(forKey: Key.noHaptics) {
        didSet {
            defaults.set(!isHapticOn, forKey: Key.noHaptics)
            sounds.play(.auswahl)
        }
    }

    /// Lieblingsgebiete stehen bei der Kategoriewahl zuerst zur Auswahl. Leer heißt: alles gemischt.
    var favorites = Set((UserDefaults.standard.stringArray(forKey: Key.favorites) ?? []).compactMap(QuizCategory.init(rawValue:))) {
        didSet { defaults.set(favorites.map(\.rawValue), forKey: Key.favorites) }
    }

    /// Fragen nur zu diesem Land, gegen den Computer und in neuen Duellen. Leer heißt: allgemeine Fragen.
    var land = UserDefaults.standard.string(forKey: Key.land).flatMap(Land.init(rawValue:)) {
        didSet { defaults.set(land?.rawValue, forKey: Key.land) }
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

    private let sounds = SoundPlayer.shared
    private var correctInARow = 0
    private var bank: QuestionBank
    private var bankLand: Land?
    private var celebration: Task<Void, Never>?
    private var seen: [String] = []
    private var rng = SystemRandomNumberGenerator()
    private let defaults: UserDefaults

    private enum Key {
        static let game = "spielstand", stats = "statistik", seen = "gesehen", muted = "stumm"
        static let noHaptics = "ohneVibration", terms = "nutzungsbedingungen", favorites = "lieblingsgebiete"
        static let level = "staerke", timeMode = "bedenkzeit", land = "land", family = "familienrunde", heard = "gehoerteDuelle"
    }

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        defaults = .standard
        if arguments.contains("-frischerStart") {
            [Key.game, Key.stats, Key.seen, Key.family].forEach(defaults.removeObject(forKey:))
        }
        bank = Self.loadBank(nil)
        if arguments.contains("-frischerStart") {
            acceptedTerms = nil
            favorites = []
            land = nil
            level = .mittel
            timeMode = .normal
        }
        sounds.isEnabled = isSoundOn
        stats = load(PlayerStats.self, Key.stats) ?? PlayerStats()
        // Für das Bild im Bedientest bleibt die Feier stehen.
        if arguments.contains("-perleZeigen") { newPearl = .kunstLiteratur }
        seen = defaults.stringArray(forKey: Key.seen) ?? []
        if let saved = load(SavedGame.self, Key.game) {
            game = saved.game
            timeMode = saved.timeMode
            countdown = saved.countdown
        }
    }

    private static func loadBank(_ land: Land?) -> QuestionBank {
        do {
            return try QuestionBank.bundled(language: AppLanguage.current, land: land)
        } catch {
            fatalError("Fragenbestand fehlt oder ist beschädigt: \(error)")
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
    func showDaily() { screen = .daily }
    func showFamily() { screen = .family }
    func showSettings() { screen = .settings }

    func continueGame() {
        guard hasOpenGame else { return }
        screen = .game
        sounds.play(.wischen)
        resumeClock()
    }

    // MARK: Spiel

    func startGame() {
        game = SoloGame(level: level, land: land, favorites: favorites, using: &rng)
        countdown = nil
        screen = .game
        correctInARow = 0
        sounds.play(.los)
        save()
    }

    func choose(_ category: QuizCategory) {
        guard var game else { return }
        useBank(for: game.land)
        guard game.start(category, from: bank, seen: seen, using: &rng) else { return }
        self.game = game
        beginQuestion()
    }

    private func useBank(for land: Land?) {
        guard bankLand != land else { return }
        bank = Self.loadBank(land)
        bankLand = land
    }

    func familyGame(_ players: [FamilyGame.Player]) -> FamilyGame {
        useBank(for: land)
        return FamilyGame(players: players, from: bank, seen: seen, using: &rng)
    }

    /// Eine angefangene Familienrunde übersteht auch das Beenden der App.
    var savedFamilyGame: FamilyGame? {
        get { load(FamilyGame.self, Key.family) }
        set { if let newValue { store(newValue, Key.family) } else { defaults.removeObject(forKey: Key.family) } }
    }

    func answer(_ answer: String?) {
        guard var game, game.submit(answer) else { return }
        playAnswer(isCorrect: game.currentTurn?.playerIsCorrect == true, isTimeout: answer == nil)
        if let turn = game.currentTurn, turn.playerIsCorrect { know([turn.question.id]) }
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
            if let round = game.rounds.last {
                if round.playerScore == round.turns.count, !stats.hasPearl(round.category) {
                    earnPearl(round.category)
                } else {
                    sounds.play(round.playerScore < round.computerScore ? .rundeVerloren : .runde)
                }
            }
        } else if game.phase == .finished {
            sounds.play(game.outcome == .win ? .sieg : game.outcome == .loss ? .niederlage : .runde)
            stats.record(game)
            store(stats, Key.stats)
        } else {
            sounds.play(game.computerChoice == nil ? .karten : .krake)
        }
        save()
    }

    /// Perlen zählen auch in Duellen.
    func earnPearl(_ category: QuizCategory, after delay: TimeInterval = 0) {
        guard !stats.hasPearl(category) else { return }
        stats.earnPearl(category)
        store(stats, Key.stats)
        sounds.play(.perle, after: delay)
        celebration?.cancel()
        celebration = Task {
            if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
            guard !Task.isCancelled else { return }
            newPearl = category
            try? await Task.sleep(for: .seconds(2.6))
            if !Task.isCancelled { newPearl = nil }
        }
    }

    /// Trägt richtig beantwortete Länderfragen in den Kulturpass ein.
    func know(_ ids: [String]) {
        var isNew = false
        let stamps = earnedStamps
        for id in ids where stats.know(id) { isNew = true }
        guard isNew else { return }
        store(stats, Key.stats)
        // Folgt auf den Ton für die richtige Antwort.
        if earnedStamps != stamps { sounds.play(.stempel, after: 1.1) }
    }

    private var earnedStamps: [Stamp?] { Land.allCases.map { Stamp.earned(for: stats.known(in: $0)) } }

    // MARK: Ton und Uhr

    func remaining(at date: Date) -> TimeInterval? { countdown?.remaining(at: date) }

    func tick() { sounds.play(.tick) }

    func play(_ effect: SoundPlayer.Effect) { sounds.play(effect) }

    /// Der Ausgang eines Duells klingt nur beim ersten Ansehen, nicht nach jedem Blick in den Chat.
    func playResult(of duel: Duel) {
        var heard = defaults.stringArray(forKey: Key.heard) ?? []
        guard !heard.contains(duel.id) else { return }
        heard.append(duel.id)
        defaults.set(Array(heard.suffix(200)), forKey: Key.heard)
        sounds.play(duel.result == .sieg ? .sieg : duel.result == .niederlage ? .niederlage : .runde)
    }

    func resetStreak() { correctInARow = 0 }

    /// Mehrere richtige Antworten in Folge klingen höher, jede dritte glitzert.
    func playAnswer(isCorrect: Bool, isTimeout: Bool) {
        correctInARow = isCorrect ? correctInARow + 1 : 0
        switch correctInARow {
        case 0: sounds.play(isTimeout ? .zeitUm : .falsch)
        case 1: sounds.play(.richtig)
        // Der lange Glitzerton bleibt etwas Besonderes.
        case let count where count.isMultiple(of: 3): sounds.play(.richtig3)
        default: sounds.play(.richtig2)
        }
    }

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
        if let id = game?.currentTurn?.question.id { markSeen([id]) }
        countdown = timeMode.seconds.map { Countdown(total: $0) }
        countdown?.resume(at: .now)
        save()
    }

    /// Zuletzt gesehene Fragen kommen als letzte wieder. Auch die aus Duellen zählen.
    func markSeen(_ ids: [String]) {
        guard !ids.isEmpty else { return }
        let new = Set(ids)
        seen.removeAll(where: new.contains)
        seen += ids
        defaults.set(seen, forKey: Key.seen)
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
