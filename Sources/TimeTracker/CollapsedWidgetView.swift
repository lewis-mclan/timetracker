import AppKit
import SwiftUI

/// Purely visual — all mouse handling lives in `BubbleContainerView` so dragging can use
/// screen coordinates instead of SwiftUI's view-relative translation.
struct CollapsedWidgetView: View {
    @ObservedObject var store: TimeTrackerStore

    static let diameter: CGFloat = 52
    /// Extra room around the circle so its shadow is not clipped by the window edge.
    static let padding: CGFloat = 7
    static var windowSize: CGFloat { diameter + padding * 2 }

    var body: some View {
        ZStack {
            Circle().fill(.regularMaterial)
            Circle().stroke(ringColor, lineWidth: 3)
            VStack(spacing: 1) {
                Image(systemName: iconName)
                    .font(.system(size: 12))
                Text(TimeFormat.hm(store.currentSessionElapsed))
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
            }
            .foregroundStyle(.primary)
        }
        .frame(width: Self.diameter, height: Self.diameter)
        .clipShape(Circle())
        .shadow(color: .black.opacity(0.3), radius: 5, y: 2)
        .padding(Self.padding)
    }

    private var ringColor: Color {
        store.isPaused ? .orange : (store.isRunning ? .green : .gray)
    }

    private var iconName: String {
        if store.isPaused { return "cup.and.saucer.fill" }
        return store.isRunning ? "play.fill" : "clock"
    }
}

/// Hosts the round button and handles click / drag / right-click itself.
///
/// Dragging is driven by `NSEvent.mouseLocation` (screen space). Using SwiftUI's
/// `DragGesture.translation` moves the window out from under the cursor, which makes each
/// subsequent translation smaller — the "only half comes along and it stutters" effect.
final class BubbleContainerView: NSView {
    var onClick: () -> Void = {}
    var onQuit: () -> Void = {}

    private var dragStartMouse: NSPoint = .zero
    private var dragStartOrigin: NSPoint = .zero
    private var didDrag = false

    init(store: TimeTrackerStore) {
        super.init(frame: NSRect(x: 0, y: 0, width: CollapsedWidgetView.windowSize, height: CollapsedWidgetView.windowSize))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor

        let hosting = NSHostingView(rootView: CollapsedWidgetView(store: store))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: trailingAnchor),
            hosting.topAnchor.constraint(equalTo: topAnchor),
            hosting.bottomAnchor.constraint(equalTo: bottomAnchor)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// Only the circle itself is clickable; the transparent corners are not part of the button.
    override func hitTest(_ point: NSPoint) -> NSView? {
        let center = NSPoint(x: bounds.midX, y: bounds.midY)
        let radius = CollapsedWidgetView.diameter / 2
        let dx = point.x - center.x
        let dy = point.y - center.y
        return (dx * dx + dy * dy) <= radius * radius ? self : nil
    }

    override func mouseDown(with event: NSEvent) {
        guard let window else { return }
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = window.frame.origin
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let current = NSEvent.mouseLocation
        let dx = current.x - dragStartMouse.x
        let dy = current.y - dragStartMouse.y
        if abs(dx) > 3 || abs(dy) > 3 { didDrag = true }
        window.setFrameOrigin(NSPoint(x: dragStartOrigin.x + dx, y: dragStartOrigin.y + dy))
    }

    override func mouseUp(with event: NSEvent) {
        if !didDrag { onClick() }
    }

    override func rightMouseDown(with event: NSEvent) {
        let menu = NSMenu()
        menu.addItem(NSMenuItem(title: "Fenster anzeigen", action: #selector(expandAction), keyEquivalent: ""))
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Beenden", action: #selector(quitAction), keyEquivalent: ""))
        menu.items.forEach { $0.target = self }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }

    @objc private func expandAction() { onClick() }
    @objc private func quitAction() { onQuit() }
}
