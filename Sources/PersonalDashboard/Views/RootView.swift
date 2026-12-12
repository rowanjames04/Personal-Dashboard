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
            MarketPill(open: model.anyMarketOpen)
                .help("Prices updated \(updated.formatted(date: .omitted, time: .shortened))")
        }
    }
}

struct MarketPill: View {
    let open: Bool

    var body: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(open ? Theme.openLight : Theme.closedLight)
                .frame(width: 8, height: 8)
                .background { Circle().fill((open ? Theme.openLight : Theme.closedLight).opacity(0.35)).padding(-3) }
            Text(open ? "Market open" : "Market closed")
        }
        .sans(13, .medium)
        .foregroundStyle(.white)
        .padding(.leading, 13)
        .padding(.trailing, 14)
        .frame(height: 30)
        .background((open ? Theme.openPill : Theme.closedPill).opacity(0.8), in: .capsule)
        .overlay { Capsule(style: .circular).strokeBorder((open ? Theme.openLight : Theme.closedLight).opacity(0.3)) }
    }
}
