import Charts
import DashboardCore
import SwiftUI

extension ChartRange {
    var label: String {
        switch self {
        case .day: "D"
        case .week: "W"
        case .month: "M"
        case .halfYear: "6M"
        case .year: "Y"
        case .fiveYears: "5Y"
        }
    }

    var period: String {
        switch self {
        case .day: "today"
        case .week: "past 5 days"
        case .month: "past month"
        case .halfYear: "past 6 months"
        case .year: "past year"
        case .fiveYears: "past 5 years"
        }
    }
}

/// Price, change, chart and range picker for one symbol. Pointing at the chart shows that
/// moment's price in the headline.
struct PricePanel: View {
    @Environment(AppModel.self) private var model
    let symbol: String
    var chartHeight: CGFloat = 280
    @State private var range = ChartRange.day
    @State private var history: Quote?
    @State private var loadedRange: ChartRange?
    @State private var error: String?
    @State private var hovered: Int?

    /// The live watchlist quote covers today; other ranges are fetched on demand. Until one
    /// arrives, the previous chart stays up, dimmed.
    private var isCurrent: Bool { range == .day || loadedRange == range }
    private var shownRange: ChartRange { range == .day ? .day : loadedRange ?? .day }
    private var shown: Quote? { shownRange == .day ? model.quotes[symbol] : history }

    var body: some View {
        if let live = model.quotes[symbol], let shown {
            VStack(alignment: .leading, spacing: 16) {
                header(live: live, shown: shown)
                Group {
                    if let error {
                        EmptyMessage(title: "Couldn’t load this range", detail: error)
                    } else if shown.points.isEmpty {
                        EmptyMessage(title: "No chart yet", detail: "There are no trades for this period.")
                    } else {
                        PriceChart(quote: shown, range: shownRange, hovered: $hovered).opacity(isCurrent ? 1 : 0.35)
                    }
                }
                .frame(height: chartHeight)
                PillPicker(options: ChartRange.allCases, selection: $range) { $0.label }
            }
            .task(id: range) { await load() }
        } else if let error = model.marketError {
            EmptyMessage(title: "Couldn’t load \(symbol)", detail: error).frame(height: chartHeight + 140)
        } else {
            ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: chartHeight + 140)
        }
    }

    private func header(live: Quote, shown: Quote) -> some View {
        let point = hovered.flatMap { shown.points.indices.contains($0) ? shown.points[$0] : nil }
        let price = point?.price ?? live.price
        let period = shownRange == .day && !live.isMarketOpen() ? "last session" : shownRange.period
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Badge(text: live.shortTitle, size: 28)
                Text(live.shortTitle).sans(15, .medium).foregroundStyle(Theme.ink)
                if !live.isIndex { Text(live.companyName).sans(15).foregroundStyle(Theme.muted) }
            }
            .lineLimit(1)
            Text(live.format(price)).serif(46).foregroundStyle(Theme.ink)
            ChangeLine(quote: shown, price: price, period: point.map { shownRange.describe($0.date, detailed: true) } ?? period)
        }
    }

    private func load() async {
        error = nil
        hovered = nil
        guard range != .day else { return }
        do {
            let result = try await model.market.quote(for: symbol, range: range)
            history = result
            loadedRange = range
        } catch {
            if !Task.isCancelled { self.error = error.localizedDescription }
        }
    }
}

/// X is the point's position, not its date, so nights and weekends don't leave gaps.
private struct PriceChart: View {
    let quote: Quote
    let range: ChartRange
    @Binding var hovered: Int?

    var body: some View {
        let points = quote.points
        let prices = points.map(\.price) + (range == .day ? [quote.baseline] : [])
        let low = prices.min()!, high = prices.max()!
        let padding = max((high - low) * 0.1, high * 0.0005)
        let last = max(points.count - 1, quote.fullDayPointCount ?? 1, 1)
        let marked = hovered.flatMap { points.indices.contains($0) ? $0 : nil } ?? points.count - 1
        let color = quote.change >= 0 ? Theme.green : Theme.red

        Chart {
            if range == .day {
                RuleMark(y: .value("Previous close", quote.baseline))
                    .foregroundStyle(Theme.muted.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 4]))
            }
            if hovered != nil {
                RuleMark(x: .value("Time", marked)).foregroundStyle(Theme.line).lineStyle(StrokeStyle(lineWidth: 1))
            }
            ForEach(Array(points.enumerated()), id: \.offset) { index, point in
                LineMark(x: .value("Time", index), y: .value("Price", point.price))
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineJoin: .round))
            }
            PointMark(x: .value("Time", marked), y: .value("Price", points[marked].price))
                .foregroundStyle(color.opacity(0.25)).symbolSize(260)
            PointMark(x: .value("Time", marked), y: .value("Price", points[marked].price))
                .foregroundStyle(color).symbolSize(60)
        }
        .chartXScale(domain: 0...last, range: .plotDimension(endPadding: 12))
        .chartYScale(domain: (low - padding)...(high + padding))
        .chartYAxis {
            AxisMarks(position: .trailing, values: .automatic(desiredCount: 4)) {
                AxisValueLabel().font(.custom("Helvetica Neue", fixedSize: 11)).foregroundStyle(Theme.muted)
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { value in
                // A label at the far right edge would be clipped.
                if let index = value.as(Int.self), points.indices.contains(index), Double(index) < Double(last) * 0.94 {
                    AxisValueLabel { Text(range.describe(points[index].date, detailed: false)).sans(11).foregroundStyle(Theme.muted) }
                }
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
        .accessibilityLabel("\(quote.name) price, \(range.period)")
    }
}

extension ChartRange {
    fileprivate func describe(_ date: Date, detailed: Bool) -> String {
        switch self {
        case .day: date.formatted(date: .omitted, time: .shortened)
        case .week: detailed ? date.formatted(.dateTime.weekday().hour().minute()) : date.formatted(.dateTime.weekday().day())
        case .month, .halfYear: date.formatted(.dateTime.day().month())
        case .year: detailed ? date.formatted(date: .abbreviated, time: .omitted) : date.formatted(.dateTime.month().year(.twoDigits))
        case .fiveYears: detailed ? date.formatted(date: .abbreviated, time: .omitted) : date.formatted(.dateTime.year())
        }
    }
}
