import Foundation
import ReminderQueueCore

/// In-memory stand-in for the system notification center.
///
/// Enforces the same pending limit as iOS (only the soonest-firing requests are kept), can simulate permission answers and add failures, and can
/// "deliver" notifications by advancing time.
public actor FakeNotificationCenter: NotificationCenterClient {
    public struct Request: Hashable, Sendable {
        public var systemIdentifier: String
        public var reminder: Reminder
        public var fingerprint: String
    }

    public private(set) var status: ReminderAuthorizationStatus
    /// Answer returned when `requestAuthorization()` prompts from `.notDetermined`.
    public private(set) var grantsAuthorization: Bool
    public let pendingLimit: Int
    public private(set) var requests: [String: Request] = [:]
    public private(set) var delivered: [Request] = []
    /// Number of `add` / `removePending` calls received (to assert idempotency).
    public private(set) var addCallCount = 0
    public private(set) var removeCallCount = 0
    private var failingIDs: Set<String> = []

    public init(
        status: ReminderAuthorizationStatus = .authorized,
        grantsAuthorization: Bool = true,
        pendingLimit: Int = 64
    ) {
        self.status = status
        self.grantsAuthorization = grantsAuthorization
        self.pendingLimit = pendingLimit
    }

    // MARK: Test controls

    public func setStatus(_ status: ReminderAuthorizationStatus) { self.status = status }
    public func setGrantsAuthorization(_ grants: Bool) { grantsAuthorization = grants }
    /// Make `add` throw for the given reminder ids (not system identifiers).
    public func failAdds(for reminderIDs: Set<String>) { failingIDs = reminderIDs }

    /// Moves every request with a fire date `<= date` to `delivered` and returns them, soonest first.
    @discardableResult
    public func deliver(upTo date: Date) -> [Request] {
        let due = requests.values
            .filter { $0.reminder.fireDate <= date }
            .sorted { $0.reminder.fireDate < $1.reminder.fireDate }
        for request in due { requests[request.systemIdentifier] = nil }
        delivered.append(contentsOf: due)
        return due
    }

    // MARK: NotificationCenterClient

    public func authorizationStatus() async -> ReminderAuthorizationStatus { status }

    public func requestAuthorization() async throws -> Bool {
        if status == .notDetermined {
            status = grantsAuthorization ? .authorized : .denied
        }
        return status.canDeliver
    }

    public func pendingNotifications() async -> [PendingNotification] {
        requests.values
            .map { PendingNotification(id: $0.systemIdentifier, fireDate: $0.reminder.fireDate, fingerprint: $0.fingerprint) }
            .sorted { $0.id < $1.id }
    }

    public func add(_ reminder: Reminder, systemIdentifier: String, fingerprint: String) async throws {
        addCallCount += 1
        if failingIDs.contains(reminder.id) {
            throw FakeError.addRejected(reminder.id)
        }
        requests[systemIdentifier] = Request(
            systemIdentifier: systemIdentifier,
            reminder: reminder,
            fingerprint: fingerprint
        )
        // Mimic iOS: keep only the soonest `pendingLimit` requests.
        if requests.count > pendingLimit {
            let overflow = requests.values
                .sorted { $0.reminder.fireDate < $1.reminder.fireDate }
                .dropFirst(pendingLimit)
            for request in overflow { requests[request.systemIdentifier] = nil }
        }
    }

    public func removePending(systemIdentifiers: [String]) async {
        removeCallCount += 1
        for id in systemIdentifiers { requests[id] = nil }
    }

    public enum FakeError: Error, Equatable {
        case addRejected(String)
    }
}
