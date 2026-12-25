import DeclaredAgeRange
import UIKit

/// Apples Altersabfrage. Einige Länder und US-Bundesstaaten verlangen sie, dort reicht die eigene Angabe nicht.
@MainActor
enum AgeCheck {
    enum Answer: Equatable {
        /// Hier nicht vorgeschrieben, es zählt die Angabe im Profil
        case notRequired
        /// `minimum` ist `nil` unter 13
        case age(minimum: Int?, isMinor: Bool)
        case failed
    }

    static func ask() async -> Answer {
        guard #available(iOS 26.2, *) else { return .notRequired }
        guard let isRequired = try? await AgeRangeService.shared.isEligibleForAgeFeatures, isRequired else { return .notRequired }
        guard let presenter, let response = try? await AgeRangeService.shared.requestAgeRange(ageGates: 13, 16, 18, in: presenter),
              case .sharing(let range) = response else { return .failed }
        return .age(minimum: range.lowerBound, isMinor: (range.lowerBound ?? 0) < 18)
    }

    private static var presenter: UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        var top = scenes.first { $0.activationState == .foregroundActive }?.keyWindow?.rootViewController
        while let next = top?.presentedViewController { top = next }
        return top
    }
}
