# Personal Dashboard

A native macOS app (SwiftUI, macOS 14+) for one user. It shows stock prices and tech, AI, market and security news, keeps a backlog of books, games and shows and Are.na-style collections, and updates itself from GitHub.

## Commands

- `swift build`: compile
- `swift test`: run the tests (no network needed)
- `scripts/build-app.sh`: build `dist/Personal Dashboard.app`
- `scripts/build-app.sh --install`: also install it to `/Applications`
- `swift scripts/make-icon.swift`: regenerate the app icon

It's a plain Swift package with no Xcode project and no third-party dependencies. Keep it that way unless there's a strong reason.

## Layout

- `Sources/DashboardCore`: logic with no UI, covered by tests
  - `Market.swift`: the `MarketDataProvider` protocol and quote types
  - `YahooProvider.swift`: the current price source (unofficial API, no key)
  - `News.swift`: the list of news sources, fetching, merging
  - `FeedParser.swift`: RSS and Atom parsing
  - `Backlog.swift`: backlog entries, the JSON file they live in, and their covers
  - `MediaLookup.swift`: Auto-fill, which finds a game's publisher, a book's author or a show's creator, and a cover
  - `Collections.swift`: collections and their blocks (pictures, links, notes, files), and the files saved with them
  - `LinkPreview.swift`: a link's title, summary and picture, read from the page
  - `Changelog.swift`: every version and what changed in it, shown under Settings › Version history
  - `Updater.swift`: update check, build and bundle swap
- `Sources/PersonalDashboard`: the app. `AppModel.swift` holds all state; `Views/` has one file per screen
  - `Theme.swift`: colors, type, buttons. `Views/PricePanel.swift`: the price headline, chart and range picker
- `Resources`, `VERSION`: icon, Info.plist template, version number

## Things to know

- **To add a news source**, add one line to `NewsSource.all`. Check that the feed works and is still being updated first. Give it a marker in `Theme.marker(for:)`.
- **To change the price source**, write a `MarketDataProvider` and swap it in `AppModel`. Keep API keys out of the repo, which is public.
- **Updates**: `build-app.sh` stores the current commit in the app's Info.plist. The app compares that with `origin/main` using its own clone in `~/Library/Application Support/com.rowanjames.personal-dashboard/source`, builds there, swaps the bundle and relaunches. It never touches this folder.
- `build-app.sh` signs ad hoc with the bundle identifier as the designated requirement, so macOS keeps the Documents permission across updates. Keep that.
- When installing, move in a bundle that already ends in `.app`. Renaming `X.app.new` to `X.app` makes Finder open it as a folder.
- Never leave a second folder or app named "Personal Dashboard" around. Spotlight may open it instead of the app.
- A build with uncommitted changes has no commit recorded and shows as a "local build".
- Whatever is on `main` gets built and run by the installed app, so `main` must always build. `build-app.sh` must stay non-interactive, and must keep writing to `<output>/Personal Dashboard.app`.
- The user's own watchlist lives in the app's preferences (`defaults read com.rowanjames.personal-dashboard watchlist`). The repo is public, so don't put it in `defaultWatchlist`.
- The backlog (books, games and shows) is the user's own data, in `~/Documents/Dashboard/backlog.json`, so they can find it and back it up if anything happens to the app. It's the only copy: never overwrite or delete it, and keep old files loading if `BacklogItem` changes. Covers are in `covers/` beside it. `swift run` keeps its own files in Application Support. `DashboardFolder` names the folder; use it for any new file.
- Collections are the user's own data too: `~/Documents/Dashboard/collections.json`, with pictures and files in `collections/` beside it. Same rules as the backlog. Files are moved to the Trash, never deleted, and only once no collection holds them.
- Anything dropped or pasted goes through `Drops`, which reads files, picture data, links and text the same way for every drop target.
- **Each version bump adds an entry to `Changelog.releases`**, in plain words for the user. A test checks it matches `VERSION`.
- **Auto-fill** uses Wikipedia's game infobox, then Steam, for games, Open Library for books, and TVmaze for shows. None need a key. It only fills in by itself when one match is clearly right; otherwise the user picks. Keep it that way: a wrong guess is worse than a question.
- Holdings (average buy price and shares) and the Overview's section order are also in the app's preferences (`holdings`, `overviewOrder`, `overviewHidden`). Holdings are private: never put them in the repo.
- Market open and close times come from `StockMarket`'s normal hours, which don't know public holidays. Whether a market is open right now comes from the prices.
- ASX tickers end in `.AX` (`WBC.AX`). `StockMarket` sorts symbols into the Stocks sub tabs.
- Feed content and the web pages behind links are untrusted. Only http(s) links are allowed and markup is stripped.
- Green and red always come with an arrow or a +/- sign, so color is never the only signal.

## Look

Modelled on the Stake trading app, not on Apple's own apps. Don't use Stake's logo, name or licensed fonts.

- Serif (Charter) for prices, page titles and lead headlines. Helvetica Neue for everything else.
- Colors and fonts come from `Theme.swift` only. No system colors, sidebars, `List`s or grouped `Form`s.
- Green and red mean up and down. Green is also the one accent for selected controls.
- One `LeadStory` per screen: a serif headline beside its picture, on a plain panel. No gradients.
- The active tab in `TabStrip` joins the page below, so the top of every page must be `Theme.paper`.
- Check both light and dark.

## Git

Commit as you go, one commit per feature.
