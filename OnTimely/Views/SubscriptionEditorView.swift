import Foundation
import SwiftUI

private enum BillingFrequency: String, CaseIterable, Identifiable {
    case weekly = "Weekly", monthly = "Monthly", yearly = "Yearly", custom = "Custom"

    var id: Self { self }

    var unit: BillingIntervalUnit? {
        switch self {
        case .weekly: .week
        case .monthly: .month
        case .yearly: .year
        case .custom: nil
        }
    }
}

struct SubscriptionEditorView: View {
    @Environment(AppRuntime.self) private var runtime
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @FocusState private var nameFocused: Bool
    private let subscription: TrackedSubscription?
    @State private var name: String
    @State private var amount: String
    @State private var currency: String
    @State private var category: SubscriptionCategory
    @State private var dueDay: Date
    @State private var frequency: BillingFrequency
    @State private var intervalCount: String
    @State private var intervalUnit: BillingIntervalUnit
    @State private var leadDays: String
    @State private var saveError: String?

    init(subscription: TrackedSubscription?) {
        self.subscription = subscription
        let schedule = subscription?.schedule
        let defaultFrequency: BillingFrequency = if let schedule {
            BillingFrequency.allCases.first { schedule.count == 1 && $0.unit == schedule.unit } ?? .custom
        } else { .monthly }
        _name = State(initialValue: subscription?.name ?? "")
        _amount = State(initialValue: subscription?.amount.formatted(.number.grouping(.never).precision(.fractionLength(0...18))) ?? "")
        _currency = State(initialValue: subscription?.currencyCode ?? Locale.current.currency?.identifier ?? "USD")
        _category = State(initialValue: subscription?.category ?? .other)
        _dueDay = State(initialValue: schedule?.firstDueDay ?? SubscriptionSchedule.billingDay(containing: .now))
        _frequency = State(initialValue: defaultFrequency)
        _intervalCount = State(initialValue: String(schedule?.count ?? 1))
        _intervalUnit = State(initialValue: schedule?.unit ?? .month)
        _leadDays = State(initialValue: String(subscription?.leadDays ?? 3))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            PageHeading(title: subscription == nil ? "Add subscription" : "Edit subscription",
                        subtitle: "Set a billing schedule and when to get a reminder.")
            Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 12) {
                GridRow {
                    Text("Name")
                    TextField("Subscription name", text: $name).labelsHidden().focused($nameFocused)
                }
                GridRow {
                    Text("Cost per renewal")
                    HStack(spacing: 8) {
                        TextField("Amount", text: $amount).labelsHidden().accessibilityLabel("Cost per renewal")
                            .multilineTextAlignment(.trailing)
                        Picker("Currency", selection: $currency) {
                            ForEach(Set(Locale.commonISOCurrencyCodes + [currency]).sorted(), id: \.self) { code in
                                Text(code).tag(code)
                            }
                        }
                        .labelsHidden().fixedSize()
                    }
                }
                GridRow {
                    Text("Category")
                    Picker("Category", selection: $category) {
                        ForEach(SubscriptionCategory.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .labelsHidden()
                }
                GridRow {
                    Text("Renewal date")
                    DatePicker("Renewal date", selection: $dueDay, displayedComponents: .date)
                        .labelsHidden()
                        .environment(\.calendar, SubscriptionSchedule.calendar)
                        .environment(\.timeZone, .gmt)
                }
                GridRow {
                    Text("Billing cycle")
                    Picker("Billing cycle", selection: $frequency) {
                        ForEach(BillingFrequency.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented).labelsHidden()
                }
                if frequency == .custom {
                    GridRow {
                        Text("Repeat every")
                        HStack(spacing: 8) {
                            TextField("Interval", text: $intervalCount).labelsHidden()
                                .accessibilityLabel("Billing interval").frame(width: 50)
                                .multilineTextAlignment(.trailing)
                            Picker("Interval unit", selection: $intervalUnit) {
                                ForEach(BillingIntervalUnit.allCases) { Text("\($0.rawValue)s").tag($0) }
                            }
                            .labelsHidden().fixedSize()
                        }
                    }
                }
                GridRow {
                    Text("Remind me")
                    HStack(spacing: 8) {
                        TextField("Days", text: $leadDays).labelsHidden()
                            .accessibilityLabel("Days before renewal").frame(width: 50)
                            .multilineTextAlignment(.trailing)
                        Text("days before renewal").foregroundStyle(.secondary)
                    }
                }
                GridRow {
                    Color.clear.frame(width: 0, height: 0).accessibilityHidden(true)
                    Text("Enter 0 for the day of renewal. Reminders arrive at 9 AM.")
                        .font(TaskStyle.metadata).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .font(.system(size: 13))
            .textFieldStyle(.roundedBorder)

            if let message = saveError ?? validationMessage {
                Text(message).font(TaskStyle.metadata).foregroundStyle(TaskStyle.coral)
            }
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.buttonStyle(QuietButtonStyle()).keyboardShortcut(.cancelAction)
                Button("Save", action: save).buttonStyle(PrimaryButtonStyle()).keyboardShortcut(.defaultAction)
                    .disabled(trimmedName.isEmpty || parsedAmount == nil || schedule == nil || reminderLead == nil)
            }
        }
        .padding(24).frame(width: 500)
        .foregroundStyle(TaskStyle.text).background(TaskStyle.content).tint(TaskStyle.coral)
        .onAppear { nameFocused = subscription == nil }
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var parsedAmount: Decimal? {
        let separator = locale.decimalSeparator ?? "."
        let parts = amount.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: separator)
        guard parts.count <= 2, parts.joined().count <= 18, parts.last?.isEmpty == false else { return nil }
        let digits = parts.map { $0.compactMap(\.wholeNumberValue).map(String.init).joined() }
        guard zip(parts, digits).allSatisfy({ $0.count == $1.count }) else { return nil }
        return Decimal(string: digits.joined(separator: "."), locale: Locale(identifier: "en_US_POSIX"))
    }

    private var schedule: SubscriptionSchedule? {
        let due = SubscriptionSchedule.calendar.startOfDay(for: dueDay)
        if let unit = frequency.unit { return SubscriptionSchedule(firstDueDay: due, count: 1, unit: unit) }
        guard let count = MinuteText.value(intervalCount), (1...999).contains(count) else { return nil }
        return SubscriptionSchedule(firstDueDay: due, count: count, unit: intervalUnit)
    }

    private var reminderLead: Int? {
        MinuteText.value(leadDays).flatMap { (0...999).contains($0) ? $0 : nil }
    }

    private var validationMessage: String? {
        if !amount.isEmpty && parsedAmount == nil { return "Enter a valid amount without a currency symbol." }
        if schedule == nil { return "Enter a billing interval from 1 to 999." }
        if reminderLead == nil { return "Enter 0 to 999 days for the reminder." }
        return nil
    }

    private func save() {
        guard !trimmedName.isEmpty, let amount = parsedAmount, let schedule, let lead = reminderLead,
              let store = runtime.subscriptionStore else { return }
        do {
            try store.save(subscription, name: trimmedName, amount: amount, currencyCode: currency,
                           category: category, schedule: schedule, leadDays: lead)
            dismiss()
            Task { await runtime.subscriptionSaved() }
        } catch { saveError = "The subscription couldn’t be saved. \(error.localizedDescription)" }
    }
}
