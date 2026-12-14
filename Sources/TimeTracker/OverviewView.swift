import SwiftUI

struct OverviewView: View {
    @ObservedObject var store: TimeTrackerStore
    var onClose: () -> Void

    @State private var tab: Tab = .day
    @State private var dayCursor = Date()
    @State private var monthCursor = Date()
    @State private var dayDetail: DayDetail = .summary
    @State private var isFollowingToday = true
    @State private var editingEntryID: UUID?
    @State private var editingText = ""
    @State private var showAbout = false

    enum Tab: String, CaseIterable, Identifiable {
        case day = "Heute"
        case month = "Monat"
        var id: String { rawValue }
    }

    enum DayDetail: String, CaseIterable, Identifiable {
        case summary = "Zusammenfassung"
        case list = "Buchungen"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Picker("", selection: $tab) {
                ForEach(Tab.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 14)
            .padding(.top, 8)

            navigationRow

            if tab == .day {
                Picker("", selection: $dayDetail) {
                    ForEach(DayDetail.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 14)
                .padding(.top, 6)
            }

            ScrollView {
                if tab == .day && dayDetail == .list {
                    bookingsList(for: dayCursor)
                        .padding(14)
                } else {
                    summaryView(for: tab == .day ? store.daySummary(for: dayCursor) : store.monthSummary(for: monthCursor))
                        .padding(14)
                }
            }
        }
        .frame(width: 340, height: 440)
        .background(.regularMaterial)
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .shadow(color: .black.opacity(0.25), radius: 12, y: 4)
        .onChange(of: store.now) { newNow in
            guard isFollowingToday else { return }
            if !Calendar.current.isDate(dayCursor, inSameDayAs: newNow) {
                dayCursor = newNow
            }
        }
    }

    private var header: some View {
        HStack {
            Text("Übersicht").font(.headline)
            Spacer()
            Button { showAbout = true } label: {
                Image(systemName: "info.circle").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Über TimeTracker")
            .popover(isPresented: $showAbout) { AboutView() }
            Button(action: exportCSV) {
                Image(systemName: "square.and.arrow.up").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Als CSV exportieren")
            Button(action: onClose) {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
    }

    private func exportCSV() {
        if tab == .day {
            CSVExporter.exportDay(dayCursor, store: store)
        } else {
            CSVExporter.exportMonth(monthCursor, store: store)
        }
    }

    @ViewBuilder
    private var navigationRow: some View {
        HStack {
            Button(action: stepBack) { Image(systemName: "chevron.left") }
                .buttonStyle(.plain)
            Spacer()
            Text(periodLabel).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
            Spacer()
            Button(action: stepForward) { Image(systemName: "chevron.right") }
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    private var periodLabel: String {
        let df = DateFormatter()
        if tab == .day {
            df.dateStyle = .medium
            return df.string(from: dayCursor)
        } else {
            df.dateFormat = "LLLL yyyy"
            df.locale = Locale(identifier: "de_DE")
            return df.string(from: monthCursor)
        }
    }

    private func stepBack() {
        let cal = Calendar.current
        if tab == .day {
            dayCursor = cal.date(byAdding: .day, value: -1, to: dayCursor) ?? dayCursor
            isFollowingToday = cal.isDateInToday(dayCursor)
        } else {
            monthCursor = cal.date(byAdding: .month, value: -1, to: monthCursor) ?? monthCursor
        }
    }

    private func stepForward() {
        let cal = Calendar.current
        if tab == .day {
            dayCursor = cal.date(byAdding: .day, value: 1, to: dayCursor) ?? dayCursor
            isFollowingToday = cal.isDateInToday(dayCursor)
        } else {
            monthCursor = cal.date(byAdding: .month, value: 1, to: monthCursor) ?? monthCursor
        }
    }

    @ViewBuilder
    private func summaryView(for summary: PeriodSummary) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            if summary.groups.isEmpty {
                Text("Keine Einträge in diesem Zeitraum.")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 12))
            }

            ForEach(summary.groups) { group in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(group.customerName)
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Text(TimeFormat.hm(group.total))
                            .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    }
                    ForEach(group.tasks) { t in
                        HStack {
                            Circle()
                                .fill(t.category == .strategic ? Color.purple : Color.blue)
                                .frame(width: 6, height: 6)
                            Text(t.name)
                                .font(.system(size: 12))
                            Spacer()
                            Text(TimeFormat.hm(t.total))
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.leading, 8)
                    }
                }
                Divider()
            }

            VStack(alignment: .leading, spacing: 6) {
                totalsRow(label: "Kunden", value: summary.customerTotal, color: .blue)
                totalsRow(label: store.internLabel, value: summary.internTotal, color: .purple)
                totalsRow(label: "Pause", value: summary.pauseTotal, color: .orange)
                Divider()
                HStack {
                    Text("Gesamt").font(.system(size: 13, weight: .bold))
                    Spacer()
                    Text(TimeFormat.hm(summary.grandTotal))
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                }
            }
        }
    }

    @ViewBuilder
    private func bookingsList(for date: Date) -> some View {
        let sorted = store.entriesForDay(date).sorted { $0.start < $1.start }
        VStack(alignment: .leading, spacing: 8) {
            if sorted.isEmpty {
                Text("Keine Buchungen an diesem Tag.")
                    .foregroundStyle(.secondary)
                    .font(.system(size: 12))
            }
            ForEach(sorted) { entry in
                if editingEntryID == entry.id {
                    bookingEditRow(entry)
                } else {
                    bookingRow(entry)
                }
                Divider()
            }
        }
    }

    private func bookingRow(_ entry: TimeEntry) -> some View {
        let task = store.task(entry.taskID)
        let isPause = entry.kind == .pause
        let color: Color = isPause ? .orange : (task?.category == .strategic ? .purple : .blue)
        let title = isPause ? "Pause" : (task?.name ?? "—")
        let subtitle = store.customerName(for: task?.customerID)

        return HStack(alignment: .top, spacing: 8) {
            Circle().fill(color).frame(width: 7, height: 7).padding(.top, 4)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 12, weight: .medium))
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.secondary)
            }
            Spacer()
            if !isPause {
                Button {
                    editingText = task?.name ?? ""
                    editingEntryID = entry.id
                } label: {
                    Image(systemName: "pencil")
                        .font(.system(size: 10))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Titel dieser Buchung ändern")
            }
            VStack(alignment: .trailing, spacing: 1) {
                Text(timeRange(entry)).font(.system(size: 10, design: .monospaced)).foregroundStyle(.secondary)
                Text(TimeFormat.hm(entry.duration(reference: store.now)))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
            }
        }
    }

    /// Inline rename of a single booking. The time stays untouched — only which task
    /// (title) this booking is filed under changes.
    private func bookingEditRow(_ entry: TimeEntry) -> some View {
        HStack(spacing: 6) {
            TextField("Titel", text: $editingText, onCommit: { commitEdit(entry) })
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))
            Button {
                commitEdit(entry)
            } label: {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            }
            .buttonStyle(.plain)
            .disabled(editingText.trimmingCharacters(in: .whitespaces).isEmpty)
            Button {
                editingEntryID = nil
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
        }
    }

    private func commitEdit(_ entry: TimeEntry) {
        // originID, not id: a booking shown here may be one half of a midnight split.
        store.retitleEntry(entry.originID, to: editingText)
        editingEntryID = nil
    }

    private func timeRange(_ entry: TimeEntry) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        let start = f.string(from: entry.start)
        let end = entry.end.map { f.string(from: $0) } ?? "jetzt"
        return "\(start)–\(end)"
    }

    private func totalsRow(label: String, value: TimeInterval, color: Color) -> some View {
        HStack {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(label).font(.system(size: 12))
            Spacer()
            Text(TimeFormat.hm(value)).font(.system(size: 12, design: .monospaced)).foregroundStyle(.secondary)
        }
    }
}
