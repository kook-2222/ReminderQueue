import Foundation

/// Platform-neutral notification permission state.
public enum ReminderAuthorizationStatus: String, Sendable, Codable {
    case notDetermined
    case denied
    case authorized
    case provisional
    case ephemeral

    /// Whether notifications scheduled now can actually be shown to the user.
    public var canDeliver: Bool {
        switch self {
        case .authorized, .provisional, .ephemeral: return true
        case .notDetermined, .denied: return false
        }
    }
}

/// A notification request that is currently registered with the system.
public struct PendingNotification: Hashable, Sendable {
    public var id: String
    public var fireDate: Date?
    /// The `Reminder.fingerprint` stored with the request, if it was created by ReminderQueue.
    public var fingerprint: String?

    public init(id: String, fireDate: Date?, fingerprint: String?) {
        self.id = id
        self.fireDate = fireDate
        self.fingerprint = fingerprint
    }
}

/// The minimal surface of a local-notification center that ReminderQueue needs.
///
/// `ReminderQueue` ships a live implementation backed by `UNUserNotificationCenter`;
/// `ReminderQueueTesting` ships `FakeNotificationCenter` for unit tests.
/// Identifiers passed to this protocol are the *system* identifiers (already prefixed).
public protocol NotificationCenterClient: Sendable {
    func authorizationStatus() async -> ReminderAuthorizationStatus
    func requestAuthorization() async throws -> Bool
    func pendingNotifications() async -> [PendingNotification]
    func add(_ reminder: Reminder, systemIdentifier: String, fingerprint: String) async throws
    func removePending(systemIdentifiers: [String]) async
}

/// Keys stored inside the notification's `userInfo`.
public enum ReminderUserInfoKey {
    public static let reminderID = "reminderqueue.id"
    public static let fingerprint = "reminderqueue.fingerprint"
}
