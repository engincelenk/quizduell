import SwiftUI

@main
struct QuizkrakeApp: App {
    @State private var model = GameModel()
    @State private var account: AccountModel
    @State private var duels: DuelModel
    @State private var store: Store
    @Environment(\.scenePhase) private var scenePhase

    init() {
        let account = AccountModel()
        _account = State(initialValue: account)
        _duels = State(initialValue: DuelModel(account: account))
        _store = State(initialValue: Store(account: account))
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(account)
                .environment(duels)
                .environment(store)
                .preferredColorScheme(.dark)
                .fontDesign(.rounded)
                .tint(Theme.coral)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.resumeClock() } else { model.pauseClock() }
        }
    }
}

struct RootView: View {
    @Environment(GameModel.self) private var model

    var body: some View {
        ZStack {
            Theme.deep
                .overlay { Image(decorative: "hintergrund").resizable().scaledToFill() }
                .clipped()
                .ignoresSafeArea()
            BubblesView().ignoresSafeArea()
            switch model.screen {
            case .home: HomeView()
            case .setup: SetupView()
            case .stats: StatsView()
            case .game: GameView()
            case .account: AccountView { model.showHome() }
            case .duels: DuelsRootView()
            case .settings: SettingsView()
            }
        }
    }
}
