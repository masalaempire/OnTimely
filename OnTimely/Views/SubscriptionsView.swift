import Foundation
import SwiftData
import SwiftUI

struct SubscriptionsView: View {
    @Environment(AppRuntime.self) private var runtime
    @Query(sort: \TrackedSubscription.name) private var subscriptions: [TrackedSubscription]
    @State private var month = SubscriptionSchedule.billingDay(containing: .now)
    @State private var selectedDay: Date?
    @State private var editor: SubscriptionEditorRequest?
    @State private var removing: TrackedSubscription?

    private let calendar = SubscriptionSchedule.calendar

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                TimelineView(.periodic(from: .now, by: 60)) { context in
                    let today = SubscriptionSchedule.billingDay(containing: context.date)
                    VStack(alignment: .leading, spacing: 24) {
                        HStack(alignment: .center, spacing: 16) {
                            PageHeading(title: AppSection.subscriptions.rawValue,
                                        subtitle: "See what renews next and where your money goes.")
                            Spacer(minLength: 0)
                            if !subscriptions.isEmpty { addButton }
                        }
                        if subscriptions.isEmpty {
                            TaskEmptyState(symbol: "creditcard", title: "No subscriptions yet",
                                           message: "Add a recurring payment to see its next renewal and set a reminder.",
                                           actionTitle: "Add subscription", action: addSubscription)
                        } else {
                            if runtime.permission != .allowed && runtime.permission != .unknown {
                                NotificationNotice()
                            }
                            dashboard(today: today, wide: geometry.size.width >= 744)
                            renewalsList(today: today)
                        }
                    }
                    .frame(maxWidth: 1040, alignment: .leading)
                    .padding(24)
                    .frame(maxWidth: .infinity, alignment: .top)
                }
            }
        }
        .foregroundStyle(TaskStyle.text)
        .background(TaskStyle.content)
        .task(id: runtime.subscriptionEditorRequest?.id) {
            guard let request = runtime.subscriptionEditorRequest else { return }
            editor = request
            runtime.subscriptionEditorRequest = nil
        }
        .sheet(item: $editor) { request in
            if let id = request.subscriptionID, let subscription = subscriptions.first(where: { $0.id == id }) {
                SubscriptionEditorView(subscription: subscription)
            } else if request.subscriptionID == nil {
                SubscriptionEditorView(subscription: nil)
            }
        }
        .alert("Remove subscription?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { subscription in
            Button("Remove", role: .destructive) { remove(subscription) }
            Button("Cancel", role: .cancel) {}
        } message: { subscription in
            Text("OnTimely will stop tracking \(subscription.name) and sending its renewal reminders. Your subscription with the provider will continue.")
        }
    }

    private var addButton: some View {
        Button(action: addSubscription) { Label("Add subscription", systemImage: "plus") }
            .buttonStyle(PrimaryButtonStyle())
            .fixedSize()
    }

    private func addSubscription() { editor = SubscriptionEditorRequest(subscriptionID: nil) }

    private func dashboard(today: Date, wide: Bool) -> some View {
        let layout = wide ? AnyLayout(HStackLayout(alignment: .top, spacing: 16))
                          : AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
        return layout {
            SpendingForecastCard(subscriptions: subscriptions, today: today)
            calendarCard(today: today)
        }
    }

    private func calendarCard(today: Date) -> some View {
        let grid = TaskCalendarLayout.days(in: month, calendar: calendar)
        let payments = calendar.dateInterval(of: .month, for: month).map { self.payments(in: $0.start..<$0.end) } ?? [:]
        let weekdays = calendar.veryShortStandaloneWeekdaySymbols
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Label(month.formatted(billingDateFormat.month(.wide).year()), systemImage: "calendar")
                    .font(.headline).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 4)
                Button("Today") { month = today; selectedDay = nil }
                    .buttonStyle(.borderless).font(TaskStyle.metadata)
                monthArrow(-1, label: "Previous month", symbol: "chevron.left")
                monthArrow(1, label: "Next month", symbol: "chevron.right")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                ForEach(0..<7) { index in
                    Text(weekdays[(index + calendar.firstWeekday - 1) % 7])
                        .font(TaskStyle.metadata).foregroundStyle(.secondary).accessibilityHidden(true)
                }
                ForEach(grid, id: \.self) { day in
                    if calendar.isDate(day, equalTo: month, toGranularity: .month) {
                        calendarDay(day, today: today, payments: payments[day] ?? [])
                    } else {
                        Color.clear.frame(height: 32).accessibilityHidden(true)
                    }
                }
            }
        }
        .subscriptionCard()
    }

    private func monthArrow(_ offset: Int, label: String, symbol: String) -> some View {
        Button {
            guard let start = calendar.dateInterval(of: .month, for: month)?.start,
                  let next = calendar.date(byAdding: .month, value: offset, to: start) else { return }
            month = next
            selectedDay = nil
        } label: {
            Image(systemName: symbol).frame(width: 20, height: 20)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
        .help(label)
    }

    private func calendarDay(_ day: Date, today: Date, payments: [TrackedSubscription]) -> some View {
        Button {
            selectedDay = selectedDay == day ? nil : day
        } label: {
            VStack(spacing: 3) {
                Text(day.formatted(billingDateFormat.day()))
                    .font(.system(size: 12, weight: day == today ? .bold : .regular))
                HStack(spacing: 3) {
                    ForEach(payments.prefix(3)) { subscription in
                        Circle().fill(subscription.category.color).frame(width: 4, height: 4)
                    }
                }
                .frame(height: 4)
            }
            .frame(maxWidth: .infinity, minHeight: 32)
            .background(selectedDay == day ? TaskStyle.selection : TaskStyle.content, in: RoundedRectangle(cornerRadius: 5))
            .overlay {
                if day == today || selectedDay == day {
                    RoundedRectangle(cornerRadius: 5).strokeBorder(TaskStyle.coral, lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(billingDateFormat.weekday(.wide).month(.wide).day()))
        .accessibilityValue("\(payments.count) \(payments.count == 1 ? "renewal" : "renewals")")
        .accessibilityAddTraits(selectedDay == day ? [.isSelected] : [])
    }

    private func payments(in range: Range<Date>) -> [Date: [TrackedSubscription]] {
        var payments: [Date: [TrackedSubscription]] = [:]
        for subscription in subscriptions {
            for day in subscription.schedule.renewals(in: range) {
                payments[day, default: []].append(subscription)
            }
        }
        return payments
    }

    private func renewalsList(today: Date) -> some View {
        let renewals = subscriptions.compactMap { subscription -> RenewalRow? in
            guard let due = subscription.schedule.nextRenewal(onOrAfter: selectedDay ?? today),
                  selectedDay == nil || due == selectedDay else { return nil }
            return RenewalRow(subscription: subscription, due: due)
        }.sorted { $0.due == $1.due ? $0.subscription.name < $1.subscription.name : $0.due < $1.due }

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(selectedDay.map { $0.formatted(billingDateFormat.weekday(.wide).month(.abbreviated).day()) }
                     ?? "Upcoming renewals")
                    .font(.system(size: 16, weight: .semibold)).accessibilityAddTraits(.isHeader)
                Spacer()
                if selectedDay != nil {
                    Button("Show upcoming") { selectedDay = nil }.buttonStyle(QuietButtonStyle())
                }
            }
            if renewals.isEmpty {
                Text("No renewals on this date.").font(TaskStyle.metadata).foregroundStyle(.secondary).padding(.vertical, 10)
            }
            ForEach(renewals) { renewal in
                let subscription = renewal.subscription
                HStack(spacing: 4) {
                    Button { edit(subscription) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: subscription.category.symbol)
                                .foregroundStyle(subscription.category.color).frame(width: 34, height: 34)
                                .background(subscription.category.color.opacity(0.12), in: RoundedRectangle(cornerRadius: 8))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(subscription.name).font(.system(size: 14, weight: .medium)).lineLimit(1)
                                Text(subscription.schedule.description + " · " + subscription.category.rawValue)
                                    .font(TaskStyle.metadata).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            VStack(alignment: .trailing, spacing: 4) {
                                Text(subscription.amount.formatted(.currency(code: subscription.currencyCode)))
                                    .font(.system(size: 14, weight: .medium)).monospacedDigit()
                                Text(renewal.due == today ? "Today" : renewal.due.formatted(billingDateFormat.month(.abbreviated).day().year()))
                                    .font(TaskStyle.metadata).foregroundStyle(.secondary)
                            }
                            .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.vertical, 4)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens subscription details")
                    TaskOverflowMenu(title: subscription.name) {
                        Button("Edit subscription") { edit(subscription) }
                        Button("Remove subscription", role: .destructive) { removing = subscription }
                    }
                }
                .taskRowSurface()
                TaskSeparator()
            }
        }
    }

    private func edit(_ subscription: TrackedSubscription) {
        editor = SubscriptionEditorRequest(subscriptionID: subscription.id)
    }

    private func remove(_ subscription: TrackedSubscription) {
        guard let store = runtime.subscriptionStore else { return }
        do {
            try store.delete(subscription)
            Task { await runtime.refresh() }
        } catch { runtime.errorMessage = "The subscription couldn’t be removed. \(error.localizedDescription)" }
    }
}

let billingDateFormat = Date.FormatStyle(date: .omitted, time: .omitted,
                                         calendar: SubscriptionSchedule.calendar, timeZone: .gmt)

private struct RenewalRow: Identifiable {
    let subscription: TrackedSubscription
    let due: Date
    var id: UUID { subscription.id }
}

extension View {
    func subscriptionCard() -> some View {
        self.padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(TaskStyle.sidebar, in: RoundedRectangle(cornerRadius: 12))
            .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(TaskStyle.separator, lineWidth: 1) }
    }
}

extension SubscriptionCategory {
    var color: Color {
        switch self {
        case .entertainment: TaskStyle.coral
        case .software: .purple
        case .cloud: TaskStyle.calendarPlanned
        case .education: TaskStyle.calendarWorking
        case .membership: .orange
        case .other: .teal
        }
    }

    var symbol: String {
        switch self {
        case .entertainment: "play.rectangle"
        case .software: "window.ceiling"
        case .cloud: "icloud"
        case .education: "book"
        case .membership: "person.2"
        case .other: "creditcard"
        }
    }
}
