import AppKit
import UniformTypeIdentifiers

enum CSVExporter {
    static func exportDay(_ date: Date, store: TimeTrackerStore) {
        let entries = store.entriesForDay(date).sorted { $0.start < $1.start }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        export(entries: entries, store: store, suggestedName: "TimeTracker_\(df.string(from: date)).csv")
    }

    static func exportMonth(_ date: Date, store: TimeTrackerStore) {
        let entries = store.entriesForMonth(containing: date).sorted { $0.start < $1.start }
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM"
        export(entries: entries, store: store, suggestedName: "TimeTracker_\(df.string(from: date)).csv")
    }

    private static func export(entries: [TimeEntry], store: TimeTrackerStore, suggestedName: String) {
        let csv = buildCSV(entries: entries, store: store)

        // The app is an accessory (no Dock icon), so without activating it the save panel
        // opens behind whatever the user is currently looking at.
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = suggestedName
        panel.canCreateDirectories = true
        panel.level = .modalPanel
        panel.makeKeyAndOrderFront(nil)

        guard panel.runModal() == .OK, let url = panel.url else { return }
        // BOM so Excel opens the file as UTF-8 and shows umlauts correctly.
        try? ("\u{FEFF}" + csv).write(to: url, atomically: true, encoding: .utf8)
    }

    private static func buildCSV(entries: [TimeEntry], store: TimeTrackerStore) -> String {
        let dateFmt = DateFormatter()
        dateFmt.dateFormat = "dd.MM.yyyy"
        let timeFmt = DateFormatter()
        timeFmt.dateFormat = "HH:mm"

        var lines = ["Datum;Start;Ende;Dauer (hh:mm);Kunde;Task;Kategorie;Art"]
        for e in entries {
            let task = store.task(e.taskID)
            let fields = [
                dateFmt.string(from: e.start),
                timeFmt.string(from: e.start),
                e.end.map { timeFmt.string(from: $0) } ?? timeFmt.string(from: store.now),
                TimeFormat.hm(e.duration(reference: store.now)),
                store.customerName(for: task?.customerID),
                e.kind == .pause ? "" : (task?.name ?? ""),
                e.kind == .pause ? "" : (task?.category.rawValue ?? ""),
                e.kind == .pause ? "Pause" : "Arbeit"
            ]
            lines.append(fields.map(escape).joined(separator: ";"))
        }
        return lines.joined(separator: "\n")
    }

    /// Quotes a field if it contains the separator, a quote or a newline, so a task name
    /// like "Angebot; Nachfassen" cannot shift every following column.
    private static func escape(_ field: String) -> String {
        guard field.contains(";") || field.contains("\"") || field.contains("\n") || field.contains("\r") else {
            return field
        }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
