import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = TimeTrackerStore()

    private var miniPanel: FloatingPanel!
    private var bubblePanel: FloatingPanel!
    private var overviewPanel: FloatingPanel!
    private var overviewVisible = false
    private var isCollapsed = false

    private var statusItem: NSStatusItem!
    private var toggleMenuItem: NSMenuItem?
    private var statusClock: Timer?

    private let miniWidth: CGFloat = 320
    private let miniHeight: CGFloat = 76

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory) // no Dock icon, no menu bar

        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        let miniOrigin = NSPoint(
            x: screenFrame.maxX - miniWidth - 24,
            y: screenFrame.maxY - miniHeight - 24
        )
        miniPanel = FloatingPanel(contentRect: NSRect(origin: miniOrigin, size: NSSize(width: miniWidth, height: miniHeight)))
        miniPanel.contentView = NSHostingView(rootView: MiniWidgetView(
            store: store,
            onToggleOverview: { [weak self] in self?.toggleOverview() },
            onMinimize: { [weak self] in self?.collapse() },
            onQuit: { NSApp.terminate(nil) },
            onSizeChange: { [weak self] size in self?.resizeMiniPanel(to: size) }
        ))
        miniPanel.orderFrontRegardless()

        let bubbleSize = CollapsedWidgetView.windowSize
        bubblePanel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: bubbleSize, height: bubbleSize))
        bubblePanel.hasShadow = false          // the SwiftUI circle draws its own round shadow
        bubblePanel.isMovableByWindowBackground = false // dragging is handled in BubbleContainerView
        let bubbleView = BubbleContainerView(store: store)
        bubbleView.onClick = { [weak self] in self?.expand() }
        bubbleView.onQuit = { NSApp.terminate(nil) }
        bubblePanel.contentView = bubbleView

        overviewPanel = FloatingPanel(contentRect: NSRect(x: 0, y: 0, width: 340, height: 440))
        overviewPanel.contentView = NSHostingView(rootView: OverviewView(
            store: store,
            onClose: { [weak self] in self?.toggleOverview() }
        ))

        setupStatusItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.finishForQuit()
    }

    // MARK: - Collapse / expand

    private func collapse() {
        guard !isCollapsed else { return }
        isCollapsed = true
        if overviewVisible {
            overviewPanel.orderOut(nil)
            overviewVisible = false
        }
        // Keep the top-right corner in place so the button appears where the widget was.
        let anchor = NSPoint(x: miniPanel.frame.maxX, y: miniPanel.frame.maxY)
        let size = CollapsedWidgetView.windowSize
        bubblePanel.setFrameOrigin(NSPoint(x: anchor.x - size, y: anchor.y - size))
        miniPanel.orderOut(nil)
        bubblePanel.orderFrontRegardless()
        updateToggleMenuTitle()
    }

    private func expand() {
        guard isCollapsed else { return }
        isCollapsed = false
        let anchor = NSPoint(x: bubblePanel.frame.maxX, y: bubblePanel.frame.maxY)
        miniPanel.setFrameOrigin(NSPoint(x: anchor.x - miniPanel.frame.width, y: anchor.y - miniPanel.frame.height))
        bubblePanel.orderOut(nil)
        miniPanel.orderFrontRegardless()
        updateToggleMenuTitle()
    }

    // MARK: - Status bar

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        if let button = statusItem.button {
            button.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
            button.image = NSImage(systemSymbolName: "timer", accessibilityDescription: "TimeTracker")
            button.imagePosition = .imageLeading
        }
        updateStatusItemTitle()

        let menu = NSMenu()
        let toggle = NSMenuItem(title: "Fenster minimieren", action: #selector(toggleCollapseAction), keyEquivalent: "")
        toggle.target = self
        menu.addItem(toggle)
        toggleMenuItem = toggle
        menu.addItem(.separator())
        let openOverview = NSMenuItem(title: "Übersicht öffnen", action: #selector(openOverviewAction), keyEquivalent: "")
        openOverview.target = self
        menu.addItem(openOverview)
        menu.addItem(.separator())
        let about = NSMenuItem(title: "Über TimeTracker", action: #selector(showAboutAction), keyEquivalent: "")
        about.target = self
        menu.addItem(about)
        menu.addItem(.separator())
        let quit = NSMenuItem(title: "Beenden", action: #selector(quitAction), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu

        statusClock = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.updateStatusItemTitle()
        }
    }

    private func updateStatusItemTitle() {
        if store.currentEntry != nil {
            statusItem.button?.title = " " + TimeFormat.hm(store.currentSessionElapsed) + (store.isPaused ? " (Pause)" : "")
        } else {
            statusItem.button?.title = " --:--"
        }
    }

    private func updateToggleMenuTitle() {
        toggleMenuItem?.title = isCollapsed ? "Fenster anzeigen" : "Fenster minimieren"
    }

    @objc private func toggleCollapseAction() {
        if isCollapsed { expand() } else { collapse() }
    }

    @objc private func openOverviewAction() {
        if isCollapsed { expand() }
        if !overviewVisible { toggleOverview() }
    }

    @objc private func showAboutAction() {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.icon = NSImage(systemSymbolName: "timer", accessibilityDescription: nil)
        alert.messageText = "TimeTracker \(AboutView.version)"
        alert.informativeText = "\(AboutView.author)\n\(AboutView.website)"
        alert.addButton(withTitle: "OK")
        alert.addButton(withTitle: "Website öffnen")
        alert.window.level = .modalPanel
        if alert.runModal() == .alertSecondButtonReturn,
           let url = URL(string: "https://\(AboutView.website)") {
            NSWorkspace.shared.open(url)
        }
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    // MARK: - Panel layout

    /// Grows/shrinks the mini panel to fit its SwiftUI content, keeping the top-right corner fixed.
    private func resizeMiniPanel(to size: CGSize) {
        // Deferred: this arrives from a SwiftUI layout pass, and resizing the window
        // synchronously re-enters that pass.
        DispatchQueue.main.async { [weak self] in
            guard let self, let panel = self.miniPanel, !self.isCollapsed else { return }
            let current = panel.frame
            let newHeight = ceil(size.height)
            guard abs(newHeight - current.height) > 0.5 else { return }
            let newOrigin = NSPoint(x: current.maxX - current.width, y: current.maxY - newHeight)
            panel.setFrame(NSRect(origin: newOrigin, size: NSSize(width: current.width, height: newHeight)), display: true)
        }
    }

    private func toggleOverview() {
        if isCollapsed { expand() }
        overviewVisible.toggle()
        if overviewVisible {
            let miniFrame = miniPanel.frame
            let origin = NSPoint(
                x: miniFrame.minX,
                y: miniFrame.minY - overviewPanel.frame.height - 8
            )
            overviewPanel.setFrameOrigin(origin)
            overviewPanel.orderFrontRegardless()
        } else {
            overviewPanel.orderOut(nil)
        }
    }
}
