import Foundation

/// The result of comparing the desired reminder set with what the system has pending.
public struct SchedulePlan: Equatable, Sendable {
    /// Reminders that must be (re-)registered with the system, soonest first.
    public var toAdd: [Reminder]
    /// System identifiers that must be removed.
    public var toRemove: [String]
    /// Reminder ids that are wanted but do not fit into the capacity window yet.
    public var deferred: [String]

    public var isEmpty: Bool { toAdd.isEmpty && toRemove.isEmpty }
}

/// Pure, deterministic planning logic. No I/O, fully unit-testable on any platform.
///
/// iOS keeps at most 64 pending local notifications per app and silently drops the rest.
/// The planner keeps only the `capacity` soonest reminders registered with the system and
/// defers the remainder until earlier ones have fired.
public struct SchedulePlanner: Sendable {
    public var capacity: Int
    public var identifierPrefix: String

    public init(capacity: Int, identifierPrefix: String) {
        self.capacity = capacity
        self.identifierPrefix = identifierPrefix
    }

    public func systemIdentifier(for reminderID: String) -> String {
        identifierPrefix + reminderID
    }

    public func plan(desired: [Reminder], pending: [PendingNotification], now: Date) -> SchedulePlan {
        // 1. Only future reminders, ordered by fire date then id for stable output.
        let upcoming = desired
            .filter { $0.fireDate > now }
            .sorted { lhs, rhs in
                lhs.fireDate == rhs.fireDate ? lhs.id < rhs.id : lhs.fireDate < rhs.fireDate
            }
        let window = Array(upcoming.prefix(max(0, capacity)))
        let deferred = upcoming.dropFirst(window.count).map(\.id)

        // 2. Only touch notifications we own; never remove the host app's other requests.
        let ours = pending.filter { $0.id.hasPrefix(identifierPrefix) }
        var pendingByID: [String: PendingNotification] = [:]
        for item in ours { pendingByID[item.id] = item }

        let windowIDs = Set(window.map { systemIdentifier(for: $0.id) })

        let toRemove = ours
            .map(\.id)
            .filter { !windowIDs.contains($0) }
            .sorted()

        let toAdd = window.filter { reminder in
            guard let existing = pendingByID[systemIdentifier(for: reminder.id)] else { return true }
            return existing.fingerprint != reminder.fingerprint
        }

        return SchedulePlan(toAdd: toAdd, toRemove: toRemove, deferred: Array(deferred))
    }
}
