import SwiftUI

struct PaywallView: View {
    @Environment(GameModel.self) private var model
    @Environment(AccountModel.self) private var account
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Theme.deep.ignoresSafeArea()
            Page {
                HStack {
                    Spacer()
                    Button("Schließen", systemImage: "xmark") {
                        model.play(.zurueck)
                        dismiss()
                    }
                        .labelStyle(.iconOnly)
                        .font(.title3.bold())
                        .frame(width: 44, height: 44)
                }
                KrakeView(mood: .happy).frame(height: 180)
                Text("Unbegrenzt duellieren")
                    .font(.title.bold())
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                Text("Einmal zahlen. Kein Abo.")
                    .font(.title3.bold())
                    .foregroundStyle(Theme.good)
                VStack(alignment: .leading, spacing: 14) {
                    Label("So viele Duelle gegen Menschen, wie du willst", systemImage: "infinity")
                    Label("Gilt auf allen iPhones mit deinem Apple-Account", systemImage: "checkmark.seal.fill")
                    Label("Deine Zahlung hält die App werbefrei", systemImage: "heart.fill")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(Theme.card, in: .rect(cornerRadius: 20))
                Text("Gegen den Kraken spielst du immer kostenlos.").multilineTextAlignment(.center)
                if store.isPending { Text("Der Kauf wartet auf eine Bestätigung, zum Beispiel durch deine Familie.") }
                ErrorNote(text: store.errorText)
            } footer: {
                if let product = store.product {
                    Button("Für \(product.displayPrice) freischalten") { Task { await store.buy() } }
                        .buttonStyle(MainButtonStyle(isWorking: store.isBusy))
                        .disabled(store.isBusy)
                } else if store.errorText == nil {
                    ProgressView()
                } else {
                    Button("Noch einmal versuchen") {
                        store.errorText = nil
                        Task { await store.load() }
                    }
                    .buttonStyle(MainButtonStyle())
                }
                Button("Kauf wiederherstellen") { Task { await store.restore() } }
                    .buttonStyle(MainButtonStyle(prominent: false))
                    .disabled(store.isBusy)
            }
        }
        .foregroundStyle(.white)
        .task { await store.load() }
        .onChange(of: account.info?.unlocked) { _, unlocked in
            guard unlocked == true else { return }
            model.play(.perle)
            dismiss()
        }
    }
}
