import SwiftUI
import UserNotifications

/// Reminds the user of their chores at noon. All of it happens on the phone.
enum Reminders {
    enum Plan: String, CaseIterable {
        case monday, wednesday, saturday, twice, daily

        /// As iOS counts them: Sunday is the first.
        var weekdays: [Int] {
            switch self {
            case .monday: [2]
            case .wednesday: [4]
            case .saturday: [7]
            case .twice: [3, 6]
            case .daily: Array(1...7)
            }
        }

        var name: LocalizedStringKey {
            switch self {
            case .monday: "Every Monday"
            case .wednesday: "Every Wednesday"
            case .saturday: "Every Saturday"
            case .twice: "Twice a week"
            case .daily: "Every day (lmao)"
            }
        }
    }

    static let isOnKey = "reminders"
    static let planKey = "reminderPlan"

    /// Whether the user lets the app show any. Asks them the first time.
    static func isAllowed() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Puts the settings into effect. `isActive` is whether the user is
    /// available to work: nobody needs a reminder during their time off.
    static func schedule(isActive: Bool) async {
        let center = UNUserNotificationCenter.current()
        // Also those that the old version of the app has left behind.
        center.removeAllPendingNotificationRequests()
        let settings = UserDefaults.standard
        guard isActive, settings.bool(forKey: isOnKey) else { return }
        let plan = settings.string(forKey: planKey).flatMap(Plan.init) ?? .monday

        let content = UNMutableNotificationContent()
        // In the language the phone has by then.
        content.title = NSString.localizedUserNotificationString(forKey: "Reminder", arguments: nil)
        content.body = NSString.localizedUserNotificationString(
            forKey: "to finish your chores for the week.", arguments: nil)
        content.sound = .default
        for weekday in plan.weekdays {
            let noon = DateComponents(hour: 12, weekday: weekday)
            try? await center.add(
                UNNotificationRequest(
                    identifier: "reminder-\(weekday)", content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: noon, repeats: true)))
        }
    }
}
