import Foundation
import SwiftData

/// Requests contain public instrument identifiers only, never holdings or transactions.
struct DailyMarketPrices {
    struct Close: Equatable { let price: Double; let currency: String; let date: Date }
    static func symbolKey(_ id: UUID) -> String { "market.symbol.\(id.uuidString)" }

    static func decode(_ data: Data, now: Date = Date()) throws -> Close {
        let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let chart = root?["chart"] as? [String: Any],
              let result = (chart["result"] as? [[String: Any]])?.first,
              let meta = result["meta"] as? [String: Any], let currency = meta["currency"] as? String,
              let timestamps = result["timestamp"] as? [Double],
              let indicators = result["indicators"] as? [String: Any],
              let quotes = (indicators["quote"] as? [[String: Any]])?.first,
              let closes = quotes["close"] as? [Any] else { throw MarketDataError.noData(symbol: "") }
        // Use completed days only: today's changing bar is never treated as a closing price.
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let today = calendar.startOfDay(for: now)
        for index in timestamps.indices.reversed() where index < closes.count {
            let date = Date(timeIntervalSince1970: timestamps[index])
            if date < today, let price = closes[index] as? Double, price.isFinite, price > 0 {
                return Close(price: price, currency: currency.uppercased(), date: date)
            }
        }
        throw MarketDataError.noData(symbol: "")
    }

    static func fetch(_ symbol: String) async throws -> Close {
        var components = URLComponents(string: "https://query2.finance.yahoo.com")!
        components.path = "/v8/finance/chart/" + symbol
        components.queryItems = [URLQueryItem(name: "interval", value: "1d"), URLQueryItem(name: "range", value: "1mo")]
        guard let url = components.url else { throw MarketDataError.noData(symbol: symbol) }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Mozilla/5.0 Finanzas/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200 else {
            throw MarketDataError.noData(symbol: symbol)
        }
        return try decode(data)
    }
}

@MainActor
final class DailyPriceCoordinator {
    static let shared = DailyPriceCoordinator()
    private var running = false
    private var lastAttempt: [UUID: Date] = [:]
    private(set) var status = ""

    func refresh(context: ModelContext, force: Bool = false) async -> String {
        guard !running else { return status }
        running = true
        defer { running = false }
        let positions: [InvestmentPosition]
        do { positions = try context.fetch(FetchDescriptor<InvestmentPosition>()) }
        catch { return loc("Could not save market prices.") }
        var updated = 0
        var failed = 0
        var rates: [String: DailyMarketPrices.Close] = [:]
        for position in positions where position.quantity > 0 && position.hasCompleteValuation {
            let key = DailyMarketPrices.symbolKey(position.id)
            guard let symbol = UserDefaults.standard.string(forKey: key), !symbol.isEmpty else { continue }
            if !force, let attempt = lastAttempt[position.id], Date().timeIntervalSince(attempt) < 3600 { continue }
            lastAttempt[position.id] = Date()
            do {
                let quote = try await DailyMarketPrices.fetch(symbol)
                guard quote.currency == position.currencyCode.uppercased(),
                      UserDefaults.standard.string(forKey: key) == symbol, !position.isDeleted else {
                    failed += 1; continue
                }
                var fx = 1.0
                if quote.currency != "EUR" {
                    let rate: DailyMarketPrices.Close
                    if let cached = rates[quote.currency] { rate = cached }
                    else { rate = try await DailyMarketPrices.fetch(quote.currency + "EUR=X"); rates[quote.currency] = rate }
                    guard rate.currency == "EUR", abs(rate.date.timeIntervalSince(quote.date)) < 4 * 86400 else {
                        failed += 1; continue
                    }
                    fx = rate.price
                }
                guard quote.date > position.lastPriceUpdate else { continue }
                let oldPrice = position.currentPrice, oldFX = position.currentFXRateToEUR, oldDate = position.lastPriceUpdate
                position.currentPrice = quote.price
                position.currentFXRateToEUR = fx
                position.lastPriceUpdate = quote.date
                let entry = PriceEntry(symbol: position.symbol, date: quote.date, price: quote.price, fxRateToEUR: fx)
                context.insert(entry)
                do { try context.save(); updated += 1 }
                catch {
                    context.delete(entry)
                    position.currentPrice = oldPrice; position.currentFXRateToEUR = oldFX; position.lastPriceUpdate = oldDate
                    failed += 1
                }
            } catch { failed += 1 }
        }
        status = failed > 0 ? loc("Some prices could not be updated. Previous values were kept.") :
            (updated > 0 ? loc("Daily closing prices updated.") : loc("No newer closing prices available."))
        return status
    }
}
