# Roadmap

Priorities may change based on issues and feedback.

## 1.x
- Verified SwiftUI example app on device; DocC catalog published to GitHub Pages.
- `BGAppRefreshTask` helper that calls `reconcile()` with sensible scheduling.
- Optional `UNUserNotificationCenterDelegate` helper that maps taps back to `Reminder.id`.
- Notification attachments (images) and custom sounds.

## 2.0
- Repeating reminders (daily / weekly / custom) expanded into one-shot occurrences inside the window.
- Pluggable priority: let important reminders win the window over sooner but less important ones.
- Optional AlarmKit backend for iOS 26+ (only after validating the API on device).

## Out of scope
- Remote (push) notifications.
- Server-side scheduling.
