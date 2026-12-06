# Getting started

## 1. Add the package
Xcode → **File → Add Package Dependencies…** → repository URL → add the `ReminderQueue` library to your app target.

## 2. Create one scheduler for the app
```swift
import ReminderQueue

enum Reminders {
    static let scheduler: ReminderScheduler = {
        do { return try ReminderScheduler.live() }
        catch { fatalError("ReminderQueue setup failed: \(error)") }
    }()
}
```
Use a single instance. Its mutations (`schedule`, `cancel`, `cancelAll`, `reconcile`) are queued and run one at a time in call order, so overlapping calls (for example `reconcile()` on foreground while the user taps "Schedule") cannot overwrite each other's changes to the store.

## 3. Ask for permission at a meaningful moment
```swift
let granted = try await Reminders.scheduler.requestAuthorization()
```
If `.notDetermined`, the system prompt appears once. Later calls return the current answer.

## 4. Schedule, edit, cancel
```swift
let memo = Reminder(id: memoID, title: "Pick up documents", body: note,
                    fireDate: Date().addingTimeInterval(120 * 60))
try await Reminders.scheduler.schedule(memo)          // add or replace
try await Reminders.scheduler.cancel(id: memoID)      // remove
let upcoming = try await Reminders.scheduler.reminders()
```
Use your own model's stable identifier as `id` so editing never creates a duplicate.

## 5. Reconcile on launch and foreground
```swift
.onChange(of: scenePhase) { phase in
    if phase == .active { Task { try? await Reminders.scheduler.reconcile() } }
}
```
Optional: register a `BGAppRefreshTask` and call `reconcile()` inside it to promote deferred reminders while the app is in the background (iOS decides when it runs).

## 6. Handle errors
| Error | Meaning | Typical handling |
|---|---|---|
| `invalidIdentifier` | Empty id or longer than 200 characters | Programming error |
| `emptyContent` | No title and no body | Validate the form |
| `fireDateInPast` | Fire date not in the future | Ask the user for a later time |
| `storeFailure` | Disk read/write failed | Retry; report |
| `schedulingFailed(ids:reason:)` | The system rejected some requests | Others stay scheduled; the next `reconcile()` retries |
| `invalidConfiguration` | Capacity outside 1...64 or empty prefix | Fix configuration |
