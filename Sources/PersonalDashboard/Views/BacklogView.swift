import AppKit
import DashboardCore
import SwiftUI
import UniformTypeIdentifiers

struct BacklogView: View {
    enum Tab: Hashable { case upNext, add, finished }

    @Environment(AppModel.self) private var model
    @State private var tab = Tab.upNext
    /// The kind the add box is set to, kept between visits.
    @AppStorage("backlogAddKind") private var addKind = BacklogItem.Kind.book

    var body: some View {
        let backlog = model.backlog
        let finished = backlog.items.filter { $0.finished != nil }.count
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Backlog").serif(36).foregroundStyle(Theme.ink)
                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([backlog.folder])
                    } label: {
                        Label(backlog.folder.path.replacingOccurrences(of: NSHomeDirectory() + "/", with: "").replacingOccurrences(of: "/", with: " › "),
                              systemImage: "folder")
                    }
                    .buttonStyle(.plain)
                    .sans(13)
                    .foregroundStyle(Theme.muted)
                    .help("Show the saved list and covers in Finder")
                    .padding(.leading, 12)
                    Spacer()
                    PillPicker(options: [.upNext, .add, .finished], selection: $tab) {
                        switch $0 {
                        case .upNext: "Up next"
                        case .add: "Add"
                        case .finished: "Finished \(finished)"
                        }
                    }
                }
                if let error = backlog.error { Notice(text: error) }
                switch tab {
                case .add:
                    AddPanel(kind: $addKind)
                case .upNext, .finished:
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 20, alignment: .top)], alignment: .leading, spacing: 20) {
                        ForEach(BacklogItem.Kind.shelves, id: \.self) { kind in
                            Shelf(kind: kind, finished: tab == .finished) {
                                addKind = kind
                                tab = .add
                            }
                        }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 1240)
            .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .bottom) { if let deleted = backlog.lastDeleted { undoBar(deleted.item) } }
    }

    private func undoBar(_ item: BacklogItem) -> some View {
        HStack(spacing: 16) {
            Text("Deleted “\(item.title)”").lineLimit(1)
            Button("Undo") { model.backlog.undoDelete() }.buttonStyle(.plain).underline()
        }
        .sans(13, .medium)
        .foregroundStyle(Theme.paper)
        .padding(.horizontal, 18)
        .frame(height: 40)
        .background(Theme.ink, in: .capsule)
        .padding(24)
        .task(id: item.id) {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { model.backlog.forgetDeleted() }
        }
    }
}

/// The one box for adding anything, beside what was added last.
private struct AddPanel: View {
    @Environment(AppModel.self) private var model
    @Binding var kind: BacklogItem.Kind

    var body: some View {
        let recent = model.backlog.items.sorted { $0.added > $1.added }.prefix(8)
        HStack(alignment: .top, spacing: 20) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Add to your backlog").serif(26).foregroundStyle(Theme.ink)
                EntryForm(item: BacklogItem(title: "", kind: kind), isNew: true, kindChoice: $kind) { model.backlog.add($0, cover: $1) }
                    .disabled(!model.backlog.canEdit)
                Text("Type a name and use Auto-fill to find the rest, or fill it in yourself. Drop a picture on the cover to use your own.")
                    .sans(13).foregroundStyle(Theme.muted)
            }
            .panel(20)
            .frame(maxWidth: .infinity)
            VStack(alignment: .leading, spacing: 12) {
                Text("Recently added").serif(26).foregroundStyle(Theme.ink)
                if recent.isEmpty {
                    Text("Nothing yet.").sans(14).foregroundStyle(Theme.muted).padding(.vertical, 24)
                } else {
                    EntryList(items: Array(recent), showsKind: true)
                }
            }
            .panel(20)
            .frame(width: 380)
        }
    }
}

/// All the books, games or shows: the ones still to do, or the finished ones.
private struct Shelf: View {
    @Environment(AppModel.self) private var model
    let kind: BacklogItem.Kind
    let finished: Bool
    let add: () -> Void
    /// Saved for each kind apart, since a game has no author.
    @AppStorage private var sort: FinishedSort

    init(kind: BacklogItem.Kind, finished: Bool, add: @escaping () -> Void) {
        self.kind = kind
        self.finished = finished
        self.add = add
        _sort = AppStorage(wrappedValue: .newest, "finishedSort." + kind.rawValue)
    }

    var body: some View {
        let items = model.backlog.items.filter { $0.kind == kind }
        let waiting = items.filter { $0.finished == nil }
        let done = sort.sorted(items.filter { $0.finished != nil })
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text(kind.title).serif(26).foregroundStyle(Theme.ink)
                Spacer()
                let count = finished ? done.count : waiting.count
                if count > 0 { Text(finished ? "\(count) finished" : "\(count) to go").sans(13).foregroundStyle(Theme.muted) }
                if finished, count > 1 {
                    SortMenu(sort: $sort) {
                        switch $0 {
                        case .newest: "Recently finished"
                        case .oldest: "First finished"
                        case .title: "Title A to Z"
                        case .creator: "\(kind.creator) A to Z"
                        }
                    }
                    .padding(.leading, 8)
                }
                if !finished {
                    Button(action: add) {
                        Image(systemName: "plus").font(.system(size: 12, weight: .semibold)).frame(width: 28, height: 28)
                            .overlay { Circle().strokeBorder(Theme.line) }
                            .contentShape(.circle)
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Theme.ink)
                    .help("Add a \(kind.singular)")
                    .accessibilityLabel("Add a \(kind.singular)")
                    .padding(.leading, 6)
                }
            }
            if finished {
                if done.isEmpty {
                    empty("No finished \(kind.plural) yet. Tick one off and it lands here.")
                } else {
                    EntryList(items: done)
                }
            } else if waiting.isEmpty {
                VStack(spacing: 12) {
                    empty(items.isEmpty ? "No \(kind.plural) yet. Add one you want to \(kind.verb)." : "All done here.")
                    Button("Add a \(kind.singular)", action: add).buttonStyle(PillButton())
                }
                .frame(maxWidth: .infinity)
                .padding(.bottom, 16)
            } else {
                EntryList(items: waiting)
            }
        }
        .panel(20)
        .frame(maxWidth: .infinity)
    }

    private func empty(_ text: String) -> some View {
        Text(text)
            .sans(14)
            .foregroundStyle(Theme.muted)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .padding(.top, 24)
    }
}

/// Rows that open into the edit box in place.
private struct EntryList: View {
    @Environment(AppModel.self) private var model
    let items: [BacklogItem]
    var showsKind = false
    @State private var editing: UUID?

    var body: some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                if editing == item.id {
                    EntryForm(item: item, isNew: false, cancel: { editing = nil }) { item, cover in
                        model.backlog.update(item, cover: cover)
                        editing = nil
                    }
                    .padding(.vertical, 10)
                } else {
                    EntryRow(item: item, showsKind: showsKind) { editing = item.id }
                }
                if item != items.last { Rule() }
            }
        }
    }
}

/// The box for adding or changing a game, book or show.
private struct EntryForm: View {
    @Environment(AppModel.self) private var model
    @State var item: BacklogItem
    let isNew: Bool
    /// Set when the box can add any kind. It follows this as it changes.
    var kindChoice: Binding<BacklogItem.Kind>? = nil
    var cancel: () -> Void = {}
    let save: (BacklogItem, Data?) -> Void

    @State private var cover: Data?
    /// A picture the user picked isn't replaced by Auto-fill.
    @State private var coverIsOwn = false
    @State private var matches: [MediaMatch] = []
    @State private var chosen: String?
    @State private var message: String?
    @State private var work: Task<Void, Never>?
    @State private var busy = false
    @State private var choosingFile = false
    @FocusState private var titleFocused: Bool

    private var title: String { item.title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var creator: String { item.creator.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let kindChoice {
                PillPicker(options: BacklogItem.Kind.shelves, selection: kindChoice) { $0.singular.capitalized }
                    .onChange(of: kindChoice.wrappedValue) { _, kind in switchKind(to: kind) }
            }
            HStack(alignment: .top, spacing: 14) {
                coverButton
                VStack(spacing: 10) {
                    EntryField(prompt: "Name", text: $item.title).focused($titleFocused)
                    EntryField(prompt: item.kind.creator, text: $item.creator)
                    HStack(spacing: 8) {
                        Button(action: search) {
                            HStack(spacing: 6) {
                                Image(systemName: "wand.and.stars").font(.system(size: 12))
                                Text(busy ? "Looking…" : "Auto-fill")
                            }
                        }
                        .buttonStyle(PillButton(kind: .primary))
                        .disabled(title.isEmpty || busy)
                        .help("Find the \(item.kind.creator.lowercased()) and cover from the name")
                        Spacer(minLength: 0)
                        if !isNew { Button("Cancel", action: cancel).buttonStyle(PillButton()).keyboardShortcut(.cancelAction) }
                        Button(isNew ? "Add" : "Save", action: submit)
                            .buttonStyle(PillButton(kind: .ink))
                            .disabled(title.isEmpty || busy)
                    }
                }
                .onSubmit(submit)
            }
            if let message { Text(message).sans(13).foregroundStyle(Theme.muted) }
            if !matches.isEmpty { choices }
        }
        .padding(14)
        .background(Theme.paper, in: .rect(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).strokeBorder(Theme.line) }
        .fileImporter(isPresented: $choosingFile, allowedContentTypes: [.image]) { useFile($0) }
        .task { if !isNew { titleFocused = true } }
        .onDisappear { work?.cancel() }
    }

    private var coverButton: some View {
        VStack(spacing: 6) {
            Button { choosingFile = true } label: {
                CoverImage(url: model.backlog.coverURL(item), data: cover, kind: item.kind, width: kindChoice == nil ? 84 : 112)
                    .overlay(alignment: .bottom) {
                        if cover == nil, item.cover == nil {
                            Text("Add cover").sans(11, .medium).foregroundStyle(Theme.muted).padding(.bottom, 12)
                        }
                    }
            }
            .buttonStyle(.plain)
            .coverDrop { result in
                switch result {
                case .success(let picture):
                    cover = picture
                    coverIsOwn = true
                    message = nil
                case .failure(let error): message = error.localizedDescription
                }
            }
            .help("Choose a picture, or drop one here from Finder, the Dock or a browser")
            .accessibilityLabel(cover == nil && item.cover == nil ? "Add a cover" : "Change the cover")
            if cover != nil || item.cover != nil {
                Button("Remove") {
                    cover = nil
                    item.cover = nil
                    coverIsOwn = false
                }
                .buttonStyle(.plain)
                .sans(12)
                .foregroundStyle(Theme.muted)
                .accessibilityLabel("Remove the cover")
            }
        }
        .disabled(busy)
    }

    private var choices: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 8) {
                    ForEach(matches) { match in
                        Button { work = Task { await fill(match) } } label: { MatchCard(match: match, kind: item.kind, chosen: match.id == chosen) }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(match.id == chosen ? .isSelected : [])
                    }
                }
                .padding(.bottom, 8)
            }
            Text("From \(item.kind.sources)").sans(11).foregroundStyle(Theme.muted)
        }
        .disabled(busy)
    }

    /// Keeps what's typed, but a match or cover found for the last kind is wrong for this one.
    private func switchKind(to kind: BacklogItem.Kind) {
        work?.cancel()
        busy = false
        item.kind = kind
        matches = []
        chosen = nil
        message = nil
        if !coverIsOwn {
            cover = nil
            item.cover = nil
        }
    }

    private func search() {
        guard !title.isEmpty else { return }
        work?.cancel()
        work = Task {
            busy = true
            defer { busy = false }
            matches = []
            chosen = nil
            message = nil
            do {
                let result = try await model.backlog.lookup.search(item.kind, title: title, creator: creator)
                try Task.checkCancellation()
                matches = result.matches
                if let best = result.best {
                    await fill(best)
                    if message == nil, matches.count > 1 { message = "Filled in. If that’s the wrong one, pick another." }
                } else {
                    message = matches.isEmpty ? "Nothing found for “\(title)”. You can still fill it in yourself." : "Which one is it?"
                }
            } catch {
                if !Task.isCancelled { message = "Couldn’t look that up. \(error.localizedDescription)" }
            }
        }
    }

    private func fill(_ match: MediaMatch) async {
        busy = true
        defer { busy = false }
        item.title = match.title
        item.creator = match.creator
        chosen = match.id
        message = nil
        guard !coverIsOwn else { return }
        // The last match's cover would be wrong for this one.
        cover = nil
        item.cover = nil
        guard let url = match.coverURL else { message = "No cover found for this one. Click the cover to add your own."; return }
        do {
            let data = try await model.backlog.lookup.cover(at: url)
            guard !Task.isCancelled else { return }
            guard let picture = BacklogStore.shrink(data) else { throw BacklogStore.NotAnImage() }
            cover = picture
        } catch {
            if !Task.isCancelled { message = "The cover didn’t load. Try again, or click the cover to add your own." }
        }
    }

    private func useFile(_ result: Result<URL, Error>) {
        do {
            let file = try result.get()
            let scoped = file.startAccessingSecurityScopedResource()
            defer { if scoped { file.stopAccessingSecurityScopedResource() } }
            guard let picture = BacklogStore.shrink(try Data(contentsOf: file)) else { throw BacklogStore.NotAnImage() }
            cover = picture
            coverIsOwn = true
            message = nil
        } catch {
            message = error.localizedDescription
        }
    }

    private func submit() {
        guard !title.isEmpty, !busy else { return }
        var item = item
        item.title = title
        item.creator = creator
        save(item, cover)
        guard isNew else { return }
        self.item = BacklogItem(title: "", kind: item.kind)
        cover = nil
        coverIsOwn = false
        matches = []
        chosen = nil
        message = "Added “\(item.title)” to \(item.kind.title)."
        titleFocused = true
    }
}

private struct MatchCard: View {
    let match: MediaMatch
    let kind: BacklogItem.Kind
    let chosen: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            CoverFrame(kind: kind, width: 96) {
                if let url = match.thumbnailURL {
                    AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
                }
            }
            .overlay { if chosen { RoundedRectangle(cornerRadius: 6).strokeBorder(Theme.green, lineWidth: 3) } }
            .overlay(alignment: .topTrailing) {
                if chosen {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 18))
                        .foregroundStyle(.white, Theme.greenFill)
                        .padding(6)
                }
            }
            Text(match.title).sans(12, .medium).foregroundStyle(Theme.ink).lineLimit(4)
            Text([match.year.map(String.init), match.creator.isEmpty ? nil : match.creator].compactMap(\.self).joined(separator: ", "))
                .sans(11)
                .foregroundStyle(Theme.muted)
                .lineLimit(2)
        }
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
        .frame(width: 96, alignment: .leading)
        .contentShape(.rect)
        .help(match.title)
    }
}

private struct EntryRow: View {
    @Environment(AppModel.self) private var model
    let item: BacklogItem
    var showsKind = false
    let edit: () -> Void
    @State private var askingDate = false

    var body: some View {
        let done = item.finished != nil
        HStack(spacing: 12) {
            Button { if done { model.backlog.setFinished(item, on: nil) } else { askingDate = true } } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(done ? Theme.green : Theme.muted)
                    .frame(width: 28, height: 28)
                    .contentShape(.rect)
            }
            .help(done ? "Move back to Up next" : "Mark as finished")
            .accessibilityLabel(done ? "Move \(item.title) back to Up next" : "Mark \(item.title) as finished")
            .popover(isPresented: $askingDate, arrowEdge: .bottom) { FinishDate(item: item) { askingDate = false } }
            CoverImage(url: model.backlog.coverURL(item), data: nil, kind: item.kind, width: 48)
                .coverDrop { if case .success(let picture) = $0 { model.backlog.update(item, cover: picture) } }
                .help("Drop a picture here to change the cover")
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).sans(15, .medium).foregroundStyle(Theme.ink)
                if !item.creator.isEmpty { Text(item.creator).sans(13).foregroundStyle(Theme.muted) }
                if showsKind, item.finished == nil {
                    Label(item.kind.singular.capitalized, systemImage: item.kind.symbol).sans(12).foregroundStyle(Theme.muted)
                }
                if let finished = item.finishedText {
                    Button { askingDate = true } label: {
                        Label("Finished \(finished)", systemImage: "checkmark")
                            .sans(12, .medium)
                            .foregroundStyle(Theme.greenText)
                    }
                    .help("Change the date")
                }
            }
            .lineLimit(2)
            Spacer(minLength: 4)
            HStack(spacing: 0) {
                icon("pencil", "Edit \(item.title)", action: edit)
                icon("trash", "Delete \(item.title)") { model.backlog.delete(item) }
            }
        }
        .buttonStyle(.plain)
        .disabled(!model.backlog.canEdit)
        .padding(.vertical, 10)
        .contextMenu {
            Button("Edit", action: edit)
            Button("Delete", role: .destructive) { model.backlog.delete(item) }
        }
    }

    private func icon(_ name: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name).font(.system(size: 13)).foregroundStyle(Theme.muted).frame(width: 28, height: 28).contentShape(.rect)
        }
        .help(label)
        .accessibilityLabel(label)
    }
}

/// Asks when something was finished, then moves it to Finished. Also changes the date of a finished one.
private struct FinishDate: View {
    @Environment(AppModel.self) private var model
    let item: BacklogItem
    let close: () -> Void
    @State private var date: Date
    /// For something finished long enough ago that only the year is remembered.
    @State private var yearOnly: Bool
    private let thisYear = Calendar.current.component(.year, from: .now)

    init(item: BacklogItem, close: @escaping () -> Void) {
        self.item = item
        self.close = close
        _date = State(initialValue: item.finished ?? .now)
        _yearOnly = State(initialValue: item.finishedYearOnly == true)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(item.finished == nil ? "When did you finish it?" : "Finished on").sans(15, .medium).foregroundStyle(Theme.ink)
            Text(item.title).sans(13).foregroundStyle(Theme.muted).lineLimit(2)
            PillPicker(options: [false, true], selection: $yearOnly) { $0 ? "Just the year" : "Date" }
            if yearOnly {
                yearPicker
            } else {
                DatePicker("Finished on", selection: $date, in: ...Date.now, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .labelsHidden()
                    .tint(Theme.green)
            }
            HStack {
                Button(yearOnly ? "This year" : "Today") { date = .now }.buttonStyle(PillButton())
                Spacer()
                Button("Cancel", action: close).buttonStyle(PillButton()).keyboardShortcut(.cancelAction)
                Button(item.finished == nil ? "Finished" : "Save") {
                    model.backlog.setFinished(item, on: date, yearOnly: yearOnly)
                    close()
                }
                .buttonStyle(PillButton(kind: .ink))
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 320)
        .background(Theme.paper)
    }

    private var year: Int { Calendar.current.component(.year, from: date) }

    private var yearPicker: some View {
        HStack {
            step("chevron.left", by: -1, enabled: year > 1950, label: "Year before")
            Spacer()
            Text(String(year)).serif(40).foregroundStyle(Theme.ink).monospacedDigit()
            Spacer()
            step("chevron.right", by: 1, enabled: year < thisYear, label: "Year after")
        }
        .padding(.vertical, 18)
        .padding(.horizontal, 6)
        .background(Theme.panel, in: .rect(cornerRadius: 12))
    }

    private func step(_ symbol: String, by change: Int, enabled: Bool, label: String) -> some View {
        Button {
            date = min(Calendar.current.date(byAdding: .year, value: change, to: date) ?? date, .now)
        } label: {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold)).frame(width: 34, height: 34).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(enabled ? Theme.ink : Theme.muted.opacity(0.4))
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

/// A cover from a file or from data not saved yet, or a placeholder.
private struct CoverImage: View {
    let url: URL?
    let data: Data?
    let kind: BacklogItem.Kind
    let width: CGFloat
    @State private var picture: NSImage?

    var body: some View {
        CoverFrame(kind: kind, width: width) {
            if let picture { Image(nsImage: picture).resizable().scaledToFill() }
        }
        .onChange(of: url, initial: true, load)
        .onChange(of: data, load)
    }

    private func load() { picture = data.flatMap(NSImage.init(data:)) ?? url.flatMap(NSImage.init(contentsOf:)) }
}

private struct CoverFrame<Content: View>: View {
    let kind: BacklogItem.Kind
    let width: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        RoundedRectangle(cornerRadius: 6)
            .fill(Theme.strip)
            .overlay { Image(systemName: kind.symbol).font(.system(size: width * 0.28)).foregroundStyle(Theme.muted) }
            .overlay { content }
            .frame(width: width, height: width * 1.4)
            .clipShape(.rect(cornerRadius: 6))
            .contentShape(.rect)
    }
}

private struct EntryField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        TextField("", text: $text)
            .textFieldStyle(.plain)
            .foregroundStyle(Theme.ink)
            // The field's own prompt ignores its color and looks like typed text.
            .background(alignment: .leading) {
                if text.isEmpty { Text(prompt).foregroundStyle(Theme.muted).accessibilityHidden(true) }
            }
            .sans(14)
            .accessibilityLabel(prompt)
            .padding(.horizontal, 12)
            .frame(height: 36)
            .background(Theme.raised, in: .rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line) }
    }
}
