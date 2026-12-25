import SwiftUI

/// Das Maskottchen: ein Krake mit acht Armen, einer je Kategorie.
struct KrakeView: View {
    enum Mood: String {
        case neutral
        case happy = "jubelt"
        case sad = "geknickt"
        case thinking = "denkt"
    }

    var mood: Mood = .neutral

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isStill = reduceMotion || ProcessInfo.processInfo.isLowPowerModeEnabled
        TimelineView(.animation(minimumInterval: 1 / 30, paused: isStill)) { timeline in
            let time = isStill ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Image(decorative: "krake-\(mood.rawValue)")
                .resizable()
                .scaledToFit()
                .scaleEffect(x: 1 - breath(at: time), y: 1 + breath(at: time), anchor: .bottom)
                .rotationEffect(.degrees(sin(time * 0.9) * 2))
                .offset(y: lift(at: time))
        }
    }

    private func breath(at time: TimeInterval) -> CGFloat {
        CGFloat(sin(time * 2) * 0.012)
    }

    /// Ein fröhlicher Krake hüpft, sonst schwebt er ruhig.
    private func lift(at time: TimeInterval) -> CGFloat {
        CGFloat(mood == .happy ? -abs(sin(time * 3)) * 10 : sin(time * 1.4) * 4)
    }
}

#Preview { KrakeView().frame(width: 260, height: 260).background(Theme.sea) }
