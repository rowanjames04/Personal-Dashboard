import Foundation

public enum NewsCategory: String, CaseIterable, Identifiable, Sendable {
    case ai = "AI for Engineers", tech = "Tech", markets = "Markets", security = "Security"
    public var id: String { rawValue }
}

public struct NewsSource: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let category: NewsCategory
    public let url: URL

    init(_ id: String, _ name: String, _ category: NewsCategory, _ url: String) {
        self.id = id
        self.name = name
        self.category = category
        self.url = URL(string: url)!
    }

    /// When two sources carry the same link, the earlier one in this list wins.
    public static let all: [NewsSource] = [
        .init("simonw", "Simon Willison", .ai, "https://simonwillison.net/atom/everything/"),
        .init("latent", "Latent Space", .ai, "https://www.latent.space/feed"),
        .init("openai", "OpenAI", .ai, "https://openai.com/news/rss.xml"),
        .init("huggingface", "Hugging Face", .ai, "https://huggingface.co/blog/feed.xml"),
        .init("github-ai", "GitHub AI", .ai, "https://github.blog/ai-and-ml/feed/"),
        .init("techcrunch-ai", "TechCrunch AI", .ai, "https://techcrunch.com/category/artificial-intelligence/feed/"),
        .init("ars", "Ars Technica", .tech, "https://feeds.arstechnica.com/arstechnica/index"),
        .init("register", "The Register", .tech, "https://www.theregister.com/headlines.atom"),
        .init("hn", "Hacker News", .tech, "https://news.ycombinator.com/rss"),
        .init("verge", "The Verge", .tech, "https://www.theverge.com/rss/index.xml"),
        .init("techcrunch", "TechCrunch", .tech, "https://techcrunch.com/feed/"),
        .init("cnbc", "CNBC", .markets, "https://www.cnbc.com/id/100003114/device/rss/rss.html"),
        .init("marketwatch", "MarketWatch", .markets, "https://feeds.content.dowjones.io/public/rss/mw_topstories"),
        .init("bleeping", "BleepingComputer", .security, "https://www.bleepingcomputer.com/feed/"),
        .init("krebs", "Krebs on Security", .security, "https://krebsonsecurity.com/feed/"),
    ]
}

public struct Article: Identifiable, Hashable, Sendable {
    public var id: String { url.absoluteString }
    public let title: String
    public let summary: String
    public let url: URL
    public let commentsURL: URL?
    public let imageURL: URL?
    public let date: Date
    public let source: NewsSource
}

public struct NewsService: Sendable {
    private static let perSource = 25
    private let session: URLSession
    public init(session: URLSession = .shared) { self.session = session }

    public func articles(from source: NewsSource) async throws -> [Article] {
        var request = URLRequest(url: source.url, timeoutInterval: 20)
        request.setValue("PersonalDashboard/0.1", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return Array(try FeedParser.parse(data, source: source).sorted { $0.date > $1.date }.prefix(Self.perSource))
    }

    /// Newest first, one entry per link.
    public static func merge(_ bySource: [String: [Article]], sources: [NewsSource]) -> [Article] {
        var seen = Set<String>()
        return sources.flatMap { bySource[$0.id] ?? [] }
            .filter { seen.insert(dedupeKey($0.url)).inserted }
            .sorted { $0.date > $1.date }
    }

    /// Keeps one busy source from filling a short list.
    public static func varied(_ articles: [Article], count: Int, perSource: Int) -> [Article] {
        var used: [String: Int] = [:]
        return Array(articles.filter {
            used[$0.source.id, default: 0] += 1
            return used[$0.source.id]! <= perSource
        }.prefix(count))
    }

    private static func dedupeKey(_ url: URL) -> String {
        guard var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return url.absoluteString }
        let kept = (parts.queryItems ?? []).filter { !$0.name.hasPrefix("utm_") && $0.name != "mod" }
        parts.queryItems = kept.isEmpty ? nil : kept
        parts.fragment = nil
        return parts.string ?? url.absoluteString
    }
}
