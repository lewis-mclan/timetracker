import Foundation

struct TaskSummary: Identifiable {
    let id: UUID
    let name: String
    let category: TaskCategory
    let total: TimeInterval
}

struct CustomerGroup: Identifiable {
    let id: String
    let customerName: String
    let tasks: [TaskSummary]
    var total: TimeInterval { tasks.reduce(0) { $0 + $1.total } }
}

struct PeriodSummary {
    let groups: [CustomerGroup]
    let customerTotal: TimeInterval
    let internTotal: TimeInterval
    let pauseTotal: TimeInterval
    var grandTotal: TimeInterval { customerTotal + internTotal }
}

extension TimeTrackerStore {
    func summarize(entries subset: [TimeEntry]) -> PeriodSummary {
        let workEntries = subset.filter { $0.kind == .work }
        let pauseEntries = subset.filter { $0.kind == .pause }

        var byTask: [UUID: TimeInterval] = [:]
        for e in workEntries {
            guard let taskID = e.taskID else { continue }
            byTask[taskID, default: 0] += e.duration(reference: now)
        }

        var byCustomer: [String: [TaskSummary]] = [:]
        var customerTotal: TimeInterval = 0
        var internTotal: TimeInterval = 0

        for (taskID, total) in byTask {
            guard let task = task(taskID) else { continue }
            let key = customerName(for: task.customerID)
            byCustomer[key, default: []].append(
                TaskSummary(id: taskID, name: task.name, category: task.category, total: total)
            )
            if task.customerID == nil {
                internTotal += total
            } else {
                customerTotal += total
            }
        }

        let groups = byCustomer.map { key, tasks in
            CustomerGroup(
                id: key,
                customerName: key,
                tasks: tasks.sorted { $0.total > $1.total }
            )
        }.sorted { $0.total > $1.total }

        let pauseTotal = pauseEntries.reduce(0) { $0 + $1.duration(reference: now) }

        return PeriodSummary(
            groups: groups,
            customerTotal: customerTotal,
            internTotal: internTotal,
            pauseTotal: pauseTotal
        )
    }

    func daySummary(for date: Date) -> PeriodSummary {
        summarize(entries: entriesForDay(date))
    }

    func monthSummary(for date: Date) -> PeriodSummary {
        summarize(entries: entriesForMonth(containing: date))
    }
}
