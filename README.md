# ReminderQueue

**Queue more than 64 local reminders on iOS: the soonest ones are registered with the system, the rest wait and are promoted whenever your app reconciles. Deduplicated by id, and the core logic is unit-testable on any platform, including Linux.**

[English](README.md) · [한국어](README.ko.md)

[![CI](https://github.com/kook-2222/ReminderQueue/actions/workflows/ci.yml/badge.svg)](https://github.com/kook-2222/ReminderQueue/actions/workflows/ci.yml)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-orange)
![Platforms](https://img.shields.io/badge/platforms-iOS%2015%20%7C%20macOS%2012%20%7C%20watchOS%208%20%7C%20Linux%20(core)-blue)
![License: MIT](https://img.shields.io/badge/license-MIT-green)

## The problem

iOS keeps at most **64 pending local notifications per app**. Anything beyond that is
dropped silently — no error, no callback. Apps that let users create many reminders
(memo timers, medication or study schedules, habit trackers) eventually lose some.

The usual workarounds are hand-written and hard to test, because
`UNUserNotificationCenter` cannot be instantiated in unit tests.

## What ReminderQueue does

| | |
|---|---|
| **Queue beyond 64** | Keeps the soonest *N* reminders (default 60) registered with the system and stores the rest. Each `reconcile()` promotes deferred reminders as earlier ones fire. |
| **No duplicates** | `id` is the dedup key. Re-scheduling an id replaces it; unchanged reminders are never re-registered (content fingerprint). |
| **Survives relaunch** | The full set is persisted (JSON, atomic writes). After the app is killed or the device restarts, `reconcile()` repairs any drift. |
| **Never touches your other notifications** | Only requests with its identifier prefix (`rq.`) are managed. |
| **Testable** | All logic lives in `ReminderQueueCore` (Foundation only, also builds on Linux). `ReminderQueueTesting` ships `FakeNotificationCenter`, which enforces the 64 limit and can simulate delivery, denial and failures. |
| **Modern API** | `async/await`, actor-isolated, `Sendable`. |

## Requirements

| | Minimum |
|---|---|
| Swift | 5.9+ (CI: Swift 5.9 / 5.10 / 6.0 on Linux, Xcode 16.4 on macOS) |
| iOS / macOS / watchOS | 15 / 12 / 8 |
| Linux | `ReminderQueueCore` and `ReminderQueueTesting` only |

## Installation (Swift Package Manager)

```swift
dependencies: [
    .package(url: "https://github.com/kook-2222/ReminderQueue.git", from: "1.0.0")
],
targets: [
    .target(name: "YourApp", dependencies: [
        .product(name: "ReminderQueue", package: "ReminderQueue")
    ]),
    .testTarget(name: "YourAppTests", dependencies: [
        .product(name: "ReminderQueueTesting", package: "ReminderQueue")
    ]),
]
```

In Xcode: **File → Add Package Dependencies…** and paste the repository URL.

## Quick start

```swift
import ReminderQueue

let scheduler = try ReminderScheduler.live()   // UNUserNotificationCenter + JSON store

try await scheduler.requestAuthorization()

// "Remind me in 120 minutes"
try await scheduler.schedule(
    .after(120 * 60, id: "memo-42", title: "Call the client", body: "Re: renewal")
)

// Edit = schedule again with the same id (no duplicate)
// Cancel
try await scheduler.cancel(id: "memo-42")
```

Call `reconcile()` when the app launches and whenever it becomes active:

```swift
.onChange(of: scenePhase) { phase in
    if phase == .active { Task { try? await scheduler.reconcile() } }
}
```

`reconcile()` is idempotent: if nothing changed, it makes no add or remove calls (it still reads the permission status and the pending list).

## Testing your own code

```swift
import ReminderQueueCore
import ReminderQueueTesting

let center = FakeNotificationCenter(status: .notDetermined, pendingLimit: 64)
let scheduler = try ReminderScheduler(center: center, store: InMemoryReminderStore(),
                                      now: { fixedDate })
await center.setGrantsAuthorization(false)
// ... drive your feature, then:
await center.deliver(upTo: fixedDate.addingTimeInterval(3600))
let pending = await center.pendingNotifications()
```

## Real-world use cases

- **Memo / delayed-note timers** — "show this note on my lock screen in 2 hours", many per day.
- **Medication, study or habit schedules** — dozens of one-shot reminders generated ahead of time.
- **Event apps** — per-session reminders for a multi-day conference.
- **Any app** that needs deterministic, unit-tested notification scheduling.

## Documentation

- [Getting started](Documentation/GettingStarted.md)
- [API reference](Documentation/API.md)
- [Design and limitations](Documentation/Design.md)
- [Roadmap](Documentation/Roadmap.md)
- Examples: [CLI simulation](Examples/CLIDemo) (runs on macOS and Linux; the repository folder must be named `ReminderQueue`) · [SwiftUI app](Examples/iOSDemo) (not yet run on a device)

## Known limitations

- **Deferred reminders need the app to run.** iOS gives no callback when a notification fires
  while the app is not running, so promotion happens on `reconcile()`. If a user schedules more
  than the capacity and never opens the app, reminders beyond the window will not be shown.
  Use background app refresh (`BGAppRefreshTask`) to call `reconcile()` more often; iOS decides
  when it runs. A deferred reminder whose time passes before the next `reconcile()` is dropped
  and reported in `ReconcileReport.expired`, the same field used for reminders that were delivered.
- **One-shot reminders only** (no repeating triggers yet — see the roadmap).
- **Delivery depends on permission.** Scheduling works while permission is denied, so reminders
  apply once the user enables notifications; check `ReconcileReport.authorizationStatus`.
- **`.timeSensitive`** requires the Time Sensitive Notifications capability in your app.
- AlarmKit (iOS 26) alarms are not covered; this package is about standard local notifications.

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). Security issues: [SECURITY.md](SECURITY.md).

## License

MIT — see [LICENSE](LICENSE). Maintained by KOOK STUDIO.
