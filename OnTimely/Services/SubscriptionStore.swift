import Foundation
import SwiftData

@MainActor
final class SubscriptionStore {
    private let context: ModelContext

    init(context: ModelContext) {
        self.context = context
    }

    func all() throws -> [TrackedSubscription] {
        try context.fetch(FetchDescriptor<TrackedSubscription>())
    }

    func subscription(id: UUID) throws -> TrackedSubscription? {
        var descriptor = FetchDescriptor<TrackedSubscription>(predicate: #Predicate { $0.id == id })
        descriptor.fetchLimit = 1
        return try context.fetch(descriptor).first
    }

    func save(_ existing: TrackedSubscription?, name: String, amount: Decimal, currencyCode: String,
              category: SubscriptionCategory, schedule: SubscriptionSchedule, leadDays: Int, now: Date = .now) throws {
        if let existing {
            let scheduleChanged = existing.schedule != schedule || existing.leadDays != leadDays
            if scheduleChanged { existing.reminderConfiguredAt = now }
            if scheduleChanged || existing.name != name { existing.reminderRevision = UUID() }
            existing.name = name
            existing.amount = amount
            existing.currencyCode = currencyCode
            existing.categoryValue = category.rawValue
            existing.firstDueDay = schedule.firstDueDay
            existing.intervalCount = schedule.count
            existing.intervalUnit = schedule.unit.rawValue
            existing.leadDays = leadDays
        } else {
            context.insert(TrackedSubscription(name: name, amount: amount, currencyCode: currencyCode,
                                               category: category, schedule: schedule, leadDays: leadDays, now: now))
        }
        try commit()
    }

    func delete(_ subscription: TrackedSubscription) throws {
        context.delete(subscription)
        try commit()
    }

    private func commit() throws {
        do { try context.save() }
        catch { context.rollback(); throw error }
    }
}
