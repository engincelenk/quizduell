import QuizCore
import SwiftUI

/// Aufsteigende Luftblasen hinter dem Spiel.
struct BubblesView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if !reduceMotion, !ProcessInfo.processInfo.isLowPowerModeEnabled {
            TimelineView(.animation(minimumInterval: 1 / 20)) { timeline in
                Canvas { context, size in
                    let time = timeline.date.timeIntervalSinceReferenceDate
                    for index in 0..<14 {
                        let seed = Double(index)
                        let duration = 11 + (seed * 3.7).truncatingRemainder(dividingBy: 9)
                        let progress = ((time + seed * 5.3) / duration).truncatingRemainder(dividingBy: 1)
                        let radius = 3 + (seed * 2.3).truncatingRemainder(dividingBy: 8)
                        let column = (seed * 0.618).truncatingRemainder(dividingBy: 1)
                        let x = Double(size.width) * column + sin(time * 0.8 + seed) * 10
                        let y = Double(size.height) * (1.05 - progress * 1.1)
                        let bubble = Path(ellipseIn: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
                        context.stroke(bubble, with: .color(.white.opacity(0.14)), lineWidth: 1.5)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}

/// Einmaliger Konfettiregen in den Kategoriefarben.
struct ConfettiView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date.now
    @State private var isDone = false
    private let duration = 3.5

    var body: some View {
        if !reduceMotion, !isDone {
            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    let time = timeline.date.timeIntervalSince(start)
                    let colors = QuizCategory.allCases.map(\.color)
                    for index in 0..<70 {
                        let seed = Double(index)
                        let delay = (seed * 0.37).truncatingRemainder(dividingBy: 0.8)
                        let progress = (time - delay) / (duration - 0.8)
                        guard (0...1).contains(progress) else { continue }
                        let column = (seed * 0.618).truncatingRemainder(dividingBy: 1)
                        var piece = context
                        piece.opacity = min(1, (1 - progress) * 4)
                        let x = Double(size.width) * column + sin(time * 3 + seed) * 18
                        piece.translateBy(x: CGFloat(x), y: CGFloat(Double(size.height) * progress))
                        piece.rotate(by: .radians(time * 4 + seed))
                        piece.fill(Path(CGRect(x: -5, y: -3, width: 10, height: 6)), with: .color(colors[index % colors.count]))
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            .task {
                try? await Task.sleep(for: .seconds(duration))
                isDone = true
            }
        }
    }
}

private struct RiseIn: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isVisible = false
    let index: Int

    func body(content: Content) -> some View {
        content
            .opacity(isVisible || reduceMotion ? 1 : 0)
            .offset(y: isVisible || reduceMotion ? 0 : 24)
            .onAppear {
                withAnimation(.spring(duration: 0.4, bounce: 0.3).delay(Double(index) * 0.06)) { isVisible = true }
            }
    }
}

extension View {
    /// Lässt Karten nacheinander von unten hereingleiten.
    func riseIn(_ index: Int) -> some View { modifier(RiseIn(index: index)) }
}
