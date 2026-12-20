import Foundation

/// A projection of existing tasks using the user's local calendar. No new status or reminder schedule.
struct TodayAgenda {
    let featured: TaskItem?
    let remaining: [TaskItem]
    let finished: [TaskItem]
    let tomorrow: [TomorrowPlan]
    var total: Int { (featured == nil ? 0 : 1) + remaining.count + finished.count }

    init(tasks: [TaskItem], now: Date, calendar: Calendar) {
        let active = tasks.filter { $0.status == .active }
        let current = active.filter { TaskFormatting.group($0.snapshot, now: now, calendar: calendar).isToday }
        let ordered = TaskFormatting.sortedActive(current, now: now)
        let next = ordered.first { !$0.snapshot.isSnoozed(at: now) }
        featured = next
        remaining = ordered.filter { $0.id != next?.id }
        finished = tasks.filter {
            guard $0.status == .completed, let date = $0.completedAt else { return false }
            return calendar.isDate(date, inSameDayAs: now)
        }.sorted { ($0.completedAt ?? .distantPast) > ($1.completedAt ?? .distantPast) }

        if let day = calendar.date(byAdding: .day, value: 1, to: now) {
            tomorrow = active.compactMap { TomorrowPlan(task: $0, day: day, calendar: calendar) }
                .sorted { $0.time == $1.time ? $0.task.createdAt < $1.task.createdAt : $0.time < $1.time }
        } else {
            tomorrow = []
        }
    }
}

/// A plan begun today can still have a deadline tomorrow. Show each task once in the preview.
struct TomorrowPlan: Identifiable {
    let task: TaskItem
    let time: Date
    let label: String
    let deadline: Date?
    var id: UUID { task.id }

    init?(task: TaskItem, day: Date, calendar: Calendar) {
        let snapshot = task.snapshot
        let due = snapshot.dueDate.flatMap { calendar.isDate($0, inSameDayAs: day) ? $0 : nil }
        let checkpoint = TaskFormatting.firstCheckpoint(snapshot)
        self.task = task
        if !task.hasConfirmedWorking, calendar.isDate(checkpoint, inSameDayAs: day) {
            time = checkpoint
            label = checkpoint == snapshot.submissionStartDate ? "Submission reminder" : "Start"
            deadline = due
        } else if let due {
            time = due
            label = "Due"
            deadline = nil
        } else {
            return nil
        }
    }
}
