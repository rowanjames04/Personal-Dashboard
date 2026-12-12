import DashboardCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                Text("Settings").serif(36).foregroundStyle(Theme.ink)
                section("Stocks") {
                    row("Refresh prices every") {
                        PillPicker(options: [10, 15, 30, 60], selection: $model.refreshSeconds) { "\($0)s" }
                    }
                    Rule()
                    row("Price source") { Text(model.market.name).sans(14).foregroundStyle(Theme.muted) }
                    Rule()
                    row("Watchlist") { Button("Reset to default") { model.resetWatchlist() }.buttonStyle(PillButton()) }
                }
                ForEach(NewsCategory.allCases) { category in
                    let sources = NewsSource.all.filter { $0.category == category }
                    section(category.rawValue) {
                        ForEach(sources) { source in
                            row(source.name) {
                                Toggle(source.name, isOn: Binding(
                                    get: { !model.disabledSources.contains(source.id) },
                                    set: { model.setSource(source, enabled: $0) }))
                                    .toggleStyle(GreenSwitch())
                            }
                            if source != sources.last { Rule() }
                        }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: title)
            VStack(spacing: 0, content: content).padding(.horizontal, 18).padding(.vertical, 4).panel(0)
        }
    }

    private func row(_ title: String, @ViewBuilder control: () -> some View) -> some View {
        HStack {
            Text(title).sans(14).foregroundStyle(Theme.ink)
            Spacer()
            control()
        }
        .frame(height: 48)
    }
}
