import Foundation

/// Something to play, read or watch one day.
public struct BacklogItem: Codable, Identifiable, Equatable, Sendable {
    /// The raw values are saved to disk, so don't change them.
    public enum Kind: String, Codable, CaseIterable, Identifiable, Sendable {
        case game, book, screen, other
        public var id: String { rawValue }
        public var title: String {
            switch self {
            case .game: "Games"
            case .book: "Books"
            case .screen: "Shows & films"
            case .other: "Other"
            }
        }
    }

    public let id: UUID
    public var title: String
    public var note: String
    public var kind: Kind
    public let added: Date
    public var finished: Date?

    public init(id: UUID = UUID(), title: String, note: String = "", kind: Kind, added: Date = .now, finished: Date? = nil) {
        self.id = id
        self.title = title
        self.note = note
        self.kind = kind
        self.added = added
        self.finished = finished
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
}
