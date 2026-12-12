import AppKit
import DashboardCore
import Observation

enum Page: String, CaseIterable, Identifiable {
    case overview = "Overview", stocks = "Stocks", news = "News"
    var id: String { rawValue }
    var icon: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .stocks: "chart.line.uptrend.xyaxis"
        case .news: "newspaper"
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
    static let defaultWatchlist = ["^GSPC", "^IXIC", "^DJI", "^VIX", "AAPL", "MSFT", "NVDA", "GOOGL", "AMZN", "META", "TSLA"]
    static let idleInterval: TimeInterval = 120

    var page: Page? = .overview
    var selectedSymbol: String?

    // Markets. To change price source, swap the provider here.
    let market: any MarketDataProvider = YahooProvider()
    private(set) var watchlist: [String] { didSet { defaults.set(watchlist, forKey: "watchlist") } }
    private(set) var quotes: [String: Quote] = [:]
    private(set) var marketError: String?
    private(set) var quotesUpdated: Date?
    var refreshSeconds: Int { didSet { defaults.set(refreshSeconds, forKey: "refreshSeconds") } }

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
    var showingUpdate = false
    let builtCommit: String?
    private let updater: Updater

    private let defaults = UserDefaults.standard
    private var started = false
    private var backoff = 1.0

    init() {
        watchlist = defaults.stringArray(forKey: "watchlist") ?? Self.defaultWatchlist
        disabledSources = Set(defaults.stringArray(forKey: "disabledSources") ?? [])
        readArticles = defaults.stringArray(forKey: "readArticles") ?? []
        refreshSeconds = defaults.object(forKey: "refreshSeconds") as? Int ?? 15
        let info = Bundle.main.infoDictionary ?? [:]
        let commit = info["DashboardCommit"] as? String ?? ""
        builtCommit = commit.isEmpty ? nil : commit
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
        Task {
            while true {
                await checkForUpdate()
                try? await Task.sleep(for: .seconds(3600))
            }
        }
    }

    func refreshAll() {
        Task { await refreshQuotes() }
        Task { await refreshNews() }
    }

    private var isVisible: Bool { NSApp.occlusionState.contains(.visible) }

    // MARK: Markets

    var indices: [Quote] { watchlist.compactMap { quotes[$0] }.filter(\.isIndex) }
    var stocks: [Quote] { watchlist.compactMap { quotes[$0] }.filter { !$0.isIndex } }
    var anyMarketOpen: Bool { quotes.values.contains { $0.isMarketOpen() } }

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
        Task { await refreshQuotes() }
    }

    func remove(_ symbol: String) {
        watchlist.removeAll { $0 == symbol }
        quotes[symbol] = nil
        if selectedSymbol == symbol { selectedSymbol = nil }
    }

    func resetWatchlist() {
        watchlist = Self.defaultWatchlist
        Task { await refreshQuotes() }
    }

    func open(_ symbol: String) {
        selectedSymbol = symbol
        page = .stocks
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

    var updateAvailable: Bool {
        if case .checked(.available) = updateState { true } else { false }
    }

    func checkForUpdate() async {
        guard updateState != .checking, updateState != .installing else { return }
        updateState = .checking
        do { updateState = .checked(try await updater.check()) }
        catch { updateState = .failed(error.localizedDescription) }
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
