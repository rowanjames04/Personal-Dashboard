import Foundation

public enum ChartRange: String, CaseIterable, Identifiable, Sendable {
    case day = "1D", week = "5D", month = "1M", halfYear = "6M", year = "1Y", fiveYears = "5Y"
    public var id: String { rawValue }
}

public struct PricePoint: Sendable, Equatable {
    public let date: Date
    public let price: Double
    public init(date: Date, price: Double) {
        self.date = date
        self.price = price
    }
}

/// A symbol's current price plus the price series for one chart range.
public struct Quote: Identifiable, Sendable {
    public var id: String { symbol }
    public let symbol: String
    public let name: String
    public let exchange: String
    public let currency: String?
    public let isIndex: Bool
    public let price: Double
    /// Close before the first point of the series: yesterday's close for `.day`.
    public let baseline: Double
    public let dayHigh: Double?
    public let dayLow: Double?
    public let yearHigh: Double?
    public let yearLow: Double?
    public let volume: Double?
    public let asOf: Date
    public let session: DateInterval?
    /// How many points a full trading day holds, so a partial day doesn't stretch to full width.
    public let fullDayPointCount: Int?
    public let points: [PricePoint]

    public var change: Double { price - baseline }
    public var changePercent: Double { baseline == 0 ? 0 : change / baseline * 100 }
    public func isMarketOpen(at date: Date = .now) -> Bool { session.map { $0.start <= date && date < $0.end } ?? false }
}

/// Where a stock trades, read from Yahoo's symbol format: "WBC.AX" is the ASX, "NVDA" is the US.
public enum StockMarket: String, CaseIterable, Identifiable, Sendable {
    case wallStreet = "Wall St", asx = "ASX"
    public var id: String { rawValue }

    /// Nil for anything else: other exchanges, indices, currencies and futures.
    public init?(symbol: String) {
        if symbol.hasSuffix(".AX") {
            self = .asx
        } else if symbol.contains(where: { ".^=".contains($0) }) || symbol.hasSuffix("-USD") {
            return nil
        } else {
            self = .wallStreet
        }
    }

    /// Normal trading hours, in the exchange's own time zone.
    public var timeZone: TimeZone { TimeZone(identifier: self == .asx ? "Australia/Sydney" : "America/New_York")! }
    private var opens: (hour: Int, minute: Int) { self == .asx ? (10, 0) : (9, 30) }
    private var closes: (hour: Int, minute: Int) { (16, 0) }

    /// The next weekday opening after `date`. Public holidays aren't known, so on one this is a day early.
    public func nextOpen(after date: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let today = calendar.startOfDay(for: date)
        for offset in 0..<8 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today),
                  !calendar.isDateInWeekend(day),
                  let open = calendar.date(bySettingHour: opens.hour, minute: opens.minute, second: 0, of: day),
                  open > date else { continue }
            return open
        }
        return date
    }

    /// When the session that's open at `date` closes.
    public func close(after date: Date) -> Date {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let close = calendar.date(bySettingHour: closes.hour, minute: closes.minute, second: 0, of: date) ?? date
        return close > date ? close : date
    }
}

/// The order of the watchlist on Stocks. The raw values are saved in the app's preferences.
public enum WatchlistSort: String, CaseIterable, Identifiable, Sendable {
    case alphabetical, movePercent, moveAmount
    public var id: String { rawValue }

    /// Up and down count the same for moves, and symbols without a price go last.
    /// `.moveAmount` compares plain numbers, so A$1 counts the same as US$1.
    public func sorted(_ symbols: [String], quotes: [String: Quote]) -> [String] {
        let size: (String) -> Double
        switch self {
        case .alphabetical: return symbols.sorted()
        case .movePercent: size = { quotes[$0].map { abs($0.changePercent) } ?? -1 }
        case .moveAmount: size = { quotes[$0].map { abs($0.change) } ?? -1 }
        }
        return symbols.sorted { (size($0), $1) > (size($1), $0) }
    }
}

public struct SymbolMatch: Identifiable, Sendable {
    public var id: String { symbol }
    public let symbol: String
    public let name: String
    public let exchange: String
    public let kind: String
}

public enum MarketDataError: LocalizedError, Equatable {
    case unknownSymbol(String), rateLimited, badResponse(Int)
    public var errorDescription: String? {
        switch self {
        case .unknownSymbol(let symbol): "No price data for \(symbol)."
        case .rateLimited: "The price source is limiting requests. Slowing down."
        case .badResponse(let code): "The price source returned an error (\(code))."
        }
    }
}

/// The only thing the app knows about a price source. Add a provider by conforming to this
/// and swapping it in `AppModel`.
public protocol MarketDataProvider: Sendable {
    var name: String { get }
    func quote(for symbol: String, range: ChartRange) async throws -> Quote
    func search(_ text: String) async throws -> [SymbolMatch]
}

/// The shares the user owns of one stock. Kept in the app's preferences, never in the repo.
public struct Holding: Codable, Equatable, Sendable {
    public var shares: Double
    /// What one share cost on average, in the stock's own currency.
    public var averagePrice: Double

    public init(shares: Double, averagePrice: Double) {
        self.shares = shares
        self.averagePrice = averagePrice
    }

    public var cost: Double { shares * averagePrice }
    public func value(at price: Double) -> Double { shares * price }
    /// Per share, against what was paid.
    public func change(at price: Double) -> Double { price - averagePrice }
    public func gain(at price: Double) -> Double { shares * change(at: price) }
    public func percent(at price: Double) -> Double { averagePrice == 0 ? 0 : change(at: price) / averagePrice * 100 }
}
