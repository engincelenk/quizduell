import SwiftUI

@main
struct QuizkrakeApp: App {
    @State private var model = GameModel()
    @State private var account = AccountModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(account)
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
            }
        }
    }
}
