# Design and limitations

## Architecture
```
your app ──► ReminderScheduler (actor)
                 │  validate → store → reconcile
                 ├─► ReminderStore            (full desired set, persisted)
                 ├─► SchedulePlanner          (pure: desired + pending → plan)
                 └─► NotificationCenterClient (UNUserNotificationCenter | Fake)
```

### Reconciliation
1. Read permission status (reported, never blocking).
2. Drop stored reminders whose fire date has passed (`expired`).
3. Read the system's pending requests; keep only those with our prefix.
4. Window = the `capacity` soonest future reminders (ties broken by id).
5. Remove our pending requests that are outside the window.
6. Add window reminders that are missing or whose fingerprint differs.

Because steps 5–6 only act on differences, a second `reconcile()` with no changes makes no add or remove calls.

### Why a fingerprint
`UNNotificationRequest` with an existing identifier replaces the old one, but re-adding every reminder on every launch is wasteful and can reorder delivery. A deterministic FNV-1a hash of all delivery-relevant fields is stored in `userInfo` and compared instead. Swift's `Hasher` is randomly seeded per process, so it cannot be used.

### Why calendar triggers with a time zone
`UNTimeIntervalNotificationTrigger` measures from the moment of scheduling, so re-registering during reconciliation would need a recomputed interval. A `UNCalendarNotificationTrigger` with year…second plus `timeZone` components is intended to pin an absolute instant, so re-registration does not shift it. Behaviour when the user changes time zone is not yet covered by an automated test.

## Scenario review
| Scenario | Behaviour |
|---|---|
| Permission denied / not determined | Reminders are stored and registered; iOS will not display them. Report exposes the status. |
| Same id scheduled twice | Replaced; one system request. |
| More than capacity | Soonest `capacity` registered; rest deferred and promoted on later `reconcile()`. |
| App killed | System keeps pending requests; store keeps the full set; next `reconcile()` repairs. |
| Device reboot | Same as above (pending local notifications survive reboot). |
| User deletes app data / reinstall | Store and pending requests are both gone; nothing to repair. |
| Another part of the app uses notifications | Untouched (prefix filter). Lower `capacity` to leave room for them. |
| Clock changed by user | Reminders whose fire date is now in the past are expired on the next reconcile. |

## Limitations
- Promotion of deferred reminders requires the app (or a background task) to run.
- One-shot reminders only.
- `FileReminderStore` rewrites the whole file; designed for hundreds to low thousands of reminders, not millions.
- Not an alarm: notifications obey Focus / silent mode. AlarmKit (iOS 26) is a separate system.
