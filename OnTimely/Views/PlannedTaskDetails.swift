import SwiftUI

/// Today, Active and the calendar popover share one set of reminder controls.
struct PlannedTaskDetails: View {
    @Environment(AppRuntime.self) private var runtime
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let task: TaskItem
    let now: Date
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void
    let featured: Bool
    @State private var detailsExpanded: Bool
    @State private var confirmingDelete = false

    init(task: TaskItem, now: Date, onPlan: @escaping (TaskItem) -> Void,
         onRename: @escaping (TaskItem) -> Void, initiallyExpanded: Bool = false, featured: Bool = false) {
        self.task = task
        self.now = now
        self.onPlan = onPlan
        self.onRename = onRename
        self.featured = featured
        _detailsExpanded = State(initialValue: initiallyExpanded)
    }

    private var snapshot: TaskSnapshot { task.snapshot }
    private var phase: ReminderPhase? { snapshot.phase(at: now) }
    private var attention: TaskAttention { snapshot.attention(at: now) }
    private var confirmed: Bool {
        if let phase { return snapshot.isConfirmed(phase) }
        return task.hasConfirmedWorking
    }

    private var accent: Color {
        if attention == .overdue { return TaskStyle.urgent }
        if snapshot.isSnoozed(at: now) { return TaskStyle.blue }
        switch attention {
        case .mustStart, .overdue: return TaskStyle.urgent
        case .submission, .shouldStart: return TaskStyle.coral
        case .working: return TaskStyle.sage
        case .later, .inactive: return TaskStyle.secondary
        }
    }

    private var tint: Color? {
        if attention == .working { return TaskStyle.sage }
        if runtime.highlightedTaskID == task.id { return TaskStyle.terracotta }
        if featured { return attention == .later ? TaskStyle.honey : accent }
        return detailsExpanded ? TaskStyle.secondary : nil
    }

    private var summary: String {
        if task.status == .completed {
            return task.completedAt.map { "Completed \(TaskFormatting.date($0))" } ?? "Completed"
        }
        return TaskFormatting.summary(snapshot, now: now)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                if task.status == .active {
                    CompletionButton(task: task)
                } else {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(TaskStyle.sage)
                        .font(.system(size: 18)).frame(width: 28, height: 28).accessibilityHidden(true)
                }
                TaskSummaryButton(title: task.title, summary: summary, accent: accent, featured: featured,
                                  expanded: detailsExpanded) {
                    withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) { detailsExpanded.toggle() }
                }
                if task.status == .active && !detailsExpanded {
                    RowEditButton(label: "Edit plan for \(task.title)") { onPlan(task) }
                }
                if task.status == .active && !confirmed {
                    if phase != .submission { startButton }
                    if phase != nil { snoozeMenu }
                }
                TaskOverflowMenu(title: task.title) { actions }
            }
            if task.calendarPlanNeedsReview {
                Label("Deadline changed. Review start times.", systemImage: "exclamationmark.circle")
                    .font(TaskStyle.metadata).foregroundStyle(TaskStyle.urgent).padding(.leading, 38)
            }
            if task.calendarIsCancelled {
                Text("Cancelled in ManageBac").font(TaskStyle.metadata)
                    .foregroundStyle(TaskStyle.secondary).padding(.leading, 38)
            }
            if detailsExpanded {
                timingDetails
                    .padding(.leading, 38).padding(.trailing, 8).padding(.vertical, 4)
                    .transition(.opacity)
            } else if attention == .working, let nextCheck {
                Label("Next check \(TaskFormatting.date(nextCheck))", systemImage: "bell")
                    .font(TaskStyle.metadata).foregroundStyle(TaskStyle.sage).padding(.leading, 38)
            }
        }
        .padding(.vertical, featured ? 6 : 0).padding(.horizontal, featured ? 4 : 0)
        .taskRowSurface(tint: tint)
        .contextMenu { actions }
        .confirmTaskDeletion(task, isPresented: $confirmingDelete)
    }

    private var nextCheck: Date? {
        let latest = task.hasConfirmedLatestStart ? nil : task.latestSafeStartDate
        return [latest, snapshot.submissionStartDate].compactMap { $0 }.filter { $0 > now }.min()
    }

    private var startButton: some View {
        let reconfirm = phase == .latestStart && task.hasConfirmedWorking
        return Button {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
                _ = runtime.perform { try $0.confirmWorking(task) }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: reconfirm ? "checkmark" : "play.fill").font(.system(size: 9, weight: .semibold))
                Text(reconfirm ? "Confirm" : "Start")
            }
        }
        .buttonStyle(TaskActionStyle(color: TaskStyle.sage))
        .accessibilityLabel(reconfirm ? "Confirm you’re working on \(task.title)" : "Start \(task.title)")
        .help(reconfirm ? "Confirm you’re still working" : "Confirm that you’ve started working")
    }

    private var snoozeMenu: some View {
        Menu {
            ForEach([5, 10, 15, 30, 60], id: \.self) { minutes in
                Button(minutes == 60 ? "1 hour" : "\(minutes) minutes") {
                    runtime.perform { try $0.snooze(task, minutes: minutes) }
                }
            }
        } label: {
            Image(systemName: snapshot.isSnoozed(at: now) ? "bell.slash.fill" : "zzz")
                .font(.system(size: 14)).frame(width: 24, height: 28).contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .tint(TaskStyle.secondary).help("Snooze reminders")
        .accessibilityLabel("Snooze reminders for \(task.title)")
    }

    private var timingDetails: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let suggested = task.suggestedStartDate {
                TimingDetail(label: "Suggested start", value: TaskFormatting.date(suggested))
            }
            if let latest = task.latestSafeStartDate {
                TimingDetail(label: task.latestStartLabel, value: TaskFormatting.date(latest))
            }
            if let due = task.dueDate { TimingDetail(label: "Deadline", value: TaskFormatting.date(due)) }
            if !task.isCalendarTask {
                TimingDetail(label: "Estimated work", value: TaskFormatting.duration(task.estimatedDuration))
                TimingDetail(label: "Safety buffer", value: "\(Int(task.safetyBuffer / 60)) min")
            }
            if let start = task.suggestedStartDate, let due = task.dueDate, start < due {
                TimingDetail(label: "Planned window", value: TaskFormatting.duration(due.timeIntervalSince(start)))
            }
            if let submission = snapshot.submissionStartDate {
                TimingDetail(label: "Submission reminders begin", value: TaskFormatting.date(submission))
            }
            TimingDetail(label: "Repeat reminders", value: "Every \(Int(task.reminderInterval / 60)) min")
            if task.status == .active {
                Button("Edit plan") { onPlan(task) }.buttonStyle(TaskActionStyle()).padding(.top, 4)
            }
        }
    }

    @ViewBuilder private var actions: some View {
        if task.status == .active { Button("Edit plan") { onPlan(task) } }
        Button("Rename") { onRename(task) }
        Button(task.status == .completed ? "Reopen in Inbox" : "Move to Inbox") {
            runtime.perform { try $0.moveToInbox(task) }
        }
        Divider()
        Button("Delete", role: .destructive) { confirmingDelete = true }
    }
}

private struct TaskSummaryButton: View {
    @FocusState private var focused: Bool
    let title: String
    let summary: String
    let accent: Color
    let featured: Bool
    let expanded: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(featured ? .system(size: 17, weight: .semibold) : TaskStyle.title)
                        .lineLimit(expanded ? nil : 2)
                    Text(summary).font(TaskStyle.metadata).foregroundStyle(accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if expanded || focused {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .medium)).foregroundStyle(TaskStyle.secondary)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
        }
        .buttonStyle(.plain).focused($focused)
        .accessibilityLabel("\(title), \(summary)")
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
        .help(expanded ? "Hide timing details" : "Show timing details")
    }
}
