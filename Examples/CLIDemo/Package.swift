// swift-tools-version:5.9
import PackageDescription

// Runs on macOS and Linux: `swift run --package-path Examples/CLIDemo`
// Note: the path dependency's identity is the repository folder name, so the
// repository must be checked out in a folder named `ReminderQueue`.
let package = Package(
    name: "CLIDemo",
    platforms: [.macOS(.v12)],
    dependencies: [
        .package(path: "../.."),
    ],
    targets: [
        .executableTarget(
            name: "CLIDemo",
            dependencies: [
                .product(name: "ReminderQueueCore", package: "ReminderQueue"),
                .product(name: "ReminderQueueTesting", package: "ReminderQueue"),
            ]
        ),
    ]
)
