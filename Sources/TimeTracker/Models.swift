import Foundation

enum TaskCategory: String, Codable, CaseIterable, Identifiable {
    case strategic = "Strategisch"
    case operational = "Operativ"
    var id: String { rawValue }
}

struct Customer: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String

    init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

struct TaskItem: Codable, Identifiable, Hashable {
    let id: UUID
    var name: String
    var customerID: UUID?
    var category: TaskCategory

    init(id: UUID = UUID(), name: String, customerID: UUID?, category: TaskCategory) {
        self.id = id
        self.name = name
        self.customerID = customerID
        self.category = category
    }
}

enum EntryKind: String, Codable {
    case work
    case pause
}

struct TimeEntry: Codable, Identifiable, Hashable {
    let id: UUID
    var taskID: UUID?
    var kind: EntryKind
    var start: Date
    var end: Date?
    /// Set on the pieces produced by `splitAcrossDays`; points at the stored entry they came from.
    var sourceID: UUID? = nil

    /// The id of the stored entry behind this value — the same as `id` unless this is a
    /// midnight-split piece.
    var originID: UUID { sourceID ?? id }

    init(id: UUID = UUID(), taskID: UUID?, kind: EntryKind, start: Date, end: Date? = nil, sourceID: UUID? = nil) {
        self.id = id
        self.taskID = taskID
        self.kind = kind
        self.start = start
        self.end = end
        self.sourceID = sourceID
    }

    func duration(reference: Date = Date()) -> TimeInterval {
        max(0, (end ?? reference).timeIntervalSince(start))
    }

    /// Splits an entry that crosses midnight into one piece per calendar day, so a session
    /// from 23:30 to 00:45 counts 30 minutes on the first day and 45 on the second.
    /// Entries within a single day are returned unchanged.
    func splitAcrossDays(reference: Date = Date()) -> [TimeEntry] {
        let cal = Calendar.current
        let finish = end ?? reference
        guard finish > start, !cal.isDate(start, inSameDayAs: finish) else { return [self] }

        var pieces: [TimeEntry] = []
        var cursor = start
        while cursor < finish {
            guard let nextMidnight = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: cursor)) else { break }
            let pieceEnd = min(nextMidnight, finish)
            // Each piece needs its own id for list identity, but remembers the stored entry
            // it belongs to so edits still land on the right record.
            pieces.append(TimeEntry(taskID: taskID, kind: kind, start: cursor, end: pieceEnd, sourceID: id))
            cursor = pieceEnd
        }
        return pieces.isEmpty ? [self] : pieces
    }
}

struct AppData: Codable {
    var customers: [Customer] = []
    var tasks: [TaskItem] = []
    var entries: [TimeEntry] = []
    /// The entry that was still running when the file was last written.
    var runningEntry: TimeEntry? = nil
    /// Last time the app was known to be alive; used to close `runningEntry` after a crash.
    var heartbeat: Date? = nil
}

enum TimeFormat {
    static func hms(_ interval: TimeInterval) -> String {
        let total = Int(interval.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    static func hm(_ interval: TimeInterval) -> String {
        let total = Int(interval.rounded())
        let h = total / 3600
        let m = (total % 3600) / 60
        return String(format: "%d:%02d", h, m)
    }
}
