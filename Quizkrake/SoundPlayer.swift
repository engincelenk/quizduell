import AVFoundation

/// Spielt kurze Effekte. Achtet auf den Stummschalter und lässt fremde Musik weiterlaufen.
@MainActor
final class SoundPlayer {
    enum Effect: String, CaseIterable {
        case auswahl, richtig, falsch, tick, runde, sieg, niederlage
        case zeitUm = "zeit-um"
    }

    var isEnabled = true
    private var players: [Effect: AVAudioPlayer] = [:]

    init() {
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

    func play(_ effect: Effect) {
        guard isEnabled, let player = players[effect] else { return }
        player.currentTime = 0
        player.play()
    }
}
