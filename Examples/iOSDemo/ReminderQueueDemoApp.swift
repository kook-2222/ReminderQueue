import SwiftUI
import ReminderQueue

// Minimal SwiftUI demo. See Examples/iOSDemo/README.md for setup steps.

@main
struct ReminderQueueDemoApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var model = DemoModel()

    var body: some Scene {
        WindowGroup {
            ContentView(model: model)
        }
        .onChange(of: scenePhase) { phase in
            // Promote deferred reminders whenever the app comes back.
            if phase == .active { Task { await model.reconcile() } }
        }
    }
}

@MainActor
final class DemoModel: ObservableObject {
    @Published var upcoming: [Reminder] = []
    @Published var status: ReminderAuthorizationStatus = .notDetermined
    @Published var lastMessage = ""

    private let scheduler: ReminderScheduler?

    init() {
        do {
            scheduler = try ReminderScheduler.live()
        } catch {
            scheduler = nil
            lastMessage = error.localizedDescription
        }
    }

    func requestPermission() async {
        guard let scheduler else { return }
        do {
            _ = try await scheduler.requestAuthorization()
        } catch {
            lastMessage = error.localizedDescription
        }
        status = await scheduler.authorizationStatus()
    }

    func add(title: String, minutes: Int) async {
        guard let scheduler else { return }
        let reminder = Reminder(
            id: UUID().uuidString,
            title: title.isEmpty ? "Reminder" : title,
            body: "Scheduled \(minutes) min ago",
            fireDate: Date().addingTimeInterval(TimeInterval(minutes * 60))
        )
        do {
            let report = try await scheduler.schedule(reminder)
            lastMessage = "Added. Waiting outside the 64 limit: \(report.deferred.count)"
        } catch {
            lastMessage = error.localizedDescription
        }
        await refresh()
    }

    func addBatch() async {
        guard let scheduler else { return }
        let now = Date()
        let batch = (1...100).map {
            Reminder(id: "batch-\($0)", title: "Batch #\($0)", fireDate: now.addingTimeInterval(Double($0) * 60))
        }
        do {
            let report = try await scheduler.schedule(contentsOf: batch)
            lastMessage = "100 added: \(report.added.count) registered, \(report.deferred.count) deferred"
        } catch {
            lastMessage = error.localizedDescription
        }
        await refresh()
    }

    func cancel(_ reminder: Reminder) async {
        guard let scheduler else { return }
        do { try await scheduler.cancel(id: reminder.id) } catch { lastMessage = error.localizedDescription }
        await refresh()
    }

    func reconcile() async {
        guard let scheduler else { return }
        do {
            let report = try await scheduler.reconcile()
            lastMessage = "Reconciled: +\(report.added.count) / -\(report.removed.count)"
        } catch {
            lastMessage = error.localizedDescription
        }
        await refresh()
    }

    func refresh() async {
        guard let scheduler else { return }
        upcoming = (try? await scheduler.reminders()) ?? []
        status = await scheduler.authorizationStatus()
    }
}

struct ContentView: View {
    @ObservedObject var model: DemoModel
    @State private var title = ""
    @State private var minutes = 1

    var body: some View {
        NavigationView {
            Form {
                Section("Permission") {
                    Text("Status: \(model.status.rawValue)")
                    Button("Request permission") { Task { await model.requestPermission() } }
                }
                Section("New reminder") {
                    TextField("Title", text: $title)
                    Stepper("In \(minutes) min", value: $minutes, in: 1...1_440)
                    Button("Schedule") { Task { await model.add(title: title, minutes: minutes) } }
                    Button("Schedule 100 (beyond the 64 limit)") { Task { await model.addBatch() } }
                }
                Section("Upcoming (\(model.upcoming.count))") {
                    ForEach(model.upcoming) { reminder in
                        VStack(alignment: .leading) {
                            Text(reminder.title)
                            Text(reminder.fireDate, style: .relative).font(.caption)
                        }
                        .swipeActions {
                            Button("Cancel", role: .destructive) { Task { await model.cancel(reminder) } }
                        }
                    }
                }
                if !model.lastMessage.isEmpty {
                    Section("Log") { Text(model.lastMessage).font(.footnote) }
                }
            }
            .navigationTitle("ReminderQueue")
            .task { await model.refresh() }
        }
    }
}
