import SwiftUI

struct InboxView: View {
    @Environment(AppRuntime.self) private var runtime
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let tasks: [TaskItem]
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void

    var body: some View {
        ScrollViewReader { proxy in
            TaskPage(title: "Inbox") {
                if let error = runtime.quickAdd?.shortcutError {
                    HStack(spacing: 12) {
                        Label("Quick Add shortcut unavailable", systemImage: "keyboard")
                            .help(error)
                        Spacer(minLength: 8)
                        SettingsLink { Text("Change shortcut") }.buttonStyle(.link)
                    }
                    .font(TaskStyle.metadata).foregroundStyle(TaskStyle.secondary)
                }
                LazyVStack(spacing: 3) {
                    ForEach(tasks) { task in
                        InboxTaskRow(task: task, onPlan: onPlan, onRename: onRename)
                            .transition(.opacity)
                    }
                    Group {
                        if let request = runtime.quickAddRequest {
                            QuickAddView(focusRequest: request)
                                .padding(.top, 8)
                                .transition(reduceMotion ? .identity : .opacity.combined(with: .offset(y: -5)))
                        } else if tasks.isEmpty {
                            TaskEmptyState(illustration: .airplane, title: "Inbox is clear", actionTitle: "Add task") {
                                runtime.focusQuickAdd()
                            }
                        } else {
                            Button { runtime.focusQuickAdd() } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "plus").frame(width: 28)
                                    Text("Add task")
                                    Spacer()
                                    Text("⌘N").font(TaskStyle.metadata).foregroundStyle(TaskStyle.secondary)
                                }
                                .font(.system(size: 14, weight: .medium))
                                .padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).foregroundStyle(TaskStyle.coral)
                            .accessibilityLabel("Add task")
                        }
                    }
                    .id("inbox-composer")
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.18), value: runtime.quickAddRequest != nil)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: tasks.map(\.id))
            }
            .task(id: runtime.quickAddRequest) {
                guard runtime.quickAddRequest != nil else { return }
                await Task.yield()
                if !Task.isCancelled { proxy.scrollTo("inbox-composer", anchor: .bottom) }
            }
            .onChange(of: tasks.count) { _, _ in
                if runtime.quickAddRequest != nil { proxy.scrollTo("inbox-composer", anchor: .bottom) }
            }
        }
    }
}

private struct InboxTaskRow: View {
    let task: TaskItem
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void
    @State private var confirmingDelete = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            CompletionButton(task: task)
            VStack(alignment: .leading, spacing: 4) {
                Text(task.title).font(TaskStyle.title).lineLimit(2).textSelection(.enabled)
                if task.calendarIsCancelled {
                    Text("Cancelled in ManageBac").font(TaskStyle.metadata).foregroundStyle(TaskStyle.secondary)
                }
            }
            Spacer(minLength: 12)
            RowEditButton(label: "Rename \(task.title)") { onRename(task) }
            Button("Plan") { onPlan(task) }.buttonStyle(TaskActionStyle())
                .accessibilityLabel("Plan \(task.title)")
            TaskOverflowMenu(title: task.title) { actions }
        }
        .taskRowSurface()
        .contextMenu {
            Button("Plan") { onPlan(task) }
            actions
        }
        .confirmTaskDeletion(task, isPresented: $confirmingDelete)
    }

    @ViewBuilder private var actions: some View {
        Button("Rename") { onRename(task) }
        Divider()
        Button("Delete", role: .destructive) { confirmingDelete = true }
    }
}
