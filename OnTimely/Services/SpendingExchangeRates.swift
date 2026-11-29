import Foundation
import Observation

@MainActor
@Observable
final class SpendingExchangeRates {
    private static let cacheKey = "payments.exchangeRates.usd.v1"
    private static let refreshInterval: TimeInterval = 6 * 60 * 60
    private static let endpoint = URL(string: "https://api.frankfurter.dev/v2/rates?base=USD")!

    private(set) var table: CurrencyRateTable?
    private(set) var isRefreshing = false
    private(set) var refreshFailed = false

    init() {
        if let saved = UserDefaults.standard.data(forKey: Self.cacheKey) {
            table = try? JSONDecoder().decode(CurrencyRateTable.self, from: saved)
        }
    }

    func refresh(force: Bool = false) async {
        guard !isRefreshing, !Task.isCancelled else { return }
        if !force, let table, (0..<Self.refreshInterval).contains(Date.now.timeIntervalSince(table.fetchedAt)) { return }

        isRefreshing = true
        defer { isRefreshing = false }
        do {
            // Fetch the public USD table. All billing amounts and currency selections stay on-device.
            let request = URLRequest(url: Self.endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 12)
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let response = response as? HTTPURLResponse, (200..<300).contains(response.statusCode) else {
                throw URLError(.badServerResponse)
            }
            let latest = try CurrencyRateTable.decodeFrankfurter(data)
            try Task.checkCancellation()
            table = latest
            refreshFailed = false
            if let saved = try? JSONEncoder().encode(latest) {
                UserDefaults.standard.set(saved, forKey: Self.cacheKey)
            }
        } catch {
            if !Task.isCancelled { refreshFailed = true }
        }
    }
}
