import AppKit
import DashboardCore
import SwiftUI

extension Quote {
    var shortTitle: String {
        let common = ["^IXIC": "Nasdaq", "^DJI": "Dow Jones", "^VIX": "VIX"]
        return isIndex ? common[symbol] ?? name : symbol.hasSuffix(".AX") ? String(symbol.dropLast(3)) : symbol
    }

    /// "Apple" rather than "Apple Inc."
    var companyName: String {
        name.replacingOccurrences(of: #",?\s+(Inc|Incorporated|Corporation|Corp|Company|Ltd|Limited|plc|N\.V)\.?$"#,
                                  with: "", options: [.regularExpression, .caseInsensitive])
    }

    func format(_ value: Double) -> String {
        // Up to four decimals for stocks that trade under $1, but no trailing zeros past two:
        // $0.10, $0.105, $0.1234.
        let digits = abs(price) < 1 && value != 0 ? 2...4 : 2...2
        guard !isIndex, let currency, currency.count == 3, currency == currency.uppercased() else {
            return value.formatted(.number.precision(.fractionLength(digits)))
        }
        // A plain $ would look like US dollars next to Wall St prices.
        if currency == "AUD" { return "A$" + value.formatted(.number.precision(.fractionLength(digits))) }
        return value.formatted(.currency(code: currency).presentation(.narrow).precision(.fractionLength(digits)))
    }
}

extension Date {
    var ago: String {
        let minutes = Int(Date.now.timeIntervalSince(self) / 60)
        switch minutes {
        case ..<1: return "now"
        case ..<60: return "\(minutes)m ago"
        case ..<1440: return "\(minutes / 60)h ago"
        case ..<10080: return "\(minutes / 1440)d ago"
        default: return formatted(.dateTime.day().month())
        }
    }
}

/// "↗ $1.96 (1.56%) today"
struct ChangeLine: View {
    let quote: Quote
    let price: Double
    let period: String

    var body: some View {
        let change = price - quote.baseline
        let percent = quote.baseline == 0 ? 0 : abs(change / quote.baseline * 100)
        HStack(spacing: 5) {
            Image(systemName: change == 0 ? "arrow.right" : change > 0 ? "arrow.up.right" : "arrow.down.right")
                .font(.system(size: 11, weight: .semibold))
                .accessibilityLabel(change > 0 ? "Up" : change < 0 ? "Down" : "Unchanged")
            Text("\(quote.format(abs(change))) (\(percent.formatted(.number.precision(.fractionLength(2))))%) \(period)")
        }
        .sans(14, .medium)
        .foregroundStyle(change == 0 ? Theme.muted : change > 0 ? Theme.greenText : Theme.redText)
    }
}

/// Solid "+1.56%" chip, or "+$1.96" with `showsAmount`.
struct ChangeChip: View {
    let quote: Quote
    var showsAmount = false

    var body: some View {
        Text(text)
            .sans(12, .medium)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 4)
            .foregroundStyle(.white)
            .frame(width: 70, height: 24)
            .background(quote.change == 0 ? Theme.flatFill : quote.change > 0 ? Theme.greenFill : Theme.redFill, in: .rect(cornerRadius: 5))
    }

    private var text: String {
        if showsAmount { return (quote.change > 0 ? "+" : quote.change < 0 ? "-" : "") + quote.format(abs(quote.change)) }
        return quote.changePercent.formatted(.number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false))) + "%"
    }
}

/// Stands in for a company logo.
struct Badge: View {
    let text: String
    var size: CGFloat = 32

    var body: some View {
        Text(text.trimmingCharacters(in: .punctuationCharacters.union(.symbols)).prefix(1))
            .serif(size * 0.5)
            .foregroundStyle(Theme.ink)
            .frame(width: size, height: size)
            .background(Theme.raised, in: .circle)
            .overlay { Circle().strokeBorder(Theme.line) }
            .accessibilityHidden(true)
    }
}

struct QuoteRow: View {
    let symbol: String
    let quote: Quote?
    var selected = false
    var showsAmount = false
    /// Puts the user's return where the company name goes.
    var holding: Holding?
    @State private var hovering = false

    var body: some View {
        HStack(spacing: 10) {
            Badge(text: quote?.shortTitle ?? symbol)
            VStack(alignment: .leading, spacing: 2) {
                Text(quote?.shortTitle ?? symbol).sans(14, .medium).foregroundStyle(Theme.ink)
                if let holding, let quote {
                    let percent = holding.percent(at: quote.price)
                    HStack(spacing: 4) {
                        Text("\(holding.shares.formatted(.number.precision(.fractionLength(0...2)))) owned")
                            .foregroundStyle(Theme.muted)
                        Text(percent.formatted(.number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false))) + "%")
                            .foregroundStyle(percent > 0 ? Theme.greenText : percent < 0 ? Theme.redText : Theme.muted)
                    }
                    .sans(12, .medium)
                    .help("Your return since buying")
                } else {
                    Text(quote.map { $0.isIndex ? "Index" : $0.companyName } ?? "No price yet")
                        .sans(12).foregroundStyle(Theme.muted)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 6)
            if let quote {
                Text(quote.format(quote.price)).sans(14).foregroundStyle(Theme.ink).lineLimit(1).layoutPriority(1)
                ChangeChip(quote: quote, showsAmount: showsAmount)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 52)
        .background {
            if selected {
                RoundedRectangle(cornerRadius: 10).fill(Theme.raised).shadow(color: .black.opacity(0.08), radius: 8, y: 2)
            } else if hovering {
                RoundedRectangle(cornerRadius: 10).fill(Theme.ink.opacity(0.04))
            }
        }
        .contentShape(.rect)
        .onHover { hovering = $0 }
    }
}

struct SectionTitle: View {
    let title: String
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).sans(18, .medium).foregroundStyle(Theme.ink)
            Spacer()
            if let action {
                Button("See all", action: action).buttonStyle(.plain).sans(13, .medium).foregroundStyle(Theme.greenText)
            }
        }
    }
}

/// "Documents › Dashboard", which shows the folder in Finder.
struct FolderLink: View {
    let folder: URL
    let help: String

    var body: some View {
        Button {
            NSWorkspace.shared.activateFileViewerSelecting([folder])
        } label: {
            Label(folder.path.replacingOccurrences(of: NSHomeDirectory() + "/", with: "").replacingOccurrences(of: "/", with: " › "),
                  systemImage: "folder")
        }
        .buttonStyle(.plain)
        .sans(13)
        .foregroundStyle(Theme.muted)
        .help(help)
    }
}

/// Says what was just deleted, with a way to bring it back for a few seconds.
struct UndoBar: View {
    let text: String
    let id: UUID
    let undo: () -> Void
    let expire: () -> Void

    var body: some View {
        HStack(spacing: 16) {
            Text(text).lineLimit(1)
            Button("Undo", action: undo).buttonStyle(.plain).underline()
        }
        .sans(13, .medium)
        .foregroundStyle(Theme.paper)
        .padding(.horizontal, 18)
        .frame(height: 40)
        .background(Theme.ink, in: .capsule)
        .padding(24)
        .task(id: id) {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { expire() }
        }
    }
}

struct Notice: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle").sans(13).foregroundStyle(Theme.muted)
    }
}

struct EmptyMessage: View {
    let title: String
    let detail: String
    var body: some View {
        VStack(spacing: 8) {
            Text(title).serif(24).foregroundStyle(Theme.ink)
            Text(detail).sans(14).foregroundStyle(Theme.muted)
        }
        .multilineTextAlignment(.center)
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: News

private struct ArticleActions: ViewModifier {
    @Environment(AppModel.self) private var model
    let article: Article

    func body(content: Content) -> some View {
        Button { model.open(article) } label: { content }
            .buttonStyle(.plain)
            .help(article.url.absoluteString)
            .contextMenu {
                Button("Open in Browser") { model.open(article) }
                if let comments = article.commentsURL {
                    Button("Open Hacker News Discussion") { NSWorkspace.shared.open(comments) }
                }
                Button("Copy Link") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(article.url.absoluteString, forType: .string)
                }
            }
    }
}

/// Colored letters and the site's name, for the top right of a story.
struct SourceMarker: View {
    let source: NewsSource
    var background = Theme.panel

    var body: some View {
        let marker = Theme.marker(for: source.id) ?? (String(source.name.prefix(1)), Theme.flatFill)
        HStack(spacing: 5) {
            Text(marker.letters)
                .sans(9, .bold)
                .foregroundStyle(.white)
                .frame(width: 18, height: 18)
                .background(marker.color, in: .rect(cornerRadius: 4))
                .accessibilityHidden(true)
            Text(source.name).sans(12, .medium).foregroundStyle(Theme.ink)
        }
        .lineLimit(1)
        .padding(.leading, 4)
        .padding(.trailing, 8)
        .frame(height: 26)
        .background(background, in: .rect(cornerRadius: 7))
        .fixedSize()
    }
}

/// One story. As a card, each story sits in its own box so it reads apart from the next.
struct ArticleRow: View {
    @Environment(AppModel.self) private var model
    let article: Article
    var showsSummary = false
    var showsImage = true
    var card = false
    @State private var hovering = false

    var body: some View {
        let read = model.isRead(article)
        VStack(alignment: .leading, spacing: card ? 10 : 8) {
            HStack {
                Text(article.date.ago).sans(12).foregroundStyle(Theme.muted)
                Spacer()
                SourceMarker(source: article.source)
            }
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(article.title)
                        .sans(card ? 17 : 15, card ? .semibold : .medium)
                        .foregroundStyle(read ? Theme.muted : Theme.ink)
                        .lineLimit(card ? 3 : 2)
                        .fixedSize(horizontal: false, vertical: true)
                    if showsSummary, !article.summary.isEmpty {
                        Text(article.summary).sans(14).foregroundStyle(Theme.muted).lineLimit(card ? 3 : 2).lineSpacing(3)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if showsImage, let image = article.imageURL {
                    Thumbnail(url: image)
                        .frame(width: card ? 132 : 88, height: card ? 88 : 60)
                        .clipShape(.rect(cornerRadius: 8))
                        .opacity(read ? 0.6 : 1)
                }
            }
        }
        .padding(.vertical, card ? 18 : 14)
        .padding(.horizontal, card ? 20 : 10)
        .background {
            if card {
                RoundedRectangle(cornerRadius: 14)
                    .fill(hovering ? Theme.raised : Theme.panel)
                    .shadow(color: .black.opacity(hovering ? 0.10 : 0), radius: 12, y: 4)
                    .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(hovering ? Theme.line : .clear) }
            } else if hovering {
                RoundedRectangle(cornerRadius: 10).fill(Theme.ink.opacity(0.04))
            }
        }
        .padding(.horizontal, card ? 0 : -10)
        .contentShape(.rect)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .modifier(ArticleActions(article: article))
    }
}

/// A story with a big picture, for the two top stories under the lead.
struct FeatureCard: View {
    @Environment(AppModel.self) private var model
    let article: Article
    @State private var hovering = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Theme.panel
                .overlay { if let image = article.imageURL { Thumbnail(url: image) } }
                .frame(height: 170)
                .clipped()
                .overlay(alignment: .topTrailing) { SourceMarker(source: article.source).padding(12) }
            VStack(alignment: .leading, spacing: 8) {
                Text(article.date.ago).sans(12).foregroundStyle(Theme.muted)
                Text(article.title)
                    .sans(18, .semibold)
                    .foregroundStyle(model.isRead(article) ? Theme.muted : Theme.ink)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
                if !article.summary.isEmpty {
                    Text(article.summary).sans(14).foregroundStyle(Theme.muted).lineLimit(3).lineSpacing(3)
                }
            }
            .multilineTextAlignment(.leading)
            .padding(18)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(hovering ? Theme.raised : Theme.panel)
        .clipShape(.rect(cornerRadius: 14))
        .overlay { RoundedRectangle(cornerRadius: 14).strokeBorder(hovering ? Theme.line : .clear) }
        .shadow(color: .black.opacity(hovering ? 0.10 : 0), radius: 12, y: 4)
        .contentShape(.rect)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .modifier(ArticleActions(article: article))
    }
}

/// The one story a screen leads with: a large serif headline beside its picture, on a plain
/// panel. Without a picture the headline takes the whole card.
struct LeadStory: View {
    @Environment(AppModel.self) private var model
    let article: Article
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Text("TOP STORY").sans(11, .bold).tracking(1.2).foregroundStyle(Theme.greenText)
                    Text(article.date.ago).sans(12).foregroundStyle(Theme.muted)
                }
                Text(article.title)
                    .serif(30)
                    .foregroundStyle(model.isRead(article) ? Theme.muted : Theme.ink)
                    .lineLimit(4)
                    .lineSpacing(1)
                    .fixedSize(horizontal: false, vertical: true)
                if !article.summary.isEmpty {
                    Text(article.summary).sans(14).foregroundStyle(Theme.muted).lineLimit(3).lineSpacing(3)
                }
                Spacer(minLength: 0)
                SourceMarker(source: article.source, background: Theme.raised)
            }
            .multilineTextAlignment(.leading)
            .padding(26)
            .frame(maxWidth: .infinity, alignment: .topLeading)
            if let image = article.imageURL {
                Thumbnail(url: image)
                    .frame(width: 340)
                    .frame(maxHeight: .infinity)
                    .clipShape(.rect(cornerRadius: 12))
                    .padding(10)
            }
        }
        .frame(minHeight: 250)
        .background(hovering ? Theme.raised : Theme.panel)
        .clipShape(.rect(cornerRadius: 16))
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(hovering ? Theme.line : .clear) }
        .shadow(color: .black.opacity(hovering ? 0.10 : 0), radius: 12, y: 4)
        .contentShape(.rect)
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.15), value: hovering)
        .modifier(ArticleActions(article: article))
    }
}

struct Rule: View {
    var body: some View { Theme.line.frame(height: 1) }
}

struct Thumbnail: View {
    let url: URL
    var body: some View {
        Theme.panel
            .overlay {
                AsyncImage(url: url) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
            }
            .clipped()
            .accessibilityHidden(true)
    }
}

/// A small boxed menu that picks how a list is ordered.
struct SortMenu<Option: Hashable & CaseIterable & Identifiable>: View where Option.AllCases: RandomAccessCollection {
    @Binding var sort: Option
    var options: [Option] = Array(Option.allCases)
    var help = ""
    let title: (Option) -> String

    var body: some View {
        Menu {
            Picker("Sort by", selection: $sort) {
                ForEach(options) { Text(title($0)).tag($0) }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "arrow.up.arrow.down").font(.system(size: 10, weight: .semibold))
                Text(title(sort)).sans(12, .medium)
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 9)
            .frame(height: 28)
            .background(Theme.raised, in: .rect(cornerRadius: 8))
            .overlay { RoundedRectangle(cornerRadius: 8).strokeBorder(Theme.line) }
            .contentShape(.rect)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(help)
        .accessibilityLabel("Sort by \(title(sort))")
    }
}
