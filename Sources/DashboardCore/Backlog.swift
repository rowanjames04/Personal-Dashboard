import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Something to play or read one day.
public struct BacklogItem: Codable, Identifiable, Equatable, Sendable {
    /// The raw values are saved to disk, so don't change them. Shows and films (`screen`) and
    /// `other` aren't on the page any more, but stay here so old entries load and are kept.
    public enum Kind: String, Codable, Sendable {
        case game, book, screen, other
    }

    public let id: UUID
    public var title: String
    /// The publisher of a game, the author of a book.
    public var creator: String
    /// The cover's file name in the store's covers folder.
    public var cover: String?
    /// No longer asked for. Kept for entries that have one.
    public var note: String
    public var kind: Kind
    public let added: Date
    public var finished: Date?

    public init(id: UUID = UUID(), title: String, creator: String = "", cover: String? = nil, note: String = "", kind: Kind, added: Date = .now, finished: Date? = nil) {
        self.id = id
        self.title = title
        self.creator = creator
        self.cover = cover
        self.note = note
        self.kind = kind
        self.added = added
        self.finished = finished
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        title = try values.decode(String.self, forKey: .title)
        // Entries saved before 0.7 don't have these two.
        creator = try values.decodeIfPresent(String.self, forKey: .creator) ?? ""
        cover = try values.decodeIfPresent(String.self, forKey: .cover)
        note = try values.decodeIfPresent(String.self, forKey: .note) ?? ""
        kind = try values.decode(Kind.self, forKey: .kind)
        added = try values.decode(Date.self, forKey: .added)
        finished = try values.decodeIfPresent(Date.self, forKey: .finished)
    }
}

/// Keeps the backlog in a JSON file. It's the only copy, so a file that can't be read is set
/// aside and never overwritten.
public struct BacklogStore: Sendable {
    public struct Unreadable: LocalizedError {
        public let keptAt: URL
        public var errorDescription: String? {
            "Your saved list couldn’t be read, so this one starts empty. The old file is kept at \(keptAt.path)."
        }
    }

    public let file: URL
    public init(file: URL) { self.file = file }

    public func load() throws -> [BacklogItem] {
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        let data = try Data(contentsOf: file)
        do {
            return try JSONDecoder().decode([BacklogItem].self, from: data)
        } catch {
            let kept = file.deletingPathExtension().appendingPathExtension("unreadable-\(Int(Date.now.timeIntervalSince1970)).json")
            try FileManager.default.moveItem(at: file, to: kept)
            throw Unreadable(keptAt: kept)
        }
    }

    public func save(_ items: [BacklogItem]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(items).write(to: file, options: .atomic)
    }

    /// Copies another store's list and covers here, if this store has no list yet. The other
    /// store is left as it was. Returns whether it copied anything.
    @discardableResult
    public func copyIn(from old: BacklogStore) throws -> Bool {
        let files = FileManager.default
        guard !files.fileExists(atPath: file.path), files.fileExists(atPath: old.file.path) else { return false }
        try files.createDirectory(at: covers, withIntermediateDirectories: true)
        for name in (try? files.contentsOfDirectory(atPath: old.covers.path)) ?? [] where !name.hasPrefix(".") {
            if !files.fileExists(atPath: coverURL(name).path) { try files.copyItem(at: old.coverURL(name), to: coverURL(name)) }
        }
        // The list goes last and all at once, so a copy that stops halfway is tried again next time.
        let partial = file.appendingPathExtension("partial")
        try? files.removeItem(at: partial)
        try files.copyItem(at: old.file, to: partial)
        try files.moveItem(at: partial, to: file)
        return true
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
