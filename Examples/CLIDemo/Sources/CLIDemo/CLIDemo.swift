import Foundation
import ReminderQueueCore
import ReminderQueueTesting

// Simulates a day of "memo timer" usage: 100 reminders, but the system only keeps 64.
// Uses FakeNotificationCenter so it runs anywhere, including Linux CI.
// Uses an explicit `@main` async entry point rather than top-level `await` in
// main.swift: with Swift 5.9 on Linux the top-level-code version hung in CI.

final class Clock: @unchecked Sendable {
    private let lock = NSLock()
    private var value = Date(timeIntervalSince1970: 1_800_000_000)
    var now: Date { lock.lock(); defer { lock.unlock() }; return value }
    func advance(minutes: Double) { lock.lock(); value += minutes * 60; lock.unlock() }
}

@main
struct DemoMain {
    static func main() async throws {
        let clock = Clock()
        let center = FakeNotificationCenter(pendingLimit: 64)
        let scheduler = try ReminderScheduler(
            center: center,
            store: InMemoryReminderStore(),
            configuration: .init(capacity: 60),
            now: { clock.now }
        )

        _ = try await scheduler.requestAuthorization()

        let memos = (1...100).map { index in
            Reminder(
                id: "memo-\(index)",
                title: "Memo #\(index)",
                body: "Remind me in \(index * 10) minutes",
                fireDate: clock.now.addingTimeInterval(Double(index) * 600)
            )
        }

        let first = try await scheduler.schedule(contentsOf: memos)
        print("Scheduled 100 memos -> registered \(first.added.count), deferred \(first.deferred.count)")

        // Without a scheduler, a naive app would have lost 36 reminders right here.
        var deliveredTotal = 0
        for hour in 1...17 {
            clock.advance(minutes: 60)
            let delivered = await center.deliver(upTo: clock.now)
            deliveredTotal += delivered.count
            // In a real app this runs on launch / foreground / background refresh.
            let report = try await scheduler.reconcile()
            let pending = await center.pendingNotifications().count
            print(String(format: "hour %2ld: delivered %2ld (total %3ld), promoted %2ld, pending %2ld, waiting %2ld",
                         hour, delivered.count, deliveredTotal, report.added.count, pending, report.deferred.count))
        }

        // Rescheduling the same id never duplicates.
        try await scheduler.schedule(Reminder(id: "memo-100", title: "Memo #100 (edited)",
                                              fireDate: clock.now.addingTimeInterval(300)))
        let remaining = try await scheduler.reminders()
        print("Remaining reminders: \(remaining.count); memo-100 title: \(remaining.first(where: { $0.id == "memo-100" })?.title ?? "-")")
        print(deliveredTotal == 100 ? "OK: all 100 memos delivered, none lost." : "Delivered \(deliveredTotal) of 100 so far.")
    }
}
