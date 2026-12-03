import Foundation
import UserNotifications

enum NotificationManager {
    static let dailyReminderID = "miles-away-daily-check-in"

    static func scheduleDailyReminder() async throws {
        let center = UNUserNotificationCenter.current()
        let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
        guard granted else {
            throw NotificationSetupError.permissionNotGranted
        }

        let content = UNMutableNotificationContent()
        content.title = "Miles Away"
        content.body = "Where has your journey taken you today? Tap to record your location."
        content.sound = .default

        // No fixed time zone is attached: the repeating calendar trigger follows
        // the iPhone's current local time zone.
        var dateComponents = DateComponents()
        dateComponents.hour = 17
        dateComponents.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: dateComponents, repeats: true)

        center.removePendingNotificationRequests(withIdentifiers: [dailyReminderID])
        let request = UNNotificationRequest(identifier: dailyReminderID,
                                            content: content,
                                            trigger: trigger)
        try await center.add(request)
    }

    static func cancelDailyReminder() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [dailyReminderID])
    }
}

enum NotificationSetupError: LocalizedError {
    case permissionNotGranted

    var errorDescription: String? {
        "Notifications are not enabled. Allow notifications for Miles Away in iPhone Settings."
    }
}
