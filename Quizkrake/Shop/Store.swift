import Foundation
import Observation
import StoreKit

/// Einmaliger Kauf der Vollversion. Freigeschaltet wird sie vom Server, der Apples Beleg prüft.
@MainActor
@Observable
final class Store {
    static let productID = "de.quizkrake.app.vollversion"

    private(set) var product: Product?
    private(set) var isBusy = false
    private(set) var isPending = false
    var errorText: String?

    private let account: AccountModel
    private struct Answer: Decodable { let unlocked: Bool }

    init(account: AccountModel) {
        self.account = account
        // Käufe, die außerhalb der App bestätigt oder erstattet werden, zum Beispiel über die Familienfreigabe
        Task { [weak self] in
            for await update in Transaction.updates { try? await self?.redeem(update) }
        }
    }

    /// `isQuiet`: Wo der Preis nur nebenbei steht, stört eine Fehlermeldung.
    func load(isQuiet: Bool = false) async {
        guard product == nil else { return }
        product = try? await Product.products(for: [Self.productID]).first
        guard !isQuiet else { return }
        errorText = product == nil ? String(localized: "Der App Store antwortet gerade nicht. Bitte versuche es später noch einmal.") : nil
    }

    /// Holt Käufe nach, die bezahlt, aber noch nicht freigeschaltet sind, etwa weil das Netz ausfiel.
    func redeemOpenPurchases() async {
        for await result in Transaction.unfinished { try? await redeem(result) }
    }

    func buy() async {
        guard let product else { return }
        await run {
            switch try await product.purchase() {
            case .success(let result):
                do {
                    try await self.redeem(result)
                } catch ServerError.offline {
                    self.errorText = String(localized: "Bezahlt. Wir schalten frei, sobald du wieder Internet hast.")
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
            guard let result = await Transaction.latest(for: Self.productID) else {
                self.errorText = String(localized: "Mit diesem Apple-Account gibt es keinen Kauf.")
                return
            }
            try await self.redeem(result)
        }
    }

    /// Schließt den Kauf erst ab, wenn der Server ihn kennt. Sonst liefert ihn StoreKit beim nächsten Start erneut.
    private func redeem(_ result: VerificationResult<Transaction>) async throws {
        guard case .verified(let transaction) = result, transaction.productID == Self.productID else {
            throw ServerError.rejected("beleg-ungueltig")
        }
        let jws = result.jwsRepresentation
        let answer: Answer = try await account.request { try await $0.post("api/purchase", ["jws": jws]) }
        await transaction.finish()
        isPending = false
        await account.refreshInfo()
        if !answer.unlocked { errorText = String(localized: "Dieser Kauf wurde erstattet.") }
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
