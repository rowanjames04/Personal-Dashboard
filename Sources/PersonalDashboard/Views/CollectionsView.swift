import AppKit
import DashboardCore
import QuickLookThumbnailing
import SwiftUI
import UniformTypeIdentifiers

/// Collections of pictures, links, notes and files, in the spirit of Are.na.
struct CollectionsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let id = model.openChannel, let channel = model.collections.channel(id) {
            ChannelView(channel: channel).id(id)
        } else {
            CollectionsIndex()
        }
    }
}

// MARK: All collections

private struct CollectionsIndex: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let collections = model.collections
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Collections").serif(36).foregroundStyle(Theme.ink)
                    FolderLink(folder: collections.dashboardFolder, help: "Show the saved collections and their files in Finder").padding(.leading, 12)
                    Spacer()
                    if !collections.channels.isEmpty { NewCollectionButton() }
                }
                if let error = collections.error { Notice(text: error) }
                if collections.channels.isEmpty {
                    VStack(spacing: 14) {
                        Image(systemName: "square.grid.2x2").font(.system(size: 30)).foregroundStyle(Theme.muted)
                        Text("Start a collection").serif(26).foregroundStyle(Theme.ink)
                        Text("Gather pictures, links, notes and files in one place. Drop things in from Finder, the Dock or a browser, or paste a link.")
                            .sans(14).foregroundStyle(Theme.muted).multilineTextAlignment(.center).frame(maxWidth: 420)
                        NewCollectionButton()
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
                    .panel(0)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: 20, alignment: .top)], alignment: .leading, spacing: 24) {
                        ForEach(collections.channels) { ChannelCard(channel: $0) }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity)
        }
    }
}

private struct NewCollectionButton: View {
    @Environment(AppModel.self) private var model
    @State private var asking = false
    @State private var name = ""

    var body: some View {
        Button { asking = true } label: { Label("New collection", systemImage: "plus") }
            .buttonStyle(PillButton(kind: .primary))
            .disabled(!model.collections.canEdit)
            .popover(isPresented: $asking, arrowEdge: .bottom) {
                VStack(alignment: .leading, spacing: 12) {
                    Text("New collection").sans(15, .medium).foregroundStyle(Theme.ink)
                    InputField(prompt: "Name", text: $name).onSubmit(create)
                    HStack {
                        Spacer()
                        Button("Cancel") { asking = false }.buttonStyle(PillButton()).keyboardShortcut(.cancelAction)
                        Button("Create", action: create).buttonStyle(PillButton(kind: .ink)).keyboardShortcut(.defaultAction)
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .padding(18)
                .frame(width: 300)
                .background(Theme.paper)
            }
    }

    private func create() {
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { return }
        let channel = model.collections.create(named: name)
        name = ""
        asking = false
        model.openChannel = channel.id
    }
}

/// A collection on the index: a few of its blocks, its name and size. Things dropped on it are added to it.
private struct ChannelCard: View {
    @Environment(AppModel.self) private var model
    let channel: Channel
    @State private var hovering = false
    @State private var targeted = false
    @State private var deleting = false

    var body: some View {
        let blocks = model.collections.blocks(in: channel)
        Button { model.openChannel = channel.id } label: {
            VStack(alignment: .leading, spacing: 12) {
                mosaic(Array(blocks.prefix(4)))
                    .frame(height: 190)
                    .clipShape(.rect(cornerRadius: 10))
                VStack(alignment: .leading, spacing: 4) {
                    Text(channel.name).serif(21).foregroundStyle(Theme.ink).lineLimit(2)
                    Text("\(blocks.count) \(blocks.count == 1 ? "block" : "blocks") · Updated \(channel.updated.formatted(.relative(presentation: .named)))")
                        .sans(12).foregroundStyle(Theme.muted)
                }
                .padding(.horizontal, 4)
            }
            .padding(10)
            .background(hovering ? Theme.raised : Theme.panel, in: .rect(cornerRadius: 16))
            .overlay {
                RoundedRectangle(cornerRadius: 16)
                    .strokeBorder(targeted ? Theme.green : hovering ? Theme.line : .clear, style: StrokeStyle(lineWidth: targeted ? 2 : 1, dash: targeted ? [5, 4] : []))
            }
            .shadow(color: .black.opacity(hovering ? 0.08 : 0), radius: 12, y: 4)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .onDrop(of: Drops.types, isTargeted: $targeted) { providers in
            Task { await model.collections.add(await Drops.load(providers), to: channel) }
            return true
        }
        .contextMenu {
            Button("Open") { model.openChannel = channel.id }
            Divider()
            Button("Delete Collection…", role: .destructive) { deleting = true }
        }
        .deleteDialog(channel, isPresented: $deleting)
        .help("Open \(channel.name). Drop things here to add them.")
    }

    @ViewBuilder private func mosaic(_ blocks: [Block]) -> some View {
        if blocks.isEmpty {
            Theme.strip.overlay {
                Text("Empty").sans(13).foregroundStyle(Theme.muted)
            }
        } else if blocks.count < 4 {
            BlockArt(block: blocks[0], compact: true)
        } else {
            Grid(horizontalSpacing: 2, verticalSpacing: 2) {
                GridRow { BlockArt(block: blocks[0], compact: true); BlockArt(block: blocks[1], compact: true) }
                GridRow { BlockArt(block: blocks[2], compact: true); BlockArt(block: blocks[3], compact: true) }
            }
        }
    }
}

private extension View {
    /// Asks before deleting a collection, and says what goes with it.
    func deleteDialog(_ channel: Channel, isPresented: Binding<Bool>, then done: @escaping () -> Void = {}) -> some View {
        modifier(DeleteChannelDialog(channel: channel, isPresented: isPresented, done: done))
    }
}

private struct DeleteChannelDialog: ViewModifier {
    @Environment(AppModel.self) private var model
    let channel: Channel
    @Binding var isPresented: Bool
    let done: () -> Void

    func body(content: Content) -> some View {
        let only = model.collections.onlyHere(channel)
        content.confirmationDialog("Delete “\(channel.name)”?", isPresented: $isPresented) {
            Button("Delete Collection", role: .destructive) {
                model.collections.delete(channel)
                done()
            }
        } message: {
            Text(only == 0 ? "Everything in it is also in another collection, so only the collection goes."
                : "\(only) \(only == 1 ? "block is" : "blocks are") only in this collection and will be deleted. Their pictures and files go to the Trash.")
        }
    }
}

// MARK: One collection

private struct ChannelView: View {
    @Environment(AppModel.self) private var model
    let channel: Channel
    @State private var targeted = false
    @State private var editing = false
    @State private var deleting = false
    @State private var selected: Block?

    var body: some View {
        let collections = model.collections
        let blocks = collections.blocks(in: channel)
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Button { model.openChannel = nil } label: {
                    Label("Collections", systemImage: "chevron.left").sans(13, .medium).foregroundStyle(Theme.greenText)
                }
                .buttonStyle(.plain)
                header(blocks.count)
                if let error = collections.error { Notice(text: error) }
                AddBar(channel: channel)
                if blocks.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "tray.and.arrow.down").font(.system(size: 28)).foregroundStyle(Theme.muted)
                        Text("Nothing here yet").serif(24).foregroundStyle(Theme.ink)
                        Text("Drop pictures, links and files anywhere on this page, or paste a link above.").sans(14).foregroundStyle(Theme.muted)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 60)
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 20, alignment: .top)], alignment: .leading, spacing: 28) {
                        ForEach(blocks) { block in
                            BlockTile(block: block, channel: channel) { selected = block }
                        }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity)
        }
        .overlay {
            if targeted {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Theme.green.opacity(0.08))
                    .strokeBorder(Theme.green, style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                    .overlay {
                        Label("Drop to add to \(channel.name)", systemImage: "arrow.down.circle.fill")
                            .sans(15, .medium).foregroundStyle(.white)
                            .padding(.horizontal, 18).frame(height: 40)
                            .background(Theme.greenFill, in: .capsule)
                    }
                    .padding(12)
                    .allowsHitTesting(false)
            }
        }
        .onDrop(of: Drops.types, isTargeted: $targeted) { providers in
            Task { await model.collections.add(await Drops.load(providers), to: channel) }
            return true
        }
        .overlay(alignment: .bottom) {
            if let removed = collections.lastRemoved {
                UndoBar(text: "Removed \(removed.block.kind == .text ? "a note" : "“\(BlockTile.name(removed.block))”")",
                        id: removed.block.id, undo: collections.undoRemove, expire: collections.finishRemoval)
            }
        }
        .sheet(item: $selected) { BlockDetail(block: $0, channel: channel) }
        .deleteDialog(channel, isPresented: $deleting) { model.openChannel = nil }
    }

    private func header(_ count: Int) -> some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 6) {
                Text(channel.name).serif(36).foregroundStyle(Theme.ink)
                if !channel.about.isEmpty {
                    Text(channel.about).sans(14).foregroundStyle(Theme.muted).frame(maxWidth: 640, alignment: .leading)
                }
                Text("\(count) \(count == 1 ? "block" : "blocks") · Started \(channel.created.formatted(.dateTime.day().month(.abbreviated).year()))")
                    .sans(12).foregroundStyle(Theme.muted)
            }
            Spacer()
            Button { editing = true } label: { Label("Edit", systemImage: "pencil") }
                .buttonStyle(PillButton())
                .disabled(!model.collections.canEdit)
                .popover(isPresented: $editing, arrowEdge: .bottom) { ChannelEditor(channel: channel) { editing = false } }
            Button { deleting = true } label: { Image(systemName: "trash") }
                .buttonStyle(PillButton())
                .help("Delete this collection")
                .accessibilityLabel("Delete this collection")
                .disabled(!model.collections.canEdit)
        }
    }
}

private struct ChannelEditor: View {
    @Environment(AppModel.self) private var model
    @State var channel: Channel
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Edit collection").sans(15, .medium).foregroundStyle(Theme.ink)
            InputField(prompt: "Name", text: $channel.name)
            InputField(prompt: "What it’s for (optional)", text: $channel.about, lines: 3)
            HStack {
                Spacer()
                Button("Cancel", action: close).buttonStyle(PillButton()).keyboardShortcut(.cancelAction)
                Button("Save") {
                    channel.name = channel.name.trimmingCharacters(in: .whitespacesAndNewlines)
                    channel.about = channel.about.trimmingCharacters(in: .whitespacesAndNewlines)
                    model.collections.update(channel)
                    close()
                }
                .buttonStyle(PillButton(kind: .ink))
                .keyboardShortcut(.defaultAction)
                .disabled(channel.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(18)
        .frame(width: 340)
        .background(Theme.paper)
    }
}

/// Paste a link or write a note, choose files, or paste what's on the clipboard.
private struct AddBar: View {
    @Environment(AppModel.self) private var model
    let channel: Channel
    @State private var text = ""
    @State private var choosing = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            InputField(prompt: "Paste a link or write a note", text: $text, lines: 4)
                .onSubmit(add)
            Button("Add", action: add)
                .buttonStyle(PillButton(kind: .ink))
                .keyboardShortcut(.return, modifiers: .command)
                .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .help("Add it (⌘Return)")
            Button { choosing = true } label: { Label("Files", systemImage: "folder") }
                .buttonStyle(PillButton())
                .help("Choose pictures or files from your Mac")
            Button {
                Task { await model.collections.add(await Drops.pasteboard(), to: channel) }
            } label: { Label("Paste", systemImage: "doc.on.clipboard") }
                .buttonStyle(PillButton())
                .help("Add whatever is on the clipboard: a picture, a file, a link or text")
        }
        .padding(12)
        .panel(0)
        .disabled(!model.collections.canEdit)
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            guard let urls = try? result.get() else { return }
            Task {
                let scoped = urls.filter { $0.startAccessingSecurityScopedResource() }
                defer { scoped.forEach { $0.stopAccessingSecurityScopedResource() } }
                await model.collections.add(urls.map { .file($0) }, to: channel)
            }
        }
    }

    private func add() {
        model.collections.addText(text, to: channel)
        text = ""
    }
}

// MARK: Blocks

/// A block in the grid: a square of its content, with its name below. Drag it out to another app,
/// onto another tile to reorder, or onto a collection to add it there too.
private struct BlockTile: View {
    @Environment(AppModel.self) private var model
    let block: Block
    let channel: Channel
    let open: () -> Void
    @State private var hovering = false
    @State private var targeted = false

    /// What a block is called in lists and messages.
    static func name(_ block: Block) -> String {
        if !block.title.isEmpty { return block.title }
        switch block.kind {
        case .link: return block.site ?? block.url?.absoluteString ?? "Link"
        case .text: return String(block.text.prefix(60))
        case .image: return "Picture"
        case .file: return "File"
        }
    }

    var body: some View {
        let collections = model.collections
        VStack(alignment: .leading, spacing: 8) {
            Button(action: open) {
                BlockArt(block: block, compact: false)
                    .aspectRatio(1, contentMode: .fit)
                    .clipShape(.rect(cornerRadius: 10))
                    .overlay {
                        RoundedRectangle(cornerRadius: 10)
                            .strokeBorder(targeted ? Theme.green : hovering ? Theme.muted.opacity(0.5) : Theme.line, lineWidth: targeted ? 2 : 1)
                    }
                    .overlay(alignment: .topTrailing) {
                        if collections.loading.contains(block.id) { ProgressView().controlSize(.small).padding(8) }
                    }
                    .shadow(color: .black.opacity(hovering ? 0.1 : 0), radius: 10, y: 4)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .onHover { hovering = $0 }
            VStack(alignment: .leading, spacing: 2) {
                if block.kind != .text || !block.title.isEmpty {
                    Text(Self.name(block)).sans(13, .medium).foregroundStyle(Theme.ink).lineLimit(1)
                }
                Text(detail).sans(12).foregroundStyle(Theme.muted).lineLimit(1)
            }
            .padding(.horizontal, 2)
        }
        .onDrag { Drops.provider(for: block, file: collections.fileURL(block)) }
        .onDrop(of: [Drops.blockType], isTargeted: $targeted) { providers in
            Task {
                for case .block(let id) in await Drops.load(providers) {
                    if channel.blocks.contains(id) { collections.move(id, onto: block.id, in: channel) } else if let other = collections.block(id) { collections.connect(other, to: channel) }
                }
            }
            return true
        }
        .contextMenu { BlockMenu(block: block, channel: channel, open: open) }
        .help(Self.name(block))
    }

    private var detail: String {
        switch block.kind {
        case .link: block.site ?? "Link"
        case .text: "Note · \(block.added.formatted(.dateTime.day().month(.abbreviated)))"
        case .image: "Picture · \(block.added.formatted(.dateTime.day().month(.abbreviated)))"
        case .file:
            [model.collections.fileURL(block).map { $0.pathExtension.uppercased() }, model.collections.fileURL(block).flatMap(Self.size)]
                .compactMap(\.self).filter { !$0.isEmpty }.joined(separator: " · ")
        }
    }

    static func size(_ url: URL) -> String? {
        (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize).map { Int64($0).formatted(.byteCount(style: .file)) }
    }
}

/// The same actions on a tile's right-click menu and in its detail view.
private struct BlockMenu: View {
    @Environment(AppModel.self) private var model
    let block: Block
    let channel: Channel
    let open: () -> Void

    var body: some View {
        let collections = model.collections
        Button("Open", action: open)
        if let url = block.url { Button("Open Link in Browser") { NSWorkspace.shared.open(url) } }
        if block.kind == .file || block.kind == .image, let file = collections.fileURL(block) {
            Button("Open in Default App") { NSWorkspace.shared.open(file) }
            Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }
        }
        if let url = block.url {
            Button("Copy Link") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.absoluteString, forType: .string)
            }
        }
        if block.kind == .text {
            Button("Copy Text") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(block.text, forType: .string)
            }
        }
        let others = collections.channels.filter { $0.id != channel.id }
        if !others.isEmpty {
            Menu("Add to Collection") {
                ForEach(others) { other in
                    Button { collections.connect(block, to: other) } label: {
                        if other.blocks.contains(block.id) { Label(other.name, systemImage: "checkmark") } else { Text(other.name) }
                    }
                    .disabled(other.blocks.contains(block.id))
                }
            }
        }
        Divider()
        Button("Remove from \(channel.name)", role: .destructive) { collections.remove(block, from: channel) }
    }
}

/// A block's content, filling whatever space it's given.
private struct BlockArt: View {
    @Environment(AppModel.self) private var model
    let block: Block
    /// Smaller text, for the mosaic on a collection's card.
    let compact: Bool

    var body: some View {
        let file = model.collections.fileURL(block)
        ZStack {
            switch block.kind {
            case .image:
                Theme.panel
                if let file { FilePicture(url: file, fill: compact).padding(compact ? 0 : 12) }
            case .link:
                if let file {
                    Theme.panel
                    // Page pictures are mostly wide, and a square crop loses their words.
                    FilePicture(url: file, fill: compact)
                } else {
                    Theme.panel
                    VStack(spacing: 8) {
                        Image(systemName: "link").font(.system(size: compact ? 16 : 22)).foregroundStyle(Theme.muted)
                        Text(block.title.isEmpty ? block.site ?? "Link" : block.title)
                            .serif(compact ? 14 : 17).foregroundStyle(Theme.ink).multilineTextAlignment(.center).lineLimit(4)
                    }
                    .padding(14)
                }
            case .text:
                Theme.raised
                Text(block.text)
                    .serif(compact ? 13 : 16)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    .padding(compact ? 10 : 18)
            case .file:
                Theme.panel
                if let file { FilePicture(url: file, fill: false).padding(compact ? 10 : 22) }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipped()
    }
}

/// A saved picture, or a preview of a saved file, drawn small and off the main thread.
struct FilePicture: View {
    let url: URL
    let fill: Bool
    @State private var picture: NSImage?

    var body: some View {
        Group {
            if let picture {
                if fill {
                    Color.clear.overlay { Image(nsImage: picture).resizable().scaledToFill() }.clipped()
                } else {
                    Image(nsImage: picture).resizable().scaledToFit()
                }
            } else {
                Color.clear
            }
        }
        .task(id: url) { picture = await Thumbnails.load(url) }
        .accessibilityHidden(true)
    }
}

/// Small pictures of saved files, kept while the app runs.
@MainActor enum Thumbnails {
    private static let cache = NSCache<NSURL, NSImage>()
    nonisolated private static let size: CGFloat = 900

    static func load(_ url: URL) async -> NSImage? {
        if let image = cache.object(forKey: url as NSURL) { return image }
        var image: NSImage?
        if UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true {
            image = await Task.detached { Picture(url: url) }.value.image
        }
        if image == nil {
            let request = QLThumbnailGenerator.Request(fileAt: url, size: CGSize(width: size / 2, height: size / 2), scale: 2, representationTypes: .thumbnail)
            image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
        }
        if image == nil { image = NSWorkspace.shared.icon(forFile: url.path) }
        if let image { cache.setObject(image, forKey: url as NSURL) }
        return image
    }

    /// Made off the main thread, so a big picture doesn't stall scrolling.
    private struct Picture: @unchecked Sendable {
        let cgImage: CGImage?
        init(url: URL) {
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                           kCGImageSourceThumbnailMaxPixelSize: size] as CFDictionary
            cgImage = CGImageSourceCreateWithURL(url as CFURL, nil).flatMap { CGImageSourceCreateThumbnailAtIndex($0, 0, options) }
        }
        var image: NSImage? { cgImage.map { NSImage(cgImage: $0, size: .zero) } }
    }
}

/// A block opened up: its content large, what it's called and any notes, and which collections hold it.
private struct BlockDetail: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var block: Block
    let channel: Channel

    var body: some View {
        let collections = model.collections
        let file = collections.fileURL(block)
        HStack(spacing: 0) {
            content(file)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.panel)
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 8) {
                        label(block.kind == .text ? "Title (optional)" : "Title")
                        InputField(prompt: "Add a title", text: $block.title)
                    }
                    if block.kind != .text {
                        VStack(alignment: .leading, spacing: 8) {
                            label("Notes")
                            InputField(prompt: "Anything worth remembering", text: $block.text, lines: 6)
                        }
                    }
                    facts(file)
                    actions(file)
                    VStack(alignment: .leading, spacing: 6) {
                        label("In collections")
                        ForEach(collections.channels) { other in
                            let holds = other.blocks.contains(block.id)
                            Button {
                                if holds { collections.remove(block, from: other) } else { collections.connect(block, to: other) }
                            } label: {
                                HStack {
                                    Image(systemName: holds ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(holds ? Theme.green : Theme.muted)
                                    Text(other.name).sans(14).foregroundStyle(Theme.ink)
                                    Spacer()
                                }
                                .frame(height: 30)
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(holds ? .isSelected : [])
                        }
                    }
                }
                .padding(22)
            }
            .frame(width: 320)
            .background(Theme.paper)
        }
        .frame(width: 940, height: 640)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            HStack {
                Button("Remove from \(channel.name)", role: .destructive) {
                    collections.remove(block, from: channel)
                    dismiss()
                }
                .buttonStyle(PillButton())
                Spacer()
                Button("Done") {
                    save()
                    dismiss()
                }
                .buttonStyle(PillButton(kind: .ink))
                .keyboardShortcut(.defaultAction)
            }
            .padding(.horizontal, 22)
            .frame(height: 60)
            .background(Theme.paper)
            .overlay(alignment: .top) { Rule() }
        }
        .onDisappear(perform: save)
    }

    /// Keeps the collections it was added to or removed from while open.
    private func save() {
        guard var saved = model.collections.block(block.id) else { return }
        saved.title = block.title.trimmingCharacters(in: .whitespacesAndNewlines)
        saved.text = block.kind == .text ? block.text : block.text.trimmingCharacters(in: .whitespacesAndNewlines)
        if saved != model.collections.block(block.id) { model.collections.update(saved) }
    }

    @ViewBuilder private func content(_ file: URL?) -> some View {
        switch block.kind {
        case .text:
            TextEditor(text: $block.text)
                .serif(20)
                .foregroundStyle(Theme.ink)
                .scrollContentBackground(.hidden)
                .padding(28)
                .background(Theme.raised)
        case .image, .file:
            if let file { FilePicture(url: file, fill: false).padding(30) }
        case .link:
            VStack(spacing: 18) {
                if let file { FilePicture(url: file, fill: false).frame(maxHeight: 360) }
                if let url = block.url {
                    Text(url.absoluteString).sans(13).foregroundStyle(Theme.muted).lineLimit(2).textSelection(.enabled)
                    Button { NSWorkspace.shared.open(url) } label: { Label("Open \(block.site ?? "link")", systemImage: "arrow.up.right") }
                        .buttonStyle(PillButton(kind: .primary))
                }
            }
            .padding(30)
        }
    }

    private func facts(_ file: URL?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Added \(block.added.formatted(.dateTime.day().month(.abbreviated).year().hour().minute()))")
            if let file, block.kind != .link, let size = BlockTile.size(file) { Text("\(file.pathExtension.uppercased()) · \(size)") }
        }
        .sans(12)
        .foregroundStyle(Theme.muted)
    }

    @ViewBuilder private func actions(_ file: URL?) -> some View {
        HStack(spacing: 8) {
            if block.kind == .file || block.kind == .image, let file {
                Button("Open") { NSWorkspace.shared.open(file) }.buttonStyle(PillButton())
                Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([file]) }.buttonStyle(PillButton())
            }
            if block.kind == .link {
                Button("Refresh preview") { Task { await model.collections.fetchPreview(for: block.id) } }
                    .buttonStyle(PillButton())
                    .disabled(model.collections.loading.contains(block.id))
            }
        }
    }

    private func label(_ text: String) -> some View {
        Text(text).sans(12, .medium).foregroundStyle(Theme.muted)
    }
}

/// A text box in the app's style, one line or several.
struct InputField: View {
    let prompt: String
    @Binding var text: String
    var lines = 1

    var body: some View {
        TextField("", text: $text, axis: lines > 1 ? .vertical : .horizontal)
            .lineLimit(lines > 1 ? 1...lines : 1...1)
            .textFieldStyle(.plain)
            .foregroundStyle(Theme.ink)
            // The field's own prompt ignores its color and looks like typed text.
            .background(alignment: .topLeading) {
                if text.isEmpty { Text(prompt).foregroundStyle(Theme.muted).lineLimit(1).accessibilityHidden(true) }
            }
            .sans(14)
            .accessibilityLabel(prompt)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .frame(minHeight: 36)
            .background(Theme.raised, in: .rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line) }
    }
}
