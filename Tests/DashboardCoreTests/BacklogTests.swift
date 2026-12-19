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

    @Test func sortsFinishedLists() {
        func day(_ n: Double) -> Date { Date(timeIntervalSinceReferenceDate: n * 86_400) }
        let items = [BacklogItem(title: "The Hobbit", creator: "J.R.R. Tolkien", kind: .book, finished: day(2)),
                     BacklogItem(title: "Animal Farm", creator: "George Orwell", kind: .book, finished: day(3)),
                     BacklogItem(title: "Normal People", creator: "Sally Rooney", kind: .book, finished: day(1)),
                     BacklogItem(title: "Dune", creator: "Frank Herbert", kind: .book, finished: day(1))]
        func titles(_ sort: FinishedSort) -> [String] { sort.sorted(items).map(\.title) }
        #expect(titles(.newest) == ["Animal Farm", "The Hobbit", "Dune", "Normal People"])
        #expect(titles(.oldest) == ["Dune", "Normal People", "The Hobbit", "Animal Farm"])
        #expect(titles(.title) == ["Animal Farm", "Dune", "The Hobbit", "Normal People"])
        #expect(titles(.creator) == ["Dune", "Animal Farm", "Normal People", "The Hobbit"])
        let games = [BacklogItem(title: "Hades", creator: "Supergiant Games", kind: .game),
                     BacklogItem(title: "Elden Ring", creator: "Bandai Namco Entertainment", kind: .game)]
        #expect(FinishedSort.creator.sorted(games).map(\.title) == ["Elden Ring", "Hades"])
        let shows = [BacklogItem(title: "Fleabag", creator: "Phoebe Waller-Bridge", kind: .show),
                     BacklogItem(title: "Breaking Bad", creator: "Vince Gilligan", kind: .show)]
        #expect(FinishedSort.creator.sorted(shows).map(\.title) == ["Breaking Bad", "Fleabag"])
    }

    @Test func keepsYearOnlyFinishes() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        let year = BacklogItem.start(ofYear: 2019)
        let items = [BacklogItem(title: "Hades", kind: .game, finished: year, finishedYearOnly: true),
                     BacklogItem(title: "Dune", kind: .book, finished: year)]
        try store.save(items)
        #expect(try store.load() == items)
        #expect(items[0].finishedText == "2019")
        #expect(items[1].finishedText != "2019")
        // Entries saved before this have no such field.
        #expect(try String(contentsOf: store.file, encoding: .utf8).components(separatedBy: "finishedYearOnly").count == 2)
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
