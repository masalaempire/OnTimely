import SwiftUI

struct TodayView: View {
    @Environment(AppRuntime.self) private var runtime
    @Environment(\.calendar) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var creatingTask = false
    @State private var showFinished = true
    let tasks: [TaskItem]
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { timeline in
            let now = timeline.date
            let agenda = TodayAgenda(tasks: tasks, now: now, calendar: calendar)
            TaskPage {
                heading(agenda, now: now)
            } content: {
                LazyVStack(alignment: .leading, spacing: 20) {
                    if let task = agenda.featured {
                        VStack(alignment: .leading, spacing: 6) {
                            featuredHeading(for: task.snapshot.attention(at: now))
                            PlannedTaskDetails(task: task, now: now, onPlan: onPlan, onRename: onRename, featured: true)
                                .id(task.id)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        if !agenda.remaining.isEmpty {
                            TaskGroupHeading(title: "Today’s tasks", symbol: "list.bullet", color: TaskStyle.blue)
                            ForEach(agenda.remaining) { task in
                                PlannedTaskDetails(task: task, now: now, onPlan: onPlan, onRename: onRename)
                            }
                        }
                        planActions
                    }
                    if !agenda.finished.isEmpty { finishedList(agenda.finished) }
                    if !agenda.tomorrow.isEmpty { tomorrowList(agenda.tomorrow) }
                }
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.22), value: agenda.featured?.id)
            }
        }
        .sheet(isPresented: $creatingTask) { CalendarTaskCreationView(day: .now) }
    }

    private func heading(_ agenda: TodayAgenda, now: Date) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                ViewThatFits(in: .horizontal) {
                    PageHeading(title: now.formatted(.dateTime.weekday(.wide).month(.wide).day())).fixedSize()
                    PageHeading(title: now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                }
                .foregroundStyle(TaskStyle.text)
                if agenda.total > 0 {
                    HStack(spacing: 9) {
                        ProgressView(value: Double(agenda.finished.count), total: Double(agenda.total))
                            .progressViewStyle(.linear).tint(TaskStyle.sage).frame(width: 64).accessibilityHidden(true)
                        Text("\(agenda.finished.count) of \(agenda.total) done").monospacedDigit()
                    }
                } else {
                    Text("Nothing planned for today")
                }
            }
            .font(.system(size: 13)).foregroundStyle(TaskStyle.secondary)
            Spacer(minLength: 0)
            NotebookIllustration.sky(hour: calendar.component(.hour, from: now))
                .frame(width: 130, height: 65)
        }
    }

    @ViewBuilder private func featuredHeading(for attention: TaskAttention) -> some View {
        switch attention {
        case .overdue:
            TaskGroupHeading(title: "Overdue", symbol: "clock.badge.exclamationmark", color: TaskStyle.urgent)
        case .working:
            TaskGroupHeading(title: "In progress", symbol: "play.circle.fill", color: TaskStyle.sage)
        case .submission:
            TaskGroupHeading(title: "Due soon", symbol: "bell.fill", color: TaskStyle.coral)
        default:
            TaskGroupHeading(title: "Up next", symbol: "sun.max.fill", color: TaskStyle.honey)
        }
    }

    private var planActions: some View {
        HStack(spacing: 18) {
            Button { creatingTask = true } label: {
                Label("Plan a task", systemImage: "plus")
                    .font(.system(size: 13, weight: .medium))
                    .frame(minHeight: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(TaskStyle.coral)
            .help("Create a task with today as the suggested deadline")
            if tasks.contains(where: { $0.status == .inbox }) {
                Button("Open Inbox") { runtime.section = .inbox }
                    .buttonStyle(.plain).foregroundStyle(TaskStyle.secondary)
            }
        }
        .padding(.horizontal, 12).padding(.top, 4)
    }

    private func finishedList(_ finished: [TaskItem]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.18)) { showFinished.toggle() }
            } label: {
                TaskGroupHeading(title: "Done today", symbol: "checkmark.circle.fill", color: TaskStyle.sage,
                                 count: finished.count, collapsed: !showFinished)
            }
            .buttonStyle(.plain).accessibilityValue(showFinished ? "Expanded" : "Collapsed")
            if showFinished {
                ForEach(finished) { task in
                    DoneTaskRow(task: task, onRename: onRename, compact: true)
                }
            }
        }
    }

    private func tomorrowList(_ plans: [TomorrowPlan]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            TaskGroupHeading(title: "Tomorrow", symbol: "sunrise.fill", color: TaskStyle.blue, count: plans.count)
            ForEach(plans) { plan in
                CalendarTaskButton(task: plan.task, onPlan: onPlan, onRename: onRename) {
                    HStack(spacing: 12) {
                        Text(plan.time.formatted(date: .omitted, time: .shortened))
                            .font(.system(size: 13, weight: .medium)).monospacedDigit()
                            .foregroundStyle(TaskStyle.blue).frame(minWidth: 62, alignment: .leading)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(plan.task.title).font(.system(size: 14)).lineLimit(2)
                            Text(tomorrowSummary(plan)).font(TaskStyle.metadata).foregroundStyle(TaskStyle.secondary)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right").font(.system(size: 10, weight: .medium))
                            .foregroundStyle(TaskStyle.secondary).padding(.trailing, 6)
                    }
                    .taskRowSurface()
                }
                .accessibilityValue("\(plan.time.formatted(date: .omitted, time: .shortened)), \(tomorrowSummary(plan))")
            }
        }
    }

    private func tomorrowSummary(_ plan: TomorrowPlan) -> String {
        guard let deadline = plan.deadline else { return plan.label }
        return "\(plan.label)  ·  Due \(deadline.formatted(date: .omitted, time: .shortened))"
    }
}
