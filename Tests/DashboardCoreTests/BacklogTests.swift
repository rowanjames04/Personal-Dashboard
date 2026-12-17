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

    @Test func keepsAFileItCannotRead() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: store.file)
        let error = try #require(throws: BacklogStore.Unreadable.self) { try store.load() }
        #expect(try String(contentsOf: error.keptAt, encoding: .utf8) == "not json")
        #expect(try store.load().isEmpty)
    }
}
