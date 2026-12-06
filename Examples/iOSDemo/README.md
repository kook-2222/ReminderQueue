# iOS demo

A single-file SwiftUI app that exercises the live `UNUserNotificationCenter` adapter.

## Run it (Xcode 15+)

1. Xcode → File → New → Project → iOS App. Interface: SwiftUI. Minimum deployment: iOS 15.
2. File → Add Package Dependencies… → Add Local… → select the root of this repository
   (or paste the GitHub URL). Add the **ReminderQueue** library to the app target.
3. Delete the generated `*App.swift` and `ContentView.swift`, then drag
   `ReminderQueueDemoApp.swift` from this folder into the project.
4. Run on a device or simulator, tap **Request permission**, then schedule reminders.
5. Tap **Schedule 100** to see deferral in action: 60 are registered with the system,
   40 wait in the store and are promoted each time the app becomes active.

Lock the device to see the notifications on the lock screen.

> Status: this demo has not yet been run on a device by the maintainers. CI only
> compiles the library for the iOS Simulator. Please open an issue if a step fails.
