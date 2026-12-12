import Foundation

/// Yahoo Finance's unofficial JSON endpoints. No key, no guarantees.
public struct YahooProvider: MarketDataProvider {
    public let name = "Yahoo Finance"
    private let session: URLSession
    private static let host = "https://query1.finance.yahoo.com"

    public init(session: URLSession = .shared) { self.session = session }

    public func quote(for symbol: String, range: ChartRange) async throws -> Quote {
        let allowed = CharacterSet.alphanumerics.union(.init(charactersIn: "-._="))
        let path = symbol.addingPercentEncoding(withAllowedCharacters: allowed) ?? symbol
        let (span, interval) = Self.parameters(for: range)
        let url = URL(string: "\(Self.host)/v8/finance/chart/\(path)?range=\(span)&interval=\(interval)&includePrePost=false")!
        do {
            return try Self.decodeQuote(await get(url), range: range)
        } catch MarketDataError.badResponse(404) {
            throw MarketDataError.unknownSymbol(symbol)
        }
    }

    public func search(_ text: String) async throws -> [SymbolMatch] {
        var parts = URLComponents(string: "\(Self.host)/v1/finance/search")!
        parts.queryItems = [.init(name: "q", value: text), .init(name: "quotesCount", value: "8"), .init(name: "newsCount", value: "0")]
        let response = try JSONDecoder().decode(SearchResponse.self, from: await get(parts.url!))
        return response.quotes.compactMap { item in
            guard let symbol = item.symbol else { return nil }
            return SymbolMatch(symbol: symbol, name: item.longname ?? item.shortname ?? symbol,
                               exchange: item.exchDisp ?? "", kind: item.typeDisp ?? "")
        }
    }

    private func get(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 429 { throw MarketDataError.rateLimited }
        guard status == 200 else { throw MarketDataError.badResponse(status) }
        return data
    }

    private static func parameters(for range: ChartRange) -> (String, String) {
        switch range {
        case .day: ("1d", "5m")
        case .week: ("5d", "30m")
        case .month: ("1mo", "1d")
        case .halfYear: ("6mo", "1d")
        case .year: ("1y", "1d")
        case .fiveYears: ("5y", "1wk")
        }
    }

    static func decodeQuote(_ data: Data, range: ChartRange) throws -> Quote {
        guard let result = try JSONDecoder().decode(ChartResponse.self, from: data).chart.result?.first else {
            throw MarketDataError.badResponse(200)
        }
        let meta = result.meta
        let closes = result.indicators.quote.first?.close ?? []
        let points = zip(result.timestamp ?? [], closes).compactMap { time, close in
            close.map { PricePoint(date: Date(timeIntervalSince1970: time), price: $0) }
        }
        let regular = meta.currentTradingPeriod?.regular
        let session = regular.flatMap { $0.end > $0.start
            ? DateInterval(start: Date(timeIntervalSince1970: $0.start), end: Date(timeIntervalSince1970: $0.end)) : nil }
        let baseline = (range == .day ? meta.previousClose : nil) ?? meta.chartPreviousClose ?? points.first?.price
        return Quote(
            symbol: meta.symbol, name: meta.longName ?? meta.shortName ?? meta.symbol,
            exchange: meta.fullExchangeName ?? "", currency: meta.currency,
            isIndex: meta.instrumentType == "INDEX", price: meta.regularMarketPrice,
            baseline: baseline ?? meta.regularMarketPrice,
            dayHigh: meta.regularMarketDayHigh, dayLow: meta.regularMarketDayLow,
            yearHigh: meta.fiftyTwoWeekHigh, yearLow: meta.fiftyTwoWeekLow,
            volume: meta.regularMarketVolume, asOf: Date(timeIntervalSince1970: meta.regularMarketTime),
            session: session, fullDayPointCount: range == .day ? session.map { Int($0.duration / 300) } : nil,
            points: points)
    }
}

private struct ChartResponse: Decodable {
    struct Chart: Decodable { let result: [Result]? }
    struct Result: Decodable { let meta: Meta; let timestamp: [Double]?; let indicators: Indicators }
    struct Indicators: Decodable { let quote: [Series] }
    struct Series: Decodable { let close: [Double?]? }
    struct Periods: Decodable { let regular: Period? }
    struct Period: Decodable { let start: Double; let end: Double }
    struct Meta: Decodable {
        let symbol: String, regularMarketPrice: Double, regularMarketTime: Double
        let currency, fullExchangeName, instrumentType, longName, shortName: String?
        let previousClose, chartPreviousClose, regularMarketDayHigh, regularMarketDayLow: Double?
        let fiftyTwoWeekHigh, fiftyTwoWeekLow, regularMarketVolume: Double?
        let currentTradingPeriod: Periods?
    }
    let chart: Chart
}

private struct SearchResponse: Decodable {
    struct Item: Decodable { let symbol, longname, shortname, exchDisp, typeDisp: String? }
    let quotes: [Item]
}
