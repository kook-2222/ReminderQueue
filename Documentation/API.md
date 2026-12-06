# API reference

## Modules
| Module | Depends on | Platforms |
|---|---|---|
| `ReminderQueueCore` | Foundation | Apple platforms, Linux |
| `ReminderQueue` | Core + UserNotifications (re-exports Core) | iOS 15, macOS 12, watchOS 8 (CI builds iOS Simulator, watchOS Simulator and macOS) |
| `ReminderQueueTesting` | Core | Apple platforms, Linux |

## `Reminder` (struct, `Codable`, `Hashable`, `Sendable`, `Identifiable`)
| Property | Type | Default | Notes |
|---|---|---|---|
| `id` | `String` | — | Dedup key. 1–200 characters. |
| `title` | `String` | — | Title or body must be non-empty. |
| `subtitle` | `String?` | `nil` | |
| `body` | `String` | `""` | |
| `fireDate` | `Date` | — | Must be in the future when scheduled. |
| `playsSound` | `Bool` | `true` | Default system sound. |
| `interruptionLevel` | `.passive / .active / .timeSensitive` | `.active` | `.timeSensitive` needs the capability. |
| `threadIdentifier` | `String?` | `nil` | Groups notifications. |
| `categoryIdentifier` | `String?` | `nil` | For actions you register yourself. |
| `userInfo` | `[String: String]` | `[:]` | Delivered with the notification. |
| `fingerprint` | `String` | computed | Deterministic 16-hex-digit hash of all fields above. |

`Reminder.after(_ interval:id:title:body:now:)` creates a reminder that fires `interval` seconds from `now`.

The delivered notification's `userInfo` also contains `ReminderUserInfoKey.reminderID` (`"reminderqueue.id"`), so your `UNUserNotificationCenterDelegate` can map a tap back to your model.

## `ReminderScheduler` (actor)
```swift
init(center: any NotificationCenterClient,
     store: any ReminderStore,
     configuration: Configuration = .init(),   // capacity: 60, identifierPrefix: "rq."
     now: @escaping @Sendable () -> Date = { Date() }) throws
static func live(configuration:) throws -> ReminderScheduler   // ReminderQueue module only

func authorizationStatus() async -> ReminderAuthorizationStatus
func requestAuthorization() async throws -> Bool
func schedule(_:) async throws -> ReconcileReport
func schedule(contentsOf:) async throws -> ReconcileReport    // all-or-nothing validation
func cancel(id:) async throws -> ReconcileReport
func cancel(ids:) async throws -> ReconcileReport
func cancelAll() async throws                                 // only this scheduler's requests
func reminders() async throws -> [Reminder]                   // upcoming, soonest first
func reconcile() async throws -> ReconcileReport              // idempotent
```

## `ReconcileReport`
`added`, `removed`, `deferred`, `expired` (reminder ids) and `authorizationStatus`.

## `ReminderAuthorizationStatus`
`.notDetermined`, `.denied`, `.authorized`, `.provisional`, `.ephemeral`; `canDeliver` is true for the last three.

## `SchedulePlanner` (struct)
`plan(desired:pending:now:) -> SchedulePlan` — pure function returning `toAdd`, `toRemove` (system identifiers) and `deferred`.

## Protocols
- `NotificationCenterClient` — implement to target another notification backend.
- `ReminderStore` — implement to persist in Core Data, SwiftData, a database, etc.
  Built in: `FileReminderStore(fileURL:)`, `FileReminderStore.defaultStore()`, `InMemoryReminderStore`.
  `defaultStore()` uses `Application Support/ReminderQueue/reminders.json`; on macOS without the App Sandbox and on Linux, pass your own `fileURL`.

## `UserNotificationCenterClient` (ReminderQueue, Apple platforms)
```swift
init(center: UNUserNotificationCenter = .current(),
     authorizationOptions: UNAuthorizationOptions = [.alert, .sound, .badge],
     calendar: Calendar = .current)
```
Use it directly to change authorization options (for example `.provisional`) or to pair the live center with a custom `ReminderStore`.
`ReminderScheduler.live(configuration:)` wires this client to `FileReminderStore.defaultStore()`.

## `FakeNotificationCenter` (actor, ReminderQueueTesting)
```swift
init(status: ReminderAuthorizationStatus = .authorized, grantsAuthorization: Bool = true, pendingLimit: Int = 64)
func setStatus(_:)
func setGrantsAuthorization(_:)
func failAdds(for reminderIDs: Set<String>)
func deliver(upTo: Date) -> [Request]
var requests: [String: Request] { get }
var delivered: [Request] { get }
var addCallCount: Int { get }
var removeCallCount: Int { get }
```
