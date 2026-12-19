import AppKit
import DashboardCore
import Observation

enum Page: String, CaseIterable, Identifiable {
    case overview = "Overview", stocks = "Stocks", news = "News", backlog = "Backlog", collections = "Collections", settings = "Settings"
    var id: String { rawValue }
    /// The pages in the tab strip. Settings opens from the cog beside them instead.
    static let tabs: [Page] = [.overview, .stocks, .news, .backlog, .collections]
}

/// The blocks of the Overview, which the user can reorder and hide. The raw values are saved.
enum OverviewSection: String, CaseIterable, Identifiable {
    case stocks, news, books, games, shows
    var id: String { rawValue }
    var title: String {
        switch self {
        case .stocks: "Stocks"
        case .news: "News"
        case .books: "Books"
        case .games: "Games"
        case .shows: "Shows"
        }
    }
    var detail: String {
        switch self {
        case .stocks: "Chart and watchlist"
        case .news: "Lead story, latest and AI"
        case .books: "Next books to read"
        case .games: "Next games to play"
        case .shows: "Next shows to watch"
        }
    }
}

enum UpdateState: Equatable {
    case idle, checking, installing
    case checked(Updater.Status)
    case failed(String)
}

@MainActor @Observable
final class AppModel {
    static let defaultWatchlist = ["AAPL", "MSFT", "NVDA", "GOOGL", "AMZN", "META", "TSLA"]
    static let idleInterval: TimeInterval = 120

    var page = Page.overview
    var newsCategory: NewsCategory?
    /// The stock shown on both Overview and Stocks.
    var selectedSymbol: String?
    var shownSymbol: String? { selectedSymbol ?? watchlist.first }
    /// The sub tab open on Stocks. Nil shows every market.
    var stockMarket: StockMarket?
    var watchlistSort: WatchlistSort { didSet { defaults.set(watchlistSort.rawValue, forKey: "watchlistSort") } }

    /// Every section, in the user's order. Sections added in later versions go at the end.
    private(set) var overviewOrder: [OverviewSection] { didSet { defaults.set(overviewOrder.map(\.rawValue), forKey: "overviewOrder") } }
    private(set) var hiddenSections: Set<OverviewSection> {
        didSet { defaults.set(hiddenSections.map(\.rawValue).sorted(), forKey: "overviewHidden") }
    }

    // Markets. To change price source, swap the provider here.
    let market: any MarketDataProvider = YahooProvider()
    private(set) var watchlist: [String] { didSet { defaults.set(watchlist, forKey: "watchlist") } }
    private(set) var quotes: [String: Quote] = [:]
    private(set) var marketError: String?
    private(set) var quotesUpdated: Date?
    /// What the user owns, by symbol.
    private(set) var holdings: [String: Holding] {
        didSet { defaults.set(try? JSONEncoder().encode(holdings), forKey: "holdings") }
    }
    var refreshSeconds: Int { didSet { defaults.set(refreshSeconds, forKey: "refreshSeconds") } }

    let backlog = Backlog()
    let collections = Collections()
    /// The collection open on Collections. Nil shows them all.
    var openChannel: UUID?

    // News
    private(set) var disabledSources: Set<String> { didSet { defaults.set(Array(disabledSources), forKey: "disabledSources") } }
    private(set) var articles: [Article] = []
    private(set) var failedSources: Set<String> = []
    private(set) var newsUpdated: Date?
    private(set) var loadingNews = false
    private var readArticles: [String] { didSet { defaults.set(readArticles, forKey: "readArticles") } }
    private var articlesBySource: [String: [Article]] = [:]
    private let news = NewsService()

    // Updates
    private(set) var updateState: UpdateState = .idle
    private(set) var lastUpdateCheck: Date?
    var showingUpdate = false
    let builtCommit: String?
    let currentVersion: String?
    /// The version on GitHub. Nil until a check succeeds.
    private(set) var latestVersion: String?
    private let updater: Updater

    private let defaults = UserDefaults.standard
    private var started = false
    private var backoff = 1.0

    init() {
        watchlist = defaults.stringArray(forKey: "watchlist") ?? Self.defaultWatchlist
        let saved = (defaults.stringArray(forKey: "overviewOrder") ?? []).compactMap(OverviewSection.init)
        overviewOrder = saved + OverviewSection.allCases.filter { !saved.contains($0) }
        hiddenSections = Set((defaults.stringArray(forKey: "overviewHidden") ?? []).compactMap(OverviewSection.init))
        holdings = (defaults.data(forKey: "holdings")).flatMap { try? JSONDecoder().decode([String: Holding].self, from: $0) } ?? [:]
        disabledSources = Set(defaults.stringArray(forKey: "disabledSources") ?? [])
        readArticles = defaults.stringArray(forKey: "readArticles") ?? []
        watchlistSort = defaults.string(forKey: "watchlistSort").flatMap(WatchlistSort.init) ?? .alphabetical
        refreshSeconds = defaults.object(forKey: "refreshSeconds") as? Int ?? 15
        let info = Bundle.main.infoDictionary ?? [:]
        let commit = info["DashboardCommit"] as? String ?? ""
        builtCommit = commit.isEmpty ? nil : commit
        currentVersion = info["CFBundleShortVersionString"] as? String
        updater = Updater(
            remote: info["DashboardRepoURL"] as? String ?? "https://github.com/rowanjames04/Personal-Dashboard.git",
            builtCommit: builtCommit,
            sourceDirectory: URL.applicationSupportDirectory.appending(path: "com.rowanjames.personal-dashboard/source"))
    }

    func start() {
        guard !started else { return }
        started = true
        // Up to 0.1.1 the updater's folder shared the app's name, so Spotlight could open it instead.
        try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "Personal Dashboard"))
        Task {
            while true {
                if isVisible || quotes.isEmpty { await refreshQuotes() }
                let wait = anyMarketOpen ? TimeInterval(refreshSeconds) : Self.idleInterval
                try? await Task.sleep(for: .seconds(wait * backoff))
            }
        }
        Task {
            while true {
                await refreshNews()
                try? await Task.sleep(for: .seconds(600))
            }
        }
    }

    func refreshAll() {
        Task { await refreshQuotes() }
        Task { await refreshNews() }
    }

    private var isVisible: Bool { NSApp.occlusionState.contains(.visible) }

    // MARK: Overview

    /// Puts `section` where `target` is.
    func move(_ section: OverviewSection, to target: OverviewSection) {
        guard section != target, let from = overviewOrder.firstIndex(of: section),
              let to = overviewOrder.firstIndex(of: target) else { return }
        overviewOrder.move(fromOffsets: [from], toOffset: to > from ? to + 1 : to)
    }

    func move(_ section: OverviewSection, by step: Int) {
        guard let from = overviewOrder.firstIndex(of: section), overviewOrder.indices.contains(from + step) else { return }
        move(section, to: overviewOrder[from + step])
    }

    func setHidden(_ section: OverviewSection, _ hidden: Bool) {
        if hidden { hiddenSections.insert(section) } else { hiddenSections.remove(section) }
    }

    // MARK: Markets

    var anyMarketOpen: Bool { quotes.values.contains { $0.isMarketOpen() } }

    /// Nil when the watchlist has no prices from that market, since the prices are what say if it's open.
    func isOpen(_ market: StockMarket) -> Bool? {
        let quotes = quotes.values.filter { StockMarket(symbol: $0.symbol) == market }
        return quotes.isEmpty ? nil : quotes.contains { $0.isMarketOpen() }
    }

    /// The watchlist under the open sub tab, in the order it was added.
    private var marketWatchlist: [String] {
        watchlist.filter { stockMarket == nil || StockMarket(symbol: $0) == stockMarket }
    }

    /// The watchlist under the open sub tab, sorted.
    var visibleWatchlist: [String] {
        watchlistSort.sorted(marketWatchlist, quotes: quotes)
    }

    /// The chosen stock, or the first in the sub tab when the chosen one isn't there. Ignores the
    /// sorting, so the chart doesn't switch stocks when new prices change the order.
    var visibleSymbol: String? {
        let visible = marketWatchlist
        return shownSymbol.flatMap { visible.contains($0) ? $0 : nil } ?? visible.first
    }

    func refreshQuotes() async {
        let provider = market
        var failure: Error?
        await withTaskGroup(of: (String, Result<Quote, Error>).self) { group in
            for symbol in watchlist {
                group.addTask {
                    do { return (symbol, .success(try await provider.quote(for: symbol, range: .day))) }
                    catch { return (symbol, .failure(error)) }
                }
            }
            for await (symbol, result) in group {
                switch result {
                case .success(let quote): if watchlist.contains(symbol) { quotes[symbol] = quote }
                case .failure(let error): failure = error
                }
            }
        }
        marketError = failure?.localizedDescription
        backoff = failure as? MarketDataError == .rateLimited ? min(backoff * 2, 16) : 1
        if failure == nil { quotesUpdated = .now }
    }

    func add(_ symbol: String) {
        if !watchlist.contains(symbol) { watchlist.append(symbol) }
        selectedSymbol = symbol
        // Switch sub tab if the new stock would be hidden in this one.
        if stockMarket != nil { stockMarket = StockMarket(symbol: symbol) }
        Task { await refreshQuotes() }
    }

    func remove(_ symbol: String) {
        watchlist.removeAll { $0 == symbol }
        quotes[symbol] = nil
        if selectedSymbol == symbol { selectedSymbol = nil }
    }

    /// Nil removes it.
    func setHolding(_ holding: Holding?, for symbol: String) { holdings[symbol] = holding }

    func resetWatchlist() {
        watchlist = Self.defaultWatchlist
        Task { await refreshQuotes() }
    }

    // MARK: News

    func refreshNews() async {
        guard !loadingNews else { return }
        loadingNews = true
        defer { loadingNews = false }
        let service = news
        let sources = NewsSource.all.filter { !disabledSources.contains($0.id) }
        var failed = Set<String>()
        await withTaskGroup(of: (String, [Article]?).self) { group in
            for source in sources { group.addTask { (source.id, try? await service.articles(from: source)) } }
            for await (id, result) in group {
                if let result { articlesBySource[id] = result } else { failed.insert(id) }
            }
        }
        failedSources = failed
        rebuildArticles()
        if failed.count < sources.count { newsUpdated = .now }
    }

    private func rebuildArticles() {
        articles = NewsService.merge(articlesBySource, sources: NewsSource.all.filter { !disabledSources.contains($0.id) })
    }

    func setSource(_ source: NewsSource, enabled: Bool) {
        if enabled { disabledSources.remove(source.id) } else { disabledSources.insert(source.id) }
        rebuildArticles()
        if enabled, articlesBySource[source.id] == nil { Task { await refreshNews() } }
    }

    func isRead(_ article: Article) -> Bool { readArticles.contains(article.id) }

    func open(_ article: Article) {
        if !isRead(article) { readArticles = (readArticles + [article.id]).suffix(500) }
        NSWorkspace.shared.open(article.url)
    }

    // MARK: Updates

    /// Opens the update window and always asks GitHub again, so it never shows an old answer.
    func checkForUpdate() {
        showingUpdate = true
        guard updateState != .checking, updateState != .installing else { return }
        updateState = .checking
        Task {
            do {
                let status = try await updater.check()
                latestVersion = await updater.latestVersion()
                updateState = .checked(status)
            } catch {
                latestVersion = nil
                updateState = .failed(error.localizedDescription)
            }
            lastUpdateCheck = .now
        }
    }

    func installUpdate() async {
        guard updateState != .installing else { return }
        let installed = Bundle.main.bundleURL
        guard installed.pathExtension == "app" else {
            updateState = .failed("Updates only work from the built app, not from swift run.")
            return
        }
        updateState = .installing
        do {
            let app = try await updater.build()
            try Updater.swapAfterExit(of: ProcessInfo.processInfo.processIdentifier, newApp: app, installedApp: installed)
            // An open sheet blocks termination.
            showingUpdate = false
            try? await Task.sleep(for: .milliseconds(500))
            NSApp.terminate(nil)
        } catch {
            updateState = .failed(error.localizedDescription)
        }
    }
}
