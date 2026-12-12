import DashboardCore
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                header
                if model.quotes.isEmpty {
                    if let error = model.marketError {
                        Label(error, systemImage: "exclamationmark.triangle").foregroundStyle(.secondary)
                    } else {
                        ProgressView("Loading prices…").frame(maxWidth: .infinity, minHeight: 160)
                    }
                }
                if !model.indices.isEmpty { indices }
                if !model.stocks.isEmpty { watchlist }
                if model.articles.isEmpty {
                    if model.loadingNews { ProgressView("Loading news…").frame(maxWidth: .infinity, minHeight: 160) }
                } else {
                    news
                }
            }
            .padding(24)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity)
        }
        .navigationTitle("Overview")
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide))).font(.largeTitle.bold())
            Spacer()
            if !model.quotes.isEmpty { MarketStatus() }
        }
    }

    private var indices: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 180), spacing: 12)], spacing: 12) {
            ForEach(model.indices) { quote in
                Button { model.open(quote.symbol) } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(quote.shortTitle).font(.callout).foregroundStyle(.secondary).lineLimit(1)
                        HStack(alignment: .firstTextBaseline) {
                            Text(quote.format(quote.price)).font(.title3.weight(.semibold)).monospacedDigit()
                            Spacer(minLength: 4)
                            ChangeLabel(quote: quote).font(.callout)
                        }
                    }
                    .padding(12)
                    .card(interactive: true)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var watchlist: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Watchlist") { model.page = .stocks }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 12)], spacing: 12) {
                ForEach(model.stocks) { quote in
                    Button { model.open(quote.symbol) } label: {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(quote.symbol).font(.headline)
                                Text(quote.name).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Sparkline(quote: quote).frame(height: 44)
                            HStack(alignment: .firstTextBaseline) {
                                Text(quote.format(quote.price)).font(.title3.weight(.semibold)).monospacedDigit()
                                Spacer(minLength: 4)
                                ChangeLabel(quote: quote).font(.callout)
                            }
                        }
                        .padding(14)
                        .card(interactive: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var news: some View {
        let ai = model.articles.filter { $0.source.category == .ai }
        let rest = model.articles.filter { $0.source.category != .ai }
        return HStack(alignment: .top, spacing: 32) {
            NewsColumn(title: "Latest", articles: NewsService.varied(rest, count: 8, perSource: 1), showsImages: true)
            NewsColumn(title: NewsCategory.ai.rawValue, articles: NewsService.varied(ai, count: 8, perSource: 2), showsImages: false)
        }
    }
}

private struct NewsColumn: View {
    @Environment(AppModel.self) private var model
    let title: String
    let articles: [Article]
    let showsImages: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            SectionHeader(title) { model.page = .news }
            ForEach(articles) { article in
                ArticleRow(article: article, showsImage: showsImages)
                if article != articles.last { Divider() }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

private struct SectionHeader: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.title2.weight(.semibold))
            Spacer()
            Button("See All", action: action).buttonStyle(.link)
        }
    }
}

struct MarketStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 6) {
            if let error = model.marketError {
                Image(systemName: "exclamationmark.triangle")
                Text(error)
            } else {
                Image(systemName: model.anyMarketOpen ? "circle.fill" : "moon.fill")
                    .imageScale(.small)
                    .foregroundStyle(model.anyMarketOpen ? Color.gain : .secondary)
                Text(model.anyMarketOpen ? "Market open" : "Market closed")
                if let updated = model.quotesUpdated {
                    Text("Updated \(updated.formatted(date: .omitted, time: .shortened))")
                }
            }
        }
        .font(.callout)
        .foregroundStyle(.secondary)
    }
}
