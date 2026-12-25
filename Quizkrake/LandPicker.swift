import QuizCore
import SwiftUI

extension Land {
    /// Aus den zwei Buchstaben des Landes macht iOS die Flagge.
    var flag: String {
        String(String.UnicodeScalarView(rawValue.uppercased().unicodeScalars.compactMap { Unicode.Scalar(0x1F1E6 + $0.value - 65) }))
    }

    var name: String {
        Locale(identifier: AppLanguage.current).localizedString(forRegionCode: rawValue.uppercased()) ?? rawValue
    }
}

/// Wählt zwischen gemischten Fragen und dem Quiz zu einem Land.
struct LandPicker: View {
    @Environment(GameModel.self) private var model
    @State private var isOpen = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Worum geht es?").font(.headline).accessibilityAddTraits(.isHeader)
            Button { isOpen = true } label: {
                HStack(spacing: 12) {
                    LandLabel(land: model.land)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down").accessibilityHidden(true)
                }
                .padding(16)
                .frame(minHeight: 56)
                .background(Theme.card, in: .rect(cornerRadius: 16))
                .contentShape(.rect)
            }
            .buttonStyle(CardButtonStyle())
            .accessibilityIdentifier("land")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .sheet(isPresented: $isOpen) { LandList() }
    }
}

private struct LandLabel: View {
    let land: Land?

    var body: some View {
        HStack(spacing: 12) {
            Text(verbatim: land?.flag ?? "🌍").font(.title).accessibilityHidden(true)
            if let land { Text(verbatim: land.name) } else { Text("Alles gemischt") }
        }
        .font(.title3)
        .multilineTextAlignment(.leading)
    }
}

private struct LandList: View {
    @Environment(GameModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private var lands: [Land] { Land.allCases.sorted { $0.name.localizedCompare($1.name) == .orderedAscending } }

    var body: some View {
        Page {
            BackHeader(title: "Worum geht es?") { dismiss() }
            Text("Spiele nur Fragen zu einem Land: Geschichte, Küche, Musik, Sport und mehr.")
                .frame(maxWidth: .infinity, alignment: .leading)
            LazyVStack(spacing: 10) {
                option(nil)
                ForEach(lands) { option($0) }
            }
        } footer: { EmptyView() }
        .foregroundStyle(.white)
        .background(Theme.deep)
    }

    private func option(_ land: Land?) -> some View {
        let isSelected = model.land == land
        return Button {
            model.land = land
            dismiss()
        } label: {
            HStack {
                LandLabel(land: land)
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Theme.coral : .white.opacity(0.6))
            }
            .padding(16)
            .frame(minHeight: 56)
            .background(Theme.card, in: .rect(cornerRadius: 16))
            .contentShape(.rect)
        }
        .buttonStyle(CardButtonStyle(sound: .auswahl))
        .accessibilityIdentifier("land-\(land?.rawValue ?? "alle")")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
