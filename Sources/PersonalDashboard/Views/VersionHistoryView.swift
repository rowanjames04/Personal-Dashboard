import DashboardCore
import SwiftUI

/// Every version and what changed in it, opened from the top of Settings.
struct VersionHistoryView: View {
    @Environment(AppModel.self) private var model
    let back: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Button(action: back) {
                    Label("Settings", systemImage: "chevron.left").sans(13, .medium).foregroundStyle(Theme.greenText)
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.cancelAction)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Version history").serif(36).foregroundStyle(Theme.ink)
                    Text(model.currentVersion.map { "You’re on \($0). Check for Updates in the app menu gets the newest one." } ?? "This is a local build, so it has no version.")
                        .sans(14).foregroundStyle(Theme.muted)
                }
                VStack(spacing: 0) {
                    ForEach(Changelog.releases) { release in
                        row(release)
                        if release.id != Changelog.releases.last?.id { Rule() }
                    }
                }
                .padding(.horizontal, 22)
                .panel(0)
            }
            .padding(28)
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
    }

    private func row(_ release: Release) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 20) {
            VStack(alignment: .leading, spacing: 6) {
                Text(release.version).serif(24).foregroundStyle(Theme.ink).monospacedDigit()
                if let day = release.day {
                    Text(day.formatted(.dateTime.day().month(.abbreviated).year())).sans(12).foregroundStyle(Theme.muted)
                }
                if release.version == model.currentVersion {
                    Label("Installed", systemImage: "checkmark")
                        .sans(11, .bold)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 8)
                        .frame(height: 20)
                        .background(Theme.greenFill, in: .capsule)
                }
            }
            .frame(width: 120, alignment: .leading)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(release.changes, id: \.self) { change in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Circle().fill(Theme.muted).frame(width: 4, height: 4).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 5 }
                        Text(change).sans(14).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 18)
    }
}
