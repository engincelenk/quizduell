import QuizCore
import SwiftUI

/// Das Maskottchen: ein Krake mit acht Armen, einer je Kategorie.
struct KrakeView: View {
    enum Mood { case neutral, happy, sad }

    var mood: Mood = .neutral
    /// Diese Arme leuchten in ihrer Kategoriefarbe, die übrigen sind blass.
    var active: Set<QuizCategory> = Set(QuizCategory.allCases)

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 200
            context.translateBy(x: (size.width - 200 * scale) / 2, y: (size.height - 200 * scale) / 2)
            context.scaleBy(x: scale, y: scale)

            for (index, category) in QuizCategory.allCases.enumerated() {
                let color = active.contains(category) ? category.color : Color.white.opacity(0.25)
                context.stroke(Self.arm(index), with: .color(color), style: StrokeStyle(lineWidth: 13, lineCap: .round))
            }
            context.fill(Path(ellipseIn: CGRect(x: 50, y: 22, width: 100, height: 104)), with: .color(Theme.coral))
            drawFace(in: context)
        }
        .accessibilityHidden(true)
    }

    private static func arm(_ index: Int) -> Path {
        let offset = CGFloat(index) - 3.5
        let end = CGPoint(x: 100 + offset * 24, y: 176 - abs(offset) * 14)
        var path = Path()
        path.move(to: CGPoint(x: 100 + offset * 10, y: 104))
        path.addCurve(
            to: end,
            control1: CGPoint(x: 100 + offset * 12, y: 150),
            control2: CGPoint(x: end.x - offset * 5, y: end.y + 22)
        )
        return path
    }

    private func drawFace(in context: GraphicsContext) {
        for x in [80.0, 120.0] {
            context.fill(Path(ellipseIn: CGRect(x: x - 13, y: 60, width: 26, height: 28)), with: .color(.white))
            context.fill(Path(ellipseIn: CGRect(x: x - 6, y: 68, width: 13, height: 15)), with: .color(Theme.deep))
            context.fill(Path(ellipseIn: CGRect(x: x + 1, y: 70, width: 4, height: 4)), with: .color(.white))
        }
        let bend: CGFloat = switch mood {
        case .neutral: 6
        case .happy: 14
        case .sad: -9
        }
        var mouth = Path()
        let y: CGFloat = mood == .sad ? 108 : 100
        mouth.move(to: CGPoint(x: 87, y: y))
        mouth.addQuadCurve(to: CGPoint(x: 113, y: y), control: CGPoint(x: 100, y: y + bend))
        context.stroke(mouth, with: .color(Theme.deep), style: StrokeStyle(lineWidth: 4, lineCap: .round))
    }
}

#Preview { KrakeView().frame(width: 260, height: 260).background(Theme.sea) }
