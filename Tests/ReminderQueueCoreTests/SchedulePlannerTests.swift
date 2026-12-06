import XCTest
@testable import ReminderQueueCore

final class SchedulePlannerTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let planner = SchedulePlanner(capacity: 3, identifierPrefix: "rq.")

    func reminder(_ id: String, in minutes: Double, title: String = "t") -> Reminder {
        Reminder(id: id, title: title, fireDate: now.addingTimeInterval(minutes * 60))
    }

    func pending(_ r: Reminder) -> PendingNotification {
        PendingNotification(id: "rq." + r.id, fireDate: r.fireDate, fingerprint: r.fingerprint)
    }

    func testEmptyInputProducesEmptyPlan() {
        let plan = planner.plan(desired: [], pending: [], now: now)
        XCTAssertTrue(plan.isEmpty)
        XCTAssertEqual(plan.deferred, [])
    }

    func testKeepsOnlySoonestWithinCapacityAndDefersTheRest() {
        let items = [reminder("e", in: 50), reminder("a", in: 10), reminder("c", in: 30),
                     reminder("b", in: 20), reminder("d", in: 40)]
        let plan = planner.plan(desired: items, pending: [], now: now)
        XCTAssertEqual(plan.toAdd.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(plan.deferred, ["d", "e"])
        XCTAssertEqual(plan.toRemove, [])
    }

    func testPastRemindersAreIgnored() {
        let plan = planner.plan(desired: [reminder("old", in: -1), reminder("now", in: 0)], pending: [], now: now)
        XCTAssertTrue(plan.toAdd.isEmpty)
    }

    func testAlreadyPendingIdenticalReminderIsNotReAdded() {
        let a = reminder("a", in: 10)
        let plan = planner.plan(desired: [a], pending: [pending(a)], now: now)
        XCTAssertTrue(plan.isEmpty)
    }

    func testChangedContentIsReAdded() {
        let old = reminder("a", in: 10, title: "old")
        let new = reminder("a", in: 10, title: "new")
        let plan = planner.plan(desired: [new], pending: [pending(old)], now: now)
        XCTAssertEqual(plan.toAdd.map(\.title), ["new"])
        XCTAssertEqual(plan.toRemove, [])
    }

    func testEarlierReminderPushesLaterOneOutOfWindow() {
        let items = (1...3).map { reminder("r\($0)", in: Double($0 * 10)) }
        let earlier = reminder("early", in: 1)
        let plan = planner.plan(desired: items + [earlier], pending: items.map(pending), now: now)
        XCTAssertEqual(plan.toAdd.map(\.id), ["early"])
        XCTAssertEqual(plan.toRemove, ["rq.r3"])
        XCTAssertEqual(plan.deferred, ["r3"])
    }

    func testForeignNotificationsAreNeverRemoved() {
        let foreign = PendingNotification(id: "host-app-daily", fireDate: now, fingerprint: nil)
        let plan = planner.plan(desired: [], pending: [foreign], now: now)
        XCTAssertEqual(plan.toRemove, [])
    }

    func testOrphanedOwnedNotificationIsRemoved() {
        let orphan = PendingNotification(id: "rq.ghost", fireDate: now.addingTimeInterval(60), fingerprint: "x")
        let plan = planner.plan(desired: [], pending: [orphan], now: now)
        XCTAssertEqual(plan.toRemove, ["rq.ghost"])
    }

    func testTiesAreOrderedByIdDeterministically() {
        let items = ["c", "a", "b", "d"].map { reminder($0, in: 5) }
        let plan = planner.plan(desired: items, pending: [], now: now)
        XCTAssertEqual(plan.toAdd.map(\.id), ["a", "b", "c"])
        XCTAssertEqual(plan.deferred, ["d"])
    }

    func testZeroOrNegativeCapacityKeepsNothing() {
        let plan = SchedulePlanner(capacity: 0, identifierPrefix: "rq.")
            .plan(desired: [reminder("a", in: 1)], pending: [], now: now)
        XCTAssertEqual(plan.toAdd, [])
        XCTAssertEqual(plan.deferred, ["a"])
    }

    func testFingerprintIsStableAndSensitiveToContent() {
        let a = reminder("a", in: 10)
        XCTAssertEqual(a.fingerprint, reminder("a", in: 10).fingerprint)
        XCTAssertEqual(a.fingerprint.count, 16)
        var b = a
        b.userInfo = ["k": "v"]
        XCTAssertNotEqual(a.fingerprint, b.fingerprint)
        var c = a
        c.fireDate = c.fireDate.addingTimeInterval(1)
        XCTAssertNotEqual(a.fingerprint, c.fingerprint)
    }

    func testFNVKnownVector() {
        // Published FNV-1a 64-bit test vectors.
        XCTAssertEqual(FNV1a64.hex(""), "cbf29ce484222325")
        XCTAssertEqual(FNV1a64.hex("a"), "af63dc4c8601ec8c")
    }
}
