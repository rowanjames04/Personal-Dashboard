import DashboardCore
import Foundation
import Observation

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
    let folder: URL

    /// With no file given, it uses the one in Documents.
    init(file: URL? = nil) {
        let place = file.map { (file: $0, problem: String?.none) } ?? Self.locate()
        store = BacklogStore(file: place.file)
        folder = place.file.deletingLastPathComponent()
        do {
            items = try store.load()
        } catch {
            self.error = error.localizedDescription
            canEdit = error is BacklogStore.Unreadable
        }
        if self.error == nil { self.error = place.problem }
    }

    /// The list is kept in Documents › Dashboard, where it's easy to find and back up if anything
    /// happens to the app. It was in Application Support before 0.9, and in Documents › Dashboard
    /// Backlog in 0.9.0. The newest of those is copied over the first time, and old copies are
    /// left alone. If Documents can't be used, the list stays in Application Support.
    nonisolated static func locate() -> (file: URL, problem: String?) {
        let own = URL.applicationSupportDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "com.rowanjames.personal-dashboard.dev")
            .appending(path: "backlog.json")
        // `swift run` has no bundle identifier and keeps its own list, away from the real one.
        guard Bundle.main.bundleIdentifier != nil else { return (own, nil) }
        // Not named "Personal Dashboard", so Spotlight never opens it in place of the app.
        let documents = URL.documentsDirectory.appending(path: "Dashboard").appending(path: "backlog.json")
        let earlier = URL.documentsDirectory.appending(path: "Dashboard Backlog").appending(path: "backlog.json")
        let source = FileManager.default.fileExists(atPath: earlier.path) ? earlier : own
        do {
            try BacklogStore(file: documents).copyIn(from: BacklogStore(file: source))
            return (documents, nil)
        } catch {
            return (own, "Your list couldn’t be moved to Documents, so it’s still kept inside the app’s own folder. \(error.localizedDescription)")
        }
    }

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

    /// Pass nil to move it back to the list.
    func setFinished(_ item: BacklogItem, on date: Date?) {
        var item = item
        item.finished = date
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
