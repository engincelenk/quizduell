import SwiftUI

@main
struct QuizkrakeApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = GameModel()
    @State private var account: AccountModel
    @State private var duels: DuelModel
    @State private var daily = DailyModel()
    @State private var reports = QuestionReports()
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
                .environment(daily)
                .environment(reports)
                .environment(store)
                .preferredColorScheme(.dark)
                .fontDesign(.rounded)
                .tint(Theme.coral)
                .onChange(of: model.favorites) { Task { await account.sync(favorites: model.favorites) } }
                .onChange(of: account.isReady) { _, isReady in
                    guard isReady else { return }
                    Task {
                        await account.syncLanguage()
                        await account.sync(favorites: model.favorites)
                        if model.acceptsRules { await account.sync(terms: GameModel.currentTerms) }
                        await store.syncPurchases()
                    }
                    openWaitingDuel()
                }
                .onChange(of: PushCenter.shared.deviceToken) { _, token in
                    if let token { Task { await account.register(device: token) } }
                }
                .onChange(of: PushCenter.shared.openedDuel, initial: true) { _, id in
                    guard id != nil else { return }
                    model.showDuels()
                    openWaitingDuel()
                }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.resumeClock() } else { model.pauseClock() }
            if phase == .active { Task { await store.syncPurchases() } }
        }
    }

    /// Beim Kaltstart ist das Konto noch nicht geladen. Die Mitteilung bleibt gemerkt, bis es so weit ist.
    private func openWaitingDuel() {
        guard account.isReady, let id = PushCenter.shared.openedDuel else { return }
        PushCenter.shared.openedDuel = nil
        Task { await duels.openFromNotification(id) }
    }
}

struct RootView: View {
    @Environment(GameModel.self) private var model
    @Environment(Store.self) private var store

    var body: some View {
        @Bindable var store = store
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
            case .daily: DailyView()
            case .family: FamilyView()
            case .settings: SettingsView()
            }
            if let pearl = model.newPearl { PearlMoment(category: pearl) }
        }
        .animation(.easeInOut(duration: 0.25), value: model.newPearl)
        .sheet(isPresented: $store.isOffering) { PaywallView() }
    }
}
