import QuizCore
import SwiftUI

/// Eine Perle in der Farbe ihrer Kategorie, oder der leere Platz dafür.
struct Pearl: View {
    let category: QuizCategory
    var isMine = true

    var body: some View {
        GeometryReader { area in
            if isMine {
                Circle().fill(RadialGradient(
                    colors: [.white, category.color, category.color.mix(with: Theme.deep, by: 0.3)],
                    center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: area.size.width * 0.75
                ))
            } else {
                Circle().strokeBorder(.white.opacity(0.3), lineWidth: 2)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// Der große Moment: Eine Muschel öffnet sich und zeigt die neue Perle.
/// Tippen geht hindurch, das Spiel wartet also nicht.
struct PearlMoment: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isOpen = false
    let category: QuizCategory

    var body: some View {
        let shows = isOpen || reduceMotion
        ZStack {
            Theme.deep.opacity(0.95).ignoresSafeArea()
            VStack(spacing: 28) {
                ZStack(alignment: .bottom) {
                    Circle()
                        .fill(RadialGradient(colors: [category.color.opacity(0.5), .clear], center: .center, startRadius: 0, endRadius: 170))
                        .frame(width: 340, height: 340)
                        .offset(y: 60)
                        .opacity(shows ? 1 : 0)
                    // Obere Schale, klappt nach hinten auf
                    Shell()
                        .frame(width: 230, height: 150)
                        .scaleEffect(y: shows ? 1 : 0.1, anchor: .bottom)
                        .offset(y: -40)
                    // Untere Schale, darin liegt die Perle
                    Shell()
                        .frame(width: 230, height: 60)
                        .scaleEffect(y: -1)
                    Pearl(category: category)
                        .frame(width: 96, height: 96)
                        .scaleEffect(shows ? 1 : 0.2, anchor: .bottom)
                        .shadow(color: Theme.deep.opacity(0.6), radius: 8, y: 6)
                        .offset(y: -34)
                }
                Text("Ohne Fehler: Diese Perle gehört dir!")
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                CategoryLabel(category: category).font(.title3.bold())
            }
            .padding(24)
            if isOpen { ConfettiView() }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .transition(.opacity)
        .onAppear {
            AccessibilityNotification.Announcement(String(localized: "Ohne Fehler: Diese Perle gehört dir!")).post()
            withAnimation(.spring(duration: 0.7, bounce: 0.35).delay(0.25)) { isOpen = true }
        }
    }
}

private struct Shell: View {
    var body: some View {
        Fan()
            .fill(LinearGradient(colors: [Color(red: 1, green: 0.86, blue: 0.80), Color(red: 0.93, green: 0.58, blue: 0.60)], startPoint: .top, endPoint: .bottom))
            .overlay { Fan(isRibs: true).stroke(Color(red: 0.72, green: 0.36, blue: 0.42).opacity(0.7), style: StrokeStyle(lineWidth: 2.5, lineCap: .round)) }
    }
}

/// Fächer mit gewelltem Rand, der Drehpunkt liegt unten in der Mitte.
private struct Fan: Shape {
    var isRibs = false

    func path(in area: CGRect) -> Path {
        let waves = 7
        func point(_ step: Double, _ reach: Double) -> CGPoint {
            let angle = Double.pi * (1 - step / Double(waves))
            return CGPoint(
                x: Double(area.midX) + cos(angle) * Double(area.width) / 2 * reach,
                y: Double(area.maxY) - sin(angle) * Double(area.height) * reach
            )
        }
        var path = Path()
        let hinge = CGPoint(x: area.midX, y: area.maxY)
        if isRibs {
            for wave in 1..<waves {
                path.move(to: hinge)
                path.addLine(to: point(Double(wave), 0.86))
            }
        } else {
            path.move(to: point(0, 0.88))
            for wave in 0..<waves {
                path.addQuadCurve(to: point(Double(wave) + 1, 0.88), control: point(Double(wave) + 0.5, 1.12))
            }
            path.closeSubpath()
        }
        return path
    }
}
