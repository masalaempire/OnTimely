import AppKit
import Observation
import SwiftUI

/// A nonactivating panel can take keyboard focus without bringing OnTimely's other windows forward.
@MainActor
final class QuickAddPanel: NSPanel, NSTextFieldDelegate {
    private let store: TaskStore
    private let input = NSTextField()
    private let state = QuickAddState()

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(store: TaskStore) {
        self.store = store
        super.init(contentRect: NSRect(x: 0, y: 0, width: 540, height: 68),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Quick Add to Inbox"
        isFloatingPanel = true
        level = .floating
        becomesKeyOnlyIfNeeded = false
        hidesOnDeactivate = false
        isRestorable = false
        isReleasedWhenClosed = false
        isExcludedFromWindowsMenu = true
        collectionBehavior = [.canJoinAllSpaces, .canJoinAllApplications, .fullScreenAuxiliary, .transient, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none

        input.placeholderString = "Add a task to Inbox"
        input.setAccessibilityLabel("Task name for Inbox")
        input.font = .systemFont(ofSize: 19)
        input.textColor = NSColor(TaskStyle.text)
        input.isEditable = true
        input.isSelectable = true
        input.isBezeled = false
        input.isBordered = false
        input.drawsBackground = false
        input.focusRingType = .none
        input.usesSingleLineMode = true
        input.cell?.isScrollable = true
        input.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        input.delegate = self

        let bar = QuickAddBar(input: input, state: state) { [weak self] in self?.submit() }
        let host = NSHostingView(rootView: bar)
        host.sizingOptions = []
        contentView = host
        initialFirstResponder = input
    }

    func present() {
        let pointer = NSEvent.mouseLocation
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(pointer) }) ?? NSScreen.main {
            let bounds = screen.visibleFrame
            let width = min(540, bounds.width - 32)
            let origin = NSPoint(x: (bounds.midX - width / 2).rounded(),
                                 y: (bounds.minY + bounds.height * 0.65 - frame.height / 2).rounded())
            setFrame(NSRect(origin: origin, size: NSSize(width: width, height: frame.height)), display: false)
        }
        contentView?.layoutSubtreeIfNeeded()
        makeKeyAndOrderFront(nil)
        focusInput()
        if input.currentEditor() == nil {
            // The hosting view can finish attaching its AppKit field on the next run loop.
            Task { @MainActor [weak self] in
                guard let self, self.isKeyWindow, self.input.currentEditor() == nil else { return }
                self.focusInput()
            }
        }
    }

    private func focusInput() {
        makeFirstResponder(input)
        // Resume a draft after a click outside the panel without selecting it for replacement.
        if let editor = input.currentEditor() {
            editor.selectedRange = NSRange(location: (editor.string as NSString).length, length: 0)
        }
    }

    override func resignKey() {
        super.resignKey()
        // Let an explicit dismissal finish before handling clicks outside the panel.
        Task { @MainActor [weak self] in
            guard let self, self.isVisible, !self.isKeyWindow else { return }
            self.orderOut(nil)
        }
    }

    func controlTextDidChange(_ notification: Notification) {
        state.canSubmit = !taskName.isEmpty
        state.saveError = nil
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        // Let the input method finish composing characters before treating Return as a save.
        guard !textView.hasMarkedText() else { return false }
        switch commandSelector {
        case #selector(NSResponder.insertNewline(_:)):
            submit()
        case #selector(NSResponder.cancelOperation(_:)):
            dismissAndClear()
        default:
            return false
        }
        return true
    }

    override func cancelOperation(_ sender: Any?) { dismissAndClear() }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // While another app owns the menu bar, route editing commands to our field editor.
        let modifiers = event.modifierFlags.intersection([.command, .option, .shift, .control])
        guard !NSApp.isActive, modifiers == .command, let editor = input.currentEditor() else {
            return super.performKeyEquivalent(with: event)
        }
        switch event.charactersIgnoringModifiers?.lowercased() {
        case "a": editor.selectAll(nil)
        case "x": editor.cut(nil)
        case "c": editor.copy(nil)
        case "v": editor.paste(nil)
        default: return super.performKeyEquivalent(with: event)
        }
        return true
    }

    private var taskName: String {
        (input.currentEditor()?.string ?? input.stringValue).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func submit() {
        let title = taskName
        guard isVisible, !title.isEmpty else { return }
        do {
            // Inbox items don't schedule reminders. Save directly through the shared main context.
            try store.capture(title: title)
            dismissAndClear()
        } catch {
            state.saveError = error.localizedDescription
            makeFirstResponder(input)
        }
    }

    private func dismissAndClear() {
        _ = input.abortEditing()
        input.stringValue = ""
        state.canSubmit = false
        state.saveError = nil
        orderOut(nil)
    }
}

@MainActor @Observable
private final class QuickAddState {
    var canSubmit = false
    var saveError: String?
}

private struct QuickAddBar: View {
    let input: NSTextField
    let state: QuickAddState
    let submit: () -> Void

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "tray")
                .font(.system(size: 19, weight: .medium)).foregroundStyle(TaskStyle.blue)
                .frame(width: 36, height: 36)
                .background(TaskStyle.blue.opacity(0.1), in: RoundedRectangle(cornerRadius: 11))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                QuickAddInput(field: input).frame(minWidth: 0, maxWidth: .infinity).frame(height: 25)
                if let error = state.saveError {
                    Text("Couldn’t save to Inbox. Try again.")
                        .font(TaskStyle.metadata).foregroundStyle(TaskStyle.urgent).help(error)
                        .accessibilityHint(error)
                }
            }
            Button(action: submit) {
                HStack(spacing: 7) {
                    Text("Add")
                    Image(systemName: "return").font(.system(size: 12, weight: .semibold))
                }
            }
            .buttonStyle(PrimaryButtonStyle()).disabled(!state.canSubmit)
            .accessibilityLabel("Add to Inbox").help("Add to Inbox (Return)")
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(TaskStyle.content, in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(TaskStyle.separator) }
    }
}

/// Keep a single AppKit field so the panel can focus it synchronously on every invocation.
private struct QuickAddInput: NSViewRepresentable {
    let field: NSTextField

    func makeNSView(context: Context) -> NSTextField { field }
    func updateNSView(_ nsView: NSTextField, context: Context) {}
}
