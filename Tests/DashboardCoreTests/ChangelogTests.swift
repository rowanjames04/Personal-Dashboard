import Foundation
import Testing
@testable import DashboardCore

@Suite struct ChangelogTests {
    /// A version bump that forgets the changelog fails here.
    @Test func newestMatchesVersionFile() throws {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../VERSION").standardized
        let version = try String(contentsOf: file, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        #expect(Changelog.releases.first?.version == version)
    }

    @Test func eachVersionOnceWithDatesAndChanges() {
        let versions = Changelog.releases.map(\.version)
        #expect(Set(versions).count == versions.count)
        for release in Changelog.releases {
            #expect(release.day != nil, "\(release.version) has a bad date")
            #expect(!release.changes.isEmpty)
        }
        let days = Changelog.releases.compactMap(\.day)
        #expect(days == days.sorted(by: >))
    }
}
