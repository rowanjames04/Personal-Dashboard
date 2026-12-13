import Foundation

public struct Commit: Identifiable, Sendable, Equatable {
    public var id: String { hash }
    public let hash: String
    public let subject: String
    public let date: Date
}

public struct CommandError: LocalizedError {
    public let output: String
    public var errorDescription: String? {
        output.split(separator: "\n").suffix(6).joined(separator: "\n")
    }
}

/// Updates the app from GitHub: fetch, build from source, swap the bundle, relaunch.
///
/// It works in its own clone under Application Support, never in the development folder, so
/// uncommitted work there can't be touched by an update or leak into one.
public struct Updater: Sendable {
    public enum Status: Sendable, Equatable {
        case nothingPublished
        case upToDate
        case available([Commit])
        /// Built from code that GitHub's main branch doesn't have: uncommitted or unpushed work.
        case localBuild(latest: [Commit])
    }

    public let remote: String
    public let builtCommit: String?
    public let sourceDirectory: URL

    public init(remote: String, builtCommit: String?, sourceDirectory: URL) {
        self.remote = remote
        self.builtCommit = builtCommit
        self.sourceDirectory = sourceDirectory
    }

    public func check() async throws -> Status {
        try await sync()
        guard let head = try? await git("rev-parse", "--verify", "--quiet", "origin/main") else { return .nothingPublished }
        guard let builtCommit, (try? await git("merge-base", "--is-ancestor", builtCommit, "origin/main")) != nil else {
            return .localBuild(latest: try await log("origin/main", limit: 5))
        }
        return head == builtCommit ? .upToDate : .available(try await log("\(builtCommit)..origin/main", limit: 50))
    }

    /// The version number on GitHub, as of the last `check()`.
    public func latestVersion() async -> String? {
        guard let version = try? await git("show", "origin/main:VERSION"), !version.isEmpty else { return nil }
        return version
    }

    /// Builds the latest main and returns the new bundle, which isn't installed yet.
    public func build() async throws -> URL {
        try await sync()
        _ = try await git("checkout", "--quiet", "--force", "-B", "main", "origin/main")
        let output = sourceDirectory.appending(path: "dist")
        _ = try await run("/bin/bash", ["scripts/build-app.sh", "--output", output.path], in: sourceDirectory,
                          extra: ["DASHBOARD_REPO_URL": remote], mergeErrors: true)
        let app = output.appending(path: "Personal Dashboard.app")
        _ = try await run("/usr/bin/codesign", ["--verify", "--deep", app.path], mergeErrors: true)
        return app
    }

    /// Starts a helper that waits for `pid` to exit, swaps the bundles and opens the new one.
    /// If the swap fails, the old app is put back. `newApp` is moved, not copied, so only one copy is left.
    public static func swapAfterExit(of pid: Int32, newApp: URL, installedApp: URL, relaunch: Bool = true) throws {
        let script = """
        pid=$1; new=$2; target=$3; relaunch=$4
        for _ in $(seq 1 150); do kill -0 "$pid" 2>/dev/null || break; sleep 0.2; done
        kill -0 "$pid" 2>/dev/null && exit 1
        # Never rename a folder to .app in place: Finder goes on opening it as a folder.
        previous="$(dirname "$new")/previous"
        rm -rf "$previous"; mkdir -p "$previous"
        old="$previous/$(basename "$target")"
        if mv "$target" "$old"; then
          mv "$new" "$target" || { rm -rf "$target"; mv "$old" "$target"; }
        fi
        [ -d "$target" ] && rm -rf "$previous"
        [ "$relaunch" = 1 ] && open "$target"
        """
        let process = Process()
        process.executableURL = URL(filePath: "/bin/bash")
        process.arguments = ["-c", script, "swap", String(pid), newApp.path, installedApp.path, relaunch ? "1" : "0"]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
    }

    private func sync() async throws {
        let files = FileManager.default
        if files.fileExists(atPath: sourceDirectory.appending(path: ".git").path) {
            _ = try await git("remote", "set-url", "origin", remote)
            _ = try await git("fetch", "--quiet", "--prune", "origin")
        } else {
            let parent = sourceDirectory.deletingLastPathComponent()
            try files.createDirectory(at: parent, withIntermediateDirectories: true)
            _ = try await run("/usr/bin/git", ["clone", "--quiet", remote, sourceDirectory.path], in: parent)
        }
    }

    private func log(_ revisions: String, limit: Int) async throws -> [Commit] {
        try await git("log", "--max-count=\(limit)", "--format=%H%x09%ct%x09%s", revisions)
            .split(separator: "\n").compactMap { line in
                let parts = line.split(separator: "\t", maxSplits: 2, omittingEmptySubsequences: false)
                guard parts.count == 3, let time = TimeInterval(parts[1]) else { return nil }
                return Commit(hash: String(parts[0]), subject: String(parts[2]), date: Date(timeIntervalSince1970: time))
            }
    }

    private func git(_ arguments: String...) async throws -> String {
        try await run("/usr/bin/git", ["-c", "http.lowSpeedLimit=1000", "-c", "http.lowSpeedTime=20"] + arguments, in: sourceDirectory)
    }

    private func run(_ tool: String, _ arguments: [String], in directory: URL? = nil,
                     extra: [String: String] = [:], mergeErrors: Bool = false) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process(), out = Pipe(), err = mergeErrors ? out : Pipe()
                process.executableURL = URL(filePath: tool)
                process.arguments = arguments
                process.currentDirectoryURL = directory
                process.environment = ProcessInfo.processInfo.environment
                    .merging(["PATH": "/usr/bin:/bin:/usr/sbin:/sbin", "GIT_TERMINAL_PROMPT": "0"]) { $1 }
                    .merging(extra) { $1 }
                process.standardOutput = out
                process.standardError = err
                do {
                    try process.run()
                    let output = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    let errors = mergeErrors ? "" : String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    process.waitUntilExit()
                    if process.terminationStatus == 0 {
                        continuation.resume(returning: output.trimmingCharacters(in: .whitespacesAndNewlines))
                    } else {
                        continuation.resume(throwing: CommandError(output: output + errors))
                    }
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}
