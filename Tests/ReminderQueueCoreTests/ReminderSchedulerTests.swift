import XCTest
import ReminderQueueCore
import ReminderQueueTesting

/// Thread-safe mutable clock for tests.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var value: Date
    init(_ start: Date) { value = start }
    var now: Date { lock.lock(); defer { lock.unlock() }; return value }
    func advance(minutes: Double) { lock.lock(); value = value.addingTimeInterval(minutes * 60); lock.unlock() }
}

final class ReminderSchedulerTests: XCTestCase {
    let start = Date(timeIntervalSince1970: 1_800_000_000)

    func make(
        capacity: Int = 3,
        status: ReminderAuthorizationStatus = .authorized,
        store: ReminderStore = InMemoryReminderStore()
    ) throws -> (ReminderScheduler, FakeNotificationCenter, TestClock) {
        let clock = TestClock(start)
        let center = FakeNotificationCenter(status: status)
        let scheduler = try ReminderScheduler(
            center: center,
            store: store,
            configuration: .init(capacity: capacity),
            now: { clock.now }
        )
        return (scheduler, center, clock)
    }

    func reminder(_ id: String, at minutes: Double, title: String = "Memo") -> Reminder {
        Reminder(id: id, title: title, fireDate: start.addingTimeInterval(minutes * 60))
    }

    func testInvalidCapacityIsRejected() {
        XCTAssertThrowsError(try make(capacity: 0)) { error in
            guard let queueError = error as? ReminderQueueError,
                  case .invalidConfiguration = queueError else { return XCTFail("\(error)") }
        }
        XCTAssertThrowsError(try make(capacity: 65))
    }

    func testScheduleRegistersWithSystem() async throws {
        let (scheduler, center, _) = try make()
        let report = try await scheduler.schedule(reminder("a", at: 120))
        XCTAssertEqual(report.added, ["a"])
        let pending = await center.pendingNotifications()
        XCTAssertEqual(pending.map(\.id), ["rq.a"])
    }

    func testSameIdReplacesInsteadOfDuplicating() async throws {
        let (scheduler, center, _) = try make()
        try await scheduler.schedule(reminder("a", at: 10, title: "first"))
        try await scheduler.schedule(reminder("a", at: 20, title: "second"))
        let all = try await scheduler.reminders()
        XCTAssertEqual(all.count, 1)
        XCTAssertEqual(all.first?.title, "second")
        let requests = await center.requests
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests["rq.a"]?.reminder.title, "second")
    }

    func testReconcileIsIdempotent() async throws {
        let (scheduler, center, _) = try make()
        try await scheduler.schedule(contentsOf: [reminder("a", at: 1), reminder("b", at: 2)])
        let addsBefore = await center.addCallCount
        let removesBefore = await center.removeCallCount
        let report = try await scheduler.reconcile()
        XCTAssertEqual(report.added, [])
        XCTAssertEqual(report.removed, [])
        let addsAfter = await center.addCallCount
        let removesAfter = await center.removeCallCount
        XCTAssertEqual(addsBefore, addsAfter)
        XCTAssertEqual(removesBefore, removesAfter)
    }

    func testOverflowIsDeferredAndPromotedAfterDelivery() async throws {
        let (scheduler, center, clock) = try make(capacity: 3)
        let items = (1...5).map { reminder("r\($0)", at: Double($0 * 10)) }
        let report = try await scheduler.schedule(contentsOf: items)
        XCTAssertEqual(report.added, ["r1", "r2", "r3"])
        XCTAssertEqual(report.deferred, ["r4", "r5"])

        clock.advance(minutes: 25)
        let delivered = await center.deliver(upTo: clock.now)
        XCTAssertEqual(delivered.map(\.reminder.id), ["r1", "r2"])

        let next = try await scheduler.reconcile()
        XCTAssertEqual(next.expired, ["r1", "r2"])
        XCTAssertEqual(next.added, ["r4", "r5"])
        XCTAssertEqual(next.deferred, [])
        let pendingIDs = await center.pendingNotifications().map(\.id)
        XCTAssertEqual(pendingIDs, ["rq.r3", "rq.r4", "rq.r5"])
    }

    func testCancelRemovesFromSystemAndPromotesDeferred() async throws {
        let (scheduler, center, _) = try make(capacity: 2)
        try await scheduler.schedule(contentsOf: [reminder("a", at: 1), reminder("b", at: 2), reminder("c", at: 3)])
        let report = try await scheduler.cancel(id: "a")
        XCTAssertEqual(report.removed, ["a"])
        XCTAssertEqual(report.added, ["c"])
        let pendingIDs = await center.pendingNotifications().map(\.id)
        XCTAssertEqual(pendingIDs, ["rq.b", "rq.c"])
    }

    func testCancelUnknownIdIsNoOp() async throws {
        let (scheduler, _, _) = try make()
        let report = try await scheduler.cancel(id: "missing")
        XCTAssertEqual(report.removed, [])
    }

    func testCancelAllKeepsForeignNotifications() async throws {
        let (scheduler, center, _) = try make()
        try await center.add(reminder("x", at: 5), systemIdentifier: "host.daily", fingerprint: "f")
        try await scheduler.schedule(contentsOf: [reminder("a", at: 1), reminder("b", at: 2)])
        try await scheduler.cancelAll()
        let pendingIDs = await center.pendingNotifications().map(\.id)
        XCTAssertEqual(pendingIDs, ["host.daily"])
        let remaining = try await scheduler.reminders()
        XCTAssertTrue(remaining.isEmpty)
    }

    func testValidationRejectsBadInputAndStoresNothing() async throws {
        let (scheduler, _, _) = try make()
        await XCTAssertThrowsAsync(try await scheduler.schedule(reminder("", at: 1)))
        await XCTAssertThrowsAsync(try await scheduler.schedule(Reminder(id: "e", title: "", fireDate: start.addingTimeInterval(60))))
        await XCTAssertThrowsAsync(try await scheduler.schedule(reminder("past", at: -1)))
        await XCTAssertThrowsAsync(try await scheduler.schedule(reminder("now", at: 0)))
        // Batch with one invalid item stores nothing.
        await XCTAssertThrowsAsync(try await scheduler.schedule(contentsOf: [reminder("ok", at: 1), reminder("bad", at: -1)]))
        let all = try await scheduler.reminders()
        XCTAssertTrue(all.isEmpty)
    }

    func testAddFailureIsReportedAndOtherRemindersStayScheduled() async throws {
        let (scheduler, center, _) = try make()
        await center.failAdds(for: ["b"])
        do {
            try await scheduler.schedule(contentsOf: [reminder("a", at: 1), reminder("b", at: 2)])
            XCTFail("expected failure")
        } catch let ReminderQueueError.schedulingFailed(ids, _) {
            XCTAssertEqual(ids, ["b"])
        }
        let pendingIDs = await center.pendingNotifications().map(\.id)
        XCTAssertEqual(pendingIDs, ["rq.a"])
        // Once the system accepts it again, the next reconcile repairs the gap.
        await center.failAdds(for: [])
        let report = try await scheduler.reconcile()
        XCTAssertEqual(report.added, ["b"])
    }

    func testRelaunchRestoresStateFromPersistentStore() async throws {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
            .appendingPathComponent("reminders.json")
        let center = FakeNotificationCenter()
        let clock = TestClock(start)
        let first = try ReminderScheduler(center: center, store: FileReminderStore(fileURL: url),
                                          configuration: .init(capacity: 2), now: { clock.now })
        try await first.schedule(contentsOf: [reminder("a", at: 1), reminder("b", at: 2), reminder("c", at: 3)])

        // Simulate the app being killed: system keeps pending requests, memory is gone.
        clock.advance(minutes: 1.5)
        await center.deliver(upTo: clock.now)
        let second = try ReminderScheduler(center: center, store: FileReminderStore(fileURL: url),
                                           configuration: .init(capacity: 2), now: { clock.now })
        let report = try await second.reconcile()
        XCTAssertEqual(report.expired, ["a"])
        XCTAssertEqual(report.added, ["c"])
        let ids = try await second.reminders().map(\.id)
        XCTAssertEqual(ids, ["b", "c"])
    }

    func testAuthorizationFlowAndReportedStatus() async throws {
        let (scheduler, center, _) = try make(status: .notDetermined)
        await center.setGrantsAuthorization(false)
        let granted = try await scheduler.requestAuthorization()
        XCTAssertFalse(granted)
        let status = await scheduler.authorizationStatus()
        XCTAssertEqual(status, .denied)
        // Scheduling still records the reminder so it works once the user enables notifications.
        let report = try await scheduler.schedule(reminder("a", at: 5))
        XCTAssertEqual(report.authorizationStatus, .denied)
        XCTAssertFalse(report.authorizationStatus.canDeliver)
    }

    func testConcurrentMutationsDoNotLoseReminders() async throws {
        // Store and center are separate actors, so each mutation suspends between
        // loading and saving the stored set. Overlapping calls must not overwrite
        // each other's changes.
        let (scheduler, center, _) = try make(capacity: 64)
        let ids = (1...40).map { "c\($0)" }
        try await withThrowingTaskGroup(of: Void.self) { group in
            for (index, id) in ids.enumerated() {
                let item = reminder(id, at: Double(index + 1))
                group.addTask { _ = try await scheduler.schedule(item) }
            }
            group.addTask { _ = try await scheduler.reconcile() }
            try await group.waitForAll()
        }
        let stored = try await scheduler.reminders().map(\.id)
        XCTAssertEqual(Set(stored), Set(ids))
        _ = try await scheduler.reconcile()
        let pending = await center.pendingNotifications().map(\.id)
        XCTAssertEqual(Set(pending), Set(ids.map { "rq." + $0 }))

        try await withThrowingTaskGroup(of: Void.self) { group in
            for id in ids.prefix(20) {
                group.addTask { _ = try await scheduler.cancel(id: id) }
            }
            try await group.waitForAll()
        }
        let afterCancel = try await scheduler.reminders().map(\.id)
        XCTAssertEqual(Set(afterCancel), Set(ids.dropFirst(20)))
    }

    func testFakeCenterEnforcesSystemLimit() async throws {
        let center = FakeNotificationCenter(pendingLimit: 2)
        for i in 1...3 {
            try await center.add(reminder("r\(i)", at: Double(10 - i)), systemIdentifier: "r\(i)", fingerprint: "")
        }
        let ids = await center.pendingNotifications().map(\.id)
        XCTAssertEqual(ids, ["r2", "r3"]) // r1 fires last, so it is dropped
    }
}

func XCTAssertThrowsAsync<T>(
    _ expression: @autoclosure () async throws -> T,
    file: StaticString = #filePath,
    line: UInt = #line
) async {
    do {
        _ = try await expression()
        XCTFail("Expected an error", file: file, line: line)
    } catch {}
}
