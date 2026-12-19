import Foundation
import UniformTypeIdentifiers

/// One thing saved in a collection: a picture, a link, a note or a file. Like an Are.na block,
/// it can be in more than one collection.
public struct Block: Codable, Identifiable, Equatable, Sendable {
    /// The raw values are saved to disk, so don't change them.
    public enum Kind: String, Codable, Sendable {
        case image, link, text, file
    }

    public let id: UUID
    public var kind: Kind
    /// A link's page title, a file's name, or one the user gave it.
    public var title: String
    /// A note's text, or what the user wrote about anything else.
    public var text: String
    /// A link's address.
    public var url: URL?
    /// The saved file in the collections folder: the picture, the file, or a link's preview picture.
    public var file: String?
    public let added: Date

    public init(id: UUID = UUID(), kind: Kind, title: String = "", text: String = "", url: URL? = nil, file: String? = nil, added: Date = .now) {
        self.id = id
        self.kind = kind
        self.title = title
        self.text = text
        self.url = url
        self.file = file
        self.added = added
    }

    /// "example.com" for a link.
    public var site: String? {
        url?.host().map { $0.hasPrefix("www.") ? String($0.dropFirst(4)) : $0 }
    }
}

/// A collection. Are.na calls these channels, and Swift already has a `Collection`.
public struct Channel: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    public var about: String
    public let created: Date
    public var updated: Date
    /// Newest first.
    public var blocks: [UUID]

    public init(id: UUID = UUID(), name: String, about: String = "", created: Date = .now, blocks: [UUID] = []) {
        self.id = id
        self.name = name
        self.about = about
        self.created = created
        self.updated = created
        self.blocks = blocks
    }
}

/// Everything in Collections, as saved.
public struct CollectionsLibrary: Codable, Equatable, Sendable {
    public var channels: [Channel] = []
    public var blocks: [Block] = []
    public init(channels: [Channel] = [], blocks: [Block] = []) {
        self.channels = channels
        self.blocks = blocks
    }

    /// Blocks that no collection holds any more.
    public var unconnected: [Block] {
        let held = Set(channels.flatMap(\.blocks))
        return blocks.filter { !held.contains($0.id) }
    }
}

/// Keeps Collections in a JSON file, with its pictures and files in a folder beside it. Like the
/// backlog, it's the only copy: a file that can't be read is set aside, and files are moved to
/// the Trash, not deleted.
public struct CollectionsStore: Sendable {
    public let file: URL
    public init(file: URL) { self.file = file }

    public var folder: URL { file.deletingLastPathComponent().appending(path: "collections") }

    public func load() throws -> CollectionsLibrary {
        try SavedJSON.load(CollectionsLibrary.self, from: file, what: "collections") ?? CollectionsLibrary()
    }

    public func save(_ library: CollectionsLibrary) throws {
        try SavedJSON.save(library, to: file)
    }

    public func url(_ name: String) -> URL { folder.appending(path: URL(filePath: name).lastPathComponent) }

    /// Copies a file in and returns its saved name, which keeps the file's extension.
    public func copyIn(_ source: URL) throws -> String {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = Self.name(extension: source.pathExtension)
        try FileManager.default.copyItem(at: source, to: url(name))
        return name
    }

    public func saveData(_ data: Data, type: UTType) throws -> String {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let name = Self.name(extension: type.preferredFilenameExtension ?? "")
        try data.write(to: url(name), options: .atomic)
        return name
    }

    public func trash(_ name: String) {
        try? FileManager.default.trashItem(at: url(name), resultingItemURL: nil)
    }

    private static func name(extension ext: String) -> String {
        let safe = ext.filter { $0.isLetter || $0.isNumber }.prefix(10)
        return UUID().uuidString + (safe.isEmpty ? "" : "." + safe.lowercased())
    }
}
