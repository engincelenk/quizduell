import Foundation
import Observation
import StoreKit

/// Testphase und einmaliger Kauf der Vollversion. Für das Spiel gegen den Kraken zählt, was StoreKit auf diesem iPhone
/// kennt, auch ohne Konto. Über Duelle entscheidet der Server, der Apples Belege selbst prüft.
@MainActor
@Observable
final class Store {
    enum Access: Equatable { case none, trial(until: Date), over, full }

    static let productID = "de.quizkrake.app.vollversion"
    /// Kostenloser Kauf, mit dem die Testphase beginnt
    static let trialID = "de.quizkrake.app.testphase"
    // Dieselben Grenzen gelten für Duelle in `server/src/duel.ts`.
    static let trialDays = 3
    static let trialGames = 5

    private(set) var product: Product?
    private(set) var trialProduct: Product?
    private(set) var isBusy = false
    private(set) var isPending = false
    var errorText: String?
    /// Öffnet die Seite mit Testphase und Kauf.
    var isOffering = false

    private var isOwned = false
    private var trialStart = UserDefaults.standard.object(forKey: Key.start) as? Date {
        didSet { UserDefaults.standard.set(trialStart, forKey: Key.start) }
    }
    private var krakenGames = UserDefaults.standard.integer(forKey: Key.games) {
        didSet { UserDefaults.standard.set(krakenGames, forKey: Key.games) }
    }
    /// Im Bedientest gibt es keinen App Store.
    private var isFixed = false

    private let account: AccountModel
    private struct Answer: Decodable { let unlocked: Bool }
    private enum Key { static let start = "testphaseBeginn", games = "testphaseKrakenspiele" }

    init(account: AccountModel) {
        self.account = account
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains("-frischerStart") {
            [Key.start, Key.games].forEach(UserDefaults.standard.removeObject(forKey:))
            trialStart = nil
            krakenGames = 0
        }
        #if DEBUG
        if arguments.contains("-testphase") { trialStart = .now }
        if arguments.contains("-testphaseVorbei") { trialStart = .distantPast }
        isFixed = arguments.contains("-testphase") || arguments.contains("-testphaseVorbei")
        #endif
        // Käufe, die außerhalb der App bestätigt oder erstattet werden, zum Beispiel über die Familienfreigabe
        Task { [weak self] in
            for await update in Transaction.updates { try? await self?.redeem(update) }
        }
        Task { await refreshEntitlements() }
    }

    // MARK: Was erlaubt ist

    var access: Access {
        if isOwned || account.info?.unlocked == true { return .full }
        guard let trialStart else { return .none }
        let end = trialStart.addingTimeInterval(Double(Self.trialDays) * 24 * 60 * 60)
        return end > .now ? .trial(until: end) : .over
    }

    var krakenGamesLeft: Int { max(0, Self.trialGames - krakenGames) }

    /// Beginnt ein Spiel gegen den Kraken oder zeigt, was dafür fehlt. Begonnene Spiele laufen immer weiter.
    func playKraken(_ start: () -> Void) {
        switch access {
        case .full: break
        case .trial where krakenGamesLeft > 0: krakenGames += 1
        case .none, .trial, .over:
            isOffering = true
            return
        }
        start()
    }

    private func refreshEntitlements() async {
        guard !isFixed else { return }
        var (owns, start): (Bool, Date?) = (false, nil)
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result, transaction.revocationDate == nil else { continue }
            if transaction.productID == Self.productID { owns = true }
            if transaction.productID == Self.trialID { start = transaction.originalPurchaseDate }
        }
        isOwned = owns
        // Ohne Netz kann die Liste leer sein. Eine begonnene Testphase vergessen wir deshalb nicht.
        if let start { trialStart = start }
    }

    // MARK: Kaufen

    func load() async {
        guard product == nil || trialProduct == nil else { return }
        let products = (try? await Product.products(for: [Self.productID, Self.trialID])) ?? []
        product = products.first { $0.id == Self.productID } ?? product
        trialProduct = products.first { $0.id == Self.trialID } ?? trialProduct
        let needed = access == .none ? trialProduct : product
        errorText = needed == nil ? String(localized: "Der App Store antwortet gerade nicht. Bitte versuche es später noch einmal.") : nil
    }

    /// Holt nach, was der Server noch nicht kennt, etwa weil das Netz ausfiel oder der Kauf vor der Anmeldung kam.
    func syncPurchases() async {
        for await result in Transaction.unfinished { try? await redeem(result) }
        await refreshEntitlements()
        guard let info = account.info, account.isReady else { return }
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            let isKnown = transaction.productID == Self.productID ? info.unlocked : info.trialEndsAt != nil
            if !isKnown { try? await redeem(result) }
        }
    }

    func buy() async { await purchase(product) }
    func startTrial() async { await purchase(trialProduct) }

    private func purchase(_ product: Product?) async {
        guard let product else { return }
        await run {
            switch try await product.purchase() {
            case .success(let result):
                do {
                    try await self.redeem(result)
                } catch ServerError.offline {
                    self.errorText = String(localized: "Das hat geklappt. Für Duelle schalten wir frei, sobald du wieder Internet hast.")
                }
            case .pending: self.isPending = true
            case .userCancelled: break
            @unknown default: break
            }
        }
    }

    func restore() async {
        await run {
            try await AppStore.sync()
            await self.syncPurchases()
            if self.access != .full { self.errorText = String(localized: "Mit diesem Apple-Account gibt es keinen Kauf.") }
        }
    }

    /// Schließt den Kauf erst ab, wenn der Server ihn kennt. Sonst liefert ihn StoreKit beim nächsten Start erneut.
    private func redeem(_ result: VerificationResult<Transaction>) async throws {
        guard case .verified(let transaction) = result, [Self.productID, Self.trialID].contains(transaction.productID) else {
            throw ServerError.rejected("beleg-ungueltig")
        }
        guard account.isReady else {
            await refreshEntitlements()
            isPending = false
            // Von einer Erstattung muss der Server noch erfahren. Einen Kauf reicht `syncPurchases` nach der Anmeldung nach.
            if transaction.revocationDate == nil { await transaction.finish() }
            return
        }
        let jws = result.jwsRepresentation
        do {
            let _: Answer = try await account.request { try await $0.post("api/purchase", ["jws": jws]) }
        } catch {
            await refreshEntitlements()
            throw error
        }
        await transaction.finish()
        isPending = false
        await account.refreshInfo()
        await refreshEntitlements()
        if transaction.revocationDate != nil { errorText = String(localized: "Dieser Kauf wurde erstattet.") }
    }

    private func run(_ work: @MainActor () async throws -> Void) async {
        guard !isBusy else { return }
        isBusy = true
        errorText = nil
        do {
            try await work()
        } catch StoreKitError.userCancelled {
        } catch {
            errorText = error.localizedDescription
        }
        isBusy = false
    }
}
