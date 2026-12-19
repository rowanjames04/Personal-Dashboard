import DashboardCore
import Foundation
import Observation

/// Where the user's own data lives: Documents › Dashboard, where it's easy to find and back up
/// if anything happens to the app. It isn't named "Personal Dashboard", so Spotlight never opens
/// it in place of the app. `swift run` has no bundle identifier and keeps its own, away from the real one.
enum DashboardFolder {
    nonisolated static var url: URL {
        guard Bundle.main.bundleIdentifier != nil else {
            return URL.applicationSupportDirectory.appending(path: "com.rowanjames.personal-dashboard.dev")
        }
        return URL.documentsDirectory.appending(path: "Dashboard")
    }
}

extension BacklogItem.Kind {
    /// In the order they're shown.
    static let shelves: [Self] = [.book, .game, .show]
    var title: String { plural.capitalized }
    var singular: String { rawValue }
    var plural: String {
        switch self {
        case .book: "books"
        case .game: "games"
        case .show: "shows"
        }
    }
    var verb: String {
        switch self {
        case .book: "read"
        case .game: "play"
        case .show: "watch"
        }
    }
    var creator: String {
        switch self {
        case .book: "Author"
        case .game: "Publisher"
        case .show: "Creator"
        }
    }
    var symbol: String {
        switch self {
        case .book: "book.closed"
        case .game: "gamecontroller"
        case .show: "tv"
        }
    }
    var sources: String {
        switch self {
        case .book: "Open Library"
        case .game: "Wikipedia and Steam"
        case .show: "TVmaze"
        }
    }
}

@MainActor @Observable
final class Backlog {
    /// Newest first.
    private(set) var items: [BacklogItem] = []
    private(set) var error: String?
    private(set) var lastDeleted: (item: BacklogItem, index: Int)?
    /// Off when the saved file exists but couldn't be opened, so saving can't replace it.
    private(set) var canEdit = true
    let lookup = MediaLookup()
    private let store: BacklogStore

    /// The folder the list and its covers are in.
    var folder: URL { store.file.deletingLastPathComponent() }

    init(file: URL = Backlog.defaultFile) {
        store = BacklogStore(file: file)
        do {
            items = try store.load()
        } catch {
            self.error = error.localizedDescription
            canEdit = error is BacklogStore.Unreadable
        }
    }

    nonisolated static var defaultFile: URL { DashboardFolder.url.appending(path: "backlog.json") }

    func coverURL(_ item: BacklogItem) -> URL? { item.cover.map(store.coverURL) }

    /// `cover` is a new picture for the entry, if there is one.
    func add(_ item: BacklogItem, cover: Data? = nil) {
        items.insert(item, at: 0)
        save(withCover: cover, for: item.id)
    }

    func update(_ item: BacklogItem, cover: Data? = nil) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        let old = items[index].cover
        items[index] = item
        save(withCover: cover, for: item.id)
        // Only once the entry that used it is safely saved without it.
        if let old, error == nil, items.first(where: { $0.id == item.id })?.cover != old { store.removeCover(old) }
    }

    private func save(withCover cover: Data?, for id: UUID) {
        var problem: String?
        if let cover, canEdit, let index = items.firstIndex(where: { $0.id == id }) {
            do { items[index].cover = try store.saveCover(cover) } catch {
                problem = "The cover wasn’t saved. \(error.localizedDescription)"
            }
        }
        save()
        if let problem, error == nil { error = problem }
    }

    /// Pass nil to move it back to the list. With `yearOnly`, only the date's year counts.
    func setFinished(_ item: BacklogItem, on date: Date?, yearOnly: Bool = false) {
        var item = item
        item.finished = date.map { yearOnly ? BacklogItem.start(ofYear: Calendar.current.component(.year, from: $0)) : $0 }
        item.finishedYearOnly = date != nil && yearOnly ? true : nil
        update(item)
    }

    func delete(_ item: BacklogItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        forgetDeleted()
        lastDeleted = (items.remove(at: index), index)
        save()
    }

    func undoDelete() {
        guard let (item, index) = lastDeleted else { return }
        items.insert(item, at: min(index, items.count))
        lastDeleted = nil
        save()
    }

    func forgetDeleted() {
        if let cover = lastDeleted?.item.cover, error == nil { store.removeCover(cover) }
        lastDeleted = nil
    }

    private func save() {
        guard canEdit else { return }
        do {
            try store.save(items)
            error = nil
        } catch {
            self.error = "Your last change wasn’t saved. \(error.localizedDescription)"
        }
    }
}
