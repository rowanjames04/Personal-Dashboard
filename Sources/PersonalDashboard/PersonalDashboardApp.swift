import SwiftUI

@main
struct PersonalDashboardApp: App {
    @State private var model = AppModel()

    var body: some Scene {
        Window("Personal Dashboard", id: "main") {
            RootView()
                .environment(model)
                .frame(minWidth: 960, minHeight: 620)
                .task { model.start() }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1180, height: 820)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    model.showingUpdate = true
                    Task { await model.checkForUpdate() }
                }
            }
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.page = .settings }.keyboardShortcut(",")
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
    }
}
