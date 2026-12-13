import DashboardCore
import SwiftUI

struct UpdateView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).serif(28).foregroundStyle(Theme.ink)
            content.sans(14).foregroundStyle(Theme.ink).lineSpacing(3)
            Spacer(minLength: 0)
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("This build: \(model.builtCommit.map { String($0.prefix(7)) } ?? "local changes")")
                    Text(versions)
                    if model.updateState != .checking, let checked = model.lastUpdateCheck {
                        Text("Checked at \(checked.formatted(date: .omitted, time: .standard))")
                    }
                }
                    .sans(12).foregroundStyle(Theme.muted)
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).buttonStyle(PillButton())
                actions
            }
        }
        .padding(28)
        .frame(width: 520, height: 360)
        .background(Theme.paper)
        .interactiveDismissDisabled(model.updateState == .installing)
    }

    private var versions: String {
        let current = "Current version: \(model.currentVersion ?? "unknown")"
        guard model.updateState != .checking, let latest = model.latestVersion else { return current }
        return "\(current), latest: \(latest)"
    }

    private var title: String {
        switch model.updateState {
        case .idle, .checking: "Checking GitHub…"
        case .installing: "Updating…"
        case .failed: "Update failed"
        case .checked(.nothingPublished): "Nothing on GitHub yet"
        case .checked(.upToDate): "You’re up to date"
        case .checked(.available(let commits)): commits.count == 1 ? "1 new change" : "\(commits.count) new changes"
        case .checked(.localBuild): "You’re running a local build"
        }
    }

    @ViewBuilder private var content: some View {
        switch model.updateState {
        case .idle, .checking:
            ProgressView().controlSize(.small)
        case .installing:
            HStack(spacing: 10) {
                ProgressView().controlSize(.small)
                Text("Downloading and building the latest version. This can take a minute, then the app reopens.")
            }
        case .failed(let message):
            ScrollView { Text(message).font(.callout.monospaced()).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
        case .checked(.nothingPublished):
            Text("Once you push the project to the main branch, updates will show up here.").foregroundStyle(Theme.muted)
        case .checked(.upToDate):
            Text("This is the latest version on the main branch.").foregroundStyle(Theme.muted)
        case .checked(.available(let commits)):
            CommitList(commits: commits)
        case .checked(.localBuild(let commits)):
            Text("It includes code that isn’t on GitHub. Installing the GitHub version replaces this build; your project folder isn’t touched.")
                .foregroundStyle(Theme.muted)
            CommitList(commits: commits)
        }
    }

    @ViewBuilder private var actions: some View {
        switch model.updateState {
        case .checked(.available):
            Button("Update and Relaunch") { Task { await model.installUpdate() } }.keyboardShortcut(.defaultAction)
                .buttonStyle(PillButton(kind: .primary))
        case .checked(.localBuild):
            Button("Install GitHub Version") { Task { await model.installUpdate() } }.buttonStyle(PillButton(kind: .ink))
        case .checked, .failed:
            Button("Check Again") { model.checkForUpdate() }.buttonStyle(PillButton(kind: .ink))
        case .idle, .checking, .installing:
            EmptyView()
        }
    }
}

private struct CommitList: View {
    let commits: [Commit]
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(commits) { commit in
                    HStack(alignment: .firstTextBaseline) {
                        Text(commit.subject)
                        Spacer()
                        Text(commit.date.ago).sans(12).foregroundStyle(Theme.muted)
                    }
                }
            }
        }
    }
}
