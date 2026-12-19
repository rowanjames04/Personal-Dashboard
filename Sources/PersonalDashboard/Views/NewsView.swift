import DashboardCore
import SwiftUI

struct NewsView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""

    private var shown: [Article] {
        model.articles.filter {
            (model.newsCategory == nil || $0.source.category == model.newsCategory)
                && (search.isEmpty || $0.title.localizedStandardContains(search)
                    || $0.summary.localizedStandardContains(search) || $0.source.name.localizedStandardContains(search))
        }
    }

    var body: some View {
        @Bindable var model = model
        let articles = shown
        // The lead is the newest story with a summary, one with a picture if there is one.
        let lead = search.isEmpty ? articles.first { !$0.summary.isEmpty && $0.imageURL != nil } ?? articles.first { !$0.summary.isEmpty } : nil
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 16) {
                    PillPicker(options: [nil] + NewsCategory.allCases.map(Optional.some), selection: $model.newsCategory) { $0?.rawValue ?? "All" }
                        .fixedSize()
                    Spacer(minLength: 0)
                    SearchField(prompt: "Search stories", text: $search).frame(maxWidth: 240)
                }
                .padding(.bottom, 20)
                if !model.failedSources.isEmpty {
                    let names = NewsSource.all.filter { model.failedSources.contains($0.id) }.map(\.name)
                    Notice(text: "Couldn’t load \(names.formatted()).").padding(.bottom, 12)
                }
                if let lead { LeadStory(article: lead).padding(.bottom, 16) }
                // The next two stories with pictures get a card each, so the page has a clear second tier.
                let featured = search.isEmpty ? Array(articles.filter { $0 != lead && $0.imageURL != nil }.prefix(2)) : []
                if featured.count == 2 {
                    SectionTitle(title: "Top stories").padding(.bottom, 12)
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(featured) { FeatureCard(article: $0) }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 28)
                    SectionTitle(title: "More stories").padding(.bottom, 12)
                }
                let rest = articles.filter { $0 != lead && (featured.count < 2 || !featured.contains($0)) }
                ForEach(rest) { article in
                    ArticleRow(article: article, showsSummary: true, card: true).padding(.bottom, 10)
                }
                if articles.isEmpty {
                    if model.loadingNews {
                        ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 240)
                    } else if search.isEmpty {
                        EmptyMessage(title: "No stories", detail: "Turn on sources in Settings, or refresh.")
                    } else {
                        EmptyMessage(title: "No matches", detail: "Nothing mentions “\(search)”.")
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }
}
