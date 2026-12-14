import AppKit
import SwiftUI

/// Shared metrics so the task field and its suggestion rows line up exactly.
enum TaskFieldMetrics {
    static let fontSize: CGFloat = 14
    /// Height of one line of text — the NSTextField is sized exactly to this, so the text
    /// can never sit high in the box or get its descenders clipped.
    static let textHeight: CGFloat = 18
    /// Breathing room the white box adds around the text, drawn in SwiftUI.
    static let verticalInset: CGFloat = 4
    static let horizontalInset: CGFloat = 10
    /// Field and suggestion rows share this height.
    static var rowHeight: CGFloat { textHeight + verticalInset * 2 }
    /// AppKit's own left margin inside a borderless NSTextField, added to the dropdown
    /// rows so the suggestion text lines up with the text in the field.
    static let appKitTextMargin: CGFloat = 2
    static let maxVisibleRows = 8
    static let maxWidth: CGFloat = 420
    static let cornerRadius: CGFloat = 6
}

final class SuggestionModel: ObservableObject {
    @Published var items: [String] = []
    /// -1 means "nothing highlighted" — Enter then submits whatever was typed.
    @Published var selection: Int = -1
    var onPick: (Int) -> Void = { _ in }
}

struct SuggestionListView: View {
    @ObservedObject var model: SuggestionModel

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(model.items.enumerated()), id: \.offset) { index, item in
                row(item, index: index)
            }
        }
        .background(Color.white)
    }

    private func row(_ item: String, index: Int) -> some View {
        let isSelected = index == model.selection
        return Text(item)
            .font(.system(size: TaskFieldMetrics.fontSize))
            .lineLimit(1)
            .truncationMode(.tail)
            .padding(.horizontal, TaskFieldMetrics.horizontalInset + TaskFieldMetrics.appKitTextMargin)
            // Fixed height with centered text: identical spacing above and below.
            .frame(
                maxWidth: .infinity,
                minHeight: TaskFieldMetrics.rowHeight,
                maxHeight: TaskFieldMetrics.rowHeight,
                alignment: .leading
            )
            .background(isSelected ? Color.accentColor : Color.white)
            .foregroundStyle(isSelected ? Color.white : Color.black)
            .contentShape(Rectangle())
            .onTapGesture { model.onPick(index) }
            .onHover { inside in
                if inside { model.selection = index }
            }
    }
}

/// Borderless list shown under the task field. Never becomes key, so typing continues
/// uninterrupted while the suggestions are visible.
final class SuggestionsPanel: NSPanel {
    init(model: SuggestionModel) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 100),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .popUpMenu
        hasShadow = true
        backgroundColor = .clear
        isReleasedWhenClosed = false
        appearance = NSAppearance(named: .aqua)

        let hosting = NSHostingView(rootView: SuggestionListView(model: model))
        hosting.wantsLayer = true
        hosting.layer?.cornerRadius = 6
        hosting.layer?.masksToBounds = true
        hosting.layer?.borderWidth = 1
        hosting.layer?.borderColor = NSColor.separatorColor.cgColor
        contentView = hosting
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}
