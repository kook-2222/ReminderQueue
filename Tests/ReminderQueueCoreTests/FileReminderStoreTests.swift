import XCTest
import ReminderQueueCore

final class FileReminderStoreTests: XCTestCase {
    func tempURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
            .appendingPathComponent("nested/reminders.json")
    }

    func testMissingFileLoadsEmpty() async throws {
        let store = FileReminderStore(fileURL: tempURL())
        let loaded = try await store.load()
        XCTAssertEqual(loaded, [])
    }

    func testRoundTripCreatesIntermediateDirectories() async throws {
        let url = tempURL()
        let store = FileReminderStore(fileURL: url)
        let items = [
            Reminder(id: "a", title: "Call the client", subtitle: "Renewal", body: "Bring the documents",
                     fireDate: Date(timeIntervalSince1970: 1_800_000_000.5),
                     playsSound: false, interruptionLevel: .timeSensitive,
                     threadIdentifier: "work", categoryIdentifier: "memo", userInfo: ["k": "v"]),
        ]
        try await store.save(items)
        let reloaded = try await FileReminderStore(fileURL: url).load()
        XCTAssertEqual(reloaded, items)
        XCTAssertEqual(reloaded.first?.fingerprint, items.first?.fingerprint)
    }

    func testCorruptFileThrowsStoreFailure() async throws {
        let url = tempURL()
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: url)
        do {
            _ = try await FileReminderStore(fileURL: url).load()
            XCTFail("expected failure")
        } catch ReminderQueueError.storeFailure {
            // expected
        }
    }
}
