import Foundation

/// A one-shot reminder that should be delivered as a local notification at `fireDate`.
///
/// `id` is the deduplication key: scheduling a reminder whose `id` already exists
/// replaces the previous one instead of creating a duplicate.
public struct Reminder: Codable, Hashable, Sendable, Identifiable {
    /// How strongly the system should interrupt the user. Maps to
    /// `UNNotificationInterruptionLevel` on Apple platforms.
    public enum InterruptionLevel: String, Codable, Hashable, Sendable {
        case passive
        case active
        /// Requires the Time Sensitive Notifications capability in your app.
        case timeSensitive
    }

    public var id: String
    public var title: String
    public var subtitle: String?
    public var body: String
    public var fireDate: Date
    public var playsSound: Bool
    public var interruptionLevel: InterruptionLevel
    public var threadIdentifier: String?
    public var categoryIdentifier: String?
    /// Extra string payload delivered with the notification.
    public var userInfo: [String: String]

    public init(
        id: String,
        title: String,
        subtitle: String? = nil,
        body: String = "",
        fireDate: Date,
        playsSound: Bool = true,
        interruptionLevel: InterruptionLevel = .active,
        threadIdentifier: String? = nil,
        categoryIdentifier: String? = nil,
        userInfo: [String: String] = [:]
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.body = body
        self.fireDate = fireDate
        self.playsSound = playsSound
        self.interruptionLevel = interruptionLevel
        self.threadIdentifier = threadIdentifier
        self.categoryIdentifier = categoryIdentifier
        self.userInfo = userInfo
    }

    /// Convenience: a reminder that fires `interval` seconds after `now`.
    public static func after(
        _ interval: TimeInterval,
        id: String,
        title: String,
        body: String = "",
        now: Date = Date()
    ) -> Reminder {
        Reminder(id: id, title: title, body: body, fireDate: now.addingTimeInterval(interval))
    }

    /// A deterministic fingerprint of everything that affects delivery.
    /// Used to detect whether a pending system notification is stale.
    /// (Swift's `Hasher` is randomly seeded per process, so it cannot be used here.)
    public var fingerprint: String {
        var parts: [String] = [
            id, title, subtitle ?? "\u{0}", body,
            String(Int64((fireDate.timeIntervalSince1970 * 1000).rounded())),
            playsSound ? "1" : "0",
            interruptionLevel.rawValue,
            threadIdentifier ?? "\u{0}",
            categoryIdentifier ?? "\u{0}",
        ]
        for key in userInfo.keys.sorted() {
            parts.append(key)
            parts.append(userInfo[key] ?? "")
        }
        return FNV1a64.hex(parts.joined(separator: "\u{1F}"))
    }
}

/// 64-bit FNV-1a. Not cryptographic; only used for change detection.
enum FNV1a64 {
    static func hex(_ string: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        let hex = String(hash, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }
}
