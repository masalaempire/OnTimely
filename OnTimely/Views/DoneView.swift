import SwiftUI

struct DoneView: View {
    @Environment(AppRuntime.self) private var runtime
    let tasks: [TaskItem]
    let onRename: (TaskItem) -> Void

    var body: some View {
        TaskPage(title: "Done") {
            if tasks.isEmpty {
                TaskEmptyState(illustration: .finished, title: "No completed tasks yet",
                               actionTitle: "Go to Inbox") { runtime.section = .inbox }
            } else {
                LazyVStack(spacing: 3) {
                    ForEach(tasks.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }) { task in
                        DoneTaskRow(task: task, onRename: onRename)
                    }
                }
            }
        }
    }
}

struct DoneTaskRow: View {
    @Environment(AppRuntime.self) private var runtime
    let task: TaskItem
    let onRename: (TaskItem) -> Void
    var compact = false
    @State private var detailsExpanded = false
    @State private var confirmingDelete = false

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: compact ? 15 : 18))
                .foregroundStyle(TaskStyle.sage).frame(width: 28, height: 28)
                .accessibilityLabel("Completed")
            VStack(alignment: .leading, spacing: 5) {
                Text(task.title).font(compact ? .system(size: 14) : TaskStyle.title)
                    .foregroundStyle(compact ? TaskStyle.secondary : TaskStyle.text)
                    .strikethrough(compact, color: TaskStyle.secondary.opacity(0.55))
                    .lineLimit(2).textSelection(.enabled)
                if !compact, let completed = task.completedAt {
                    Text("Completed \(TaskFormatting.date(completed))").font(TaskStyle.metadata).foregroundStyle(.secondary)
                }
                if !compact, let due = task.dueDate {
                    DisclosureGroup("Details", isExpanded: $detailsExpanded) {
                        TimingDetail(label: "Original deadline", value: TaskFormatting.date(due)).padding(.top, 8)
                    }
                    .font(TaskStyle.metadata).foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if compact, let completed = task.completedAt {
                Text(completed.formatted(date: .omitted, time: .shortened))
                    .font(TaskStyle.metadata).monospacedDigit().foregroundStyle(TaskStyle.secondary)
            }
            TaskOverflowMenu(title: task.title) { actions }
        }
        .taskRowSurface().contextMenu { actions }
        .confirmTaskDeletion(task, isPresented: $confirmingDelete)
    }

    @ViewBuilder private var actions: some View {
        Button("Reopen in Inbox") { runtime.perform { try $0.moveToInbox(task) } }
        Button("Rename") { onRename(task) }
        Divider()
        Button("Delete", role: .destructive) { confirmingDelete = true }
    }
}
