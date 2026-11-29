import SwiftUI
import UIKit
import UserNotifications

extension Notification.Name {
    /// A push was tapped: open the notifications list.
    static let openNotifications = Notification.Name("sehhati.openNotifications")
}

/// Push notifications from the server (new booking, accepted, «قرب دورك», «تفضل، دورك هسه»).
/// The phone's token goes only to our own server, for the signed-in account. Nothing is sent in trial mode.
@MainActor
final class PushDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    static var onToken: ((String) -> Void)?
    static let savedKey = "pushToken"

    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        UserDefaults.standard.set(hex, forKey: Self.savedKey)
        PushDelegate.onToken?(hex)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        // Usually a signing without push (shared certificates). The bell inside the app still works.
    }

    /// Show the banner even while the app is open.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound, .badge]
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        await MainActor.run { NotificationCenter.default.post(name: .openNotifications, object: nil) }
    }
}

extension AppState {
    /// Ask once for permission, then let iOS hand us the token (it comes back through PushDelegate).
    func enablePush() {
        guard !isTrial, account != nil else { return }
        PushDelegate.onToken = { [weak self] token in Task { await self?.sendPushToken(token) } }
        Task {
            let center = UNUserNotificationCenter.current()
            let granted = (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            if granted { UIApplication.shared.registerForRemoteNotifications() }
        }
    }

    func sendPushToken(_ token: String) async {
        guard !isTrial, account != nil else { return }
        let _: OK? = try? await api.post("/api/me/devices", ["token": token, "kind": "apns"])
    }

    /// On sign-out: this phone stops getting this account's pushes.
    func dropPushToken() async {
        guard !isTrial, let token = UserDefaults.standard.string(forKey: PushDelegate.savedKey) else { return }
        let _: OK? = try? await api.call("DELETE", "/api/me/devices", ["token": token])
    }

    func clearBadge() { UNUserNotificationCenter.current().setBadgeCount(0) }
}
