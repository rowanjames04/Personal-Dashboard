import Foundation

/// A web page's title, summary and picture, as it describes itself for sharing. Pages are
/// untrusted: markup is stripped and only http(s) pictures are kept.
public struct LinkPreview: Equatable, Sendable {
    public var title: String?
    public var summary: String?
    public var image: URL?

    private static let largestPage = 3_000_000

    public static func fetch(_ url: URL, session: URLSession = .shared) async throws -> LinkPreview {
        guard ["http", "https"].contains(url.scheme?.lowercased()) else { throw URLError(.unsupportedURL) }
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("Mozilla/5.0 (Macintosh) PersonalDashboard/1.0", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { throw URLError(.badServerResponse) }
        // A link straight to a picture is its own preview.
        if http.mimeType?.hasPrefix("image/") == true { return LinkPreview(title: nil, summary: nil, image: response.url ?? url) }
        let html = String(decoding: data.prefix(largestPage), as: UTF8.self)
        return parse(html, page: response.url ?? url)
    }

    public static func parse(_ html: String, page: URL) -> LinkPreview {
        // Only the head describes the page; the body may quote other pages' tags.
        let head = html.range(of: "</head>", options: .caseInsensitive).map { String(html[..<$0.lowerBound]) } ?? html
        var meta: [String: String] = [:]
        for tag in head.matches(of: /<meta\s[^>]*>/.ignoresCase()) {
            let attributes = Self.attributes(String(tag.0))
            guard let key = (attributes["property"] ?? attributes["name"])?.lowercased(), let content = attributes["content"], meta[key] == nil else { continue }
            meta[key] = content
        }
        let titleTag = head.firstMatch(of: /(?is)<title[^>]*>(.*?)<\/title>/).map { String($0.1) }
        func clean(_ text: String?) -> String? {
            guard let text else { return nil }
            let plain = FeedParser.plainText(text)
            return plain.isEmpty ? nil : String(plain.prefix(500))
        }
        let image = (meta["og:image"] ?? meta["og:image:url"] ?? meta["twitter:image"] ?? meta["twitter:image:src"])
            .flatMap { URL(string: FeedParser.decodeEntities($0.trimmingCharacters(in: .whitespaces)), relativeTo: page)?.absoluteURL }
            .flatMap { ["http", "https"].contains($0.scheme?.lowercased()) ? $0 : nil }
        return LinkPreview(title: clean(meta["og:title"] ?? meta["twitter:title"] ?? titleTag),
                           summary: clean(meta["og:description"] ?? meta["twitter:description"] ?? meta["description"]),
                           image: image)
    }

    private static func attributes(_ tag: String) -> [String: String] {
        var found: [String: String] = [:]
        for match in tag.matches(of: /([a-zA-Z:-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')/) {
            found[String(match.1).lowercased()] = String(match.2 ?? match.3 ?? "")
        }
        return found
    }
}
