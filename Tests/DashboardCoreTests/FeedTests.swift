import Foundation
import Testing
@testable import DashboardCore

private let ars = NewsSource.all.first { $0.id == "ars" }!
private let hn = NewsSource.all.first { $0.id == "hn" }!

private func rss(_ items: String) -> Data {
    Data("<rss xmlns:media=\"http://search.yahoo.com/mrss/\"><channel><title>Feed</title><link>https://feed.example</link>\(items)</channel></rss>".utf8)
}

@Suite struct FeedTests {
    @Test func readsRSS() throws {
        let article = try #require(try FeedParser.parse(rss("""
        <item><title><![CDATA[Chips &#8217;n <i>dips</i>]]></title><link>https://a.example/1</link>
        <pubDate>Fri, 11 Dec 2026 15:16:48 -0500</pubDate><description>&lt;p&gt;Big &amp;amp; bold&lt;/p&gt;</description>
        <media:content url="https://a.example/i.jpg" medium="image"/></item>
        """), source: ars).first)
        #expect(article.title == "Chips ’n dips")
        #expect(article.summary == "Big & bold")
        #expect(article.imageURL?.absoluteString == "https://a.example/i.jpg")
        #expect(article.date == ISO8601DateFormatter().date(from: "2026-12-11T20:16:48Z"))
    }

    @Test func readsAtom() throws {
        let xml = """
        <feed xmlns="http://www.w3.org/2005/Atom"><title>F</title><entry><title>Post</title>
        <link rel="alternate" href="https://a.example/post"/><link rel="edit" href="https://a.example/edit"/>
        <updated>2026-12-11T17:14:33-05:00</updated></entry></feed>
        """
        let articles = try FeedParser.parse(Data(xml.utf8), source: ars)
        #expect(articles.map(\.url.absoluteString) == ["https://a.example/post"])
    }

    @Test func dropsUnsafeLinks() throws {
        let item = "<item><title>Bad</title><link>file:///etc/passwd</link><pubDate>Fri, 11 Dec 2026 15:16:48 GMT</pubDate></item>"
        #expect(try FeedParser.parse(rss(item), source: ars).isEmpty)
    }

    @Test func hackerNewsKeepsDiscussionLink() throws {
        let item = """
        <item><title>Show</title><link>https://a.example/x</link><pubDate>Fri, 11 Dec 2026 15:16:48 +0000</pubDate>
        <comments>https://news.ycombinator.com/item?id=1</comments><description>Comments</description></item>
        """
        let article = try #require(try FeedParser.parse(rss(item), source: hn).first)
        #expect(article.commentsURL?.host == "news.ycombinator.com")
        #expect(article.summary.isEmpty)
    }

    @Test func mergeRemovesDuplicateLinks() throws {
        let one = "<item><title>A</title><link>https://a.example/x?utm_source=rss</link><pubDate>Fri, 11 Dec 2026 15:16:48 +0000</pubDate></item>"
        let two = "<item><title>A</title><link>https://a.example/x</link><pubDate>Fri, 11 Dec 2026 15:16:48 +0000</pubDate></item>"
        let merged = NewsService.merge(["ars": try FeedParser.parse(rss(one), source: ars), "hn": try FeedParser.parse(rss(two), source: hn)],
                                       sources: [ars, hn])
        #expect(merged.map(\.source.id) == ["ars"])
    }
}
