import AppKit
import Charts
import DashboardCore
import SwiftUI

extension Color {
    static let gain = adaptive(light: 0x006C10, dark: 0x53C556)
    static let loss = adaptive(light: 0xC42B2C, dark: 0xFF6B66)

    private static func adaptive(light: Int, dark: Int) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                           blue: CGFloat(hex & 255) / 255, alpha: 1)
        })
    }
}

extension Quote {
    var tint: Color { change == 0 ? .secondary : change > 0 ? .gain : .loss }
    /// Indices are tickers like ^GSPC, which nobody reads.
    var shortTitle: String {
        let common = ["^IXIC": "Nasdaq", "^DJI": "Dow Jones", "^VIX": "VIX"]
        return isIndex ? common[symbol] ?? name : symbol
    }

    func format(_ value: Double) -> String {
        let digits = abs(value) < 1 && value != 0 ? 4 : 2
        guard !isIndex, let currency, currency.count == 3, currency == currency.uppercased() else {
            return value.formatted(.number.precision(.fractionLength(digits)))
        }
        return value.formatted(.currency(code: currency).presentation(.narrow).precision(.fractionLength(digits)))
    }
}

extension Date {
    var ago: String {
        let minutes = Int(Date.now.timeIntervalSince(self) / 60)
        switch minutes {
        case ..<1: return "now"
        case ..<60: return "\(minutes)m ago"
        case ..<1440: return "\(minutes / 60)h ago"
        case ..<10080: return "\(minutes / 1440)d ago"
        default: return formatted(.dateTime.day().month())
        }
    }
}

struct ChangeLabel: View {
    let quote: Quote
    var showsAmount = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: quote.change == 0 ? "minus" : quote.change > 0 ? "arrow.up" : "arrow.down")
                .imageScale(.small)
                .accessibilityLabel(quote.change > 0 ? "Up" : quote.change < 0 ? "Down" : "Unchanged")
            if showsAmount { Text(quote.format(abs(quote.change))) }
            Text(showsAmount ? "(\(percent))" : percent)
        }
        .fontWeight(.medium)
        .monospacedDigit()
        .foregroundStyle(quote.tint)
    }

    private var percent: String { abs(quote.changePercent).formatted(.number.precision(.fractionLength(2))) + "%" }
}

struct Sparkline: View {
    let quote: Quote

    var body: some View {
        let prices = quote.points.map(\.price)
        let low = min(prices.min() ?? 0, quote.baseline), high = max(prices.max() ?? 1, quote.baseline)
        Chart {
            RuleY(value: quote.baseline)
            ForEach(Array(prices.enumerated()), id: \.offset) { index, price in
                LineMark(x: .value("Time", index), y: .value("Price", price))
            }
            .foregroundStyle(quote.tint)
            .lineStyle(StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
        .chartXScale(domain: 0...max(prices.count - 1, quote.fullDayPointCount ?? 1, 1))
        .chartYScale(domain: low...max(high, low + 0.0001))
        .chartXAxis(.hidden)
        .chartYAxis(.hidden)
        .accessibilityHidden(true)
    }
}

/// Dashed line at the previous close.
struct RuleY: ChartContent {
    let value: Double
    var body: some ChartContent {
        RuleMark(y: .value("Previous close", value))
            .foregroundStyle(Color.secondary.opacity(0.6))
            .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
    }
}

struct Card: ViewModifier {
    @State private var hovering = false
    var interactive = false

    func body(content: Content) -> some View {
        content
            .background(Color(nsColor: .controlBackgroundColor), in: .rect(cornerRadius: 10))
            .overlay {
                RoundedRectangle(cornerRadius: 10)
                    .strokeBorder(.primary.opacity(interactive && hovering ? 0.25 : 0.09))
            }
            .contentShape(.rect(cornerRadius: 10))
            .onHover { hovering = $0 }
    }
}

extension View {
    func card(interactive: Bool = false) -> some View { modifier(Card(interactive: interactive)) }
}

struct ArticleRow: View {
    @Environment(AppModel.self) private var model
    let article: Article
    var showsSummary = false
    var showsImage = true

    var body: some View {
        Button { model.open(article) } label: {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(article.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(model.isRead(article) ? .secondary : .primary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if showsSummary, !article.summary.isEmpty {
                        Text(article.summary).font(.callout).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Text("\(article.source.name), \(article.date.ago)").font(.caption).foregroundStyle(.secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if showsImage, let image = article.imageURL {
                    Thumbnail(url: image).frame(width: 84, height: 56).clipShape(.rect(cornerRadius: 6))
                }
            }
            .padding(.vertical, 10)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .help(article.url.absoluteString)
        .contextMenu {
            Button("Open in Browser") { model.open(article) }
            if let comments = article.commentsURL {
                Button("Open Hacker News Discussion") { NSWorkspace.shared.open(comments) }
            }
            Button("Copy Link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(article.url.absoluteString, forType: .string)
            }
        }
    }
}

struct Thumbnail: View {
    let url: URL
    var body: some View {
        Color.primary.opacity(0.06)
            .overlay {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}
