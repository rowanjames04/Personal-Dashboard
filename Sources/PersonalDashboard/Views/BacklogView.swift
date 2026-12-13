import DashboardCore
import SwiftUI

struct BacklogView: View {
    @Environment(AppModel.self) private var model
    @State private var kind: BacklogItem.Kind?
    @State private var editing: UUID?

    var body: some View {
        let backlog = model.backlog
        let shown = backlog.items.filter { kind == nil || $0.kind == kind }
        let waiting = shown.filter { $0.finished == nil }
        let finished = shown.filter { $0.finished != nil }.sorted { $0.finished! > $1.finished! }
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Backlog").serif(36).foregroundStyle(Theme.ink)
                if let error = backlog.error { Notice(text: error) }
                AddEntry(filter: kind).disabled(!backlog.canEdit)
                PillPicker(options: [nil] + BacklogItem.Kind.allCases.map(Optional.some), selection: $kind) { option in
                    let count = backlog.items.filter { $0.finished == nil && (option == nil || $0.kind == option) }.count
                    return "\(option?.title ?? "All") \(count)"
                }
                if shown.isEmpty {
                    EmptyMessage(title: "Nothing here yet", detail: "Add something you want to play, read or watch.")
                } else {
                    if waiting.isEmpty {
                        Text("All done here.").sans(14).foregroundStyle(Theme.muted)
                    } else {
                        rows(waiting)
                    }
                    if !finished.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            SectionTitle(title: "Finished")
                            rows(finished)
                        }
                    }
                }
            }
            .padding(28)
            .frame(maxWidth: 800)
            .frame(maxWidth: .infinity)
        }
        .overlay(alignment: .bottom) { if let deleted = backlog.lastDeleted { undoBar(deleted.item) } }
    }

    private func rows(_ items: [BacklogItem]) -> some View {
        VStack(spacing: 0) {
            ForEach(items) { item in
                if editing == item.id {
                    EditEntry(item: item) { editing = nil }
                } else {
                    EntryRow(item: item) { editing = item.id }
                }
                if item != items.last { Rule() }
            }
        }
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

private struct AddEntry: View {
    @Environment(AppModel.self) private var model
    let filter: BacklogItem.Kind?
    @State private var title = ""
    @State private var note = ""
    @State private var kind = BacklogItem.Kind.game
    @FocusState private var titleFocused: Bool

    private var cleanTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                EntryField(prompt: "What do you want to get to?", text: $title).focused($titleFocused)
                EntryField(prompt: "Note (optional)", text: $note).frame(maxWidth: 220)
            }
            .onSubmit(add)
            HStack {
                PillPicker(options: BacklogItem.Kind.allCases, selection: $kind) { $0.title }
                Spacer()
                Button("Add", action: add).buttonStyle(PillButton(kind: .ink)).disabled(cleanTitle.isEmpty)
            }
        }
        .panel()
        .onChange(of: filter, initial: true) { if let filter { kind = filter } }
    }

    private func add() {
        guard !cleanTitle.isEmpty else { return }
        model.backlog.add(title: cleanTitle, note: note.trimmingCharacters(in: .whitespacesAndNewlines), kind: kind)
        title = ""
        note = ""
        titleFocused = true
    }
}

private struct EditEntry: View {
    @Environment(AppModel.self) private var model
    @State var item: BacklogItem
    let close: () -> Void

    private var cleanTitle: String { item.title.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                EntryField(prompt: "Title", text: $item.title)
                EntryField(prompt: "Note (optional)", text: $item.note).frame(maxWidth: 220)
            }
            .onSubmit(save)
            HStack {
                PillPicker(options: BacklogItem.Kind.allCases, selection: $item.kind) { $0.title }
                Spacer()
                Button("Cancel", action: close).buttonStyle(PillButton()).keyboardShortcut(.cancelAction)
                Button("Save", action: save).buttonStyle(PillButton(kind: .ink)).disabled(cleanTitle.isEmpty)
            }
        }
        .panel()
        .padding(.vertical, 10)
    }

    private func save() {
        guard !cleanTitle.isEmpty else { return }
        item.title = cleanTitle
        item.note = item.note.trimmingCharacters(in: .whitespacesAndNewlines)
        model.backlog.update(item)
        close()
    }
}

private struct EntryRow: View {
    @Environment(AppModel.self) private var model
    let item: BacklogItem
    let edit: () -> Void

    var body: some View {
        let done = item.finished != nil
        HStack(spacing: 14) {
            Button { model.backlog.toggleFinished(item) } label: {
                Image(systemName: done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20))
                    .foregroundStyle(done ? Theme.green : Theme.muted)
                    .frame(width: 28, height: 28)
                    .contentShape(.rect)
            }
            .help(done ? "Move back to the list" : "Mark as finished")
            .accessibilityLabel(done ? "Mark \(item.title) as not finished" : "Mark \(item.title) as finished")
            VStack(alignment: .leading, spacing: 3) {
                Text(item.title).sans(15, .medium).foregroundStyle(done ? Theme.muted : Theme.ink).strikethrough(done)
                if !item.note.isEmpty { Text(item.note).sans(13).foregroundStyle(Theme.muted) }
            }
            .lineLimit(2)
            Spacer(minLength: 8)
            Text(item.kind.title)
                .sans(12, .medium)
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 8)
                .frame(height: 24)
                .background(Theme.panel, in: .rect(cornerRadius: 7))
            icon("pencil", "Edit \(item.title)", action: edit)
            icon("trash", "Delete \(item.title)") { model.backlog.delete(item) }
        }
        .buttonStyle(.plain)
        .disabled(!model.backlog.canEdit)
        .padding(.vertical, 12)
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

private struct EntryField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Theme.muted))
            .textFieldStyle(.plain)
            .sans(14)
            .foregroundStyle(Theme.ink)
            .accessibilityLabel(prompt)
            .padding(.horizontal, 12)
            .frame(height: 38)
            .background(Theme.raised, in: .rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line) }
    }
}
