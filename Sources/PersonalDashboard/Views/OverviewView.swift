import DashboardCore
import SwiftUI

struct OverviewView: View {
    @Environment(AppModel.self) private var model
    /// As many rows as fit beside the chart.
    private static let listed = 10
    private var hidden: Int { max(model.watchlist.count - Self.listed, 0) }
    @State private var editing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 44) {
                HStack {
                    if editing {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Arrange your Overview").serif(30).foregroundStyle(Theme.ink)
                            Text("Drag sections into the order you want. Switch off any you don’t need.").sans(14).foregroundStyle(Theme.muted)
                        }
                    }
                    Spacer()
                    Button { withAnimation(.easeOut(duration: 0.2)) { editing.toggle() } } label: {
                        Label(editing ? "Done" : "Edit", systemImage: editing ? "checkmark" : "slider.horizontal.3")
                    }
                    .buttonStyle(PillButton(kind: editing ? .ink : .quiet))
                    .help(editing ? "Finish arranging" : "Move or hide the sections of this page")
                }
                .padding(.bottom, editing ? 0 : -28)
                if editing {
                    SectionEditor()
                } else {
                    let shown = model.overviewOrder.filter { !model.hiddenSections.contains($0) }
                    ForEach(shown) { section($0) }
                    if shown.isEmpty {
                        EmptyMessage(title: "Nothing to show", detail: "Use Edit to switch some sections back on.")
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder private func section(_ section: OverviewSection) -> some View {
        switch section {
        case .stocks:
            if !model.watchlist.isEmpty {
                HStack(alignment: .top, spacing: 36) {
                    if let symbol = model.shownSymbol { PricePanel(symbol: symbol, chartHeight: hidden > 0 ? 424 : 396).id(symbol) }
                    watchlist.frame(width: 350)
                }
            }
        case .news:
            if !model.articles.isEmpty { news }
            else if model.loadingNews { ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 160) }
        case .books: CoverShelf(kind: .book)
        case .games: CoverShelf(kind: .game)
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
        // The lead is the newest tech or AI story with a summary, one with a picture if there is one.
        let leads = model.articles.filter { [.ai, .tech].contains($0.source.category) && !$0.summary.isEmpty }
        let lead = leads.first { $0.imageURL != nil } ?? leads.first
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

/// The sections as cards to drag into order, each with a switch to show or hide it.
private struct SectionEditor: View {
    @Environment(AppModel.self) private var model
    @State private var dragging: OverviewSection?

    var body: some View {
        VStack(spacing: 10) {
            ForEach(model.overviewOrder) { section in
                card(section)
                    .onDrag {
                        dragging = section
                        return NSItemProvider(object: section.rawValue as NSString)
                    }
                    .onDrop(of: [.text], delegate: Reorder(target: section, dragging: $dragging, model: model))
            }
        }
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    private func card(_ section: OverviewSection) -> some View {
        let shown = !model.hiddenSections.contains(section)
        let index = model.overviewOrder.firstIndex(of: section) ?? 0
        return HStack(spacing: 14) {
            Image(systemName: "line.3.horizontal")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.muted)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(section.title).sans(16, .medium).foregroundStyle(shown ? Theme.ink : Theme.muted)
                Text(shown ? section.detail : "Hidden").sans(13).foregroundStyle(Theme.muted)
            }
            Spacer()
            HStack(spacing: 2) {
                arrow("chevron.up", "Move \(section.title) up", disabled: index == 0) { model.move(section, by: -1) }
                arrow("chevron.down", "Move \(section.title) down", disabled: index == model.overviewOrder.count - 1) { model.move(section, by: 1) }
            }
            Toggle("Show \(section.title)", isOn: Binding(get: { shown }, set: { model.setHidden(section, !$0) }))
                .toggleStyle(GreenSwitch())
                .labelsHidden()
        }
        .padding(.horizontal, 16)
        .frame(height: 64)
        .background(Theme.raised, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
        .opacity(dragging == section ? 0.4 : 1)
        .contentShape(.rect)
        .help("Drag to move")
    }

    private func arrow(_ name: String, _ label: String, disabled: Bool, action: @escaping () -> Void) -> some View {
        Button { withAnimation(.easeOut(duration: 0.2), action) } label: {
            Image(systemName: name).font(.system(size: 12, weight: .semibold)).frame(width: 28, height: 28).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(Theme.ink)
        .disabled(disabled)
        .opacity(disabled ? 0.3 : 1)
        .accessibilityLabel(label)
    }

    /// Moves the dragged card as soon as it passes over another, so the list shows where it will land.
    private struct Reorder: DropDelegate {
        let target: OverviewSection
        @Binding var dragging: OverviewSection?
        let model: AppModel

        func dropEntered(info: DropInfo) {
            guard let dragging, dragging != target else { return }
            withAnimation(.easeOut(duration: 0.2)) { model.move(dragging, to: target) }
        }

        func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

        func performDrop(info: DropInfo) -> Bool {
            dragging = nil
            return true
        }
    }
}

/// The next few books or games still to do, as covers.
private struct CoverShelf: View {
    @Environment(AppModel.self) private var model
    let kind: BacklogItem.Kind

    var body: some View {
        let waiting = model.backlog.items.filter { $0.kind == kind && $0.finished == nil }
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(title: kind == .book ? "Books to read" : "Games to play") { model.page = .backlog }
            if waiting.isEmpty {
                Text(kind == .book ? "No books on your list. Add some on Backlog." : "No games on your list. Add some on Backlog.")
                    .sans(14).foregroundStyle(Theme.muted).padding(.vertical, 8)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(waiting.prefix(12)) { item in
                            Button { model.page = .backlog } label: { ShelfItem(item: item) }
                                .buttonStyle(.plain)
                                .help(item.creator.isEmpty ? item.title : "\(item.title), \(item.creator)")
                        }
                    }
                    .padding(.bottom, 6)
                }
                .scrollIndicators(.never)
            }
        }
    }
}

private struct ShelfItem: View {
    @Environment(AppModel.self) private var model
    let item: BacklogItem
    @State private var picture: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            RoundedRectangle(cornerRadius: 8)
                .fill(Theme.panel)
                .overlay {
                    Image(systemName: item.kind == .game ? "gamecontroller" : "book.closed")
                        .font(.system(size: 26)).foregroundStyle(Theme.muted)
                }
                .overlay { if let picture { Image(nsImage: picture).resizable().scaledToFill() } }
                .frame(width: 110, height: 154)
                .clipShape(.rect(cornerRadius: 8))
                .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line) }
            Text(item.title).sans(13, .medium).foregroundStyle(Theme.ink).lineLimit(2)
            if !item.creator.isEmpty { Text(item.creator).sans(12).foregroundStyle(Theme.muted).lineLimit(1) }
        }
        .multilineTextAlignment(.leading)
        .frame(width: 110, alignment: .topLeading)
        .contentShape(.rect)
        .onChange(of: item.cover, initial: true) { picture = model.backlog.coverURL(item).flatMap(NSImage.init(contentsOf:)) }
    }
}
