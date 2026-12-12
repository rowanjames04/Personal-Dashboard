import DashboardCore
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model
    @State private var chosenIndex: String?

    private var featured: String? { chosenIndex ?? model.indices.first?.symbol ?? model.watchlist.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 44) {
                HStack(alignment: .top, spacing: 36) {
                    VStack(alignment: .leading, spacing: 24) {
                        if let featured { PricePanel(symbol: featured, chartHeight: 310).id(featured) }
                        if model.indices.count > 1 { indices }
                    }
                    if !model.stocks.isEmpty { watchlist.frame(width: 350) }
                }
                if !model.articles.isEmpty { news }
                else if model.loadingNews { ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 160) }
            }
            .padding(28)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity)
        }
    }

    private var indices: some View {
        HStack(spacing: 8) {
            ForEach(model.indices) { quote in
                let chosen = quote.symbol == featured
                Button { chosenIndex = quote.symbol } label: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(quote.shortTitle).sans(13).foregroundStyle(chosen ? Theme.ink : Theme.muted)
                        Text(quote.changePercent.formatted(.number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false))) + "%")
                            .sans(15, .medium)
                            .foregroundStyle(quote.change >= 0 ? Theme.greenText : Theme.redText)
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(Theme.panel, in: .rect(cornerRadius: 10))
                    .overlay { if chosen { RoundedRectangle(cornerRadius: 10).strokeBorder(Theme.ink, lineWidth: 1.5) } }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
    }

    private var watchlist: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Watchlist") { model.page = .stocks }.padding(.horizontal, 10)
            VStack(spacing: 0) {
                ForEach(model.stocks.prefix(12)) { quote in
                    Button { model.open(quote.symbol) } label: { QuoteRow(symbol: quote.symbol, quote: quote) }.buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 6)
        .panel(12)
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
