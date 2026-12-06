import Foundation

public enum ReminderQueueError: Error, Equatable, Sendable {
    /// The reminder id is empty or longer than `ReminderScheduler.maxIdentifierLength`.
    case invalidIdentifier(String)
    /// Both title and body are empty; the system would show a blank notification.
    case emptyContent(id: String)
    /// The fire date is not in the future.
    case fireDateInPast(id: String)
    /// The configuration is not usable (for example capacity outside 1...64).
    case invalidConfiguration(String)
    /// Reading or writing the persistent store failed.
    case storeFailure(String)
    /// The system rejected one or more requests. Successfully added reminders stay scheduled.
    case schedulingFailed(ids: [String], reason: String)
}

extension ReminderQueueError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .invalidIdentifier(let id): return "Invalid reminder identifier: \"\(id)\"."
        case .emptyContent(let id): return "Reminder \"\(id)\" has neither a title nor a body."
        case .fireDateInPast(let id): return "Reminder \"\(id)\" has a fire date in the past."
        case .invalidConfiguration(let reason): return "Invalid configuration: \(reason)"
        case .storeFailure(let reason): return "Reminder store failure: \(reason)"
        case .schedulingFailed(let ids, let reason):
            return "Failed to schedule \(ids.joined(separator: ", ")): \(reason)"
        }
    }
}
