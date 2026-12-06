# Changelog

All notable changes to this project are documented here.
The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.0.0] - unreleased (pending first CI run on macOS)

### Added
- `ReminderScheduler` actor: schedule, replace, cancel, cancel-all and idempotent `reconcile()`.
- `SchedulePlanner`: pure planning of which reminders occupy the system's pending window.
- Content fingerprinting (FNV-1a 64) to skip re-registering unchanged reminders.
- `FileReminderStore` (atomic JSON) and `InMemoryReminderStore`.
- `UserNotificationCenterClient`: live adapter for `UNUserNotificationCenter` with absolute-time calendar triggers.
- `ReminderQueueTesting.FakeNotificationCenter` enforcing the 64-request limit, with delivery, permission and failure simulation.
- CLI simulation example and SwiftUI example app.
- CI for Linux (core) and macOS (all targets + iOS Simulator build).
