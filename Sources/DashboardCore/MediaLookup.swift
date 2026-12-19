import Foundation

/// A game, book or show found online.
public struct MediaMatch: Identifiable, Equatable, Sendable {
    public let id: String
    public let title: String
    /// The publisher of a game, the author of a book, the creator of a show.
    public let creator: String
    public let year: Int?
    public let coverURL: URL?
    public let thumbnailURL: URL?
    /// Anything else that tells two matches apart, like a show's network.
    public var detail: String? = nil
}

public struct LookupResult: Equatable, Sendable {
    public let matches: [MediaMatch]
    /// Set only when one match is clearly the one asked for. Otherwise the user has to choose.
    public let best: MediaMatch?
}

/// Finds the details of a game, book or show from its title. None of the sources need a key.
public struct MediaLookup: Sendable {
    private static let shown = 8
    private static let largestCover = 15_000_000
    private let session: URLSession
    public init(session: URLSession = .shared) { self.session = session }

    public func search(_ kind: BacklogItem.Kind, title: String, creator: String = "") async throws -> LookupResult {
        switch kind {
        case .game: try await games(title)
        case .book: try await books(title, author: creator)
        case .show: try await shows(title)
        }
    }

    public func cover(at url: URL) async throws -> Data {
        let data = try await get(url)
        guard data.count <= Self.largestCover else { throw URLError(.dataLengthExceedsMaximum) }
        return data
    }

    // MARK: Games

    private func games(_ title: String) async throws -> LookupResult {
        // Quotes and colons mean something to Wikipedia's search.
        let words = title.replacingOccurrences(of: #"["':]"#, with: " ", options: .regularExpression)
        let wikipedia: LookupResult
        do {
            wikipedia = try Self.games(from: try await get(Self.url("https://en.wikipedia.org/w/api.php", [
                "action": "query", "format": "json", "formatversion": "2",
                "generator": "search", "gsrsearch": words + #" hastemplate:"Infobox video game""#, "gsrlimit": "20",
                "prop": "pageimages|revisions|description",
                "piprop": "thumbnail", "pithumbsize": "600", "pilicense": "any", "pilimit": "20",
                "rvprop": "content", "rvslots": "main", "rvsection": "0",
            ])), title: title)
        } catch {
            let steam = try? await steamGames(title)
            guard let steam, !steam.matches.isEmpty else { throw error }
            return steam
        }
        if wikipedia.matches.contains(where: { Self.key($0.title) == Self.key(title) }) { return wikipedia }
        // Small games often have no Wikipedia article.
        guard let steam = try? await steamGames(title), !steam.matches.isEmpty else { return wikipedia }
        return LookupResult(matches: Array((steam.matches + wikipedia.matches).prefix(Self.shown)), best: steam.best)
    }

    static func games(from data: Data, title: String) throws -> LookupResult {
        struct Reply: Decodable {
            struct Query: Decodable { let pages: [Page] }
            struct Page: Decodable {
                struct Thumbnail: Decodable { let source: URL }
                struct Revision: Decodable { let slots: [String: Slot] }
                struct Slot: Decodable { let content: String? }
                let pageid: Int
                let title: String
                let index: Int?
                let description: String?
                let thumbnail: Thumbnail?
                let revisions: [Revision]?
            }
            let query: Query?
        }
        // Wikipedia leaves "query" out when nothing matches.
        let pages = try JSONDecoder().decode(Reply.self, from: data).query?.pages ?? []
        var remade = Set<String>()
        let found = pages.sorted { ($0.index ?? .max) < ($1.index ?? .max) }.compactMap { page -> MediaMatch? in
            guard let text = page.revisions?.first?.slots["main"]?.content, let box = Infobox(text) else { return nil }
            let name = page.title.replacingOccurrences(of: #"\s*\([^()]*\)$"#, with: "", options: .regularExpression)
            let id = "wikipedia-\(page.pageid)"
            // "God of War (2018 video game)" means there's another God of War.
            if page.title != name, year(in: String(page.title.dropFirst(name.count))) != nil { remade.insert(id) }
            let cover = page.thumbnail?.source ?? box.imageURL
            return MediaMatch(id: id, title: name, creator: box.publisher,
                              year: year(in: page.description ?? "") ?? year(in: box.fields["released"] ?? ""),
                              coverURL: cover.flatMap(safe), thumbnailURL: cover.flatMap(safe))
        }
        let exact = found.filter { key($0.title) == key(title) }
        let best = exact.count == 1 && !remade.contains(exact[0].id) ? exact[0] : nil
        return LookupResult(matches: Array((exact + found.filter { !exact.contains($0) }).prefix(shown)), best: best)
    }

    /// Only games with exactly this name, because Steam's search also returns add-ons and lookalikes.
    private func steamGames(_ title: String) async throws -> LookupResult {
        struct Search: Decodable {
            struct Item: Decodable { let id: Int; let name: String }
            let items: [Item]
        }
        let data = try await get(Self.url("https://store.steampowered.com/api/storesearch/", ["term": title, "l": "english", "cc": "US"]))
        let items = try JSONDecoder().decode(Search.self, from: data).items.filter { Self.key($0.name) == Self.key(title) }
        var matches: [MediaMatch] = []
        for item in items.prefix(3) {
            let details = try await get(Self.url("https://store.steampowered.com/api/appdetails", ["appids": "\(item.id)", "l": "english", "cc": "US"]))
            guard var match = Self.steamGame(from: details, id: item.id) else { continue }
            let poster = URL(string: "https://shared.akamai.steamstatic.com/store_item_assets/steam/apps/\(item.id)/library_600x900.jpg")!
            if (try? await get(poster)) != nil {
                match = MediaMatch(id: match.id, title: match.title, creator: match.creator, year: match.year,
                                   coverURL: poster, thumbnailURL: poster)
            }
            matches.append(match)
        }
        return LookupResult(matches: matches, best: matches.count == 1 ? matches[0] : nil)
    }

    static func steamGame(from data: Data, id: Int) -> MediaMatch? {
        struct App: Decodable {
            struct Details: Decodable {
                struct Release: Decodable { let date: String? }
                let type: String
                let name: String
                let publishers: [String]?
                let header_image: URL?
                let release_date: Release?
            }
            let data: Details?
        }
        guard let app = (try? JSONDecoder().decode([String: App].self, from: data))?["\(id)"]?.data, app.type == "game" else { return nil }
        let name = app.name.replacingOccurrences(of: "[®™©]", with: "", options: .regularExpression)
        return MediaMatch(id: "steam-\(id)", title: name, creator: (app.publishers ?? []).prefix(2).joined(separator: ", "),
                          year: year(in: app.release_date?.date ?? ""),
                          coverURL: app.header_image.flatMap(safe), thumbnailURL: app.header_image.flatMap(safe))
    }

    // MARK: Books

    private func books(_ title: String, author: String) async throws -> LookupResult {
        var query = ["title": title, "limit": "20", "lang": "en",
                     "fields": "key,title,author_name,first_publish_year,cover_i,edition_count,editions,editions.title,editions.cover_i"]
        if !author.isEmpty { query["author"] = author }
        var books = try Self.parse(try await get(Self.url("https://openlibrary.org/search.json", query)))
        // Some books are listed under another title, such as a translation's original name, so a
        // title search finds only stray records with one edition. A looser search also looks at
        // each book's English edition, and finds both titles typed with their author and a word wrong.
        let known = books.filter { Self.named($0, title) }.map { $0.edition_count ?? 0 }.max() ?? 0
        if known < 5, title.count >= 3 {
            var loose = query
            loose["title"] = nil
            loose["author"] = nil
            loose["q"] = author.isEmpty ? title : "\(title) \(author)"
            let more = try Self.parse(try await get(Self.url("https://openlibrary.org/search.json", loose)))
            books += more.filter { book in !books.contains { $0.key == book.key } }
        }
        let found = Self.rank(books, title: title)
        if books.contains(where: { Self.named($0, title) }) { return found }
        // Books are listed without their subtitle. The user still chooses, since "Dune: Messiah" isn't "Dune".
        if let colon = title.firstIndex(of: ":"), colon != title.startIndex {
            query["title"] = String(title[..<colon])
            let short = try Self.books(from: try await get(Self.url("https://openlibrary.org/search.json", query)), title: query["title"]!)
            let rest = found.matches.filter { match in !short.matches.contains { $0.id == match.id } }
            if !short.matches.isEmpty { return LookupResult(matches: Array((short.matches + rest).prefix(Self.shown)), best: nil) }
        }
        return found
    }

    struct Book: Decodable {
        struct Editions: Decodable {
            struct Edition: Decodable {
                let title: String?
                let cover_i: Int?
            }
            let docs: [Edition]
        }
        let key: String
        let title: String
        let author_name: [String]?
        let first_publish_year: Int?
        let cover_i: Int?
        let edition_count: Int?
        /// With `lang=en`, the English edition that best fits the search.
        let editions: Editions?
        var edition: Editions.Edition? { editions?.docs.first }
    }

    static func parse(_ data: Data) throws -> [Book] {
        struct Reply: Decodable { let docs: [Book] }
        return try JSONDecoder().decode(Reply.self, from: data).docs
    }

    static func books(from data: Data, title: String) throws -> LookupResult { rank(try parse(data), title: title) }

    /// Whether a book goes by this title, in its own name or its English edition's.
    static func named(_ book: Book, _ title: String) -> Bool {
        key(book.title) == key(title) || book.edition?.title.map(key) == key(title)
    }

    static func rank(_ found: [Book], title: String) -> LookupResult {
        let books = found.filter { book in
            // Books about the book, which often carry its name.
            let about = #"^(summary|study guide|sparknotes|cliffsnotes|workbook|analysis|conversation)\b|\bsummary\b"#
            return title.range(of: about, options: [.regularExpression, .caseInsensitive]) != nil
                || book.title.range(of: about, options: [.regularExpression, .caseInsensitive]) == nil
        }
        func match(_ book: Book) -> MediaMatch {
            var seen = Set<String>()
            let authors = (book.author_name ?? []).filter { seen.insert(key($0)).inserted }
            // A book listed under a title that isn't the one typed, or isn't in English, is shown
            // by its English edition's title, and that edition's cover.
            let english = key(book.title) != key(title) && (book.edition?.title.map(key) == key(title) || !book.title.contains { $0.isASCII && $0.isLetter })
            let name = english ? book.edition?.title.map(capitalized) ?? book.title : book.title
            let id = english ? book.edition?.cover_i ?? book.cover_i : book.cover_i
            let cover = { (size: String) in id.flatMap { URL(string: "https://covers.openlibrary.org/b/id/\($0)-\(size).jpg") } }
            return MediaMatch(id: book.key, title: name, creator: authors.prefix(3).joined(separator: ", "),
                              year: book.first_publish_year, coverURL: cover("L"), thumbnailURL: cover("M"))
        }
        let exact = books.filter { named($0, title) }.sorted { ($0.edition_count ?? 0) > ($1.edition_count ?? 0) }
        let rest = books.filter { book in !exact.contains { $0.key == book.key } }
        // Many books share a title. One with far more editions than the others is the one people mean.
        let clear = exact.count == 1 || (exact.count > 1 && (exact[0].edition_count ?? 0) >= 5 * max(1, exact[1].edition_count ?? 0))
        return LookupResult(matches: (exact + rest).prefix(shown).map(match), best: clear ? match(exact[0]) : nil)
    }

    // MARK: Shows

    /// From TVmaze. Many shows share a name, and remakes often do, so it only fills in by itself
    /// when one show has exactly that name.
    private func shows(_ title: String) async throws -> LookupResult {
        let found = try Self.shows(from: try await get(Self.url("https://api.tvmaze.com/search/shows", ["q": title])), title: title)
        // The creators are listed with the crew, one request per show.
        let creators = await withTaskGroup(of: (String, String).self) { group in
            for match in found.matches {
                guard let id = match.id.split(separator: "-").last else { continue }
                group.addTask {
                    let crew = try? await get(Self.url("https://api.tvmaze.com/shows/\(id)/crew", [:]))
                    return (match.id, crew.map(Self.creators) ?? "")
                }
            }
            return await group.reduce(into: [:]) { $0[$1.0] = $1.1 }
        }
        func named(_ match: MediaMatch) -> MediaMatch {
            MediaMatch(id: match.id, title: match.title, creator: creators[match.id] ?? "", year: match.year,
                       coverURL: match.coverURL, thumbnailURL: match.thumbnailURL, detail: match.detail)
        }
        return LookupResult(matches: found.matches.map(named), best: found.best.map(named))
    }

    static func shows(from data: Data, title: String) throws -> LookupResult {
        struct Hit: Decodable {
            struct Show: Decodable {
                struct Channel: Decodable { let name: String }
                struct Image: Decodable { let medium: URL?; let original: URL? }
                let id: Int
                let name: String
                let premiered: String?
                let network: Channel?
                let webChannel: Channel?
                let image: Image?
            }
            let show: Show
        }
        let found = try JSONDecoder().decode([Hit].self, from: data).map { hit in
            let show = hit.show
            return MediaMatch(id: "tvmaze-\(show.id)", title: show.name, creator: "", year: year(in: show.premiered ?? ""),
                              coverURL: show.image?.original.flatMap(safe), thumbnailURL: (show.image?.medium ?? show.image?.original).flatMap(safe),
                              detail: (show.network ?? show.webChannel)?.name)
        }
        let exact = found.filter { key($0.title) == key(title) }
        return LookupResult(matches: Array((exact + found.filter { !exact.contains($0) }).prefix(shown)), best: exact.count == 1 ? exact[0] : nil)
    }

    /// Up to two of the people a show's crew lists as its creators.
    static func creators(_ crew: Data) -> String {
        struct Member: Decodable {
            struct Person: Decodable { let name: String }
            let type: String
            let person: Person
        }
        var seen = Set<String>()
        return ((try? JSONDecoder().decode([Member].self, from: crew)) ?? [])
            .filter { $0.type == "Creator" && seen.insert($0.person.name).inserted }
            .prefix(2).map(\.person.name).joined(separator: ", ")
    }

    // MARK: Helpers

    /// Some editions are listed all in lower case: "courage to be disliked".
    static func capitalized(_ title: String) -> String {
        guard title == title.lowercased() else { return title }
        let small: Set = ["a", "an", "and", "as", "at", "by", "for", "in", "of", "on", "or", "the", "to"]
        return title.split(separator: " ").enumerated().map { index, word in
            index > 0 && small.contains(String(word)) ? String(word) : word.prefix(1).uppercased() + word.dropFirst()
        }.joined(separator: " ")
    }

    /// What's left of a title when case, accents, punctuation and roman numerals don't matter.
    static func key(_ title: String) -> String {
        let numerals = ["i": "1", "ii": "2", "iii": "3", "iv": "4", "v": "5", "vi": "6", "vii": "7", "viii": "8", "ix": "9", "x": "10"]
        var words = title.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US"))
            .replacingOccurrences(of: "['’®™©]", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&", with: " and ")
            .split { !$0.isLetter && !$0.isNumber }
            .map { numerals[String($0)] ?? String($0) }
        if words.count > 1, words[0] == "the" { words.removeFirst() }
        return words.joined(separator: " ")
    }

    private static func year(in text: String) -> Int? {
        text.range(of: #"\b(19|20)\d\d\b"#, options: .regularExpression).flatMap { Int(text[$0]) }
    }

    private static func safe(_ url: URL) -> URL? { url.scheme == "https" ? url : nil }

    private static func url(_ base: String, _ query: [String: String]) -> URL {
        var parts = URLComponents(string: base)!
        parts.queryItems = query.isEmpty ? nil : query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        // URLComponents leaves + alone, and servers read it as a space.
        parts.percentEncodedQuery = parts.percentEncodedQuery?.replacingOccurrences(of: "+", with: "%2B")
        return parts.url!
    }

    private func get(_ url: URL) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue("PersonalDashboard/1.0", forHTTPHeaderField: "User-Agent")
        var (data, response) = try await session.data(for: request)
        // Open Library now and then fails a request that works a moment later.
        if let status = (response as? HTTPURLResponse)?.statusCode, status >= 500 {
            try await Task.sleep(for: .seconds(1))
            (data, response) = try await session.data(for: request)
        }
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return data
    }
}

/// The facts box at the top of a Wikipedia article about a game.
struct Infobox {
    private(set) var fields: [String: String] = [:]

    init?(_ article: String) {
        let text = article
            .replacing(#"(?s)<!--.*?-->"#, "")
            .replacing(#"<ref[^>]*/>"#, "")
            .replacing(#"(?s)<ref[^>]*>.*?</ref>"#, "")
        // "Infobox video game series" is a different box.
        guard let start = text.range(of: #"\{\{\s*Infobox video game\s*(?=\||\n)"#, options: [.regularExpression, .caseInsensitive]) else { return nil }
        // Split on the bars that belong to the box itself, not to a link or template inside it.
        var depth = 0
        var parts = [""]
        var index = start.upperBound
        while index < text.endIndex {
            let pair = text[index...].prefix(2)
            if pair == "{{" || pair == "[[" {
                depth += 1
            } else if pair == "}}" || pair == "]]" {
                if depth == 0 { break }
                depth -= 1
            } else {
                if text[index] == "|", depth == 0 { parts.append("") } else { parts[parts.count - 1].append(text[index]) }
                index = text.index(after: index)
                continue
            }
            parts[parts.count - 1] += pair
            index = text.index(index, offsetBy: 2)
        }
        for part in parts {
            guard let equals = part.firstIndex(of: "=") else { continue }
            fields[part[..<equals].trimmed.lowercased()] = part[part.index(after: equals)...].trimmed
        }
    }

    /// Up to two names. Ones that only cover a region or platform, like "Sega (Japan)", come last.
    var publisher: String {
        let region = #"^(WW|NA|EU|PAL|JP|JPN|AU|UK|US)(/[A-Z]+)*:\s*"#
        let names = Self.plain(fields["publisher"] ?? "")
            .replacing(#"(?i)<br\s*/?>"#, "\n")
            .replacing(#"(?is)<small>(.*?)</small>"#, " ($1)")
            .replacing(#"<[^>]+>"#, "")
            .replacing(#"'{2,}"#, "")
            .replacing("&nbsp;", " ")
            .split { $0 == "\n" || $0 == "*" }
            .map(\.trimmed)
            .filter { !$0.isEmpty }
        let main = names.filter { !$0.hasSuffix(")") && $0.range(of: region, options: .regularExpression) == nil }
        return (main.isEmpty ? Array(names.prefix(1)) : Array(main.prefix(2)))
            .map { $0.replacing(region, "").replacing(#"[\s(]*\([^()]*\)+$"#, "").trimmed }
            .joined(separator: ", ")
    }

    var imageURL: URL? {
        guard let name = fields["image"]?.replacing(#"^\[*\s*(File|Image):"#, "").split(separator: "|").first?.trimmed,
              name.range(of: #"\.(jpe?g|png|webp)$"#, options: [.regularExpression, .caseInsensitive]) != nil,
              let encoded = name.addingPercentEncoding(withAllowedCharacters: .alphanumerics) else { return nil }
        return URL(string: "https://en.wikipedia.org/wiki/Special:FilePath/\(encoded)?width=600")
    }

    /// Wiki markup with its links and templates worked out, innermost first.
    private static func plain(_ markup: String) -> String {
        var text = markup.replacing(#"\[\[(?:[^\[\]|]*\|)?([^\[\]|]*)\]\]"#, "$1")
        while let range = text.range(of: #"\{\{[^{}]*\}\}"#, options: .regularExpression) {
            text.replaceSubrange(range, with: template(text[range].dropFirst(2).dropLast(2).split(separator: "|", omittingEmptySubsequences: false).map(\.trimmed)))
        }
        return text
    }

    private static func template(_ parts: [String]) -> String {
        let values = parts.dropFirst().filter { $0.range(of: #"^\w+\s*="#, options: .regularExpression) == nil }
        switch parts[0].lowercased() {
        case "efn", "refn", "sfn", "r", "cn", "citation needed", "cite web": return ""
        case "small": return " (" + values.joined() + ")"
        case "vgrelease", "video game release", "vgrelease new":
            // Alternating region and name.
            let names = Array(values)
            let pairs = stride(from: 0, to: names.count - 1, by: 2).map { (names[$0], names[$0 + 1]) }
            let pick = ["WW", "NA"].lazy.compactMap { region in pairs.first { $0.0.contains(region) } }.first ?? pairs.first
            guard let pick else { return "\n" }
            // A name only given for one region, like Japan, is secondary to the others.
            let everywhere = ["WW", "NA"].contains { pick.0.contains($0) }
            return "\n" + pick.1 + (everywhere ? "" : " (\(pick.0))") + "\n"
        case "collapsible list":
            let title = parts.first { $0.hasPrefix("title") }?.split(separator: "=", maxSplits: 1).last?.trimmed ?? ""
            return title.isEmpty || title.lowercased().contains("publisher") ? values.joined(separator: "\n") : title
        case "unbulleted list", "ubl", "plainlist", "plain list", "flatlist", "hlist", "indented plainlist": return values.joined(separator: "\n")
        default: return values.first ?? ""
        }
    }
}

private extension StringProtocol {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    func replacing(_ pattern: String, _ replacement: String) -> String {
        replacingOccurrences(of: pattern, with: replacement, options: .regularExpression)
    }
}
