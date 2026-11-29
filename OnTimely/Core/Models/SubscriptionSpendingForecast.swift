import Foundation

struct SubscriptionSpendingForecast {
    struct Contribution: Identifiable {
        let id: UUID
        let name: String
        let renewalCount: Int
        let amount: Decimal
    }

    struct Slice: Identifiable {
        let category: SubscriptionCategory
        let contributions: [Contribution]
        var id: SubscriptionCategory { category }
        var amount: Decimal { contributions.reduce(0) { $0 + $1.amount } }
    }

    let slices: [Slice]
    let missingCurrencies: Set<String>
    let rateDay: Date?

    var total: Decimal { slices.reduce(0) { $0 + $1.amount } }

    init(subscriptions: [TrackedSubscription], during days: Range<Date>, in currency: String, rates: CurrencyRateTable?) {
        let rateTable = rates ?? CurrencyRateTable(quotes: [:], fetchedAt: .distantPast)
        var contributions: [SubscriptionCategory: [Contribution]] = [:]
        var missing: Set<String> = []
        var oldestRateDay: Date?

        for subscription in subscriptions {
            let renewalCount = subscription.schedule.renewalCount(in: days)
            let amount = subscription.amount * Decimal(renewalCount)
            guard amount > 0 else { continue }

            let source = subscription.currencyCode
            let converted: Decimal
            if source == currency {
                converted = amount
            } else {
                let sourceUnits = rateTable.unitsPerUSD(for: source)
                let destinationUnits = rateTable.unitsPerUSD(for: currency)
                guard let sourceUnits, let destinationUnits else {
                    if sourceUnits == nil { missing.insert(source) }
                    if destinationUnits == nil { missing.insert(currency) }
                    continue
                }
                converted = amount * destinationUnits / sourceUnits
                for day in [rateTable.quotes[source]?.day, rateTable.quotes[currency]?.day].compactMap({ $0 }) {
                    oldestRateDay = min(oldestRateDay ?? day, day)
                }
            }
            contributions[subscription.category, default: []].append(
                Contribution(id: subscription.id, name: subscription.name, renewalCount: renewalCount, amount: converted)
            )
        }

        missingCurrencies = missing
        rateDay = oldestRateDay
        // Withhold the chart if a positive payment was missing a rate, to avoid a partial total.
        if missing.isEmpty {
            slices = contributions.map { category, items in
                Slice(category: category, contributions: items.sorted { left, right in
                    if left.amount != right.amount { return left.amount > right.amount }
                    if left.name != right.name { return left.name < right.name }
                    return left.id.uuidString < right.id.uuidString
                })
            }.sorted { left, right in
                left.amount == right.amount ? left.category.rawValue < right.category.rawValue : left.amount > right.amount
            }
        } else {
            slices = []
        }
    }
}
