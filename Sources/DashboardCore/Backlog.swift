import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Something to play, read or watch one day.
public struct BacklogItem: Codable, Identifiable, Equatable, Sendable {
    /// The raw values are saved to disk, so don't change them.
    public enum Kind: String, Codable, Sendable {
        case game, book, show
    }

    public let id: UUID
    public var title: String
    /// The publisher of a game, the author of a book, the creator of a show.
    public var creator: String
    /// The cover's file name in the store's covers folder.
    public var cover: String?
    public var kind: Kind
    public let added: Date
    public var finished: Date?
    /// True when only the year it was finished is known. `finished` is then 1 January of that
    /// year. Left out of the file otherwise, so older files load as they are.
    public var finishedYearOnly: Bool?

    public init(id: UUID = UUID(), title: String, creator: String = "", cover: String? = nil, kind: Kind, added: Date = .now, finished: Date? = nil, finishedYearOnly: Bool? = nil) {
        self.id = id
        self.title = title
        self.creator = creator
        self.cover = cover
        self.kind = kind
        self.added = added
        self.finished = finished
        self.finishedYearOnly = finishedYearOnly
    }

    /// "15 Dec 2026", or "2021" when only the year is known.
    public var finishedText: String? {
        guard let finished else { return nil }
        return finishedYearOnly == true ? finished.formatted(.dateTime.year()) : finished.formatted(.dateTime.day().month(.abbreviated).year())
    }

    /// Midday on 1 January, so the year reads the same in any time zone near this one.
    public static func start(ofYear year: Int, calendar: Calendar = .current) -> Date {
        calendar.date(from: DateComponents(year: year, month: 1, day: 1, hour: 12)) ?? .now
    }
}

/// How a finished list is ordered.
public enum FinishedSort: String, CaseIterable, Identifiable, Sendable {
    case newest, oldest, title, creator
    public var id: String { rawValue }

    /// Titles sort without a leading "The", "A" or "An". Books sort by their first author's
    /// surname, as do shows by their creator's; games by publisher. Ties go to the title.
    public func sorted(_ items: [BacklogItem]) -> [BacklogItem] {
        func name(_ text: String) -> String {
            text.lowercased().replacing(/^(the|a|an)\s+/, with: "")
        }
        func creator(_ item: BacklogItem) -> String {
            let first = item.creator.split(separator: ",").first.map(String.init) ?? ""
            return item.kind != .game ? (first.split(separator: " ").last.map(String.init) ?? "") + " " + first : first
        }
        let byTitle = { (a: BacklogItem, b: BacklogItem) in name(a.title).localizedStandardCompare(name(b.title)) == .orderedAscending }
        let when = { (item: BacklogItem) in item.finished ?? item.added }
        return items.sorted { a, b in
            switch self {
            case .newest: when(a) != when(b) ? when(a) > when(b) : byTitle(a, b)
            case .oldest: when(a) != when(b) ? when(a) < when(b) : byTitle(a, b)
            case .title: byTitle(a, b)
            case .creator:
                switch creator(a).localizedStandardCompare(creator(b)) {
                case .orderedSame: byTitle(a, b)
                case let order: order == .orderedAscending
                }
            }
        }
    }
}

/// A saved file that couldn't be read. It's moved aside, never overwritten, and kept here.
public struct UnreadableFile: LocalizedError {
    public let keptAt: URL
    /// What the file held, as "list" or "collections".
    public var what = "list"
    public var errorDescription: String? {
        "Your saved \(what) couldn’t be read, so this starts empty. The old file is kept at \(keptAt.path)."
    }
}

/// Reads and writes the user's own files, which are the only copy.
enum SavedJSON {
    /// Nil when there's no file yet. A file that can't be read is set aside, so saving can't replace it.
    static func load<T: Decodable>(_ type: T.Type, from file: URL, what: String) throws -> T? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let data = try Data(contentsOf: file)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            let kept = file.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json")
            try FileManager.default.moveItem(at: file, to: kept)
            throw UnreadableFile(keptAt: kept, what: what)
        }
    }

    static func save<T: Encodable>(_ value: T, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(value).write(to: file, options: .atomic)
    }
}

/// Keeps the backlog in a JSON file. It's the only copy, so a file that can't be read is set
/// aside and never overwritten.
public struct BacklogStore: Sendable {
    public typealias Unreadable = UnreadableFile

    public let file: URL
    public init(file: URL) { self.file = file }

    public func load() throws -> [BacklogItem] {
        try SavedJSON.load([BacklogItem].self, from: file, what: "list") ?? []
    }

    public func save(_ items: [BacklogItem]) throws {
        try SavedJSON.save(items, to: file)
    }

    // MARK: Covers

    public struct NotAnImage: LocalizedError {
        public init() {}
        public var errorDescription: String? { "That file isn’t a picture this app can open." }
    }

    private var covers: URL { file.deletingLastPathComponent().appending(path: "covers") }

    public func coverURL(_ name: String) -> URL { covers.appending(path: URL(filePath: name).lastPathComponent) }

    /// Saves a picture next to the backlog and returns its file name.
    public func saveCover(_ image: Data) throws -> String {
        guard let small = Self.shrink(image) else { throw NotAnImage() }
        try FileManager.default.createDirectory(at: covers, withIntermediateDirectories: true)
        let name = UUID().uuidString + ".jpg"
        try small.write(to: coverURL(name), options: .atomic)
        return name
    }

    public func removeCover(_ name: String) { try? FileManager.default.removeItem(at: coverURL(name)) }

    /// A JPEG no larger than a cover needs to be, or nil if the data isn't a picture.
    public static func shrink(_ image: Data) -> Data? {
        let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                       kCGImageSourceThumbnailMaxPixelSize: 800] as CFDictionary
        let output = NSMutableData()
        guard let source = CGImageSourceCreateWithData(image as CFData, nil),
              let picture = CGImageSourceCreateThumbnailAtIndex(source, 0, options),
              let target = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(target, picture, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
        return CGImageDestinationFinalize(target) ? output as Data : nil
    }
}
