import AppKit
import SwiftUI
import SwiftData

private struct NoteDraft: Equatable {
    var title: String
    var content: RichNoteContent
}

struct NoteEditorView: View {
    @Environment(AppRuntime.self) private var runtime
    let note: NoteItem
    let onDelete: (NoteItem) -> Void
    @State private var draft: NoteDraft
    @StateObject private var formatting = NoteFormattingController()
    @State private var saveError: String?
    @FocusState private var titleFocused: Bool

    init(note: NoteItem, onDelete: @escaping (NoteItem) -> Void) {
        self.note = note
        self.onDelete = onDelete
        _draft = State(initialValue: NoteDraft(title: note.title,
                                              content: RichNoteContent(markdown: note.markdown, richTextData: note.richTextData)))
    }

    private var hasChanges: Bool {
        draft.title != note.title || draft.content.markdown != note.markdown || draft.content.richTextData != note.richTextData
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TextField("Untitled note", text: $draft.title)
                    .textFieldStyle(.plain).font(.system(size: 24, weight: .semibold, design: .rounded))
                    .padding(.leading, 5)
                    .focused($titleFocused).accessibilityLabel("Note title")
                if hasChanges || saveError != nil {
                    Button(saveError == nil ? "Save" : "Retry") { save() }
                        .buttonStyle(.link).font(TaskStyle.metadata)
                        .keyboardShortcut("s").help("Save now (⌘S)")
                } else {
                    Image(systemName: "checkmark").font(.system(size: 12, weight: .medium))
                        .foregroundStyle(TaskStyle.sage).frame(width: 24)
                        .accessibilityLabel("Saved").help("Saved on this Mac")
                }
                TaskOverflowMenu(title: note.displayTitle) {
                    Button("Delete note", role: .destructive) { onDelete(note) }
                }
            }
            if let saveError {
                Text(saveError).font(TaskStyle.metadata).foregroundStyle(TaskStyle.urgent)
                    .fixedSize(horizontal: false, vertical: true)
            }
            RichNoteEditor(content: $draft.content, formatting: formatting)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            NoteFormattingToolbar(formatting: formatting)
        }
        .onAppear { titleFocused = note.title.isEmpty && draft.content.markdown.isEmpty }
        .task(id: draft) {
            guard hasChanges else { saveError = nil; return }
            do { try await Task.sleep(for: .milliseconds(400)) }
            catch { return }
            guard !Task.isCancelled else { return }
            save()
        }
        // Flush the local draft when leaving Notes, switching notes, closing a window, or quitting.
        .onDisappear { save(reportGlobally: true) }
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in
            save(reportGlobally: true)
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
            save(reportGlobally: true)
        }
    }

    private func save(reportGlobally: Bool = false) {
        guard note.modelContext != nil, hasChanges, let store = runtime.noteStore else { return }
        do {
            try store.update(note, title: draft.title, markdown: draft.content.markdown,
                             richTextData: draft.content.richTextData)
            saveError = nil
        } catch {
            let message = "Your edits couldn’t be saved. \(error.localizedDescription)"
            saveError = message
            if reportGlobally { runtime.errorMessage = message }
        }
    }
}
