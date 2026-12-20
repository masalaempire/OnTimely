import SwiftUI

struct ActiveView: View {
    @Environment(AppRuntime.self) private var runtime
    @Environment(\.calendar) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var collapsed: Set<ActiveTaskGroup> = []
    let tasks: [TaskItem]
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { timeline in
            ScrollViewReader { proxy in
                TaskPage {
                    HStack(alignment: .firstTextBaseline) {
                        PageHeading(title: "Active")
                        Spacer()
                        Text(timeline.date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                            .font(.system(size: 13, weight: .medium)).foregroundStyle(TaskStyle.secondary)
                    }
                } content: {
                    if tasks.isEmpty {
                        TaskEmptyState(illustration: .restingSun, title: "Nothing planned yet",
                                       actionTitle: "Go to Inbox") { runtime.section = .inbox }
                    } else {
                        taskList(at: timeline.date)
                    }
                }
                .task(id: runtime.highlightedTaskID) { await scrollToHighlight(proxy) }
                .onReceive(NotificationCenter.default.publisher(for: .showMainWindow)) { _ in
                    Task { @MainActor in await scrollToHighlight(proxy) }
                }
            }
        }
    }

    private func taskList(at now: Date) -> some View {
        let ordered = TaskFormatting.sortedActive(tasks, now: now)
        let groups = Dictionary(grouping: ordered) { TaskFormatting.group($0.snapshot, now: now, calendar: calendar) }
        let firstGroup = ActiveTaskGroup.allCases.first { groups[$0] != nil }
        return LazyVStack(alignment: .leading, spacing: 4) {
            ForEach(ActiveTaskGroup.allCases) { group in
                if let items = groups[group] {
                    Button {
                        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) {
                            if collapsed.contains(group) { collapsed.remove(group) }
                            else { collapsed.insert(group) }
                        }
                    } label: {
                        TaskGroupHeading(title: group.rawValue, symbol: group.symbol,
                                         color: group.color, count: items.count, collapsed: collapsed.contains(group))
                    }
                    .buttonStyle(.plain)
                    .accessibilityValue(collapsed.contains(group) ? "Collapsed" : "Expanded")
                    .padding(.top, group == firstGroup ? 0 : 16)
                    if !collapsed.contains(group) {
                        ForEach(items) { task in
                            PlannedTaskDetails(task: task, now: now, onPlan: onPlan, onRename: onRename)
                                .id(task.id)
                                .transition(.opacity)
                        }
                    }
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: ordered.map(\.id))
    }

    private func scrollToHighlight(_ proxy: ScrollViewProxy) async {
        guard let id = runtime.highlightedTaskID, let task = tasks.first(where: { $0.id == id }) else { return }
        collapsed.remove(TaskFormatting.group(task.snapshot, now: .now, calendar: calendar))
        await Task.yield()
        guard !Task.isCancelled, runtime.highlightedTaskID == id else { return }
        if reduceMotion { proxy.scrollTo(id, anchor: .center) }
        else { withAnimation(.easeInOut(duration: 0.2)) { proxy.scrollTo(id, anchor: .center) } }
    }
}

private extension ActiveTaskGroup {
    var symbol: String {
        switch self {
        case .needsAttention: "bell.fill"
        case .working: "play.circle.fill"
        case .today: "sun.max.fill"
        case .tomorrow: "sunrise.fill"
        case .later: "calendar"
        }
    }

    var color: Color {
        switch self {
        case .needsAttention: TaskStyle.coral
        case .working: TaskStyle.sage
        case .today: TaskStyle.honey
        case .tomorrow: TaskStyle.blue
        case .later: TaskStyle.plum
        }
    }
}

struct TaskGroupHeading: View {
    let title: String
    let symbol: String
    let color: Color
    var count: Int? = nil
    var collapsed: Bool? = nil

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).foregroundStyle(color).frame(width: 20).accessibilityHidden(true)
            Text(title).font(TaskStyle.subheading)
            if let count {
                Text("\(count)").monospacedDigit().font(TaskStyle.metadata).foregroundStyle(TaskStyle.secondary)
            }
            Spacer(minLength: 0)
            if let collapsed {
                Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(TaskStyle.secondary)
                    .frame(width: 24).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 4).frame(minHeight: 30)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}
