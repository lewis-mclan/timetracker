import AppKit

enum Alerts {
    /// Shows a destructive confirmation in front of everything else. The app is an
    /// accessory (no Dock icon), so it has to activate itself or the sheet hides behind
    /// whatever the user is looking at.
    @discardableResult
    static func confirmDestructive(title: String, message: String, confirmTitle: String) -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = title
        alert.informativeText = message
        let deleteButton = alert.addButton(withTitle: confirmTitle)
        deleteButton.hasDestructiveAction = true
        alert.addButton(withTitle: "Abbrechen")
        alert.window.level = .modalPanel
        return alert.runModal() == .alertFirstButtonReturn
    }
}
