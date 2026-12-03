import SwiftUI
import UIKit
import UserNotifications

@main
struct MilesAwayApp: App {
    @UIApplicationDelegateAdaptor(MilesAwayAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
                .preferredColorScheme(.dark)
        }
    }
}

final class MilesAwayAppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let isDefaultTap = response.actionIdentifier == UNNotificationDefaultActionIdentifier
        if isDefaultTap {
            UserDefaults.standard.set(true, forKey: "milesAwayPendingCheckIn")
            Task { @MainActor in
                NotificationCenter.default.post(name: Notification.Name("milesAwayCheckInRequested"), object: nil)
            }
        }
        completionHandler()
    }
}

extension Notification.Name {
    static let milesAwayCheckInRequested = Notification.Name("milesAwayCheckInRequested")
}
