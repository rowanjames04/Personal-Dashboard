import Foundation
import Testing
@testable import DashboardCore

@Suite struct BacklogTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "backlog-\(UUID().uuidString)")
    var store: BacklogStore { BacklogStore(file: folder.appending(path: "backlog.json")) }

    @Test func savesAndLoads() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try store.load().isEmpty)
        let items = [BacklogItem(title: "Hades", note: "On sale", kind: .game),
                     BacklogItem(title: "Dune", kind: .book, finished: .now)]
        try store.save(items)
        #expect(try store.load() == items)
    }

    @Test func keepsAFileItCannotRead() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.file)
        let error = try #require(throws: BacklogStore.Unreadable.self) { try store.load() }
        #expect(try String(contentsOf: error.keptAt, encoding: .utf8) == "not json")
        #expect(try store.load().isEmpty)
    }
}
