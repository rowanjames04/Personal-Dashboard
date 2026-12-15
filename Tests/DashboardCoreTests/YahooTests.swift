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
        func quote(_ symbol: String, from baseline: Double, to price: Double) -> (String, Quote) {
            (symbol, Quote(symbol: symbol, name: symbol, exchange: "", currency: "USD", isIndex: false, price: price,
                           baseline: baseline, dayHigh: nil, dayLow: nil, yearHigh: nil, yearLow: nil, volume: nil,
                           asOf: .now, session: nil, fullDayPointCount: nil, points: []))
        }
        let symbols = ["NVDA", "WBC.AX", "NEW", "AMC", "HAS"]
        let quotes = Dictionary(uniqueKeysWithValues: [
            quote("NVDA", from: 200, to: 204), quote("WBC.AX", from: 40, to: 37),
            quote("AMC", from: 4, to: 3), quote("HAS", from: 100, to: 100),
        ])
        #expect(WatchlistSort.alphabetical.sorted(symbols, quotes: quotes) == ["AMC", "HAS", "NEW", "NVDA", "WBC.AX"])
        #expect(WatchlistSort.movePercent.sorted(symbols, quotes: quotes) == ["AMC", "WBC.AX", "NVDA", "HAS", "NEW"])
        #expect(WatchlistSort.moveAmount.sorted(symbols, quotes: quotes) == ["NVDA", "WBC.AX", "AMC", "HAS", "NEW"])
    }
}

@Suite struct MarketHoursTests {
    private func date(_ text: String) -> Date { try! Date(text, strategy: .iso8601) }

    @Test func findsTheNextOpening() {
        // Friday evening in New York, so Monday morning.
        #expect(StockMarket.wallStreet.nextOpen(after: date("2026-12-11T22:00:00Z")) == date("2026-12-14T14:30:00Z"))
        // Before the bell on a weekday, so later that day.
        #expect(StockMarket.wallStreet.nextOpen(after: date("2026-12-15T12:00:00Z")) == date("2026-12-15T14:30:00Z"))
        // Sydney is on daylight time in December: 10am is 11pm UTC the day before.
        #expect(StockMarket.asx.nextOpen(after: date("2026-12-15T06:00:00Z")) == date("2026-12-15T23:00:00Z"))
        // Saturday in Sydney.
        #expect(StockMarket.asx.nextOpen(after: date("2026-12-12T01:00:00Z")) == date("2026-12-13T23:00:00Z"))
        #expect(StockMarket.asx.close(after: date("2026-12-15T01:00:00Z")) == date("2026-12-15T05:00:00Z"))
    }
}

@Suite struct HoldingTests {
    @Test func worksOutGains() {
        let holding = Holding(shares: 12.5, averagePrice: 40)
        #expect(holding.cost == 500)
        #expect(holding.value(at: 50) == 625)
        #expect(holding.change(at: 50) == 10)
        #expect(holding.gain(at: 50) == 125)
        #expect(holding.percent(at: 50) == 25)
        #expect(holding.gain(at: 30) == -125)
        #expect(holding.percent(at: 30) == -25)
        #expect(Holding(shares: 1, averagePrice: 0).percent(at: 5) == 0)
    }
}
