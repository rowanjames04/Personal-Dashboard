import DashboardCore
import SwiftUI

struct UpdateView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.title2.weight(.semibold))
            content
            Spacer(minLength: 0)
            HStack {
                Text("This build: \(model.builtCommit.map { String($0.prefix(7)) } ?? "local changes")")
                    .font(.caption).foregroundStyle(.secondary).monospaced()
                Spacer()
                Button("Close") { dismiss() }.keyboardShortcut(.cancelAction)
                actions
            }
        }
        .padding(20)
        .frame(width: 480, height: 340)
        .interactiveDismissDisabled(model.updateState == .installing)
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
            Text("Once you push the project to the main branch, updates will show up here.").foregroundStyle(.secondary)
        case .checked(.upToDate):
            Text("This is the latest version on the main branch.").foregroundStyle(.secondary)
        case .checked(.available(let commits)):
            CommitList(commits: commits)
        case .checked(.localBuild(let commits)):
            Text("It includes code that isn’t on GitHub. Installing the GitHub version replaces this build; your project folder isn’t touched.")
                .foregroundStyle(.secondary)
            CommitList(commits: commits)
        }
    }

    @ViewBuilder private var actions: some View {
        switch model.updateState {
        case .checked(.available):
            Button("Update and Relaunch") { Task { await model.installUpdate() } }.keyboardShortcut(.defaultAction)
        case .checked(.localBuild):
            Button("Install GitHub Version") { Task { await model.installUpdate() } }
        case .checked, .failed:
            Button("Check Again") { Task { await model.checkForUpdate() } }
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
                        Text(commit.date.ago).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
    }
}
