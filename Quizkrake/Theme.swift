import QuizCore
import SwiftUI

enum Theme {
    static let coral = Color(red: 1.00, green: 0.48, blue: 0.40)
    static let deep = Color(red: 0.03, green: 0.09, blue: 0.20)
    static let sea = Color(red: 0.05, green: 0.24, blue: 0.38)
    static let card = Color.white.opacity(0.10)
    static let good = Color(red: 0.40, green: 0.90, blue: 0.62)
    static let bad = Color(red: 1.00, green: 0.62, blue: 0.62)
}

extension QuizCategory {
    var title: LocalizedStringKey {
        switch self {
        case .geschichte: "Geschichte"
        case .erdkunde: "Erdkunde"
        case .natur: "Tiere und Natur"
        case .wissenschaft: "Wissenschaft"
        case .sport: "Sport"
        case .filmTv: "Film und TV"
        case .musik: "Musik"
        case .kunstLiteratur: "Kunst und Literatur"
        case .alltag: "Alltag"
        case .essen: "Essen und Trinken"
        case .technik: "Technik und Games"
        case .mythen: "Mythen und Sagen"
        }
    }

    var imageName: String { "kategorie-\(rawValue)" }

    var color: Color {
        switch self {
        case .geschichte: Color(red: 0.96, green: 0.76, blue: 0.36)
        case .erdkunde: Color(red: 0.38, green: 0.74, blue: 1.00)
        case .natur: Color(red: 0.50, green: 0.88, blue: 0.50)
        case .wissenschaft: Color(red: 0.72, green: 0.62, blue: 1.00)
        case .sport: Color(red: 1.00, green: 0.60, blue: 0.32)
        case .filmTv: Color(red: 1.00, green: 0.54, blue: 0.76)
        case .musik: Color(red: 0.86, green: 0.47, blue: 0.94)
        case .kunstLiteratur: Color(red: 0.36, green: 0.88, blue: 0.84)
        case .alltag: Color(red: 0.93, green: 0.74, blue: 0.55)
        case .essen: Color(red: 0.90, green: 0.90, blue: 0.46)
        case .technik: Color(red: 0.52, green: 0.58, blue: 1.00)
        case .mythen: Color(red: 0.26, green: 0.80, blue: 0.62)
        }
    }
}

/// Bild und Name einer Kategorie in einer Zeile.
struct CategoryLabel: View {
    let category: QuizCategory

    var body: some View {
        Label {
            Text(category.title)
        } icon: {
            Image(decorative: category.imageName)
                .resizable()
                .scaledToFit()
                .frame(width: 32, height: 32)
        }
    }
}

extension OpponentLevel {
    var title: LocalizedStringKey {
        switch self {
        case .leicht: "Leicht"
        case .mittel: "Mittel"
        case .schwer: "Schwer"
        }
    }
}

extension TimeMode {
    var title: LocalizedStringKey {
        switch self {
        case .normal: "20 Sekunden"
        case .mehrZeit: "60 Sekunden"
        case .ohneLimit: "Ohne Limit"
        }
    }
}

/// Das Aussehen der großen Knöpfe, ohne Ton
struct MainButtonLook: ButtonStyle {
    var prominent = true
    /// Zeigt statt der Schrift, dass die App auf den Server wartet.
    var isWorking = false

    func makeBody(configuration: Configuration) -> some View {
        Face(configuration: configuration, prominent: prominent, isWorking: isWorking)
    }

    private struct Face: View {
        @Environment(\.isEnabled) private var isEnabled
        let configuration: Configuration
        let prominent: Bool
        let isWorking: Bool

        var body: some View {
            configuration.label
                .opacity(isWorking ? 0 : 1)
                .overlay { if isWorking { ProgressView().tint(prominent ? Theme.deep : .white) } }
                .font(.title3.bold())
                .multilineTextAlignment(.center)
                .foregroundStyle(prominent ? Theme.deep : .white)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(prominent ? Theme.coral : Theme.card, in: .rect(cornerRadius: 20))
                .opacity(configuration.isPressed ? 0.75 : isEnabled || isWorking ? 1 : 0.5)
        }
    }
}

/// Großer Knopf mit Tipp-Ton
struct MainButtonStyle: PrimitiveButtonStyle {
    var prominent = true
    /// Zeigt statt der Beschriftung einen Ladekreis.
    var isWorking = false

    func makeBody(configuration: Configuration) -> some View {
        SoundButton(configuration: configuration, sound: .tippen)
            .buttonStyle(MainButtonLook(prominent: prominent, isWorking: isWorking))
    }
}

/// Zeigt Karten auch gesperrt in voller Farbe. `.plain` würde sie abblenden und die Lösung unlesbar machen.
struct CardButtonLook: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.75 : 1)
    }
}

/// Antippbare Karte mit Ton
struct CardButtonStyle: PrimitiveButtonStyle {
    var sound = SoundPlayer.Effect.karte

    func makeBody(configuration: Configuration) -> some View {
        SoundButton(configuration: configuration, sound: sound).buttonStyle(CardButtonLook())
    }
}

/// Spielt den Ton erst beim Auslösen, damit Karten beim Scrollen still bleiben.
private struct SoundButton: View {
    let configuration: PrimitiveButtonStyleConfiguration
    let sound: SoundPlayer.Effect

    var body: some View {
        Button(role: configuration.role) {
            SoundPlayer.shared.play(sound)
            configuration.trigger()
        } label: { configuration.label }
    }
}

/// Scrollbarer Inhalt mit festen Knöpfen am unteren Rand.
/// Bei sehr großer Schrift scrollen die Knöpfe mit, damit sie nichts verdecken.
struct Page<Content: View, Footer: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        if typeSize.isAccessibilitySize {
            scroll { content; footer }
        } else {
            VStack(spacing: 0) {
                scroll { content }
                VStack(spacing: 12) { footer }
                    .frame(maxWidth: 560)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 12)
            }
        }
    }

    private func scroll<Inner: View>(@ViewBuilder _ inner: () -> Inner) -> some View {
        ScrollView {
            VStack(spacing: 20) { inner() }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(20)
        }
        .scrollBounceBehavior(.basedOnSize)
    }
}

struct BackHeader: View {
    let title: LocalizedStringKey
    let action: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button("Zurück", systemImage: "chevron.backward", action: goBack)
                .labelStyle(.iconOnly)
                .font(.title3.bold())
                .frame(width: 44, height: 44)
            Text(title)
                .font(.title.bold())
                .accessibilityAddTraits(.isHeader)
            Spacer()
        }
        // Größer würde die Überschrift den halben Bildschirm füllen.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .accessibilityAction(.escape, goBack)
    }

    private func goBack() {
        SoundPlayer.shared.play(.zurueck)
        action()
    }
}
