@_exported import ReminderQueueCore

#if canImport(UserNotifications)
import Foundation
import UserNotifications

/// Live `NotificationCenterClient` backed by `UNUserNotificationCenter`.
public struct UserNotificationCenterClient: NotificationCenterClient, @unchecked Sendable {
    // UNUserNotificationCenter is documented as thread-safe; it is not annotated Sendable.
    private let center: UNUserNotificationCenter
    private let authorizationOptions: UNAuthorizationOptions
    private let calendar: Calendar

    public init(
        center: UNUserNotificationCenter = .current(),
        authorizationOptions: UNAuthorizationOptions = [.alert, .sound, .badge],
        calendar: Calendar = .current
    ) {
        self.center = center
        self.authorizationOptions = authorizationOptions
        self.calendar = calendar
    }

    public func authorizationStatus() async -> ReminderAuthorizationStatus {
        let settings = await center.notificationSettings()
        return Self.map(settings.authorizationStatus)
    }

    public func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization(options: authorizationOptions)
    }

    public func pendingNotifications() async -> [PendingNotification] {
        let requests = await center.pendingNotificationRequests()
        return requests.map { request in
            PendingNotification(
                id: request.identifier,
                fireDate: Self.nextFireDate(of: request.trigger),
                fingerprint: request.content.userInfo[ReminderUserInfoKey.fingerprint] as? String
            )
        }
    }

    public func add(_ reminder: Reminder, systemIdentifier: String, fingerprint: String) async throws {
        let request = UNNotificationRequest(
            identifier: systemIdentifier,
            content: Self.content(for: reminder, fingerprint: fingerprint),
            trigger: Self.trigger(for: reminder.fireDate, calendar: calendar)
        )
        try await center.add(request)
    }

    public func removePending(systemIdentifiers: [String]) async {
        center.removePendingNotificationRequests(withIdentifiers: systemIdentifiers)
    }

    // MARK: Mapping (internal for tests)

    static func content(for reminder: Reminder, fingerprint: String) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = reminder.title
        if let subtitle = reminder.subtitle { content.subtitle = subtitle }
        content.body = reminder.body
        if reminder.playsSound { content.sound = .default }
        if let thread = reminder.threadIdentifier { content.threadIdentifier = thread }
        if let category = reminder.categoryIdentifier { content.categoryIdentifier = category }
        content.interruptionLevel = map(reminder.interruptionLevel)

        var info: [AnyHashable: Any] = [:]
        for (key, value) in reminder.userInfo { info[key] = value }
        info[ReminderUserInfoKey.reminderID] = reminder.id
        info[ReminderUserInfoKey.fingerprint] = fingerprint
        content.userInfo = info
        return content
    }

    /// Absolute-time calendar trigger. Including the time zone pins the moment,
    /// so a time-zone change does not shift a "remind me in 120 minutes" reminder.
    /// Static so it can be unit-tested without creating a notification center
    /// (`UNUserNotificationCenter.current()` traps in processes without an app bundle).
    static func trigger(for fireDate: Date, calendar: Calendar) -> UNCalendarNotificationTrigger {
        let components = calendar.dateComponents(
            [.timeZone, .year, .month, .day, .hour, .minute, .second],
            from: fireDate
        )
        return UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
    }

    static func nextFireDate(of trigger: UNNotificationTrigger?) -> Date? {
        switch trigger {
        case let calendarTrigger as UNCalendarNotificationTrigger:
            return calendarTrigger.nextTriggerDate()
        case let intervalTrigger as UNTimeIntervalNotificationTrigger:
            return intervalTrigger.nextTriggerDate()
        default:
            return nil
        }
    }

    static func map(_ status: UNAuthorizationStatus) -> ReminderAuthorizationStatus {
        switch status {
        case .notDetermined: return .notDetermined
        case .denied: return .denied
        case .authorized: return .authorized
        case .provisional: return .provisional
        #if os(iOS)
        case .ephemeral: return .ephemeral
        #endif
        @unknown default: return .denied
        }
    }

    static func map(_ level: Reminder.InterruptionLevel) -> UNNotificationInterruptionLevel {
        switch level {
        case .passive: return .passive
        case .active: return .active
        case .timeSensitive: return .timeSensitive
        }
    }
}

extension ReminderScheduler {
    /// Scheduler wired to `UNUserNotificationCenter.current()` and a JSON file in Application Support.
    public static func live(
        configuration: Configuration = Configuration()
    ) throws -> ReminderScheduler {
        try ReminderScheduler(
            center: UserNotificationCenterClient(),
            store: FileReminderStore.defaultStore(),
            configuration: configuration
        )
    }
}
#endif
