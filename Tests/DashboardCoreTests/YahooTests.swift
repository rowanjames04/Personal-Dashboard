import Foundation
import Testing
@testable import DashboardCore

@Suite struct YahooTests {
    @Test func skipsMissingPointsAndUsesPreviousClose() throws {
        let json = """
        {"chart":{"result":[{"meta":{"symbol":"X","regularMarketPrice":110,"regularMarketTime":300,"previousClose":100,
        "chartPreviousClose":90,"currentTradingPeriod":{"regular":{"start":0,"end":23400}}},
        "timestamp":[0,300,600],"indicators":{"quote":[{"close":[101,null,110]}]}}]}}
        """
        let day = try YahooProvider.decodeQuote(Data(json.utf8), range: .day)
        #expect(day.points.map(\.price) == [101, 110])
        #expect(day.changePercent == 10)
        #expect(day.fullDayPointCount == 78)
        #expect(day.isMarketOpen(at: Date(timeIntervalSince1970: 100)))
        #expect(!day.isMarketOpen(at: Date(timeIntervalSince1970: 23400)))
        #expect(try YahooProvider.decodeQuote(Data(json.utf8), range: .year).baseline == 90)
    }

    @Test(arguments: [("NVDA", StockMarket.wallStreet), ("BRK-B", .wallStreet), ("WBC.AX", .asx),
                      ("WBC.NZ", nil), ("^GSPC", nil), ("AUDUSD=X", nil), ("BTC-USD", nil)])
    func sortsSymbolsByMarket(symbol: String, market: StockMarket?) {
        #expect(StockMarket(symbol: symbol) == market)
    }

    @Test func sortsWatchlist() {
        let symbols = ["NVDA", "WBC.AX", "NEW", "AMC", "HAS"]
        let changes = ["NVDA": 1.5, "WBC.AX": -3.2, "AMC": 1.5, "HAS": 0]
        #expect(WatchlistSort.added.sorted(symbols, changes: changes) == symbols)
        #expect(WatchlistSort.alphabetical.sorted(symbols, changes: changes) == ["AMC", "HAS", "NEW", "NVDA", "WBC.AX"])
        #expect(WatchlistSort.movement.sorted(symbols, changes: changes) == ["WBC.AX", "AMC", "NVDA", "HAS", "NEW"])
    }
}
