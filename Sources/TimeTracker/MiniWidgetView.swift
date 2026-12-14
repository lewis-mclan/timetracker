import SwiftUI

private struct SizeKey: PreferenceKey {
    static var defaultValue: CGSize = .zero
    static func reduce(value: inout CGSize, nextValue: () -> CGSize) {
        value = nextValue()
    }
}

struct MiniWidgetView: View {
    @ObservedObject var store: TimeTrackerStore
    var onToggleOverview: () -> Void
    var onMinimize: () -> Void
    var onQuit: () -> Void
    var onSizeChange: (CGSize) -> Void = { _ in }

    @State private var taskFieldText: String = ""
    @State private var showCustomerMenu = false
    @State private var pendingCategory: TaskCategory = .operational

    var body: some View {
        VStack(spacing: 6) {
            customerMenu

            HStack(spacing: 6) {
                taskField
                categoryToggle
            }

            // Fixed-height area: normal stats, or the pause indicator — never changes the panel size.
            ZStack {
                HStack {
                    Text("Task heute: \(TimeFormat.hm(store.currentTaskTotalToday))")
                    Spacer()
                    Text("Pause heute: \(TimeFormat.hm(store.pauseTotalToday))")
                }
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .opacity(store.isPaused ? 0 : 1)

                HStack(spacing: 6) {
                    Image(systemName: "cup.and.saucer.fill")
                        .font(.system(size: 14))
                    Text("PAUSE")
                        .font(.system(size: 13, weight: .heavy))
                        .tracking(2)
                }
                .foregroundStyle(.orange)
                .opacity(store.isPaused ? 1 : 0)
            }
            .frame(height: 18)

            HStack(spacing: 10) {
                statusDot
                Text(TimeFormat.hms(store.currentSessionElapsed))
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .frame(minWidth: 64, alignment: .leading)

                Spacer(minLength: 4)

                controlButton(icon: "play.fill", enabled: canStart) { store.start() }
                controlButton(icon: store.isPaused ? "play.circle.fill" : "pause.fill", enabled: store.currentEntry != nil) {
                    store.togglePause()
                }
                controlButton(icon: "stop.fill", enabled: store.currentEntry != nil) { store.stop() }

                Button(action: onToggleOverview) {
                    Image(systemName: "chevron.down.circle")
                        .font(.system(size: 16))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .frame(width: 320)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.25), radius: 10, y: 3)
        )
        .overlay(alignment: .topTrailing) {
            Button(action: onMinimize) {
                Image(systemName: "minus.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .padding(7)
            .help("Zu rundem Button minimieren")
        }
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: SizeKey.self, value: geo.size)
            }
        )
        .onPreferenceChange(SizeKey.self) { onSizeChange($0) }
        .contextMenu {
            Button("Übersicht öffnen", action: onToggleOverview)
            Button("Minimieren", action: onMinimize)
            Divider()
            Button("Beenden", action: onQuit)
        }
        .onAppear {
            taskFieldText = store.selectedTask?.name ?? ""
            pendingCategory = store.selectedTask?.category ?? .operational
        }
        .onChange(of: store.selectedTaskID) { _ in
            taskFieldText = store.selectedTask?.name ?? ""
            pendingCategory = store.selectedTask?.category ?? .operational
        }
    }

    private var categoryToggle: some View {
        Button {
            pendingCategory = pendingCategory == .strategic ? .operational : .strategic
            if let taskID = store.selectedTaskID {
                store.setCategory(pendingCategory, for: taskID)
            }
        } label: {
            Text(pendingCategory == .strategic ? "S" : "O")
                .font(.system(size: 10, weight: .bold))
                .frame(width: 20, height: 20)
                .background(Circle().fill(pendingCategory == .strategic ? Color.purple : Color.blue))
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
        .help(pendingCategory == .strategic ? "Strategisch (klicken für Operativ)" : "Operativ (klicken für Strategisch)")
    }

    private var canStart: Bool {
        store.currentEntry == nil && store.selectedTaskID != nil
    }

    private var statusDot: some View {
        Circle()
            .fill(store.isPaused ? Color.orange : (store.isRunning ? Color.green : Color.gray))
            .frame(width: 9, height: 9)
    }

    private func controlButton(icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 15))
                .frame(width: 22, height: 22)
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.3)
        .disabled(!enabled)
    }

    private var customerMenu: some View {
        Menu {
            Button(store.internLabel) { store.selectCustomer(existingID: nil) }
            if !store.customers.isEmpty { Divider() }
            ForEach(sortedCustomers) { c in
                Button(c.name) { store.selectCustomer(existingID: c.id) }
            }
            Divider()
            Button("Neuer Kunde…") { showCustomerMenu = true }
            if !store.customers.isEmpty {
                Menu("Kunde löschen…") {
                    ForEach(sortedCustomers) { c in
                        Button(c.name) { confirmDelete(c) }
                    }
                }
            }
        } label: {
            // The chevron sits directly after the name rather than at the row's trailing
            // edge, where it previously collided with the minimise button.
            HStack(spacing: 4) {
                Text(store.selectedCustomerDisplayName)
                    .font(.system(size: 12, weight: .semibold))
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.primary.opacity(0.06)))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        // Keep clear of the minimise button in the corner.
        .padding(.trailing, 20)
        .popover(isPresented: $showCustomerMenu) {
            NewCustomerPopover { name in
                store.selectOrCreateCustomer(named: name)
                showCustomerMenu = false
            }
        }
    }

    private var sortedCustomers: [Customer] {
        store.customers.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func confirmDelete(_ customer: Customer) {
        let impact = store.deletionImpact(customerID: customer.id)
        let detail = impact.entries == 0
            ? "Für diesen Kunden sind noch keine Zeiten erfasst."
            : "Dabei werden \(impact.tasks) Task(s) und \(impact.entries) Zeitbuchung(en) unwiderruflich gelöscht."
        let confirmed = Alerts.confirmDestructive(
            title: "Kunde „\(customer.name)“ löschen?",
            message: detail,
            confirmTitle: "Löschen"
        )
        if confirmed {
            store.deleteCustomer(customer.id)
        }
    }

    /// The 8 most recently used tasks across *all* customers — deliberately unfiltered,
    /// so this button always offers the same quick-switch list.
    private var recentTasks: [TaskItem] {
        Array(store.allTasksByRecency().prefix(8))
    }

    private var taskField: some View {
        HStack(spacing: 4) {
            AutocompleteTextField(
                text: $taskFieldText,
                placeholder: "Task…",
                suggestions: { store.taskNamesByRecency() },
                currentValue: { store.selectedTask?.name ?? "" },
                onSubmit: { submitted in store.startTask(named: submitted, category: pendingCategory) }
            )
            .frame(height: TaskFieldMetrics.textHeight)
            .padding(.horizontal, TaskFieldMetrics.horizontalInset)
            .padding(.vertical, TaskFieldMetrics.verticalInset)
            .background(
                RoundedRectangle(cornerRadius: TaskFieldMetrics.cornerRadius, style: .continuous)
                    .fill(Color.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: TaskFieldMetrics.cornerRadius, style: .continuous)
                    .stroke(Color.black.opacity(0.18), lineWidth: 1)
            )

            Menu {
                ForEach(recentTasks) { t in
                    Button("\(t.name) · \(store.customerName(for: t.customerID))") {
                        taskFieldText = t.name
                        store.selectExistingTask(t)
                    }
                }
                if recentTasks.isEmpty {
                    Text("Noch keine Tasks")
                }
            } label: {
                Image(systemName: "clock.arrow.circlepath")
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.06)))
            }
            .menuStyle(.borderlessButton)
            .frame(width: 24)
            .help("Letzte 8 Tasks (alle Kunden)")
        }
    }
}

private struct NewCustomerPopover: View {
    @State private var name = ""
    var onCreate: (String) -> Void

    var body: some View {
        VStack(spacing: 8) {
            Text("Neuer Kunde").font(.headline)
            TextField("Name", text: $name, onCommit: { onCreate(name) })
                .textFieldStyle(.roundedBorder)
                .frame(width: 180)
            Button("Anlegen & auswählen") { onCreate(name) }
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .padding()
    }
}
