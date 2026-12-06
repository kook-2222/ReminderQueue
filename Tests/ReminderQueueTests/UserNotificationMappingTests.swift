import XCTest
@testable import ReminderQueue

final class ReExportTests: XCTestCase {
    func testCoreTypesAreReExported() {
        // `import ReminderQueue` alone must expose the core API.
        XCTAssertEqual(ReminderScheduler.Configuration().capacity, 60)
    }
}

#if canImport(UserNotifications)
import UserNotifications

final class UserNotificationMappingTests: XCTestCase {
    func testContentMapping() {
        let reminder = Reminder(
            id: "a", title: "Title", subtitle: "Sub", body: "Body",
            fireDate: Date(timeIntervalSinceNow: 600), playsSound: true,
            interruptionLevel: .passive, threadIdentifier: "t", categoryIdentifier: "c",
            userInfo: ["custom": "1"]
        )
        let content = UserNotificationCenterClient.content(for: reminder, fingerprint: "fp")
        XCTAssertEqual(content.title, "Title")
        XCTAssertEqual(content.subtitle, "Sub")
        XCTAssertEqual(content.body, "Body")
        XCTAssertNotNil(content.sound)
        XCTAssertEqual(content.threadIdentifier, "t")
        XCTAssertEqual(content.categoryIdentifier, "c")
        XCTAssertEqual(content.interruptionLevel, .passive)
        XCTAssertEqual(content.userInfo["custom"] as? String, "1")
        XCTAssertEqual(content.userInfo[ReminderUserInfoKey.reminderID] as? String, "a")
        XCTAssertEqual(content.userInfo[ReminderUserInfoKey.fingerprint] as? String, "fp")
    }

    func testSilentReminderHasNoSound() {
        let reminder = Reminder(id: "s", title: "x", fireDate: Date(timeIntervalSinceNow: 60), playsSound: false)
        XCTAssertNil(UserNotificationCenterClient.content(for: reminder, fingerprint: "").sound)
    }

    func testTriggerFiresAtTheRequestedInstant() throws {
        let fireDate = Date(timeIntervalSinceNow: 7_200).rounded()
        let client = UserNotificationCenterClient(calendar: Calendar(identifier: .gregorian))
        let trigger = client.trigger(for: fireDate)
        XCTAssertFalse(trigger.repeats)
        let next = try XCTUnwrap(trigger.nextTriggerDate())
        XCTAssertEqual(next.timeIntervalSince1970, fireDate.timeIntervalSince1970, accuracy: 1)
    }

    func testStatusMapping() {
        XCTAssertEqual(UserNotificationCenterClient.map(UNAuthorizationStatus.notDetermined), .notDetermined)
        XCTAssertEqual(UserNotificationCenterClient.map(UNAuthorizationStatus.denied), .denied)
        XCTAssertEqual(UserNotificationCenterClient.map(UNAuthorizationStatus.authorized), .authorized)
        XCTAssertEqual(UserNotificationCenterClient.map(UNAuthorizationStatus.provisional), .provisional)
    }
}

private extension Date {
    func rounded() -> Date { Date(timeIntervalSince1970: timeIntervalSince1970.rounded()) }
}
#endif
