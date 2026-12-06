# Contributing

Thanks for helping! Issues and pull requests are welcome.

## Before you start
- For bugs, open an issue with the iOS version, device/simulator, and a minimal reproduction.
- For features, open an issue first so we can agree on the API before you write code.

## Development
```bash
swift build
swift test                                   # macOS: all targets; Linux: core + testing
swift run --package-path Examples/CLIDemo    # end-to-end simulation (repo folder must be named ReminderQueue)
```
Keep logic in `ReminderQueueCore` whenever possible so it stays testable on Linux.
Code that imports `UserNotifications` belongs in `Sources/ReminderQueue` behind `#if canImport(UserNotifications)`.

## Pull requests
- One topic per PR, with tests for behaviour changes.
- Update `CHANGELOG.md` under **Unreleased** and the docs in `Documentation/` if the public API changes.
- CI must pass. Public API should stay source-compatible within a major version.
- By contributing you agree your work is licensed under the MIT License.

## Code of conduct
This project follows [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).
