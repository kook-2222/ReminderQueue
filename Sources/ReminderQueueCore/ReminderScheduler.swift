import Foundation

/// What a reconciliation pass changed.
public struct ReconcileReport: Equatable, Sendable {
    /// Reminder ids newly registered (or re-registered because their content changed).
    public var added: [String] = []
    /// Reminder ids whose system request was removed (cancelled, or pushed out of the window).
    public var removed: [String] = []
    /// Reminder ids that are stored but wait outside the capacity window.
    public var deferred: [String] = []
    /// Reminder ids dropped from the store because their fire date passed.
    public var expired: [String] = []
    /// Permission state observed during this pass.
    public var authorizationStatus: ReminderAuthorizationStatus = .notDetermined

    public init() {}
}

/// Schedules an unbounded number of one-shot reminders on top of a notification
/// center that only keeps a limited number of pending requests (64 on iOS).
///
/// Call ``reconcile()`` whenever the app launches, becomes active, or runs a
/// background refresh. Reconciliation is idempotent: running it twice in a row
/// makes no add or remove calls the second time (it still reads the permission
/// status and the pending list).
///
/// Mutations (`schedule`, `cancel`, `cancelAll`, `reconcile`) run one at a time,
/// in call order, even though each one suspends while talking to the store and
/// the notification center.
public actor ReminderScheduler {
    public struct Configuration: Sendable {
        /// Number of system slots ReminderQueue may use. iOS allows 64 per app;
        /// the default leaves 4 slots for notifications your app schedules itself.
        public var capacity: Int
        /// Prefix for system identifiers. ReminderQueue never touches requests without it.
        public var identifierPrefix: String

        public init(capacity: Int = 60, identifierPrefix: String = "rq.") {
            self.capacity = capacity
            self.identifierPrefix = identifierPrefix
        }

        public static let systemPendingLimit = 64
    }

    public static let maxIdentifierLength = 200

    private let center: any NotificationCenterClient
    private let store: any ReminderStore
    private let planner: SchedulePlanner
    private let now: @Sendable () -> Date
    /// Tail of the mutation queue. Actor methods can interleave at every `await`,
    /// so read-modify-write of the store is chained through this task instead.
    private var lastOperation: Task<Void, Never>?

    public init(
        center: any NotificationCenterClient,
        store: any ReminderStore,
        configuration: Configuration = Configuration(),
        now: @escaping @Sendable () -> Date = { Date() }
    ) throws {
        guard (1...Configuration.systemPendingLimit).contains(configuration.capacity) else {
            throw ReminderQueueError.invalidConfiguration(
                "capacity must be between 1 and \(Configuration.systemPendingLimit), got \(configuration.capacity)"
            )
        }
        guard !configuration.identifierPrefix.isEmpty else {
            throw ReminderQueueError.invalidConfiguration("identifierPrefix must not be empty")
        }
        self.center = center
        self.store = store
        self.planner = SchedulePlanner(
            capacity: configuration.capacity,
            identifierPrefix: configuration.identifierPrefix
        )
        self.now = now
    }

    // MARK: Permission

    public func authorizationStatus() async -> ReminderAuthorizationStatus {
        await center.authorizationStatus()
    }

    /// Prompts the user if the status is `.notDetermined`; otherwise returns the current answer.
    @discardableResult
    public func requestAuthorization() async throws -> Bool {
        try await center.requestAuthorization()
    }

    // MARK: Mutations

    /// Adds or replaces (same `id`) a reminder, then reconciles.
    @discardableResult
    public func schedule(_ reminder: Reminder) async throws -> ReconcileReport {
        try await schedule(contentsOf: [reminder])
    }

    /// Adds or replaces several reminders atomically: if any is invalid, nothing is stored.
    @discardableResult
    public func schedule(contentsOf newReminders: [Reminder]) async throws -> ReconcileReport {
        let current = now()
        for reminder in newReminders { try validate(reminder, now: current) }
        return try await serialized { try await $0.unsafeSchedule(newReminders) }
    }

    private func unsafeSchedule(_ newReminders: [Reminder]) async throws -> ReconcileReport {
        var all = try await store.load()
        for reminder in newReminders {
            if let index = all.firstIndex(where: { $0.id == reminder.id }) {
                all[index] = reminder
            } else {
                all.append(reminder)
            }
        }
        try await store.save(all)
        return try await unsafeReconcile()
    }

    /// Cancels a reminder. Cancelling an unknown id is not an error.
    @discardableResult
    public func cancel(id: String) async throws -> ReconcileReport {
        try await cancel(ids: [id])
    }

    @discardableResult
    public func cancel(ids: [String]) async throws -> ReconcileReport {
        try await serialized { try await $0.unsafeCancel(ids) }
    }

    private func unsafeCancel(_ ids: [String]) async throws -> ReconcileReport {
        let remove = Set(ids)
        let all = try await store.load()
        try await store.save(all.filter { !remove.contains($0.id) })
        return try await unsafeReconcile()
    }

    /// Removes every reminder owned by this scheduler (other app notifications are untouched).
    public func cancelAll() async throws {
        try await serialized { try await $0.unsafeCancelAll() }
    }

    private func unsafeCancelAll() async throws {
        try await store.save([])
        let ours = await center.pendingNotifications()
            .map(\.id)
            .filter { $0.hasPrefix(planner.identifierPrefix) }
        if !ours.isEmpty { await center.removePending(systemIdentifiers: ours) }
    }

    // MARK: Queries

    /// Upcoming reminders, soonest first.
    public func reminders() async throws -> [Reminder] {
        let current = now()
        return try await store.load()
            .filter { $0.fireDate > current }
            .sorted { $0.fireDate == $1.fireDate ? $0.id < $1.id : $0.fireDate < $1.fireDate }
    }

    // MARK: Reconciliation

    /// Brings the system's pending requests in line with the stored reminder set.
    @discardableResult
    public func reconcile() async throws -> ReconcileReport {
        try await serialized { try await $0.unsafeReconcile() }
    }

    private func unsafeReconcile() async throws -> ReconcileReport {
        var report = ReconcileReport()
        report.authorizationStatus = await center.authorizationStatus()

        let current = now()
        let stored = try await store.load()
        let expired = stored.filter { $0.fireDate <= current }
        if !expired.isEmpty {
            report.expired = expired.map(\.id).sorted()
            try await store.save(stored.filter { $0.fireDate > current })
        }

        let pending = await center.pendingNotifications()
        let plan = planner.plan(desired: stored, pending: pending, now: current)
        report.deferred = plan.deferred

        if !plan.toRemove.isEmpty {
            await center.removePending(systemIdentifiers: plan.toRemove)
            let prefixCount = planner.identifierPrefix.count
            report.removed = plan.toRemove.map { String($0.dropFirst(prefixCount)) }
        }

        var failed: [String] = []
        var lastError: Error?
        for reminder in plan.toAdd {
            do {
                try await center.add(
                    reminder,
                    systemIdentifier: planner.systemIdentifier(for: reminder.id),
                    fingerprint: reminder.fingerprint
                )
                report.added.append(reminder.id)
            } catch {
                failed.append(reminder.id)
                lastError = error
            }
        }
        if !failed.isEmpty {
            throw ReminderQueueError.schedulingFailed(
                ids: failed,
                reason: lastError.map { String(describing: $0) } ?? "unknown"
            )
        }
        return report
    }

    // MARK: Serialization

    /// Runs `operation` after every previously started mutation has finished.
    private func serialized<T: Sendable>(
        _ operation: @escaping @Sendable (ReminderScheduler) async throws -> T
    ) async throws -> T {
        let previous = lastOperation
        let task = Task<T, Error> {
            await previous?.value
            return try await operation(self)
        }
        lastOperation = Task { _ = try? await task.value }
        return try await task.value
    }

    // MARK: Validation

    private func validate(_ reminder: Reminder, now: Date) throws {
        if reminder.id.isEmpty || reminder.id.count > Self.maxIdentifierLength {
            throw ReminderQueueError.invalidIdentifier(reminder.id)
        }
        if reminder.title.isEmpty && reminder.body.isEmpty {
            throw ReminderQueueError.emptyContent(id: reminder.id)
        }
        if reminder.fireDate <= now {
            throw ReminderQueueError.fireDateInPast(id: reminder.id)
        }
    }
}
