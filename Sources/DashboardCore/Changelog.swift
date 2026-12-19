import Foundation

/// One version of the app and what changed in it, in plain words.
public struct Release: Identifiable, Sendable {
    public let version: String
    /// When it went out, as "2026-12-19".
    public let date: String
    public let changes: [String]
    public var id: String { version }

    public var day: Date? { try? Date(date + "T12:00:00Z", strategy: .iso8601) }
}

/// Every version, newest first. Each version bump adds its changes here; a test checks that the
/// newest entry matches VERSION.
public enum Changelog {
    public static let releases: [Release] = [
        Release(version: "0.10.0", date: "2026-12-19", changes: [
            "A Collections tab, in the spirit of Are.na: gather pictures, links, notes and files, and keep one thing in several collections.",
            "Shows join the backlog, with Auto-fill for the creator and poster, and finishing on a date or just a year.",
            "The backlog has an Add tab with one box for books, games and shows. Up next is just your lists.",
            "Drop pictures on a cover, or anything into a collection, from Finder, the Dock or a browser.",
            "Version history, at the top of Settings.",
        ]),
        Release(version: "0.9.8", date: "2026-12-19", changes: [
            "Prices under $1 drop trailing zeros, so $0.10 no longer reads $0.1000.",
            "The top story is a plain card with its picture beside the headline, in place of the gradient.",
        ]),
        Release(version: "0.9.7", date: "2026-12-19", changes: [
            "Pill buttons keep their labels on one line, so “Finished” no longer wraps.",
        ]),
        Release(version: "0.9.6", date: "2026-12-19", changes: [
            "A finish can be just a year, for things finished long enough ago that the date is gone.",
        ]),
        Release(version: "0.9.5", date: "2026-12-19", changes: [
            "Settings opens from a cog beside the market pills, in place of its own tab.",
        ]),
        Release(version: "0.9.4", date: "2026-12-18", changes: [
            "Finished books and games can be sorted by date, title, or author and publisher.",
        ]),
        Release(version: "0.9.3", date: "2026-12-17", changes: [
            "Auto-fill finds books listed under another title by their English edition, such as The Courage to Be Disliked.",
        ]),
        Release(version: "0.9.2", date: "2026-12-17", changes: [
            "Cleared out the old backlog copy and the kinds and notes no longer used.",
        ]),
        Release(version: "0.9.1", date: "2026-12-17", changes: [
            "The backlog lives in Documents › Dashboard.",
            "Fixed Elden Ring’s publisher and Normal People’s author.",
        ]),
        Release(version: "0.9.0", date: "2026-12-17", changes: [
            "The backlog is saved in Documents, where it’s easy to find and back up.",
        ]),
        Release(version: "0.8.0", date: "2026-12-15", changes: [
            "Each market pill shows how long until that market opens or closes.",
            "Finished games and books move to their own tab, with the date finished.",
            "Track your average buy price and shares, and see your return.",
            "Overview sections can be rearranged and hidden, and the backlog shows there.",
            "News stories each get their own card, under two top stories.",
            "Publishers listed for one region only are left out.",
        ]),
        Release(version: "0.7.1", date: "2026-12-14", changes: [
            "Separate status pills for Wall St and the ASX.",
        ]),
        Release(version: "0.7.0", date: "2026-12-14", changes: [
            "Books and games side by side, with covers.",
            "Auto-fill finds a game’s publisher or a book’s author, and a cover.",
            "Add ticker moved to the bottom of the watchlist, and the sort menu sits in a box.",
        ]),
        Release(version: "0.6.2", date: "2026-12-13", changes: [
            "The update window shows the version you have and the latest one.",
        ]),
        Release(version: "0.6.1", date: "2026-12-13", changes: [
            "Biggest move sorts by percent or by dollars.",
            "Removed the date added.",
        ]),
        Release(version: "0.6.0", date: "2026-12-13", changes: [
            "Sort the watchlist by name or by biggest move.",
        ]),
        Release(version: "0.5.0", date: "2026-12-13", changes: [
            "Stocks splits into All, Wall St and ASX.",
            "Each story is marked with its news site.",
            "A Backlog tab for games and books.",
        ]),
        Release(version: "0.4.2", date: "2026-12-13", changes: [
            "Drag the window from anywhere on the tab bar.",
        ]),
        Release(version: "0.4.1", date: "2026-12-13", changes: [
            "A taller tab bar.",
        ]),
        Release(version: "0.4.0", date: "2026-12-13", changes: [
            "Connected tabs replace the top bar.",
        ]),
        Release(version: "0.3.0", date: "2026-12-13", changes: [
            "Dropped the indices. Overview features your watchlist stocks instead.",
        ]),
        Release(version: "0.2.4", date: "2026-12-13", changes: [
            "The market pill is half see-through.",
        ]),
        Release(version: "0.2.3", date: "2026-12-13", changes: [
            "Market status shows in a red or green pill.",
        ]),
        Release(version: "0.2.2", date: "2026-12-13", changes: [
            "Check for Updates moved to the menu bar, and checks each time you open it.",
        ]),
        Release(version: "0.2.1", date: "2026-12-13", changes: [
            "Unchanged prices show in grey.",
            "Up to 12 stocks fit on Overview.",
        ]),
        Release(version: "0.2.0", date: "2026-12-13", changes: [
            "A new look inspired by Stake, with serif prices and headlines.",
            "A price panel with range pills, and change chips on Stocks.",
            "Overview and News lead with a top story.",
            "Settings moved into the main window. A new icon.",
        ]),
        Release(version: "0.1.3", date: "2026-12-12", changes: [
            "Finder no longer opens the app as a folder.",
        ]),
        Release(version: "0.1.2", date: "2026-12-12", changes: [
            "Spotlight no longer opens a folder in place of the app.",
        ]),
        Release(version: "0.1.1", date: "2026-12-12", changes: [
            "Shorter index names.",
        ]),
        Release(version: "0.1.0", date: "2026-12-12", changes: [
            "The first version: stock prices, charts and ticker search, and AI, tech, market and security news.",
            "Updates itself from GitHub.",
        ]),
    ]
}
