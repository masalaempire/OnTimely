import Foundation
import SwiftData

enum SubscriptionCategory: String, CaseIterable, Identifiable {
    case entertainment = "Entertainment"
    case software = "Software"
    case cloud = "Cloud & storage"
    case education = "Education"
    case membership = "Memberships"
    case other = "Other"

    var id: Self { self }
}

@Model
final class TrackedSubscription {
    @Attribute(.unique) var id: UUID
    var name: String
    var amount: Decimal
    var currencyCode: String
    var categoryValue: String
    var firstDueDay: Date
    var intervalCount: Int
    var intervalUnit: String
    var leadDays: Int
    var reminderRevision: UUID
    var reminderConfiguredAt: Date

    init(name: String, amount: Decimal, currencyCode: String, category: SubscriptionCategory,
         schedule: SubscriptionSchedule, leadDays: Int, now: Date = .now) {
        id = UUID()
        self.name = name
        self.amount = amount
        self.currencyCode = currencyCode
        categoryValue = category.rawValue
        firstDueDay = schedule.firstDueDay
        intervalCount = schedule.count
        intervalUnit = schedule.unit.rawValue
        self.leadDays = leadDays
        reminderRevision = UUID()
        reminderConfiguredAt = now
    }

    var category: SubscriptionCategory { SubscriptionCategory(rawValue: categoryValue) ?? .other }

    var schedule: SubscriptionSchedule {
        SubscriptionSchedule(firstDueDay: firstDueDay, count: intervalCount,
                             unit: BillingIntervalUnit(rawValue: intervalUnit) ?? .month)
    }
}
