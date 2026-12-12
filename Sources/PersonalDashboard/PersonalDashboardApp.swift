import SwiftUI

@main
struct PersonalDashboardApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Personal Dashboard", id: "main") {
            RootView()
                .environment(model)
                .frame(minWidth: 900, minHeight: 600)
                .task { model.start() }
        }
        .defaultSize(width: 1180, height: 800)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    model.showingUpdate = true
                    Task { await model.checkForUpdate() }
                }
            }
            CommandGroup(after: .toolbar) {
                Button("Refresh") { model.refreshAll() }.keyboardShortcut("r")
                Divider()
                ForEach(Array(Page.allCases.enumerated()), id: \.element) { index, page in
                    Button(page.rawValue) { model.page = page }
                        .keyboardShortcut(KeyEquivalent(Character("\(index + 1)")))
                }
                Divider()
            }
        }

        Settings { SettingsView().environment(model) }
    }
}
