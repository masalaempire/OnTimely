import Foundation
import Testing
@testable import OnTimelyCore

struct SubscriptionScheduleTests {
    @Test func monthlyRenewalsKeepTheOriginalDayAfterFebruary() {
        let schedule = SubscriptionSchedule(firstDueDay: day(2026, 1, 31), count: 1, unit: .month)
        #expect(schedule.nextRenewal(onOrAfter: day(2026, 2, 1)) == day(2026, 2, 28))
        #expect(schedule.renewals(in: day(2026, 2, 28)..<day(2026, 5, 1)) ==
                [day(2026, 2, 28), day(2026, 3, 31), day(2026, 4, 30)])
    }

    @Test func leapDayReturnsInLeapYears() {
        let schedule = SubscriptionSchedule(firstDueDay: day(2024, 2, 29), count: 1, unit: .year)
        #expect(schedule.nextRenewal(onOrAfter: day(2027, 2, 1)) == day(2027, 2, 28))
        #expect(schedule.nextRenewal(onOrAfter: day(2027, 3, 1)) == day(2028, 2, 29))
    }

    @Test func customIntervalsAndForecastsUseActualRenewals() {
        let schedule = SubscriptionSchedule(firstDueDay: day(2026, 1, 31), count: 3, unit: .month)
        let window = day(2026, 4, 30)..<day(2027, 4, 30)
        #expect(schedule.renewalCount(in: window) == 4)
        #expect(schedule.renewals(in: window) == [day(2026, 4, 30), day(2026, 7, 31), day(2026, 10, 31), day(2027, 1, 31)])

        let biweekly = SubscriptionSchedule(firstDueDay: day(2026, 1, 1), count: 2, unit: .week)
        #expect(biweekly.nextRenewal(onOrAfter: day(2026, 2, 1)) == day(2026, 2, 12))
        #expect(biweekly.renewalCount(in: day(2025, 1, 1)..<day(2026, 1, 1)) == 0)
    }

    @Test func reminderUsesLocalMorningAcrossDaylightSavingTime() throws {
        var localCalendar = SubscriptionSchedule.calendar
        localCalendar.timeZone = try #require(TimeZone(identifier: "America/Los_Angeles"))
        let schedule = SubscriptionSchedule(firstDueDay: day(2026, 3, 10), count: 1, unit: .month)
        let now = day(2026, 3, 1)
        let reminders = schedule.upcomingReminders(after: now, configuredAt: now, leadDays: 2,
                                                   limit: 2, localCalendar: localCalendar)
        #expect(reminders == [
            SubscriptionReminderDate(dueDay: day(2026, 3, 10), fireDate: day(2026, 3, 8, hour: 16)),
            SubscriptionReminderDate(dueDay: day(2026, 4, 10), fireDate: day(2026, 4, 8, hour: 16))
        ])
        #expect(SubscriptionSchedule.billingDay(containing: day(2026, 3, 8, hour: 2), in: localCalendar) == day(2026, 3, 7))
    }

    @Test func insideLeadWindowDoesNotReplayTheSameRenewal() {
        let calendar = SubscriptionSchedule.calendar
        let configuredAt = day(2026, 11, 29, hour: 18)
        let schedule = SubscriptionSchedule(firstDueDay: day(2026, 11, 30), count: 1, unit: .month)
        let pending = schedule.upcomingReminders(after: configuredAt, configuredAt: configuredAt, leadDays: 3,
                                                 limit: 2, localCalendar: calendar)
        #expect(pending.first == SubscriptionReminderDate(dueDay: day(2026, 11, 30),
                                                           fireDate: configuredAt.addingTimeInterval(10)))
        let next = schedule.upcomingReminders(after: configuredAt.addingTimeInterval(30), configuredAt: configuredAt,
                                              leadDays: 3, limit: 2, localCalendar: calendar)
        #expect(next.first == SubscriptionReminderDate(dueDay: day(2026, 12, 30), fireDate: day(2026, 12, 27, hour: 9)))
    }

    private func day(_ year: Int, _ month: Int, _ day: Int, hour: Int = 0) -> Date {
        SubscriptionSchedule.calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
}
