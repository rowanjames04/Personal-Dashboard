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
    private let store: BacklogStore

    init(file: URL = Backlog.defaultFile) {
        store = BacklogStore(file: file)
        do {
            items = try store.load()
        } catch {
            self.error = error.localizedDescription
            canEdit = error is BacklogStore.Unreadable
        }
    }

    /// `swift run` has no bundle identifier and gets its own file, away from the real list.
    nonisolated static var defaultFile: URL {
        URL.applicationSupportDirectory
            .appending(path: Bundle.main.bundleIdentifier ?? "com.rowanjames.personal-dashboard.dev")
            .appending(path: "backlog.json")
    }

    func add(title: String, note: String, kind: BacklogItem.Kind) {
        items.insert(BacklogItem(title: title, note: note, kind: kind), at: 0)
        save()
    }

    func update(_ item: BacklogItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        items[index] = item
        save()
    }

    func toggleFinished(_ item: BacklogItem) {
        var item = item
        item.finished = item.finished == nil ? .now : nil
        update(item)
    }

    func delete(_ item: BacklogItem) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        lastDeleted = (items.remove(at: index), index)
        save()
    }

    func undoDelete() {
        guard let (item, index) = lastDeleted else { return }
        items.insert(item, at: min(index, items.count))
        lastDeleted = nil
        save()
    }

    func forgetDeleted() { lastDeleted = nil }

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
