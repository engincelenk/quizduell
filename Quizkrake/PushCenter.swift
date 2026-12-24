import Observation
import UIKit
import UserNotifications

/// Mitteilungen, wenn man in einem Duell dran ist oder eine Nachricht bekommt.
@MainActor
@Observable
final class PushCenter {
    static let shared = PushCenter()

    fileprivate(set) var deviceToken: String?
    /// Duell, dessen Mitteilung gerade angetippt wurde
    var openedDuel: String?

    private init() {}

    /// Fragt erst nach dem ersten eigenen Zug, dann ist klar, wozu die Mitteilungen dienen.
    func askForPermission() {
        // Der Systemdialog würde die Bedientests aufhalten.
        guard !ProcessInfo.processInfo.arguments.contains("-frischerStart") else { return }
        Task {
            guard (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) == true else { return }
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    /// Meldet das Gerät nach jedem Start neu an, falls Mitteilungen schon erlaubt sind.
    func refreshRegistration() {
        Task {
            guard await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .authorized else { return }
            // Nach einem Kontowechsel auch dasselbe Token noch einmal weitergeben
            deviceToken = nil
            UIApplication.shared.registerForRemoteNotifications()
        }
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        PushCenter.shared.deviceToken = token.map { String(format: "%02x", $0) }.joined()
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        let duelId = response.notification.request.content.userInfo["duelId"] as? String
        await MainActor.run { PushCenter.shared.openedDuel = duelId }
    }
}
