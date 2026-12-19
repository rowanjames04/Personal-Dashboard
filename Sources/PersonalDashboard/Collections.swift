import AppKit
import DashboardCore
import Foundation
import Observation
import UniformTypeIdentifiers

/// The user's collections and everything in them.
@MainActor @Observable
final class Collections {
    struct Removal {
        let block: Block
        let channel: UUID
        let index: Int
    }

    private(set) var library = CollectionsLibrary()
    private(set) var error: String?
    /// Off when the saved file exists but couldn't be opened, so saving can't replace it.
    private(set) var canEdit = true
    private(set) var lastRemoved: Removal?
    /// Links whose title and picture are still being fetched.
    private(set) var loading: Set<UUID> = []
    let store: CollectionsStore

    init(file: URL = DashboardFolder.url.appending(path: "collections.json")) {
        store = CollectionsStore(file: file)
        do {
            library = try store.load()
            // Removed blocks are kept until their undo runs out. If the app quit before then, finish removing them.
            for block in library.unconnected { forget(block) }
        } catch {
            self.error = error.localizedDescription
            canEdit = error is UnreadableFile
        }
    }

    /// The folder the collections file and its folder of pictures and files are in.
    var dashboardFolder: URL { store.file.deletingLastPathComponent() }

    var channels: [Channel] { library.channels.sorted { $0.updated > $1.updated } }

    func channel(_ id: UUID) -> Channel? { library.channels.first { $0.id == id } }

    func block(_ id: UUID) -> Block? { library.blocks.first { $0.id == id } }

    func blocks(in channel: Channel) -> [Block] {
        let byID = Dictionary(uniqueKeysWithValues: library.blocks.map { ($0.id, $0) })
        return channel.blocks.compactMap { byID[$0] }
    }

    func channels(holding block: Block) -> [Channel] { channels.filter { $0.blocks.contains(block.id) } }

    /// The saved picture or file, or a link's preview picture.
    func fileURL(_ block: Block) -> URL? { block.file.map(store.url) }

    // MARK: Collections

    @discardableResult
    func create(named name: String) -> Channel {
        let channel = Channel(name: name.trimmingCharacters(in: .whitespacesAndNewlines))
        library.channels.append(channel)
        save()
        return channel
    }

    func update(_ channel: Channel) {
        guard let index = library.channels.firstIndex(where: { $0.id == channel.id }) else { return }
        library.channels[index] = channel
        save()
    }

    /// Blocks in no other collection go too, and their files go to the Trash.
    func delete(_ channel: Channel) {
        library.channels.removeAll { $0.id == channel.id }
        if lastRemoved?.channel == channel.id { lastRemoved = nil }
        save()
        for block in library.unconnected { forget(block) }
    }

    /// How many blocks deleting this collection would delete with it.
    func onlyHere(_ channel: Channel) -> Int {
        channel.blocks.filter { id in !library.channels.contains { $0.id != channel.id && $0.blocks.contains(id) } }.count
    }

    // MARK: Blocks

    /// Adds what was dropped or pasted, newest first. A block dragged from another collection is
    /// connected here, not copied.
    func add(_ items: [Dropped], to channel: Channel) async {
        for item in items.reversed() {
            switch item {
            case .file(let url):
                if let existing = library.blocks.first(where: { $0.file != nil && fileURL($0)?.standardizedFileURL == url.standardizedFileURL }) {
                    connect(existing, to: channel)
                    continue
                }
                let image = UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true
                let source = url
                let store = store
                do {
                    // Big files take a moment, so copy off the main thread.
                    let name = try await Task.detached { try store.copyIn(source) }.value
                    insert(Block(kind: image ? .image : .file, title: url.deletingPathExtension().lastPathComponent, file: name), into: channel)
                } catch {
                    self.error = "“\(url.lastPathComponent)” wasn’t added. \(error.localizedDescription)"
                }
            case .image(let data, let type):
                do { insert(Block(kind: .image, file: try store.saveData(data, type: type)), into: channel) } catch {
                    self.error = "The picture wasn’t added. \(error.localizedDescription)"
                }
            case .link(let url):
                addLink(url, to: channel)
            case .text(let text):
                addText(text, to: channel)
            case .block(let id):
                if let block = block(id) { connect(block, to: channel) }
            }
        }
    }

    /// A lone web address becomes a link; anything else a note.
    func addText(_ text: String, to channel: Channel) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        if !text.contains(where: \.isWhitespace), let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()), url.host() != nil {
            addLink(url, to: channel)
        } else {
            insert(Block(kind: .text, text: text), into: channel)
        }
    }

    private func addLink(_ url: URL, to channel: Channel) {
        let block = Block(kind: .link, url: url)
        insert(block, into: channel)
        Task { await fetchPreview(for: block.id) }
    }

    /// Fills in a link's title, summary and picture, unless the user has already written their own.
    func fetchPreview(for id: UUID) async {
        guard let url = block(id)?.url, !loading.contains(id) else { return }
        loading.insert(id)
        defer { loading.remove(id) }
        guard let preview = try? await LinkPreview.fetch(url) else { return }
        var picture: String?
        if let image = preview.image, let data = try? await MediaLookup().cover(at: image), let small = BacklogStore.shrink(data) {
            picture = try? store.saveData(small, type: .jpeg)
        }
        guard var block = block(id) else {
            if let picture { store.trash(picture) }
            return
        }
        if block.title.isEmpty { block.title = preview.title ?? "" }
        if block.text.isEmpty { block.text = preview.summary ?? "" }
        if let picture {
            if let old = block.file { store.trash(old) }
            block.file = picture
        }
        update(block)
    }

    private func insert(_ block: Block, into channel: Channel) {
        library.blocks.append(block)
        guard let index = library.channels.firstIndex(where: { $0.id == channel.id }) else { return }
        library.channels[index].blocks.insert(block.id, at: 0)
        library.channels[index].updated = .now
        save()
    }

    func update(_ block: Block) {
        guard let index = library.blocks.firstIndex(where: { $0.id == block.id }) else { return }
        library.blocks[index] = block
        save()
    }

    /// Puts a block where another is in a collection, as when dragging one onto the other.
    func move(_ id: UUID, onto target: UUID, in channel: Channel) {
        guard id != target, let c = library.channels.firstIndex(where: { $0.id == channel.id }),
              let from = library.channels[c].blocks.firstIndex(of: id), let to = library.channels[c].blocks.firstIndex(of: target) else { return }
        library.channels[c].blocks.move(fromOffsets: [from], toOffset: to > from ? to + 1 : to)
        save()
    }

    func connect(_ block: Block, to channel: Channel) {
        guard let index = library.channels.firstIndex(where: { $0.id == channel.id }), !library.channels[index].blocks.contains(block.id) else { return }
        library.channels[index].blocks.insert(block.id, at: 0)
        library.channels[index].updated = .now
        save()
    }

    /// Takes a block out of one collection. If it was in no other, it can be brought back with
    /// `undoRemove` until the next removal.
    func remove(_ block: Block, from channel: Channel) {
        guard let c = library.channels.firstIndex(where: { $0.id == channel.id }),
              let index = library.channels[c].blocks.firstIndex(of: block.id) else { return }
        finishRemoval()
        library.channels[c].blocks.remove(at: index)
        lastRemoved = Removal(block: block, channel: channel.id, index: index)
        save()
    }

    func undoRemove() {
        guard let removal = lastRemoved, let c = library.channels.firstIndex(where: { $0.id == removal.channel }) else { return }
        library.channels[c].blocks.insert(removal.block.id, at: min(removal.index, library.channels[c].blocks.count))
        lastRemoved = nil
        save()
    }

    /// Ends the chance to undo, and deletes the block if no collection holds it.
    func finishRemoval() {
        guard let removal = lastRemoved else { return }
        lastRemoved = nil
        if library.unconnected.contains(where: { $0.id == removal.block.id }) { forget(removal.block) }
    }

    private func forget(_ block: Block) {
        library.blocks.removeAll { $0.id == block.id }
        save()
        if let file = block.file, error == nil { store.trash(file) }
    }

    private func save() {
        guard canEdit else { return }
        do {
            try store.save(library)
            error = nil
        } catch {
            self.error = "Your last change wasn’t saved. \(error.localizedDescription)"
        }
    }
}
