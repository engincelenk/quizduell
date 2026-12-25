import SwiftUI

struct SettingsView: View {
    @Environment(GameModel.self) private var model
    @Environment(AccountModel.self) private var account
    @Environment(Store.self) private var store
    @State private var hasUnblocked = false
    @State private var showsPaywall = false

    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "" }

    var body: some View {
        @Bindable var model = model
        Page {
            BackHeader(title: "Einstellungen") { model.showHome() }
            card {
                Toggle("Ton", isOn: $model.isSoundOn)
                Toggle("Vibration", isOn: $model.isHapticOn)
            }
            card { FavoritePicker() }
            if let info = account.info, account.isReady {
                card {
                    Toggle("Chat mit Gegnern", isOn: Binding { info.chatEnabled } set: { isOn in
                        Task { await account.setChatEnabled(isOn) }
                    })
                    .disabled(account.isBusy)
                    Button(hasUnblocked ? "Alle Blockierungen aufgehoben" : "Alle Blockierungen aufheben") {
                        Task {
                            await account.unblockAll()
                            hasUnblocked = account.errorText == nil
                        }
                    }
                    .frame(minHeight: 44)
                    .disabled(hasUnblocked || account.isBusy)
                    ErrorNote(text: account.errorText)
                }
                card {
                    if info.unlocked {
                        Label("Vollversion freigeschaltet", systemImage: "checkmark.seal.fill")
                    } else {
                        Text("Noch \(info.freeDuelsLeft) von 3 Gratis-Duellen")
                        Button("Vollversion ansehen") { showsPaywall = true }.bold().frame(minHeight: 44)
                        Button("Kauf wiederherstellen") { Task { await store.restore() } }
                            .frame(minHeight: 44)
                            .disabled(store.isBusy)
                        ErrorNote(text: store.errorText)
                    }
                }
            }
            if API.serverURL != nil {
                card {
                    ServerLink("Hilfe und Kontakt", path: "hilfe")
                    ServerLink("Regeln", path: "regeln")
                    ServerLink("Nutzungsbedingungen", path: "nutzungsbedingungen")
                    ServerLink("Datenschutz", path: "datenschutz")
                    ServerLink("Impressum", path: "impressum")
                }
            }
            Text("Version \(version)").font(.footnote)
        } footer: { EmptyView() }
        .task { await account.refresh() }
        .sheet(isPresented: $showsPaywall) { PaywallView() }
    }

    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 12) { content() }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(Theme.card, in: .rect(cornerRadius: 20))
    }
}
