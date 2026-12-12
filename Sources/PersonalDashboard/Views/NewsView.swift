import DashboardCore
import SwiftUI

struct NewsView: View {
    @Environment(AppModel.self) private var model
    @State private var category: NewsCategory?
    @State private var search = ""

    private var shown: [Article] {
        model.articles.filter {
            (category == nil || $0.source.category == category)
                && (search.isEmpty || $0.title.localizedStandardContains(search)
                    || $0.summary.localizedStandardContains(search) || $0.source.name.localizedStandardContains(search))
        }
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                Picker("Category", selection: $category) {
                    Text("All").tag(NewsCategory?.none)
                    ForEach(NewsCategory.allCases) { Text($0.rawValue).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.bottom, 12)
                if !model.failedSources.isEmpty {
                    let names = NewsSource.all.filter { model.failedSources.contains($0.id) }.map(\.name)
                    Label("Couldn’t load \(names.formatted()).", systemImage: "exclamationmark.triangle")
                        .font(.callout).foregroundStyle(.secondary).padding(.bottom, 8)
                }
                ForEach(shown) { article in
                    ArticleRow(article: article, showsSummary: true)
                    Divider()
                }
            }
            .padding(24)
            .frame(maxWidth: 820)
            .frame(maxWidth: .infinity)
        }
        .overlay {
            if shown.isEmpty {
                if model.loadingNews { ProgressView() }
                else if !search.isEmpty { ContentUnavailableView.search(text: search) }
                else { ContentUnavailableView("No stories", systemImage: "newspaper", description: Text("Turn on sources in Settings, or refresh.")) }
            }
        }
        .searchable(text: $search, prompt: "Search stories")
        .navigationTitle("News")
    }
}
