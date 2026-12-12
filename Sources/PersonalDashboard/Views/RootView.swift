import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            List(Page.allCases, selection: $model.page) { page in
                Label(page.rawValue, systemImage: page.icon).tag(page)
            }
            .navigationSplitViewColumnWidth(min: 170, ideal: 190, max: 240)
            .safeAreaInset(edge: .bottom) { SidebarFooter() }
        } detail: {
            switch model.page ?? .overview {
            case .overview: OverviewView()
            case .stocks: StocksView()
            case .news: NewsView()
            }
        }
        .toolbar {
            ToolbarItem {
                Button("Refresh", systemImage: "arrow.clockwise") { model.refreshAll() }
                    .help("Refresh prices and news (⌘R)")
            }
        }
        .sheet(isPresented: $model.showingUpdate) { UpdateView() }
    }
}

private struct SidebarFooter: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button { model.showingUpdate = true } label: {
                Label(model.updateAvailable ? "Update available" : "Updates",
                      systemImage: model.updateAvailable ? "arrow.down.circle.fill" : "arrow.down.circle")
                    .foregroundStyle(model.updateAvailable ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
            SettingsLink {
                Label("Settings", systemImage: "gearshape")
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
            }
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }
}
