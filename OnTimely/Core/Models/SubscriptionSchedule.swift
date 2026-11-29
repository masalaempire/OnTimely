import Foundation

enum BillingIntervalUnit: String, CaseIterable, Identifiable {
    case day, week, month, year

    var id: Self { self }

    var component: Calendar.Component {
        switch self {
        case .day, .week: .day
        case .month: .month
        case .year: .year
        }
    }
}

struct SubscriptionSchedule: Equatable {
    /// Billing dates are calendar days. Store them at midnight UTC so travel cannot change the date.
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.locale = .autoupdatingCurrent
        calendar.timeZone = .gmt
        return calendar
    }()

    let firstDueDay: Date
    let count: Int
    let unit: BillingIntervalUnit

    var description: String {
        switch (count, unit) {
        case (1, .week): "Weekly"
        case (1, .month): "Monthly"
        case (1, .year): "Yearly"
        case (1, _): "Every \(unit.rawValue)"
        default: "Every \(count) \(unit.rawValue)s"
        }
    }

    private var step: Int { count * (unit == .week ? 7 : 1) }

    static func billingDay(containing instant: Date, in localCalendar: Calendar = .autoupdatingCurrent) -> Date {
        // Copy the local day's Gregorian components even when macOS uses another display calendar.
        var gregorian = calendar
        gregorian.timeZone = localCalendar.timeZone
        let components = gregorian.dateComponents([.year, .month, .day], from: instant)
        return calendar.date(from: components) ?? calendar.startOfDay(for: instant)
    }

    func nextRenewal(onOrAfter day: Date) -> Date? {
        renewal(at: firstIndex(onOrAfter: day))
    }

    func renewals(in days: Range<Date>) -> [Date] {
        (firstIndex(onOrAfter: days.lowerBound)..<firstIndex(onOrAfter: days.upperBound)).compactMap(renewal(at:))
    }

    func renewalCount(in days: Range<Date>) -> Int {
        firstIndex(onOrAfter: days.upperBound) - firstIndex(onOrAfter: days.lowerBound)
    }

    func upcomingReminders(after now: Date, configuredAt: Date, leadDays: Int,
                           limit: Int, localCalendar: Calendar = .autoupdatingCurrent) -> [SubscriptionReminderDate] {
        guard limit > 0 else { return [] }
        let calendar = Self.calendar
        let today = Self.billingDay(containing: now, in: localCalendar)
        let threshold = calendar.date(byAdding: .day, value: leadDays, to: today) ?? today
        let start = firstIndex(onOrAfter: threshold)
        var result: [SubscriptionReminderDate] = []

        // If a reminder is configured inside its lead window, alert once for the nearest renewal.
        let configuredDay = Self.billingDay(containing: configuredAt, in: localCalendar)
        if let due = nextRenewal(onOrAfter: configuredDay),
           let preferred = Self.reminderTime(for: due, leadDays: leadDays, localCalendar: localCalendar),
           preferred <= configuredAt {
            let catchUp = Date(timeIntervalSince1970: ceil(configuredAt.timeIntervalSince1970) + 10)
            if catchUp > now { result.append(SubscriptionReminderDate(dueDay: due, fireDate: catchUp)) }
        }

        for index in start...(start + limit) {
            guard result.count < limit, let due = renewal(at: index) else { break }
            guard let fire = Self.reminderTime(for: due, leadDays: leadDays, localCalendar: localCalendar),
                  fire > now, fire > configuredAt else { continue }
            result.append(SubscriptionReminderDate(dueDay: due, fireDate: fire))
        }
        return result.sorted { $0.fireDate < $1.fireDate }
    }

    private static func reminderTime(for due: Date, leadDays: Int, localCalendar: Calendar) -> Date? {
        guard let day = calendar.date(byAdding: .day, value: -leadDays, to: due) else { return nil }
        var gregorian = calendar
        gregorian.timeZone = localCalendar.timeZone
        var components = calendar.dateComponents([.year, .month, .day], from: day)
        components.hour = 9
        return gregorian.date(from: components)
    }

    private func renewal(at index: Int) -> Date? {
        // Always advance from the original date. February clamps a 31st without shifting March.
        Self.calendar.date(byAdding: unit.component, value: index * step, to: firstDueDay)
    }

    private func firstIndex(onOrAfter day: Date) -> Int {
        guard day > firstDueDay else { return 0 }
        let calendar = Self.calendar
        // Comparing whole months or years avoids undercounting on dates like Jan 31 → Feb 28.
        let component = unit.component
        let anchor = calendar.dateInterval(of: component, for: firstDueDay)?.start ?? firstDueDay
        let target = calendar.dateInterval(of: component, for: day)?.start ?? day
        let distance = calendar.dateComponents([component], from: anchor, to: target).value(for: component) ?? 0
        let index = max(0, distance / step)
        guard let candidate = renewal(at: index), candidate < day else { return index }
        return index + 1
    }
}

struct SubscriptionReminderDate: Equatable {
    let dueDay: Date
    let fireDate: Date
}
