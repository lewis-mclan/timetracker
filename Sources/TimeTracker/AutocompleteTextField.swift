import AppKit
import SwiftUI

/// Task input with a custom suggestion dropdown.
///
/// The native NSTextField completion popup cannot be styled (width, font, row height are
/// all fixed by AppKit) and it swallows the first Return to accept a completion, so the
/// list is drawn by `SuggestionsPanel` instead.
struct AutocompleteTextField: NSViewRepresentable {
    @Binding var text: String
    var placeholder: String
    /// Candidate strings, best match first.
    var suggestions: () -> [String]
    /// Text to restore when the user presses Escape — the task that is actually active.
    var currentValue: () -> String
    /// Called with the final text — passed explicitly because SwiftUI state written during
    /// this call stack is not readable again until the next update.
    var onSubmit: (String) -> Void

    func makeNSView(context: Context) -> NSTextField {
        // The visible white box, its rounded border and all padding are drawn in SwiftUI.
        // The field itself is transparent and exactly one line tall, so AppKit has no room
        // to misplace the text — earlier attempts to centre it inside a taller cell left
        // the text stuck to the top edge.
        let field = NSTextField()
        field.placeholderString = placeholder
        field.delegate = context.coordinator
        field.font = .systemFont(ofSize: TaskFieldMetrics.fontSize)
        field.isBezeled = false
        field.isBordered = false
        field.drawsBackground = false
        field.textColor = .black
        field.focusRingType = .none
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.cell?.sendsActionOnEndEditing = false
        // Pin to the light appearance so the caret and selection stay legible on white.
        field.appearance = NSAppearance(named: .aqua)
        field.setContentHuggingPriority(.defaultLow, for: .horizontal)

        context.coordinator.field = field
        context.coordinator.lastPushedText = text
        field.stringValue = text
        return field
    }

    func updateNSView(_ field: NSTextField, context: Context) {
        context.coordinator.parent = self
        guard text != context.coordinator.lastPushedText else { return }
        // The value changed somewhere else (e.g. a task picked from the recents menu).
        // Push it in even while the field has focus, otherwise selecting a task would
        // leave the old text sitting in the box.
        context.coordinator.lastPushedText = text
        field.stringValue = text
        if let editor = field.currentEditor() {
            editor.selectedRange = NSRange(location: text.count, length: 0)
        }
        context.coordinator.hideSuggestions()
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: AutocompleteTextField
        weak var field: NSTextField?
        /// Last value this coordinator wrote into the binding or the field, used to tell
        /// self-inflicted changes apart from external ones.
        var lastPushedText: String = ""

        private let model = SuggestionModel()
        private lazy var panel: SuggestionsPanel = {
            let p = SuggestionsPanel(model: model)
            model.onPick = { [weak self] index in self?.pick(index) }
            return p
        }()

        init(_ parent: AutocompleteTextField) {
            self.parent = parent
        }

        // MARK: - Editing

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            let value = field.stringValue
            lastPushedText = value
            parent.text = value
            refreshSuggestions(for: value)
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            hideSuggestions()
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
            switch commandSelector {
            case #selector(NSResponder.moveDown(_:)):
                if !panel.isVisible {
                    refreshSuggestions(for: textView.string, forceShow: true)
                    if !model.items.isEmpty { model.selection = 0 }
                } else if !model.items.isEmpty {
                    model.selection = min(model.selection + 1, model.items.count - 1)
                }
                return true

            case #selector(NSResponder.moveUp(_:)):
                if panel.isVisible {
                    model.selection = max(model.selection - 1, -1)
                }
                return true

            case #selector(NSResponder.insertNewline(_:)):
                // A highlighted suggestion starts that task right away — no second Return.
                if panel.isVisible, model.items.indices.contains(model.selection) {
                    pick(model.selection)
                } else {
                    let value = textView.string
                    hideSuggestions()
                    commit(value)
                }
                return true

            case #selector(NSResponder.insertTab(_:)):
                // Tab fills the field without starting anything.
                if panel.isVisible, model.items.indices.contains(model.selection) {
                    setFieldText(model.items[model.selection])
                    hideSuggestions()
                    return true
                }
                return false

            case #selector(NSResponder.cancelOperation(_:)):
                // Escape discards whatever was typed and shows the task that is running.
                hideSuggestions()
                setFieldText(parent.currentValue())
                return true

            default:
                return false
            }
        }

        private func pick(_ index: Int) {
            guard model.items.indices.contains(index) else { return }
            let value = model.items[index]
            setFieldText(value)
            hideSuggestions()
            commit(value)
        }

        private func setFieldText(_ value: String) {
            lastPushedText = value
            field?.stringValue = value
            parent.text = value
            if let editor = field?.currentEditor() {
                editor.selectedRange = NSRange(location: value.count, length: 0)
            }
        }

        private func commit(_ value: String) {
            parent.onSubmit(value)
        }

        // MARK: - Suggestion list

        private func refreshSuggestions(for query: String, forceShow: Bool = false) {
            let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
            let all = parent.suggestions()
            let matches: [String]
            if trimmed.isEmpty {
                matches = forceShow ? Array(all.prefix(TaskFieldMetrics.maxVisibleRows)) : []
            } else {
                let prefix = all.filter { $0.hasCaseInsensitivePrefix(trimmed) }
                let contains = all.filter { !$0.hasCaseInsensitivePrefix(trimmed) && $0.localizedCaseInsensitiveContains(trimmed) }
                // An exact match adds nothing — the field already says it.
                matches = (prefix + contains)
                    .filter { $0.caseInsensitiveCompare(trimmed) != .orderedSame }
                    .prefix(TaskFieldMetrics.maxVisibleRows)
                    .map { $0 }
            }

            model.items = matches
            model.selection = -1
            if matches.isEmpty {
                hideSuggestions()
            } else {
                showSuggestions()
            }
        }

        private func showSuggestions() {
            guard let field, let host = field.window else { return }
            // The field is the inner text area; the white box around it is SwiftUI padding,
            // so grow the rect by those insets to align the list with what the user sees.
            let fieldOnScreen = host
                .convertToScreen(field.convert(field.bounds, to: nil))
                .insetBy(dx: -TaskFieldMetrics.horizontalInset, dy: -TaskFieldMetrics.verticalInset)
            let height = CGFloat(model.items.count) * TaskFieldMetrics.rowHeight
            let width = max(fieldOnScreen.width, contentWidth())

            var originY = fieldOnScreen.minY - height - 3
            if let screen = host.screen, originY < screen.visibleFrame.minY {
                originY = fieldOnScreen.maxY + 3 // no room below: flip above the field
            }
            panel.setFrame(NSRect(x: fieldOnScreen.minX, y: originY, width: width, height: height), display: true)

            if panel.parent == nil {
                host.addChildWindow(panel, ordered: .above)
            }
            panel.orderFront(nil)
        }

        func hideSuggestions() {
            guard panel.isVisible else { return }
            model.selection = -1
            panel.parent?.removeChildWindow(panel)
            panel.orderOut(nil)
        }

        /// Width needed for the longest suggestion, so the list is never narrower than the
        /// field and never clips a name it could show.
        private func contentWidth() -> CGFloat {
            let font = NSFont.systemFont(ofSize: TaskFieldMetrics.fontSize)
            let widest = model.items
                .map { ($0 as NSString).size(withAttributes: [.font: font]).width }
                .max() ?? 0
            return min(widest + TaskFieldMetrics.horizontalInset * 2 + 10, TaskFieldMetrics.maxWidth)
        }
    }
}

private extension String {
    func hasCaseInsensitivePrefix(_ prefix: String) -> Bool {
        range(of: prefix, options: [.caseInsensitive, .anchored]) != nil
    }
}
