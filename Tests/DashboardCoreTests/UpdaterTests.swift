import Foundation
import Testing
@testable import DashboardCore

/// Runs real git against throwaway repositories.
@Suite struct UpdaterTests {
    let root = FileManager.default.temporaryDirectory.appending(path: "updater-\(UUID().uuidString)")

    @discardableResult private func sh(_ script: String) throws -> String {
        let process = Process(), pipe = Pipe()
        process.executableURL = URL(filePath: "/bin/bash")
        process.arguments = ["-ec", script]
        process.currentDirectoryURL = root
        process.standardOutput = pipe
        try process.run()
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()
        #expect(process.terminationStatus == 0)
        return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func updater(_ commit: String?) -> Updater {
        Updater(remote: root.appending(path: "remote.git").path, builtCommit: commit, sourceDirectory: root.appending(path: "clone"))
    }

    @Test func reportsEachStatus() async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let commit = "git -C work -c user.name=t -c user.email=t@example.com -c commit.gpgsign=false commit -q --allow-empty -m"
        try sh("git init -q --bare -b main remote.git; git init -q -b main work; git -C work remote add origin ../remote.git")
        #expect(try await updater(nil).check() == .nothingPublished)

        let first = try sh("\(commit) one; git -C work push -q origin main; git -C work rev-parse HEAD")
        #expect(try await updater(first).check() == .upToDate)
        #expect(await updater(first).latestVersion() == nil)

        try sh("echo 1.2.3 > work/VERSION; git -C work add VERSION; \(commit) two; git -C work push -q origin main")
        guard case .available(let commits) = try await updater(first).check() else { Issue.record("expected an update"); return }
        #expect(commits.map(\.subject) == ["two"])
        #expect(await updater(first).latestVersion() == "1.2.3")

        let unpushed = try sh("\(commit) three; git -C work rev-parse HEAD")
        for local in [unpushed, nil] {
            guard case .localBuild = try await updater(local).check() else { Issue.record("expected a local build"); return }
        }
    }

    @Test func swapReplacesTheBundle() async throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try sh("mkdir new.app old.app; echo new > new.app/v; echo old > old.app/v")
        let running = Process()
        running.executableURL = URL(filePath: "/bin/sleep")
        running.arguments = ["1"]
        try running.run()
        let target = root.appending(path: "old.app")
        try Updater.swapAfterExit(of: running.processIdentifier, newApp: root.appending(path: "new.app"), installedApp: target, relaunch: false)
        #expect(try String(contentsOf: target.appending(path: "v"), encoding: .utf8) == "old\n")
        for _ in 0..<50 where (try? String(contentsOf: target.appending(path: "v"), encoding: .utf8)) != "new\n" {
            try await Task.sleep(for: .milliseconds(100))
        }
        try await Task.sleep(for: .milliseconds(300))
        #expect(try String(contentsOf: target.appending(path: "v"), encoding: .utf8) == "new\n")
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).sorted() == ["old.app"])
    }

    @Test func failedSwapKeepsTheOldApp() async throws {
        try FileManager.default.createDirectory(at: root.appending(path: "dist"), withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try sh("mkdir old.app; echo old > old.app/v")
        let finished = Process()
        finished.executableURL = URL(filePath: "/usr/bin/true")
        try finished.run()
        finished.waitUntilExit()
        let target = root.appending(path: "old.app")
        try Updater.swapAfterExit(of: finished.processIdentifier, newApp: root.appending(path: "dist/missing.app"), installedApp: target, relaunch: false)
        try await Task.sleep(for: .seconds(1))
        #expect(try String(contentsOf: target.appending(path: "v"), encoding: .utf8) == "old\n")
    }
}
