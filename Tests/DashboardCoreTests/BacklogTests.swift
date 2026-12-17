import Foundation
import ImageIO
import Testing
@testable import DashboardCore

@Suite struct BacklogTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "backlog-\(UUID().uuidString)")
    var store: BacklogStore { BacklogStore(file: folder.appending(path: "backlog.json")) }

    @Test func savesAndLoads() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try store.load().isEmpty)
        let items = [BacklogItem(title: "Hades", creator: "Supergiant Games", cover: "a.jpg", kind: .game),
                     BacklogItem(title: "Dune", kind: .book, finished: .now)]
        try store.save(items)
        #expect(try store.load() == items)
    }

    @Test func loadsEntriesFromBeforeCovers() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("""
        [{"added": 780000000, "id": "6F9619FF-8B86-D011-B42D-00C04FC964FF", "kind": "game", "note": "On sale", "title": "Hades"},
         {"added": 780000000, "finished": 780000001, "id": "6F9619FF-8B86-D011-B42D-00C04FC964FE", "kind": "screen", "note": "", "title": "Severance"}]
        """.utf8).write(to: store.file)
        let items = try store.load()
        #expect(items.map(\.title) == ["Hades", "Severance"])
        #expect(items[0].note == "On sale" && items[0].creator.isEmpty && items[0].cover == nil)
        try store.save(items)
        #expect(try store.load() == items)
    }

    @Test func savesCoversSmall() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let context = try #require(CGContext(data: nil, width: 1200, height: 1800, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let png = NSMutableData()
        let target = try #require(CGImageDestinationCreateWithData(png, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(target, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(target))
        let name = try store.saveCover(png as Data)
        let source = try #require(CGImageSourceCreateWithURL(store.coverURL(name) as CFURL, nil))
        #expect(CGImageSourceCreateImageAtIndex(source, 0, nil)?.height == 800)
        store.removeCover(name)
        #expect(!FileManager.default.fileExists(atPath: store.coverURL(name).path))
        #expect(throws: BacklogStore.NotAnImage.self) { try store.saveCover(Data("not a picture".utf8)) }
        #expect(store.coverURL("../../backlog.json").deletingLastPathComponent().lastPathComponent == "covers")
    }

    @Test func copiesAnOldListAcross() throws {
        let old = BacklogStore(file: folder.appending(path: "old/backlog.json"))
        let new = BacklogStore(file: folder.appending(path: "new/backlog.json"))
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try !new.copyIn(from: old))
        let cover = try old.saveCover(try #require(BacklogStore.shrink(png())))
        let items = [BacklogItem(title: "Dune", creator: "Frank Herbert", cover: cover, kind: .book)]
        try old.save(items)
        #expect(try new.copyIn(from: old))
        #expect(try new.load() == items)
        #expect(FileManager.default.fileExists(atPath: new.coverURL(cover).path))
        #expect(try old.load() == items)
        // Once there's a list here it's never replaced.
        try new.save([])
        #expect(try !new.copyIn(from: old))
        #expect(try new.load().isEmpty)
    }

    private func png() throws -> Data {
        let context = try #require(CGContext(data: nil, width: 40, height: 60, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
        let data = NSMutableData()
        let target = try #require(CGImageDestinationCreateWithData(data, "public.png" as CFString, 1, nil))
        CGImageDestinationAddImage(target, try #require(context.makeImage()), nil)
        #expect(CGImageDestinationFinalize(target))
        return data as Data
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
