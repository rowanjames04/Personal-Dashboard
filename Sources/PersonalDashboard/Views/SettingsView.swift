import DashboardCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Stocks") {
                Picker("Refresh prices every", selection: $model.refreshSeconds) {
                    ForEach([10, 15, 30, 60], id: \.self) { Text("\($0) seconds").tag($0) }
                }
                LabeledContent("Price source", value: model.market.name)
                LabeledContent("Watchlist") { Button("Reset to Default") { model.resetWatchlist() } }
            }
            ForEach(NewsCategory.allCases) { category in
                Section(category.rawValue) {
                    ForEach(NewsSource.all.filter { $0.category == category }) { source in
                        Toggle(source.name, isOn: Binding(
                            get: { !model.disabledSources.contains(source.id) },
                            set: { model.setSource(source, enabled: $0) }))
                    }
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460, height: 560)
    }
}
