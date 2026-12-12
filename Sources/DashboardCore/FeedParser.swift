import Foundation

/// Reads RSS 2.0 and Atom. Feed content is untrusted: only http(s) links survive and markup is stripped.
public enum FeedParser {
    public static func parse(_ data: Data, source: NewsSource) throws -> [Article] {
        let delegate = Delegate(source: source)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        // A truncated feed still yields the entries read before the error.
        if !parser.parse(), delegate.articles.isEmpty {
            throw parser.parserError ?? URLError(.cannotParseResponse)
        }
        return delegate.articles
    }

    static func date(_ text: String) -> Date? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: text) { return date }
        iso.formatOptions.insert(.withFractionalSeconds)
        if let date = iso.date(from: text) { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["EEE, d MMM yyyy HH:mm:ss Z", "EEE, d MMM yyyy HH:mm:ss zzz", "d MMM yyyy HH:mm:ss Z"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    static func plainText(_ html: String) -> String {
        // Decode before stripping too, since some feeds escape their markup.
        let stripped = decodeEntities(html).replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        return decodeEntities(stripped)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: " ([.,;:!?])", with: "$1", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }

    static func decodeEntities(_ text: String) -> String {
        guard text.contains("&") else { return text }
        var output = ""
        var rest = Substring(text)
        while let amp = rest.firstIndex(of: "&") {
            output += rest[..<amp]
            let tail = rest[rest.index(after: amp)...]
            if let end = tail.prefix(10).firstIndex(of: ";"), let character = entity(tail[..<end]) {
                output += character
                rest = tail[tail.index(after: end)...]
            } else {
                output += "&"
                rest = tail
            }
        }
        return output + rest
    }

    private static func entity(_ name: Substring) -> String? {
        if name.hasPrefix("#") {
            let digits = name.dropFirst()
            let code = digits.lowercased().hasPrefix("x") ? UInt32(digits.dropFirst(), radix: 16) : UInt32(digits)
            return code.flatMap(Unicode.Scalar.init).map { String(Character($0)) }
        }
        return ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'", "nbsp": " ", "mdash": "—", "ndash": "–",
                "hellip": "…", "rsquo": "’", "lsquo": "‘", "ldquo": "“", "rdquo": "”"][String(name)]
    }

    static func firstImage(in html: String) -> String? {
        guard let match = html.firstMatch(of: /<img[^>]+src=["']([^"']+)["']/) else { return nil }
        return String(match.1)
    }

    static func webURL(_ text: String?) -> URL? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), let url = URL(string: text),
              ["http", "https"].contains(url.scheme?.lowercased()), url.host != nil else { return nil }
        return url
    }

    private final class Delegate: NSObject, XMLParserDelegate {
        let source: NewsSource
        var articles: [Article] = []
        private var fields: [String: String] = [:]
        private var image: String?
        private var inItem = false
        private var text = ""

        init(source: NewsSource) { self.source = source }

        func parser(_: XMLParser, didStartElement element: String, namespaceURI _: String?, qualifiedName _: String?, attributes: [String: String]) {
            if element == "item" || element == "entry" {
                inItem = true
                fields = [:]
                image = nil
            }
            guard inItem else { return }
            text = ""
            switch element {
            case "link":
                if let href = attributes["href"], attributes["rel"] ?? "alternate" == "alternate" { fields["link"] = href }
            case "media:thumbnail":
                image = image ?? attributes["url"]
            case "media:content", "enclosure":
                let kind = attributes["medium"] ?? attributes["type"] ?? "image"
                if kind.hasPrefix("image") { image = image ?? attributes["url"] }
            default: break
            }
        }

        func parser(_: XMLParser, foundCharacters string: String) { if inItem { text += string } }
        func parser(_: XMLParser, foundCDATA data: Data) { if inItem { text += String(decoding: data, as: UTF8.self) } }

        func parser(_: XMLParser, didEndElement element: String, namespaceURI _: String?, qualifiedName _: String?) {
            guard inItem else { return }
            if element == "item" || element == "entry" {
                finish()
                inItem = false
            } else if fields[element] == nil, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                fields[element] = text
            }
            text = ""
        }

        private func finish() {
            let title = FeedParser.plainText(fields["title"] ?? "")
            guard !title.isEmpty, let url = FeedParser.webURL(fields["link"]),
                  let date = (fields["pubDate"] ?? fields["published"] ?? fields["updated"] ?? fields["dc:date"]).flatMap(FeedParser.date)
            else { return }
            let body = fields["content:encoded"] ?? fields["content"]
            let blurb = fields["description"] ?? fields["summary"] ?? body ?? ""
            let comments = source.id == "hn" ? FeedParser.webURL(fields["comments"]) : nil
            // Hacker News descriptions only hold a "Comments" link.
            let summary = comments == nil ? String(FeedParser.plainText(String(blurb.prefix(4000))).prefix(280)) : ""
            let picture = image ?? FeedParser.firstImage(in: blurb) ?? body.flatMap(FeedParser.firstImage)
            articles.append(Article(title: title, summary: summary, url: url, commentsURL: comments,
                                    imageURL: FeedParser.webURL(picture.map(FeedParser.decodeEntities)),
                                    date: min(date, .now), source: source))
        }
    }
}
