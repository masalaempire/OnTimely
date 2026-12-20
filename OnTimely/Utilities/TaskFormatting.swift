import Foundation

enum ActiveTaskGroup: String, CaseIterable, Identifiable {
    case needsAttention = "Needs attention", working = "In progress"
    case today = "Today", tomorrow = "Tomorrow", later = "Later"
    var id: String { rawValue }

    var isToday: Bool {
        switch self {
        case .needsAttention, .working, .today: true
        case .tomorrow, .later: false
        }
    }
}

enum TaskFormatting {
    /// The first reminder can precede the suggested start on a short plan.
    static func firstCheckpoint(_ task: TaskSnapshot) -> Date {
        [task.suggestedStartDate, task.latestSafeStartDate, task.submissionStartDate, task.dueDate]
            .compactMap { $0 }.min() ?? .distantFuture
    }

    static func group(_ task: TaskSnapshot, now: Date, calendar: Calendar = .current) -> ActiveTaskGroup {
        switch task.attention(at: now) {
        case .overdue: return .needsAttention
        case .submission, .mustStart, .shouldStart: return task.isSnoozed(at: now) ? .today : .needsAttention
        case .working: return .working
        case .inactive: return .later
        case .later:
            let next = firstCheckpoint(task)
            if next <= now || calendar.isDate(next, inSameDayAs: now) { return .today }
            if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
               calendar.isDate(next, inSameDayAs: tomorrow) { return .tomorrow }
            return .later
        }
    }

    static func sortedActive(_ tasks: [TaskItem], now: Date) -> [TaskItem] {
        // Read each model once when computing the sort keys. Put snoozed work behind actionable plans.
        let entries = tasks.map { task in
            let snapshot = task.snapshot
            let attention = snapshot.attention(at: now)
            let snoozed = snapshot.isSnoozed(at: now)
            let date = snoozed ? snapshot.snoozedUntil : attention == .later ? firstCheckpoint(snapshot) : snapshot.dueDate
            return (task: task, rank: snoozed ? TaskAttention.later.rawValue : attention.rawValue,
                    date: date ?? .distantFuture, deadline: snapshot.dueDate ?? .distantFuture)
        }
        return entries.sorted {
            if $0.rank != $1.rank { return $0.rank < $1.rank }
            if $0.date != $1.date { return $0.date < $1.date }
            if $0.deadline != $1.deadline { return $0.deadline < $1.deadline }
            return $0.task.createdAt < $1.task.createdAt
        }.map { $0.task }
    }

    static func date(_ date: Date) -> String {
        relativeDate(date, now: .now, calendar: .current, inline: false)
    }

    private static func relativeDate(_ date: Date, now: Date, calendar: Calendar, inline: Bool) -> String {
        // Use the same reference day as the agenda, including during a midnight refresh.
        var style = Date.FormatStyle(date: .omitted, time: .shortened, calendar: calendar, timeZone: calendar.timeZone)
        if calendar.isDate(date, inSameDayAs: now) {
            return inline ? date.formatted(style) : "Today, \(date.formatted(style))"
        }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: now),
           calendar.isDate(date, inSameDayAs: tomorrow) {
            return "\(inline ? "tomorrow" : "Tomorrow"), \(date.formatted(style))"
        }
        if !calendar.isDate(date, equalTo: now, toGranularity: .year) { style = style.year() }
        return date.formatted(style.month(.abbreviated).day())
    }

    static func duration(_ seconds: TimeInterval) -> String {
        if abs(seconds) < 60 { return "less than 1m" }
        let minutes = max(1, Int(ceil(abs(seconds) / 60)))
        let hours = minutes / 60
        let remainder = minutes % 60
        if hours == 0 { return "\(minutes)m" }
        return remainder == 0 ? "\(hours)h" : "\(hours)h \(remainder)m"
    }

    static func summary(_ task: TaskSnapshot, now: Date, calendar: Calendar = .current) -> String {
        func when(_ date: Date) -> String {
            relativeDate(date, now: now, calendar: calendar, inline: true)
        }

        let due = task.dueDate.map { "Due \(when($0))" }
        let attention = task.attention(at: now)
        let status: String?
        if task.isSnoozed(at: now), let until = task.snoozedUntil {
            status = attention == .overdue ? "Overdue · Snoozed until \(when(until))" : "Snoozed until \(when(until))"
        } else {
            switch attention {
            case .overdue:
                status = task.dueDate.map { "Overdue by \(duration(now.timeIntervalSince($0)))" }
            case .submission:
                return task.dueDate.map { "Submit by \(when($0))" } ?? "Ready to submit"
            case .mustStart:
                status = "Latest start reached"
            case .shouldStart:
                status = task.latestSafeStartDate.map { "Latest start in \(duration($0.timeIntervalSince(now)))" }
            case .working:
                status = task.hasConfirmedLatestStart ? "Latest start confirmed" : "Working"
            case .later:
                if let submission = task.submissionStartDate, submission < (task.suggestedStartDate ?? .distantFuture) {
                    status = "Submit reminder \(when(submission))"
                } else {
                    status = task.suggestedStartDate.map { "Start \(when($0))" }
                }
            case .inactive: status = nil
            }
        }
        return [status, due].compactMap { $0 }.joined(separator: "  ·  ")
    }
}
