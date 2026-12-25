import AVFoundation

/// Spielt kurze Effekte. Achtet auf den Stummschalter und lässt fremde Musik weiterlaufen.
@MainActor
final class SoundPlayer {
    /// Jeder Effekt heißt wie seine Datei im Ordner Sounds.
    enum Effect: String, CaseIterable {
        // Bedienung
        case tippen, karte, karten, auswahl, wischen, zurueck
        // Spiel
        case los, richtig, falsch, tick, tinte, dran, krake
        case richtig2 = "richtig-2", richtig3 = "richtig-3"
        case zeitUm = "zeit-um"
        // Ergebnisse
        case runde, sieg, niederlage, perle, stempel, serie
        case rundeVerloren = "runde-verloren"
        // Chat
        case gesendet, empfangen
    }

    /// Button-Stile haben keinen Zugriff auf das `GameModel`, deshalb gibt es einen gemeinsamen Spieler.
    static let shared = SoundPlayer()

    var isEnabled = true
    private var players: [Effect: AVAudioPlayer] = [:]

    private init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        for effect in Effect.allCases {
            guard let url = Bundle.main.url(forResource: effect.rawValue, withExtension: "m4a"),
                  let player = try? AVAudioPlayer(contentsOf: url) else {
                assertionFailure("Ton fehlt: \(effect.rawValue)")
                continue
            }
            player.prepareToPlay()
            players[effect] = player
        }
    }

    /// Mit `delay` folgt ein Ton auf einen anderen, statt ihn zu überdecken.
    func play(_ effect: Effect, after delay: TimeInterval = 0) {
        guard isEnabled, let player = players[effect] else { return }
        if delay > 0 {
            player.stop()
            player.currentTime = 0
            player.play(atTime: player.deviceCurrentTime + delay)
        } else {
            player.currentTime = 0
            player.play()
        }
    }
}
