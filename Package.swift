// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ReminderQueue",
    platforms: [
        .iOS(.v15),
        .macOS(.v12),
        .watchOS(.v8),
    ],
    products: [
        // Apple-platform adapter on top of the core (UserNotifications).
        .library(name: "ReminderQueue", targets: ["ReminderQueue"]),
        // Pure Foundation logic: planner, scheduler, persistence. Builds on Linux too.
        .library(name: "ReminderQueueCore", targets: ["ReminderQueueCore"]),
        // Test doubles for apps that want to unit-test their own reminder code.
        .library(name: "ReminderQueueTesting", targets: ["ReminderQueueTesting"]),
    ],
    targets: [
        .target(name: "ReminderQueueCore"),
        .target(name: "ReminderQueue", dependencies: ["ReminderQueueCore"]),
        .target(name: "ReminderQueueTesting", dependencies: ["ReminderQueueCore"]),
        .testTarget(
            name: "ReminderQueueCoreTests",
            dependencies: ["ReminderQueueCore", "ReminderQueueTesting"]
        ),
        .testTarget(
            name: "ReminderQueueTests",
            dependencies: ["ReminderQueue", "ReminderQueueCore"]
        ),
    ]
)
