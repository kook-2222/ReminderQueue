import Foundation

/// Persists the full desired reminder set (including reminders that do not fit
/// into the system's pending window yet).
public protocol ReminderStore: Sendable {
    func load() async throws -> [Reminder]
    func save(_ reminders: [Reminder]) async throws
}

/// Volatile store, useful for tests and previews.
public actor InMemoryReminderStore: ReminderStore {
    private var reminders: [Reminder]

    public init(_ reminders: [Reminder] = []) {
        self.reminders = reminders
    }

    public func load() async throws -> [Reminder] { reminders }
    public func save(_ reminders: [Reminder]) async throws { self.reminders = reminders }
}

/// JSON file store with atomic writes. Survives app termination and relaunch.
public actor FileReminderStore: ReminderStore {
    public let fileURL: URL

    public init(fileURL: URL) {
        self.fileURL = fileURL
    }

    /// `Application Support/ReminderQueue/reminders.json` in the app's container.
    public static func defaultStore(fileManager: FileManager = .default) throws -> FileReminderStore {
        let base = try fileManager.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        return FileReminderStore(
            fileURL: base.appendingPathComponent("ReminderQueue", isDirectory: true)
                .appendingPathComponent("reminders.json")
        )
    }

    public func load() async throws -> [Reminder] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        do {
            let data = try Data(contentsOf: fileURL)
            return try JSONDecoder().decode(StoredFile.self, from: data).reminders
        } catch {
            throw ReminderQueueError.storeFailure(String(describing: error))
        }
    }

    public func save(_ reminders: [Reminder]) async throws {
        do {
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            let data = try encoder.encode(StoredFile(version: StoredFile.currentVersion, reminders: reminders))
            try data.write(to: fileURL, options: .atomic)
        } catch {
            throw ReminderQueueError.storeFailure(String(describing: error))
        }
    }

    private struct StoredFile: Codable {
        static let currentVersion = 1
        var version: Int
        var reminders: [Reminder]
    }
}
