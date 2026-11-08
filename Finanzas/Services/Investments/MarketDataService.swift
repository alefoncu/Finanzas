import Foundation

enum MarketRange: String, CaseIterable, Identifiable {
    case oneMonth, threeMonths, oneYear, all
    var id: String { rawValue }

    var label: String {
        switch self {
        case .oneMonth: return loc("1M")
        case .threeMonths: return loc("3M")
        case .oneYear: return loc("1Y")
        case .all: return loc("ALL")
        }
    }

    /// First date shown, or `nil` for the whole history.
    func startDate(now: Date, calendar: Calendar = .current) -> Date? {
        switch self {
        case .oneMonth: return calendar.date(byAdding: .month, value: -1, to: now)
        case .threeMonths: return calendar.date(byAdding: .month, value: -3, to: now)
        case .oneYear: return calendar.date(byAdding: .year, value: -1, to: now)
        case .all: return nil
        }
    }
}

struct MarketQuote: Equatable {
    let symbol: String
    let price: Double
    let currencyCode: String
    let date: Date
}

struct MarketPricePoint: Identifiable, Equatable {
    let date: Date
    let price: Double
    var id: Date { date }
}

enum MarketDataError: LocalizedError {
    case noData(symbol: String)

    var errorDescription: String? {
        switch self {
        case .noData(let symbol): return loc("No price data for %@.", symbol)
        }
    }
}

/// Providers are replaceable: the UI only ever talks to this protocol.
protocol MarketDataService {
    func quote(for symbol: String) async throws -> MarketQuote
    func priceHistory(for symbol: String, range: MarketRange) async throws -> [MarketPricePoint]
}

/// V1 provider: prices are the ones the user entered by hand (price updates and trades).
struct ManualMarketDataService: MarketDataService {
    struct SymbolData {
        let currencyCode: String
        let points: [MarketPricePoint]
    }

    private let data: [String: SymbolData]
    private let now: Date

    init(data: [String: SymbolData], now: Date = Date()) {
        self.data = data
        self.now = now
    }

    static func make(
        positions: [InvestmentPosition],
        entries: [PriceEntry],
        transactions: [InvestmentTransaction],
        now: Date = Date()
    ) -> ManualMarketDataService {
        var result: [String: SymbolData] = [:]
        for position in positions {
            let points = PriceHistory.points(for: position, entries: entries, transactions: transactions)
                .map { MarketPricePoint(date: $0.date, price: $0.price) }
            result[position.symbol.uppercased()] = SymbolData(currencyCode: position.currencyCode, points: points)
        }
        return ManualMarketDataService(data: result, now: now)
    }

    func quote(for symbol: String) async throws -> MarketQuote {
        guard let entry = data[symbol.uppercased()], let last = entry.points.last else {
            throw MarketDataError.noData(symbol: symbol)
        }
        return MarketQuote(symbol: symbol, price: last.price, currencyCode: entry.currencyCode, date: last.date)
    }

    func priceHistory(for symbol: String, range: MarketRange) async throws -> [MarketPricePoint] {
        guard let entry = data[symbol.uppercased()], !entry.points.isEmpty else {
            throw MarketDataError.noData(symbol: symbol)
        }
        guard let start = range.startDate(now: now) else { return entry.points }
        return entry.points.filter { $0.date >= start }
    }
}
