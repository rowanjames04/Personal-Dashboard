import Foundation
import Testing
import UniformTypeIdentifiers
@testable import DashboardCore

@Suite struct CollectionsTests {
    let folder = FileManager.default.temporaryDirectory.appending(path: "collections-\(UUID().uuidString)")
    var store: CollectionsStore { CollectionsStore(file: folder.appending(path: "collections.json")) }

    @Test func savesAndLoads() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try store.load() == CollectionsLibrary())
        let note = Block(kind: .text, text: "Remember this")
        let link = Block(kind: .link, title: "Example", url: URL(string: "https://www.example.com/a"))
        let library = CollectionsLibrary(channels: [Channel(name: "Ideas", blocks: [link.id, note.id]), Channel(name: "Links", blocks: [link.id])],
                                         blocks: [note, link])
        try store.save(library)
        #expect(try store.load() == library)
        #expect(link.site == "example.com")
        #expect(CollectionsLibrary(channels: [Channel(name: "A", blocks: [note.id])], blocks: [note, link]).unconnected == [link])
    }

    @Test func copiesFilesInKeepingTheirType() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let source = folder.appending(path: "Report final.PDF")
        try Data("pdf".utf8).write(to: source)
        let name = try store.copyIn(source)
        #expect(name.hasSuffix(".pdf"))
        #expect(try Data(contentsOf: store.url(name)) == Data("pdf".utf8))
        #expect(FileManager.default.fileExists(atPath: source.path))
        #expect(try store.saveData(Data([1]), type: .png).hasSuffix(".png"))
        // Names never leave the folder.
        #expect(store.url("../../x") == store.folder.appending(path: "x"))
    }

    @Test func keepsAFileItCannotRead() throws {
        defer { try? FileManager.default.removeItem(at: folder) }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: store.file)
        let error = try #require(throws: UnreadableFile.self) { try store.load() }
        #expect(error.localizedDescription.contains("collections"))
        #expect(try String(contentsOf: error.keptAt, encoding: .utf8) == "{")
    }

    @Test func readsLinkPreviews() {
        let page = URL(string: "https://example.com/post/1")!
        let html = """
        <html><head><title>Fallback &amp; title</title>
        <meta property="og:title" content="The &quot;real&quot; title">
        <meta name="description" content='A &lt;b&gt;short&lt;/b&gt; summary.'>
        <meta property="og:image" content="/img/cover.jpg">
        </head><body><meta property="og:image" content="https://other.example/x.jpg"></body></html>
        """
        let preview = LinkPreview.parse(html, page: page)
        #expect(preview.title == "The \"real\" title")
        #expect(preview.summary == "A short summary.")
        #expect(preview.image?.absoluteString == "https://example.com/img/cover.jpg")
        let plain = LinkPreview.parse("<title>Only a title</title><meta property='og:image' content='javascript:alert(1)'>", page: page)
        #expect(plain.title == "Only a title")
        #expect(plain.image == nil)
    }
}
