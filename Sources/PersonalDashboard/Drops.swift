import AppKit
import DashboardCore
import SwiftUI
import UniformTypeIdentifiers

/// Something dragged in from Finder, a Dock stack, a browser or another app, or pasted.
enum Dropped: Sendable {
    case file(URL)
    case image(Data, UTType)
    case link(URL)
    case text(String)
    /// A block dragged from one of the user's collections.
    case block(UUID)
}

enum Drops {
    /// Only this app reads it, to tell its own blocks from things dragged in.
    static let blockType = UTType(importedAs: "com.rowanjames.personal-dashboard.block")
    static let types: [UTType] = [blockType, .fileURL, .image, .url, .plainText]

    /// What a block offers when dragged: its file, link or text for other apps, and itself for this one.
    @MainActor static func provider(for block: Block, file: URL?) -> NSItemProvider {
        let provider: NSItemProvider
        switch block.kind {
        case .image, .file: provider = file.flatMap(NSItemProvider.init(contentsOf:)) ?? NSItemProvider()
        case .link: provider = block.url.map { NSItemProvider(object: $0 as NSURL) } ?? NSItemProvider()
        case .text: provider = NSItemProvider(object: block.text as NSString)
        }
        let id = Data(block.id.uuidString.utf8)
        provider.registerDataRepresentation(forTypeIdentifier: blockType.identifier, visibility: .ownProcess) { done in
            done(id, nil)
            return nil
        }
        provider.suggestedName = block.title.isEmpty ? nil : block.title
        return provider
    }

    /// Everything in a drop, in order. Folders and links that aren't web pages are left out.
    @MainActor static func load(_ providers: [NSItemProvider]) async -> [Dropped] {
        var found: [Dropped] = []
        for provider in providers {
            if let item = await load(provider) { found.append(item) }
        }
        return found
    }

    @MainActor private static func load(_ provider: NSItemProvider) async -> Dropped? {
        if provider.hasItemConformingToTypeIdentifier(blockType.identifier),
           let data = await data(provider, blockType.identifier), let id = UUID(uuidString: String(decoding: data, as: UTF8.self)) {
            return .block(id)
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier),
           let data = await data(provider, UTType.fileURL.identifier),
           let url = URL(dataRepresentation: data, relativeTo: nil), url.isFileURL {
            let isFolder = (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true
            return isFolder ? nil : .file(url)
        }
        // A picture dragged out of a browser or Photos comes as its data.
        if let type = provider.registeredTypeIdentifiers.compactMap(UTType.init).first(where: { $0.conforms(to: .image) }),
           let data = await data(provider, type.identifier) {
            return .image(data, type)
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier),
           let data = await data(provider, UTType.url.identifier),
           let url = URL(dataRepresentation: data, relativeTo: nil), ["http", "https"].contains(url.scheme?.lowercased()) {
            return .link(url)
        }
        if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier),
           let data = await data(provider, UTType.plainText.identifier) {
            let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
            return text.isEmpty ? nil : .text(text)
        }
        return nil
    }

    /// What's on the clipboard, the same way a drop is read.
    @MainActor static func pasteboard() async -> [Dropped] {
        let board = NSPasteboard.general
        if let urls = board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty {
            return urls.map { .file($0) }
        }
        for type in [UTType.png, .jpeg, .tiff, .gif, .heic, .webP] {
            if let data = board.data(forType: NSPasteboard.PasteboardType(type.identifier)) { return [.image(data, type)] }
        }
        if let text = board.string(forType: .string)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty {
            if let url = URL(string: text), ["http", "https"].contains(url.scheme?.lowercased()), !text.contains(where: \.isWhitespace) {
                return [.link(url)]
            }
            return [.text(text)]
        }
        return []
    }

    /// The first picture in a drop, shrunk to cover size: a file, picture data, or a link to a picture.
    @MainActor static func cover(from providers: [NSItemProvider]) async throws -> Data {
        for item in await load(providers) {
            let data: Data?
            switch item {
            case .file(let url): data = try? Data(contentsOf: url)
            case .image(let image, _): data = image
            case .link(let url): data = try? await MediaLookup().cover(at: url)
            case .text, .block: data = nil
            }
            if let data, let small = BacklogStore.shrink(data) { return small }
        }
        throw BacklogStore.NotAnImage()
    }

    @MainActor private static func data(_ provider: NSItemProvider, _ type: String) async -> Data? {
        await withCheckedContinuation { done in
            _ = provider.loadDataRepresentation(forTypeIdentifier: type) { data, _ in done.resume(returning: data) }
        }
    }
}

extension View {
    /// Takes a picture dropped from Finder, the Dock, a browser or another app, and outlines
    /// the view while one is held over it.
    func coverDrop(cornerRadius: CGFloat = 6, perform: @escaping (Result<Data, Error>) -> Void) -> some View {
        modifier(CoverDrop(cornerRadius: cornerRadius, perform: perform))
    }
}

private struct CoverDrop: ViewModifier {
    let cornerRadius: CGFloat
    let perform: (Result<Data, Error>) -> Void
    @State private var targeted = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if targeted {
                    RoundedRectangle(cornerRadius: cornerRadius)
                        .fill(Theme.green.opacity(0.18))
                        .strokeBorder(Theme.green, style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .overlay { Image(systemName: "arrow.down.circle.fill").font(.system(size: 22)).foregroundStyle(.white, Theme.greenFill) }
                        .allowsHitTesting(false)
                }
            }
            .onDrop(of: Drops.types, isTargeted: $targeted) { providers in
                Task { @MainActor in
                    do { perform(.success(try await Drops.cover(from: providers))) } catch { perform(.failure(error)) }
                }
                return true
            }
    }
}
