import Charts
import DashboardCore
import SwiftUI

struct StocksView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false

    var body: some View {
        @Bindable var model = model
        HStack(spacing: 0) {
            List(selection: $model.selectedSymbol) {
                ForEach(model.watchlist, id: \.self) { symbol in
                    WatchlistRow(symbol: symbol, quote: model.quotes[symbol])
                        .tag(symbol)
                        .contextMenu { Button("Remove from Watchlist", role: .destructive) { model.remove(symbol) } }
                }
            }
            .onDeleteCommand { if let symbol = model.selectedSymbol { model.remove(symbol) } }
            .frame(width: 270)
            Divider()
            if let symbol = model.selectedSymbol {
                StockDetail(symbol: symbol).id(symbol)
            } else {
                ContentUnavailableView("No stock selected", systemImage: "chart.line.uptrend.xyaxis",
                                       description: Text("Pick one from your watchlist, or add a new ticker."))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Stocks")
        .toolbar {
            ToolbarItem {
                Button("Add Ticker", systemImage: "plus") { adding = true }
                    .help("Add a ticker to your watchlist")
                    .popover(isPresented: $adding, arrowEdge: .bottom) { AddTicker() }
            }
        }
        .onAppear { if model.selectedSymbol == nil { model.selectedSymbol = model.stocks.first?.symbol ?? model.watchlist.first } }
    }
}

private struct WatchlistRow: View {
    let symbol: String
    let quote: Quote?

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(quote?.shortTitle ?? symbol).font(.headline).lineLimit(1)
                Text(quote.map { $0.isIndex ? "Index" : $0.name } ?? "No price yet")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            if let quote {
                VStack(alignment: .trailing, spacing: 2) {
                    Text(quote.format(quote.price)).monospacedDigit()
                    ChangeLabel(quote: quote).font(.caption)
                }
            }
        }
        .padding(.vertical, 5)
    }
}

private struct AddTicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var matches: [SymbolMatch] = []
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField("Company or ticker", text: $text)
                .textFieldStyle(.roundedBorder)
                .onSubmit { if let first = matches.first { choose(first) } }
            if let message { Text(message).font(.callout).foregroundStyle(.secondary) }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(matches) { match in
                        Button { choose(match) } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(match.symbol).font(.headline)
                                    Text(match.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                                Spacer()
                                Text("\(match.kind), \(match.exchange)").font(.caption).foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 6)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding()
        .frame(width: 340, height: 320, alignment: .top)
        .task(id: text) {
            let query = text.trimmingCharacters(in: .whitespaces)
            guard !query.isEmpty else { matches = []; message = nil; return }
            do {
                try await Task.sleep(for: .milliseconds(250))
                let found = try await model.market.search(query)
                try Task.checkCancellation()
                matches = found
                message = found.isEmpty ? "Nothing found for “\(query)”." : nil
            } catch {
                if !Task.isCancelled { message = "Search failed. \(error.localizedDescription)" }
            }
        }
    }

    private func choose(_ match: SymbolMatch) {
        model.add(match.symbol)
        dismiss()
    }
}

private struct StockDetail: View {
    @Environment(AppModel.self) private var model
    let symbol: String
    @State private var range = ChartRange.day
    @State private var history: Quote?
    @State private var loadedRange: ChartRange?
    @State private var error: String?

    /// The live watchlist quote covers today; other ranges are fetched on demand.
    private var shown: Quote? { range == .day ? model.quotes[symbol] : history }

    var body: some View {
        ScrollView {
            if let quote = model.quotes[symbol] {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(quote.name).font(.title2.weight(.semibold))
                        Text("\(quote.symbol), \(quote.exchange)").foregroundStyle(.secondary)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(quote.format(quote.price)).font(.system(size: 34, weight: .semibold)).monospacedDigit()
                        if let shown { ChangeLabel(quote: shown, showsAmount: true).font(.title3) }
                        Text(range == .day ? (quote.isMarketOpen() ? "today" : "last session") : "over \(range.rawValue)").foregroundStyle(.secondary)
                    }
                    Picker("Range", selection: $range) {
                        ForEach(ChartRange.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 360, alignment: .leading)
                    chart
                    stats(quote)
                }
                .padding(24)
            } else if let error = model.marketError {
                ContentUnavailableView("Couldn’t load \(symbol)", systemImage: "wifi.exclamationmark", description: Text(error))
            } else {
                ProgressView().padding(80).frame(maxWidth: .infinity)
            }
        }
        .frame(maxWidth: .infinity)
        .task(id: range) {
            error = nil
            guard range != .day else { return }
            do {
                history = try await model.market.quote(for: symbol, range: range)
                loadedRange = range
            } catch {
                if !Task.isCancelled { self.error = error.localizedDescription }
            }
        }
    }

    @ViewBuilder private var chart: some View {
        if let error {
            ContentUnavailableView("Couldn’t load this range", systemImage: "wifi.exclamationmark", description: Text(error))
                .frame(height: 300)
        } else if let shown, !shown.points.isEmpty {
            // Until a new range arrives, the old one stays on screen dimmed.
            let current = range == .day || loadedRange == range
            PriceChart(quote: shown, range: range == .day ? .day : loadedRange ?? range)
                .frame(height: 300)
                .opacity(current ? 1 : 0.4)
        } else {
            ProgressView().frame(maxWidth: .infinity, minHeight: 300)
        }
    }

    private func stats(_ quote: Quote) -> some View {
        let price = { (value: Double?) in value.map(quote.format) ?? "–" }
        let rows: [(String, String)] = [
            ("Previous close", quote.format(quote.baseline)),
            ("Day low", price(quote.dayLow)), ("Day high", price(quote.dayHigh)),
            ("52-week low", price(quote.yearLow)), ("52-week high", price(quote.yearHigh)),
            ("Volume", quote.volume.map { $0.formatted(.number.notation(.compactName).precision(.significantDigits(3))) } ?? "–"),
        ]
        return VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: 16) {
                ForEach(rows, id: \.0) { label, value in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(label).font(.callout).foregroundStyle(.secondary)
                        Text(value).font(.body.weight(.medium)).monospacedDigit()
                    }
                }
            }
            Text("Last trade \(quote.asOf.formatted(date: .abbreviated, time: .shortened)), from \(model.market.name). Prices may be delayed.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
}

/// X is the point's position, not its date, so nights and weekends don't leave gaps.
private struct PriceChart: View {
    let quote: Quote
    let range: ChartRange
    @State private var hovered: Int?

    var body: some View {
        let points = quote.points
        let prices = points.map(\.price) + (range == .day ? [quote.baseline] : [])
        let low = prices.min()!, high = prices.max()!
        let padding = max((high - low) * 0.06, high * 0.0005)
        let floor = low - padding
        let last = max(points.count - 1, quote.fullDayPointCount ?? 1, 1)

        Chart {
            ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                AreaMark(x: .value("Time", index), yStart: .value("Floor", floor), yEnd: .value("Price", point.price))
                    .foregroundStyle(quote.tint.opacity(0.08))
                LineMark(x: .value("Time", index), y: .value("Price", point.price))
                    .foregroundStyle(quote.tint)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
            if range == .day { RuleY(value: quote.baseline) }
            if let hovered, points.indices.contains(hovered) {
                let point = points[hovered]
                RuleMark(x: .value("Time", hovered))
                    .foregroundStyle(Color.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 1))
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(quote.format(point.price)).font(.headline).monospacedDigit()
                            Text(label(point.date, detailed: true)).font(.caption).foregroundStyle(.secondary)
                        }
                        .padding(8)
                        .background(.regularMaterial, in: .rect(cornerRadius: 6))
                    }
                PointMark(x: .value("Time", hovered), y: .value("Price", point.price))
                    .foregroundStyle(quote.tint)
                    .symbolSize(60)
            }
        }
        .chartXScale(domain: 0...last)
        .chartYScale(domain: floor...(high + padding))
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { value in
                // A label at the far right edge would be clipped.
                if let index = value.as(Int.self), points.indices.contains(index), Double(index) < Double(last) * 0.94 {
                    AxisValueLabel { Text(label(points[index].date, detailed: false)) }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 5)) {
                AxisGridLine().foregroundStyle(.primary.opacity(0.08))
                AxisValueLabel()
            }
        }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Color.clear.contentShape(.rect).onContinuousHover { phase in
                    guard case .active(let location) = phase, let plot = proxy.plotFrame,
                          let x: Double = proxy.value(atX: location.x - geometry[plot].origin.x)
                    else { hovered = nil; return }
                    hovered = min(max(Int(x.rounded()), 0), points.count - 1)
                }
            }
        }
        .accessibilityLabel("\(quote.name) price, \(range.rawValue)")
    }

    private func label(_ date: Date, detailed: Bool) -> String {
        switch range {
        case .day: date.formatted(date: .omitted, time: .shortened)
        case .week: detailed ? date.formatted(.dateTime.weekday().hour().minute()) : date.formatted(.dateTime.weekday().day())
        case .month, .halfYear: date.formatted(.dateTime.day().month())
        case .year: detailed ? date.formatted(date: .abbreviated, time: .omitted) : date.formatted(.dateTime.month().year(.twoDigits))
        case .fiveYears: detailed ? date.formatted(date: .abbreviated, time: .omitted) : date.formatted(.dateTime.year())
        }
    }
}
