import Foundation

struct CurrencyRateTable: Codable {
    static let baseCurrency = "USD"

    struct Quote: Codable {
        let unitsPerUSD: Decimal
        let day: Date
    }

    let quotes: [String: Quote]
    let fetchedAt: Date

    func unitsPerUSD(for currency: String) -> Decimal? {
        currency == Self.baseCurrency ? 1 : quotes[currency]?.unitsPerUSD
    }

    static func decodeFrankfurter(_ data: Data, fetchedAt: Date = .now) throws -> Self {
        let rows = try JSONDecoder().decode([FrankfurterRate].self, from: data)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withFullDate]
        formatter.timeZone = .gmt

        var quotes: [String: Quote] = [:]
        for row in rows where row.base == baseCurrency && row.rate > 0 {
            guard let day = formatter.date(from: row.date) else { continue }
            if let previous = quotes[row.quote], previous.day > day { continue }
            quotes[row.quote] = Quote(unitsPerUSD: row.rate, day: day)
        }
        guard !quotes.isEmpty else { throw URLError(.cannotParseResponse) }
        return Self(quotes: quotes, fetchedAt: fetchedAt)
    }

    private struct FrankfurterRate: Decodable {
        let base: String
        let quote: String
        let rate: Decimal
        let date: String
    }
}
