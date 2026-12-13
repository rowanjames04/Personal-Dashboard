import DashboardCore
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model
    /// As many rows as fit beside the chart.
    private static let listed = 10
    private var hidden: Int { max(model.watchlist.count - Self.listed, 0) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 44) {
                HStack(alignment: .top, spacing: 36) {
                    if let symbol = model.shownSymbol { PricePanel(symbol: symbol, chartHeight: hidden > 0 ? 424 : 396).id(symbol) }
                    if !model.watchlist.isEmpty { watchlist.frame(width: 350) }
                }
                if !model.articles.isEmpty { news }
                else if model.loadingNews { ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 160) }
            }
            .padding(28)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity)
        }
    }

    private var watchlist: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Watchlist", action: openStocks).padding(.horizontal, 10)
            VStack(spacing: 0) {
                ForEach(model.watchlist.prefix(Self.listed), id: \.self) { symbol in
                    let selected = symbol == model.shownSymbol
                    Button { model.selectedSymbol = symbol } label: {
                        QuoteRow(symbol: symbol, quote: model.quotes[symbol], selected: selected)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            if hidden > 0 {
                Button("\(hidden) more", action: openStocks)
                    .buttonStyle(.plain).sans(13, .medium).foregroundStyle(Theme.greenText)
                    .padding(.horizontal, 10).padding(.bottom, 4)
            }
        }
        .padding(.top, 6)
        .panel(12)
    }

    private func openStocks() {
        model.stockMarket = nil
        model.page = .stocks
    }

    private var news: some View {
        // The lead is the newest tech or AI story with enough text to fill the panel.
        let lead = model.articles.first { [.ai, .tech].contains($0.source.category) && !$0.summary.isEmpty }
        let others = model.articles.filter { $0 != lead }
        let latest = NewsService.varied(others.filter { $0.source.category != .ai }, count: 6, perSource: 1)
        let ai = NewsService.varied(others.filter { $0.source.category == .ai }, count: 9, perSource: 2)
        return HStack(alignment: .top, spacing: 36) {
            VStack(alignment: .leading, spacing: 24) {
                if let lead { LeadStory(article: lead) }
                column("Latest", .none, latest, images: true)
            }
            column(NewsCategory.ai.rawValue, .ai, ai, images: false).frame(width: 350)
        }
    }

    private func column(_ title: String, _ category: NewsCategory?, _ articles: [Article], images: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            SectionTitle(title: title) {
                model.newsCategory = category
                model.page = .news
            }
            .padding(.bottom, 4)
            ForEach(articles) { article in
                ArticleRow(article: article, showsImage: images)
                if article != articles.last { Rule() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}
