import Foundation
import SwiftData
import SwiftUI

private enum TaskCalendarMode: String, CaseIterable, Identifiable {
    case month = "Month", day = "Day"
    var id: String { rawValue }
}

private struct CalendarTaskCreationRequest: Identifiable {
    let id = UUID()
    let day: Date
}

struct TaskCalendarView: View {
    @Environment(AppRuntime.self) private var runtime
    @Environment(\.showsNotificationNotice) private var showsNotificationNotice
    @Environment(\.calendar) private var calendar
    let tasks: [TaskItem]
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void
    @State private var mode: TaskCalendarMode = .month
    @State private var focusedDate = Date.now
    @State private var creationRequest: CalendarTaskCreationRequest?

    private var schedules: [CalendarTaskSchedule] { tasks.compactMap { CalendarTaskSchedule(task: $0) } }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { timeline in
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    PageHeading(title: "Calendar")
                    Spacer(minLength: 8)
                    Button { runtime.requestCalendarImport() } label: {
                        Label("Import calendar", systemImage: "calendar.badge.plus")
                    }
                    .buttonStyle(QuietButtonStyle())
                    Button { createTask(on: focusedDate) } label: {
                        Image(systemName: "plus").frame(width: 12, height: 16)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .accessibilityLabel("New task")
                    .help("New task")
                }
                if showsNotificationNotice && runtime.permission != .allowed && runtime.permission != .unknown {
                    NotificationNotice()
                }
                navigation
                if mode == .month {
                    CalendarMonthView(month: focusedDate, schedules: schedules, now: timeline.date,
                                      onDay: openDay, onCreate: createTask, onPlan: onPlan, onRename: onRename)
                } else {
                    CalendarDayTimeline(day: focusedDate, schedules: schedules, now: timeline.date,
                                        onCreate: createTask, onPlan: onPlan, onRename: onRename)
                }
            }
            .padding(.horizontal, 22).padding(.top, 20).padding(.bottom, 16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .foregroundStyle(TaskStyle.text).background(TaskStyle.content).tint(TaskStyle.coral)
        .sheet(item: $creationRequest) { request in
            CalendarTaskCreationView(day: request.day)
        }
    }

    private var navigation: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                dateNavigation
                Spacer(minLength: 8)
                modePicker
            }
            VStack(alignment: .leading, spacing: 12) {
                dateNavigation
                modePicker
            }
        }
    }

    private var dateNavigation: some View {
        HStack(spacing: 8) {
            Button { navigate(-1) } label: { Image(systemName: "chevron.left") }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel(mode == .month ? "Previous month" : "Previous day")
            Button("Today") { focusedDate = .now }.buttonStyle(QuietButtonStyle())
            Button { navigate(1) } label: { Image(systemName: "chevron.right") }
                .buttonStyle(QuietButtonStyle())
                .accessibilityLabel(mode == .month ? "Next month" : "Next day")
            Text(dateTitle).font(TaskStyle.subheading)
                .lineLimit(1).minimumScaleFactor(0.8)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var modePicker: some View {
        Picker("Calendar view", selection: $mode) {
            ForEach(TaskCalendarMode.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented).labelsHidden().frame(width: 136)
    }

    private var dateTitle: String {
        if mode == .month { return focusedDate.formatted(.dateTime.month(.wide).year()) }
        return focusedDate.formatted(.dateTime.month(.wide).day().year())
    }

    private func navigate(_ offset: Int) {
        let component: Calendar.Component = mode == .month ? .month : .day
        let anchor = mode == .month ? calendar.dateInterval(of: .month, for: focusedDate)?.start ?? focusedDate : focusedDate
        if let date = calendar.date(byAdding: component, value: offset, to: anchor) { focusedDate = date }
    }

    private func openDay(_ day: Date) {
        focusedDate = day
        mode = .day
    }

    private func createTask(on day: Date) {
        focusedDate = day
        creationRequest = CalendarTaskCreationRequest(day: day)
    }
}

private struct CalendarMonthView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.calendar) private var calendar
    let month: Date
    let schedules: [CalendarTaskSchedule]
    let now: Date
    let onDay: (Date) -> Void
    let onCreate: (Date) -> Void
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void

    private var days: [Date] { TaskCalendarLayout.days(in: month, calendar: calendar) }
    private var weekdaySymbols: [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        return (0..<7).map { symbols[($0 + calendar.firstWeekday - 1) % 7] }
    }

    var body: some View {
        let dates = days
        let weeks = max(1, dates.count / 7)
        let firstDay = calendar.dateInterval(of: .month, for: month)?.start
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(0..<7) { index in
                    Text(weekdaySymbols[index]).font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(TaskStyle.secondary)
                        .frame(maxWidth: .infinity).frame(height: 28)
                }
            }
            GeometryReader { geometry in
                // Keep at least one event legible in very short windows. Only those windows scroll.
                let height = max(56, (geometry.size.height / CGFloat(weeks)).rounded(.down))
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(0..<(dates.count / 7), id: \.self) { week in
                            HStack(spacing: 0) {
                                ForEach(0..<7) { weekday in
                                    let day = dates[week * 7 + weekday]
                                    CalendarMonthDay(day: day,
                                                     inMonth: calendar.isDate(day, equalTo: month, toGranularity: .month),
                                                     schedules: plans(on: day),
                                                     height: height, now: now, onDay: onDay, onCreate: onCreate,
                                                     onPlan: onPlan, onRename: onRename)
                                        .overlay(alignment: .trailing) {
                                            if weekday < 6 {
                                                Rectangle().fill(TaskStyle.separator.opacity(0.7))
                                                    .frame(width: 0.5).allowsHitTesting(false)
                                            }
                                        }
                                }
                            }
                            .frame(height: height)
                            .overlay(alignment: .top) {
                                Rectangle().fill(TaskStyle.separator).frame(height: 0.75).allowsHitTesting(false)
                            }
                        }
                    }
                }
                .scrollBounceBehavior(.basedOnSize)
                .id(firstDay)
                .transition(.opacity)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: firstDay)
            }
        }
    }

    private func plans(on day: Date) -> [CalendarTaskSchedule] {
        let entries = TaskCalendarLayout.schedules(schedules, on: day, calendar: calendar)
        // Preserve chronological order within each set while giving open plans the visible slots.
        return entries.filter { $0.task.status == .active } + entries.filter { $0.task.status == .completed }
    }
}

private struct CalendarMonthDay: View {
    @Environment(\.calendar) private var calendar
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hovered = false
    let day: Date
    let inMonth: Bool
    let schedules: [CalendarTaskSchedule]
    let height: CGFloat
    let now: Date
    let onDay: (Date) -> Void
    let onCreate: (Date) -> Void
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void
    private var isToday: Bool { calendar.isDate(day, inSameDayAs: now) }
    private var capacity: Int { max(1, Int((height - 30) / 20)) }

    private var background: Color {
        if hovered { return TaskStyle.hover }
        if isToday { return TaskStyle.terracotta.opacity(0.06) }
        if !inMonth { return TaskStyle.sidebar.opacity(0.7) }
        return calendar.isDateInWeekend(day) ? TaskStyle.sidebar.opacity(0.45) : TaskStyle.content
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            Button { onDay(day) } label: {
                HStack(spacing: 2) {
                    Text("\(calendar.component(.day, from: day))")
                        .font(.system(size: 12, weight: isToday ? .bold : .medium, design: .rounded))
                        .foregroundStyle(isToday ? TaskStyle.onCoral : inMonth ? TaskStyle.text : TaskStyle.secondary)
                        .frame(width: 22, height: 22)
                        .background(isToday ? TaskStyle.coral : Color.clear, in: Circle())
                    Spacer(minLength: 0)
                    if schedules.count > capacity {
                        ViewThatFits(in: .horizontal) {
                            Text("+\(schedules.count - capacity) more").fixedSize()
                            Text("+\(schedules.count - capacity)")
                        }
                        .lineLimit(1).font(.system(size: 11, weight: .medium))
                        .foregroundStyle(TaskStyle.coral).padding(.trailing, 3)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Open \(day.formatted(date: .complete, time: .omitted)), \(schedules.count) planned tasks")
            .help("Open day · Right-click to add a task")
            VStack(spacing: 2) {
                ForEach(schedules.prefix(capacity)) { schedule in
                    CalendarTaskButton(task: schedule.task, onPlan: onPlan, onRename: onRename) {
                        CalendarMonthTask(schedule: schedule, day: day, now: now)
                    }
                }
            }
            .padding(.top, 24)
        }
        .padding(.horizontal, 4).padding(.vertical, 3)
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(background)
        .contentShape(Rectangle())
        .onHover { hovered = $0 }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: hovered)
        .contextMenu {
            Button { onCreate(day) } label: { Label("New task…", systemImage: "plus") }
        }
    }
}

private struct CalendarMonthTask: View {
    @Environment(\.calendar) private var calendar
    let schedule: CalendarTaskSchedule
    let day: Date
    let now: Date

    private var finished: Bool { schedule.task.status == .completed }
    private var due: Bool { calendar.isDate(schedule.end, inSameDayAs: day) }

    private var mark: String {
        if finished { return "checkmark" }
        if schedule.task.snapshot.isSnoozed(at: now) { return "bell.slash.fill" }
        if due { return "flag.fill" }
        return calendar.isDate(schedule.start, inSameDayAs: day) ? "play.fill" : "minus"
    }

    var body: some View {
        let color = CalendarTaskAppearance.color(schedule.task, now: now)
        GeometryReader { geometry in
            HStack(spacing: 4) {
                Image(systemName: mark).font(.system(size: 8, weight: .bold)).frame(width: 9)
                Text(schedule.task.title)
                    .font(.system(size: 11, weight: finished ? .regular : .medium))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if geometry.size.width >= 135, !finished, due || calendar.isDate(schedule.start, inSameDayAs: day) {
                    Text((due ? schedule.end : schedule.start).formatted(date: .omitted, time: .shortened))
                        .font(.system(size: 10)).monospacedDigit().fixedSize()
                }
            }
            .foregroundStyle(color)
            .padding(.horizontal, 4)
            .frame(width: geometry.size.width, height: 18, alignment: .leading)
            .background(color.opacity(finished ? 0.045 : 0.11), in: RoundedRectangle(cornerRadius: 5))
            .contentShape(Rectangle())
        }
        .frame(height: 18)
    }
}

enum CalendarTaskAppearance {
    static func color(_ task: TaskItem, now: Date) -> Color {
        if task.status == .completed { return TaskStyle.secondary }
        if task.snapshot.isSnoozed(at: now) { return TaskStyle.blue }
        switch task.snapshot.attention(at: now) {
        case .overdue, .mustStart: return TaskStyle.urgent
        case .submission, .shouldStart: return TaskStyle.coral
        case .working: return TaskStyle.sage
        case .later, .inactive: return TaskStyle.blue
        }
    }
}

struct CalendarTaskButton<Content: View>: View {
    let task: TaskItem
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void
    @ViewBuilder let content: () -> Content
    @State private var presented = false

    var body: some View {
        Button { presented = true } label: { content() }
            .buttonStyle(.plain)
            .accessibilityLabel("\(task.title), \(task.status == .completed ? "completed" : "planned task")")
            .accessibilityValue(timing)
            .help("\(task.title) · \(timing)")
            .popover(isPresented: $presented, arrowEdge: .trailing) {
                CalendarTaskPopover(task: task, onPlan: onPlan, onRename: onRename)
            }
    }

    private var timing: String {
        let start = task.suggestedStartDate.map { "Start \(TaskFormatting.date($0))" }
        let due = task.dueDate.map { "Due \(TaskFormatting.date($0))" }
        return [start, due].compactMap { $0 }.joined(separator: " · ")
    }
}

private struct CalendarTaskPopover: View {
    @Environment(\.dismiss) private var dismiss
    let task: TaskItem
    let onPlan: (TaskItem) -> Void
    let onRename: (TaskItem) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Label(task.status == .completed ? "Completed task" : "Planned task", systemImage: "calendar")
                    .font(.system(size: 13, weight: .semibold))
                Spacer()
                Button { dismiss() } label: { Image(systemName: "xmark").frame(width: 24, height: 24) }
                    .buttonStyle(.plain).foregroundStyle(.secondary).accessibilityLabel("Close task details")
            }
            .padding(16)
            TaskSeparator()
            TimelineView(.periodic(from: .now, by: 15)) { timeline in
                ScrollView {
                    PlannedTaskDetails(task: task, now: timeline.date,
                                       onPlan: { dismiss(); onPlan($0) },
                                       onRename: { dismiss(); onRename($0) }, initiallyExpanded: true)
                        .padding(.horizontal, 12).padding(.bottom, 12)
                }
            }
        }
        .frame(width: 440, height: 420)
        .foregroundStyle(TaskStyle.text).background(TaskStyle.content).tint(TaskStyle.coral)
        .onChange(of: task.status) { _, _ in dismiss() }
        .onExitCommand { dismiss() }
    }
}
