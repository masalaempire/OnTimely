import SwiftUI

struct QuickAddView: View {
    @Environment(AppRuntime.self) private var runtime
    let focusRequest: UUID
    @State private var title = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "plus").foregroundStyle(TaskStyle.coral).frame(width: 28)
            TextField("Task name", text: $title)
                .textFieldStyle(.plain).font(TaskStyle.title)
                .focused($focused).onSubmit(capture)
                .accessibilityLabel("New task name")
            Button("Cancel") { runtime.quickAddRequest = nil }.buttonStyle(.plain).font(.system(size: 13))
                .foregroundStyle(TaskStyle.secondary).help("Close (Esc)")
            Button("Add task", action: capture).buttonStyle(PrimaryButtonStyle())
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("Add task (Return)")
        }
        .padding(10)
        .background(TaskStyle.sidebar, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(TaskStyle.coral.opacity(focused ? 0.6 : 0.2)) }
        .onAppear { focused = true }
        .onChange(of: focusRequest) { _, _ in focused = true }
        .onExitCommand { runtime.quickAddRequest = nil }
    }

    private func capture() {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if runtime.perform({ _ = try $0.capture(title: title) }) { title = ""; focused = true }
    }
}
