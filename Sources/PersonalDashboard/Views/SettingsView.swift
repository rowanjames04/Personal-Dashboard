import DashboardCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var showingHistory = false

    var body: some View {
        if showingHistory {
            VersionHistoryView { showingHistory = false }
        } else {
            settings
        }
    }

    private var settings: some View {
        @Bindable var model = model
        return ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                Text("Settings").serif(36).foregroundStyle(Theme.ink)
                Button { showingHistory = true } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "clock.arrow.circlepath").font(.system(size: 18)).foregroundStyle(Theme.greenText)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Version history").sans(15, .medium).foregroundStyle(Theme.ink)
                            Text(model.currentVersion.map { "You’re on \($0). See what changed in each version." } ?? "See what changed in each version.")
                                .sans(13).foregroundStyle(Theme.muted)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.muted)
                    }
                    .padding(.horizontal, 18)
                    .frame(height: 68)
                    .background(Theme.panel, in: .rect(cornerRadius: 16))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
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
