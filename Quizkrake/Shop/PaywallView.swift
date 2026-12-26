import StoreKit
import SwiftUI

struct PaywallView: View {
    @Environment(GameModel.self) private var model
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            Theme.deep.ignoresSafeArea()
            Page(header: {
                HStack {
                    Spacer()
                    Button("Schließen", systemImage: "xmark") { dismiss() }
                        .labelStyle(.iconOnly)
                        .font(.title3.bold())
                        .frame(width: 44, height: 44)
                }
            }) {
                if store.access == .none { trialOffer } else { fullOffer }
                if store.isPending { Text("Der Kauf wartet auf eine Bestätigung, zum Beispiel durch deine Familie.") }
                ErrorNote(text: store.errorText)
            } footer: {
                if store.access == .none {
                    mainButton(store.trialProduct, "Gratis starten") { await store.startTrial() }
                } else {
                    mainButton(store.product, "Für \(store.product?.displayPrice ?? "") freischalten") { await store.buy() }
                }
                Button("Kauf wiederherstellen") { Task { await store.restore() } }
                    .buttonStyle(MainButtonStyle(prominent: false))
                    .disabled(store.isBusy)
            }
        }
        .foregroundStyle(.white)
        .task {
            await store.syncPurchases()
            await store.load()
        }
        .onChange(of: store.access) { _, access in
            switch access {
            case .trial, .full:
                model.play(.perle)
                dismiss()
            case .none, .over: break
            }
        }
    }

    /// Apple verlangt vor dem Beginn: Dauer, was danach fehlt und was es dann kostet.
    @ViewBuilder private var trialOffer: some View {
        KrakeView(mood: .happy).frame(height: 160)
        title("3 Tage gratis testen")
        VStack(alignment: .leading, spacing: 14) {
            Label("5 Duelle gegen Menschen", systemImage: "person.2.fill")
            Label("5 Spiele gegen den Kraken", systemImage: "gamecontroller.fill")
            Label("Endet von selbst, nichts wird abgebucht", systemImage: "checkmark.seal.fill")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
        Text("Nach 3 Tagen oder wenn alles gespielt ist, brauchst du für weitere Duelle und Spiele gegen den Kraken die Vollversion.")
            .multilineTextAlignment(.center)
        if let price = store.product?.displayPrice {
            Text("Danach einmalig \(price), kein Abo.").bold().multilineTextAlignment(.center)
        }
    }

    @ViewBuilder private var fullOffer: some View {
        KrakeView(mood: .happy).frame(height: 180)
        title("Unbegrenzt spielen")
        Text("Einmal zahlen. Kein Abo.")
            .font(.title3.bold())
            .foregroundStyle(Theme.good)
        VStack(alignment: .leading, spacing: 14) {
            Label("So viele Duelle gegen Menschen, wie du willst", systemImage: "infinity")
            Label("So viele Spiele gegen den Kraken, wie du willst", systemImage: "gamecontroller.fill")
            Label("Gilt auf allen iPhones mit deinem Apple-Account", systemImage: "checkmark.seal.fill")
            Label("Deine Zahlung hält die App werbefrei", systemImage: "heart.fill")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .card()
    }

    private func title(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.title.bold())
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder
    private func mainButton(_ product: Product?, _ label: LocalizedStringKey, action: @escaping @MainActor () async -> Void) -> some View {
        if product != nil {
            Button(label) { Task { await action() } }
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
    }
}

/// Stand der Testphase mit dem Weg zum Kauf
struct TrialNote: View {
    @Environment(AccountModel.self) private var account
    @Environment(Store.self) private var store
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            switch store.access {
            case .full: Label("Vollversion freigeschaltet", systemImage: "checkmark.seal.fill")
            case .none:
                Text("Teste Quizkrake 3 Tage gratis: 5 Duelle gegen Menschen und 5 Spiele gegen den Kraken.")
                button("Gratis testen")
            case .trial(let end):
                Text("Testphase bis \(end, format: .dateTime.day().month().hour().minute())").bold()
                if let info = account.info { Text("Duelle übrig: \(info.freeDuelsLeft) von 5") }
                Text("Spiele gegen den Kraken übrig: \(store.krakenGamesLeft) von 5")
                button("Vollversion ansehen")
            case .over:
                Text("Deine Testphase ist vorbei. Zum Weiterspielen brauchst du die Vollversion.")
                button("Vollversion ansehen")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func button(_ title: LocalizedStringKey) -> some View {
        Button(title, action: open).bold().frame(minHeight: 44)
    }
}
