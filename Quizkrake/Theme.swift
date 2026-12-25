import QuizCore
import SwiftUI

enum Theme {
    static let coral = Color(red: 1.00, green: 0.48, blue: 0.40)
    static let deep = Color(red: 0.03, green: 0.09, blue: 0.20)
    static let sea = Color(red: 0.05, green: 0.24, blue: 0.38)
    /// Deckend, damit Hintergrund und Luftblasen nicht durch den Text scheinen
    static let card = Color(red: 0.08, green: 0.19, blue: 0.33)
    static let cardTop = Color(red: 0.09, green: 0.22, blue: 0.36)
    /// Fläche und Unterkante für alles, was man drücken kann
    static let raised = Color(red: 0.12, green: 0.29, blue: 0.45)
    static let raisedEdge = Color(red: 0.06, green: 0.17, blue: 0.29)
    static let coralTop = Color(red: 1.00, green: 0.58, blue: 0.50)
    static let coralEdge = Color(red: 0.79, green: 0.28, blue: 0.23)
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
                .background { face }
                .offset(y: configuration.isPressed ? 4 : 0)
                .background {
                    RoundedRectangle(cornerRadius: 20).fill(prominent ? Theme.coralEdge : Theme.raisedEdge).offset(y: 5)
                }
                .padding(.bottom, 5)
                .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
                .opacity(isEnabled || isWorking ? 1 : 0.5)
        }

        private var face: some View {
            RoundedRectangle(cornerRadius: 20)
                .fill(LinearGradient(
                    colors: prominent ? [Theme.coralTop, Theme.coral] : [Theme.raised, Theme.raised],
                    startPoint: .top, endPoint: .bottom
                ))
                .overlay { RoundedRectangle(cornerRadius: 20).strokeBorder(.white.opacity(prominent ? 0.3 : 0.12)) }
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
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.easeOut(duration: 0.08), value: configuration.isPressed)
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

private struct CardSurface: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast
    let radius: CGFloat

    func body(content: Content) -> some View {
        content.background {
            RoundedRectangle(cornerRadius: radius)
                .fill(LinearGradient(colors: [Theme.cardTop, Theme.card], startPoint: .top, endPoint: .bottom))
                .overlay { RoundedRectangle(cornerRadius: radius).strokeBorder(.white.opacity(contrast == .increased ? 0.7 : 0.14)) }
        }
    }
}

extension View {
    /// Einheitliche Kartenfläche
    func card(_ radius: CGFloat = 20) -> some View { modifier(CardSurface(radius: radius)) }

    /// Fläche mit Unterkante, zum Beispiel für Antworten
    func raised(_ color: Color, edge: Color, radius: CGFloat = 20) -> some View {
        background {
            RoundedRectangle(cornerRadius: radius).fill(edge).offset(y: 4)
            RoundedRectangle(cornerRadius: radius).fill(color)
        }
        .padding(.bottom, 4)
    }

    /// Wischen vom Rand führt zurück, wie in anderen Apps. Ohne `action` geschieht nichts.
    func swipeBack(_ action: (() -> Void)?) -> some View { modifier(SwipeBack(action: action)) }
}

private struct SwipeBack: ViewModifier {
    @Environment(\.layoutDirection) private var direction
    @GestureState(resetTransaction: Transaction(animation: .snappy)) private var travel: CGFloat = 0
    let action: (() -> Void)?

    private var sign: CGFloat { direction == .rightToLeft ? -1 : 1 }

    func body(content: Content) -> some View {
        content
            .offset(x: travel * sign)
            .overlay(alignment: .leading) {
                if let action {
                    // Liegt nur auf dem leeren Rand, verdeckt also keine Knöpfe.
                    Color.clear
                        .frame(width: 20)
                        .contentShape(.rect)
                        .gesture(
                            DragGesture(minimumDistance: 8, coordinateSpace: .global)
                                .updating($travel) { value, travel, _ in travel = max(0, value.translation.width * sign) }
                                .onEnded { value in if value.predictedEndTranslation.width * sign > 140 { action() } }
                        )
                        .accessibilityHidden(true)
                }
            }
    }
}

/// Feste Kopfzeile, scrollbarer Inhalt und feste Knöpfe am unteren Rand.
/// Bei sehr großer Schrift scrollt alles mit, damit nichts verdeckt wird.
struct Page<Header: View, Content: View, Footer: View>: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    /// Für das Zurückwischen
    var onBack: (() -> Void)?
    @ViewBuilder var header: Header
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    private var hasHeader: Bool { Header.self != EmptyView.self }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                scroll { header; content; footer }
            } else {
                VStack(spacing: 0) {
                    if hasHeader {
                        VStack(spacing: 8) { header }
                            .frame(maxWidth: 560)
                            .padding(.horizontal, 20)
                            .padding(.top, 4)
                    }
                    scroll { content }
                    if Footer.self != EmptyView.self {
                        VStack(spacing: 12) { footer }
                            .frame(maxWidth: 560)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 10)
                    }
                }
            }
        }
        .swipeBack(onBack)
    }

    private func scroll<Inner: View>(@ViewBuilder _ inner: () -> Inner) -> some View {
        ScrollView {
            VStack(spacing: 16) { inner() }
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 20)
                .padding(.vertical, 16)
                .slideIn()
        }
        .scrollBounceBehavior(.basedOnSize)
        // Weiche Kanten statt abgeschnittener Karten. Nichts läuft mehr unter die Uhrzeit.
        .mask {
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
                Color.black
                LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: 14)
            }
        }
    }
}

extension Page where Header == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(header: { EmptyView() }, content: content, footer: footer)
    }
}

extension Page where Header == BackHeader {
    /// Seite mit Titel und Zurück-Knopf
    init(_ title: LocalizedStringKey, back: @escaping () -> Void, @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        let header = BackHeader(title: title, action: back)
        self.init(onBack: header.goBack, header: { header }, content: content, footer: footer)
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

    func goBack() {
        SoundPlayer.shared.play(.zurueck)
        action()
    }
}
