import Foundation
import Testing
@testable import OnTimelyCore

struct SubscriptionSpendingForecastTests {
    @Test func mixesCurrenciesInTheSameCategoryAndSupportsAnUnbilledDisplayCurrency() throws {
        let today = day(2026, 11, 29)
        let period = today..<day(2027, 11, 29)
        let rates = try CurrencyRateTable.decodeFrankfurter(Data("""
            [
              {"date":"2026-11-28","base":"USD","quote":"EUR","rate":0.9},
              {"date":"2026-11-29","base":"USD","quote":"TWD","rate":32},
              {"date":"2026-11-29","base":"USD","quote":"JPY","rate":160}
            ]
            """.utf8))
        let subscriptions = [
            subscription(amount: 10, currency: "USD", category: .entertainment, due: today, unit: .month),
            subscription(amount: 800, currency: "TWD", category: .entertainment, due: today, unit: .year),
            subscription(amount: 9, currency: "EUR", category: .software, due: today, count: 3, unit: .month)
        ]

        let inTWD = SubscriptionSpendingForecast(subscriptions: subscriptions, during: period, in: "TWD", rates: rates)
        #expect(inTWD.slices.map(\.category) == [.entertainment, .software])
        #expect(inTWD.slices.map(\.amount) == [4_640, 1_280])
        #expect(inTWD.total == 5_920)
        #expect(inTWD.rateDay == day(2026, 11, 28))
        #expect(inTWD.missingCurrencies.isEmpty)

        let inJPY = SubscriptionSpendingForecast(subscriptions: subscriptions, during: period, in: "JPY", rates: rates)
        #expect(inJPY.total == 29_600)
        #expect(subscriptions.map(\.currencyCode) == ["USD", "TWD", "EUR"])
    }

    @Test func aMissingRateWithholdsTheTotalButZeroAndOutOfRangePaymentsNeedNoRate() {
        let today = day(2026, 11, 29)
        let period = today..<day(2027, 11, 29)
        let subscriptions = [
            subscription(amount: 10, currency: "TWD", category: .other, due: today, unit: .month),
            subscription(amount: 0, currency: "EUR", category: .software, due: today, unit: .month),
            subscription(amount: 8, currency: "JPY", category: .education, due: period.upperBound, unit: .year)
        ]
        let sameCurrency = SubscriptionSpendingForecast(subscriptions: subscriptions, during: period, in: "TWD", rates: nil)
        #expect(sameCurrency.total == 120)
        #expect(sameCurrency.rateDay == nil)
        #expect(sameCurrency.missingCurrencies.isEmpty)

        let paidEUR = subscription(amount: 1, currency: "EUR", category: .education, due: today, unit: .year)
        let incomplete = SubscriptionSpendingForecast(subscriptions: subscriptions + [paidEUR],
                                                       during: period, in: "TWD", rates: nil)
        #expect(incomplete.missingCurrencies == ["EUR", "TWD"])
        #expect(incomplete.slices.isEmpty)
    }

    private func day(_ year: Int, _ month: Int, _ day: Int) -> Date {
        SubscriptionSchedule.calendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    private func subscription(amount: Decimal, currency: String, category: SubscriptionCategory,
                              due: Date, count: Int = 1, unit: BillingIntervalUnit) -> TrackedSubscription {
        TrackedSubscription(name: currency, amount: amount, currencyCode: currency, category: category,
                            schedule: SubscriptionSchedule(firstDueDay: due, count: count, unit: unit), leadDays: 3)
    }
}
