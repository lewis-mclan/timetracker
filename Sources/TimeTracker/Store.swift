import Foundation
import Combine

final class TimeTrackerStore: ObservableObject {
    @Published var customers: [Customer] = []
    @Published var tasks: [TaskItem] = []
    @Published var entries: [TimeEntry] = []

    @Published var selectedCustomerID: UUID?          // nil = [intern]
    @Published var selectedTaskID: UUID?
    @Published var currentEntry: TimeEntry?
    @Published var isPaused: Bool = false

    /// Ticks every second so SwiftUI views recompute live durations.
    @Published var now: Date = Date()

    private var clock: Timer?
    private var ticksSinceHeartbeat = 0
    private let fileURL: URL
    let internLabel = "[intern]"

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("TimeTracker", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        fileURL = dir.appendingPathComponent("data.json")
        load()
        clock = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            self.now = Date()
            self.ticksSinceHeartbeat += 1
            // Persist a heartbeat while a timer runs, so a crash costs at most 15s.
            if self.currentEntry != nil && self.ticksSinceHeartbeat >= 15 {
                self.ticksSinceHeartbeat = 0
                self.save()
            }
        }
    }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL) else { return }
        guard let decoded = try? JSONDecoder().decode(AppData.self, from: data) else { return }
        customers = decoded.customers
        tasks = decoded.tasks
        entries = decoded.entries

        // The app did not shut down cleanly: close the entry that was still open at the
        // last heartbeat instead of silently losing it or counting the downtime.
        if var running = decoded.runningEntry {
            running.end = decoded.heartbeat ?? running.start
            if running.duration() >= 1 {
                entries.append(running)
            }
            save()
        }
    }

    private func save() {
        let data = AppData(
            customers: customers,
            tasks: tasks,
            entries: entries,
            runningEntry: currentEntry,
            heartbeat: Date()
        )
        guard let encoded = try? JSONEncoder().encode(data) else { return }
        try? encoded.write(to: fileURL, options: .atomic)
    }

    /// Closes any running entry and flushes to disk. Called when the app quits.
    func finishForQuit() {
        finishCurrentEntry()
        save()
    }

    // MARK: - Derived state

    var selectedCustomer: Customer? {
        guard let id = selectedCustomerID else { return nil }
        return customers.first { $0.id == id }
    }

    var selectedTask: TaskItem? {
        guard let id = selectedTaskID else { return nil }
        return tasks.first { $0.id == id }
    }

    var selectedCustomerDisplayName: String {
        selectedCustomer?.name ?? internLabel
    }

    var isRunning: Bool { currentEntry != nil && !isPaused }

    var currentSessionElapsed: TimeInterval {
        guard let e = currentEntry else { return 0 }
        return e.duration(reference: now)
    }

    var currentTaskTotalToday: TimeInterval {
        guard let taskID = selectedTaskID else { return 0 }
        return totalDuration(taskID: taskID, kind: .work, on: now)
    }

    var pauseTotalToday: TimeInterval {
        entriesForDay(now)
            .filter { $0.kind == .pause }
            .reduce(0) { $0 + $1.duration(reference: now) }
    }

    func tasksForSelectedCustomer() -> [TaskItem] {
        tasks.filter { $0.customerID == selectedCustomerID }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Most recent start per task, computed in one pass over the entries.
    private func lastUsedByTask() -> [UUID: Date] {
        var last: [UUID: Date] = [:]
        for e in entries {
            guard let id = e.taskID else { continue }
            if let existing = last[id] {
                if e.start > existing { last[id] = e.start }
            } else {
                last[id] = e.start
            }
        }
        if let cur = currentEntry, let id = cur.taskID {
            last[id] = max(last[id] ?? cur.start, cur.start)
        }
        return last
    }

    /// All tasks across all customers (including [intern]), most recently used first.
    func allTasksByRecency() -> [TaskItem] {
        let last = lastUsedByTask()
        return tasks.sorted { a, b in
            switch (last[a.id], last[b.id]) {
            case let (la?, lb?): return la > lb
            case (.some, .none): return true
            case (.none, .some): return false
            case (.none, .none): return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
        }
    }

    /// Distinct task names across all customers, most recently used first — the autocomplete source.
    func taskNamesByRecency() -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for task in allTasksByRecency() {
            let key = task.name.lowercased()
            if seen.insert(key).inserted {
                result.append(task.name)
            }
        }
        return result
    }

    // MARK: - Customer / Task selection (select existing or create new)

    /// Selects an existing customer by id, or creates one from a typed name.
    func selectCustomer(existingID: UUID?) {
        finishCurrentEntry()
        selectedCustomerID = existingID
        selectedTaskID = nil
        save()
    }

    func selectOrCreateCustomer(named rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        finishCurrentEntry()
        if name.isEmpty {
            selectedCustomerID = nil
        } else if let existing = customers.first(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            selectedCustomerID = existing.id
        } else {
            let c = Customer(name: name)
            customers.append(c)
            selectedCustomerID = c.id
        }
        selectedTaskID = nil
        save()
    }

    /// How much data deleting this customer would remove.
    func deletionImpact(customerID: UUID) -> (tasks: Int, entries: Int) {
        let taskIDs = Set(tasks.filter { $0.customerID == customerID }.map(\.id))
        let entryCount = entries.filter { id in id.taskID.map(taskIDs.contains) ?? false }.count
        return (taskIDs.count, entryCount)
    }

    /// Deletes a customer together with its tasks and all of their time entries.
    func deleteCustomer(_ customerID: UUID) {
        let taskIDs = Set(tasks.filter { $0.customerID == customerID }.map(\.id))
        if let cur = currentEntry, let id = cur.taskID, taskIDs.contains(id) {
            currentEntry = nil
            isPaused = false
        }
        entries.removeAll { entry in entry.taskID.map(taskIDs.contains) ?? false }
        tasks.removeAll { taskIDs.contains($0.id) }
        customers.removeAll { $0.id == customerID }
        if selectedCustomerID == customerID {
            selectedCustomerID = nil
            selectedTaskID = nil
        }
        if let id = selectedTaskID, taskIDs.contains(id) {
            selectedTaskID = nil
        }
        save()
    }

    /// Selects an existing task and starts tracking it.
    func selectExistingTask(_ task: TaskItem) {
        finishCurrentEntry()
        selectedTaskID = task.id
        selectedCustomerID = task.customerID
        startWork(taskID: task.id)
    }

    /// Creates (or reuses) a task by name under the current customer and starts tracking it.
    func startTask(named rawName: String, category: TaskCategory = .operational) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        finishCurrentEntry()
        let task = findOrCreateTask(named: name, customerID: selectedCustomerID, category: category)
        selectedTaskID = task.id
        startWork(taskID: task.id)
    }

    private func findOrCreateTask(named name: String, customerID: UUID?, category: TaskCategory) -> TaskItem {
        if let existing = tasks.first(where: {
            $0.customerID == customerID && $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame
        }) {
            return existing
        }
        let t = TaskItem(name: name, customerID: customerID, category: category)
        tasks.append(t)
        return t
    }

    func setCategory(_ category: TaskCategory, for taskID: UUID) {
        guard let idx = tasks.firstIndex(where: { $0.id == taskID }) else { return }
        tasks[idx].category = category
        save()
    }

    /// Retitles a single booking by pointing it at a task with the new name under the same
    /// customer. Other bookings of the original task keep their title.
    func retitleEntry(_ entryID: UUID, to rawName: String) {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }

        if let cur = currentEntry, cur.id == entryID {
            let old = task(cur.taskID)
            let replacement = findOrCreateTask(named: name, customerID: old?.customerID, category: old?.category ?? .operational)
            currentEntry?.taskID = replacement.id
            if selectedTaskID == old?.id { selectedTaskID = replacement.id }
            save()
            return
        }

        guard let idx = entries.firstIndex(where: { $0.id == entryID }) else { return }
        let old = task(entries[idx].taskID)
        let replacement = findOrCreateTask(named: name, customerID: old?.customerID, category: old?.category ?? .operational)
        entries[idx].taskID = replacement.id
        save()
    }

    // MARK: - Timer controls

    func start() {
        guard currentEntry == nil, let taskID = selectedTaskID else { return }
        startWork(taskID: taskID)
    }

    private func startWork(taskID: UUID) {
        isPaused = false
        currentEntry = TimeEntry(taskID: taskID, kind: .work, start: Date())
        save()
    }

    func togglePause() {
        guard let entry = currentEntry else { return }
        if isPaused {
            // resume: close pause entry, start work entry again
            appendFinished(entry)
            currentEntry = TimeEntry(taskID: entry.taskID, kind: .work, start: Date())
            isPaused = false
        } else {
            // pause: close work entry, start pause entry
            appendFinished(entry)
            currentEntry = TimeEntry(taskID: entry.taskID, kind: .pause, start: Date())
            isPaused = true
        }
        save()
    }

    /// Stops tracking but keeps the task selected, so Start resumes it with one click.
    func stop() {
        finishCurrentEntry()
        save()
    }

    private func finishCurrentEntry() {
        guard let entry = currentEntry else { return }
        appendFinished(entry)
        currentEntry = nil
        isPaused = false
    }

    private func appendFinished(_ entry: TimeEntry) {
        var e = entry
        e.end = Date()
        entries.append(e)
    }

    // MARK: - Aggregation helpers

    func totalDuration(taskID: UUID, kind: EntryKind, on date: Date) -> TimeInterval {
        entriesForDay(date)
            .filter { $0.taskID == taskID && $0.kind == kind }
            .reduce(0) { $0 + $1.duration(reference: now) }
    }

    /// Entries (persisted + live current) overlapping `interval`, cut at midnight so a
    /// session running past 00:00 is counted on the day it actually happened.
    private func pieces(overlapping interval: DateInterval) -> [TimeEntry] {
        var source = entries.filter { $0.start < interval.end && ($0.end ?? now) > interval.start }
        if let cur = currentEntry, cur.start < interval.end, (cur.end ?? now) > interval.start {
            source.append(cur)
        }
        return source
            .flatMap { $0.splitAcrossDays(reference: now) }
            .filter { interval.contains($0.start) }
    }

    /// All entries (persisted + live current) that fall on the given day.
    func entriesForDay(_ date: Date) -> [TimeEntry] {
        guard let day = Calendar.current.dateInterval(of: .day, for: date) else { return [] }
        return pieces(overlapping: day)
    }

    /// All entries (persisted + live current) that fall within the given month.
    func entriesForMonth(containing date: Date) -> [TimeEntry] {
        guard let month = Calendar.current.dateInterval(of: .month, for: date) else { return [] }
        return pieces(overlapping: month)
    }

    func customerName(for customerID: UUID?) -> String {
        guard let id = customerID, let c = customers.first(where: { $0.id == id }) else {
            return internLabel
        }
        return c.name
    }

    func task(_ id: UUID?) -> TaskItem? {
        guard let id else { return nil }
        return tasks.first { $0.id == id }
    }
}
