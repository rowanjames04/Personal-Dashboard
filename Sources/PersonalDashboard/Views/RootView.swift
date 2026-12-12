import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            TopBar()
            Rule()
            Group {
                switch model.page {
                case .overview: OverviewView()
                case .stocks: StocksView()
                case .news: NewsView()
                case .settings: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.paper)
        .tint(Theme.green)
        .sheet(isPresented: $model.showingUpdate) { UpdateView() }
    }
}

struct TopBar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 26) {
            ForEach(Page.allCases) { page in
                let chosen = model.page == page
                Button { model.page = page } label: {
                    Text(page.rawValue)
                        .sans(15, .medium)
                        .foregroundStyle(chosen ? Theme.ink : Theme.muted)
                        .frame(height: 44)
                        .overlay(alignment: .bottom) { if chosen { Capsule().fill(Theme.green).frame(height: 3) } }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
            Spacer()
            MarketStatus()
            Button { model.refreshAll() } label: { Image(systemName: "arrow.clockwise").frame(width: 28, height: 28).contentShape(.rect) }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.ink)
                .help("Refresh prices and news (⌘R)")
                .accessibilityLabel("Refresh")
            Button(model.updateAvailable ? "Update available" : "Updates") { model.showingUpdate = true }
                .buttonStyle(PillButton(kind: model.updateAvailable ? .primary : .quiet))
        }
        .padding(.horizontal, 28)
        .frame(height: 52, alignment: .bottom)
    }
}

private struct MarketStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let error = model.marketError {
            Notice(text: error).lineLimit(1)
        } else if let updated = model.quotesUpdated {
            HStack(spacing: 7) {
                Circle().fill(model.anyMarketOpen ? Theme.green : Theme.muted).frame(width: 7, height: 7)
                Text(model.anyMarketOpen ? "Market open" : "Market closed")
            }
            .sans(13)
            .foregroundStyle(Theme.muted)
            .help("Prices updated \(updated.formatted(date: .omitted, time: .shortened))")
        }
    }
}
