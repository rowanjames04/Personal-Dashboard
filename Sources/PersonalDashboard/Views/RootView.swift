import DashboardCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            TabStrip()
            Group {
                switch model.page {
                case .overview: OverviewView()
                case .stocks: StocksView()
                case .news: NewsView()
                case .backlog: BacklogView()
                case .collections: CollectionsView()
                case .settings: SettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Theme.paper)
        .ignoresSafeArea(edges: .top) // The strip takes the title bar's place.
        .tint(Theme.green)
        .sheet(isPresented: $model.showingUpdate) { UpdateView() }
    }
}

/// A strip of tabs beside the window buttons. Don't give the window a toolbar to center those
/// buttons: it covers the strip and swallows clicks on the tabs. The active tab shares the page's color and
/// flares out at the bottom, so it reads as part of the page.
struct TabStrip: View {
    static let height: CGFloat = 52

    @Environment(AppModel.self) private var model
    /// Where the cog goes back to when it closes Settings.
    @State private var lastTab: Page = .overview

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(Page.tabs) { page in
                PageTab(page: page, active: model.page == page) { model.page = page }
            }
            Spacer()
            HStack(spacing: 10) {
                MarketStatus()
                let inSettings = model.page == .settings
                Button { model.page = inSettings ? lastTab : .settings } label: {
                    Image(systemName: "gearshape").font(.system(size: 13, weight: .medium)).frame(width: 26, height: 26)
                        .background(inSettings ? Theme.paper : .clear, in: .circle)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .foregroundStyle(inSettings ? Theme.green : Theme.ink)
                .help(inSettings ? "Close Settings" : "Settings (⌘,)")
                .accessibilityLabel("Settings")
                .accessibilityAddTraits(inSettings ? .isSelected : [])
                Button { model.refreshAll() } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .medium)).frame(width: 26, height: 26).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.ink)
                .help("Refresh prices and news (⌘R)")
                .accessibilityLabel("Refresh")
            }
            .frame(height: Self.height)
        }
        .padding(.leading, 92) // Clears the window buttons.
        .padding(.trailing, 14)
        .frame(height: Self.height, alignment: .bottom)
        .background(WindowDragArea())
        .background(Theme.strip)
        .onChange(of: model.page, initial: true) { if model.page != .settings { lastTab = model.page } }
    }
}

private struct PageTab: View {
    let page: Page
    let active: Bool
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Text(page.rawValue)
                .sans(13, .medium)
                .foregroundStyle(active ? Theme.ink : Theme.muted)
                .frame(width: 100, height: TabStrip.height - 6)
                .background {
                    if active {
                        TabShape().fill(Theme.paper)
                    } else if hovering {
                        RoundedRectangle(cornerRadius: 7).fill(Theme.ink.opacity(0.06)).padding(.vertical, 6).padding(.horizontal, 4)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
}

/// Drags the window, and follows the system setting for double-clicking a title bar. macOS only
/// does this for its own title bar, which is shorter than the strip.
private struct WindowDragArea: NSViewRepresentable {
    final class DragView: NSView {
        override var mouseDownCanMoveWindow: Bool { false } // Handled here, for the full height.
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

        override func mouseDown(with event: NSEvent) {
            guard event.clickCount == 2 else { window?.performDrag(with: event); return }
            switch UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick") {
            case "None": break
            case "Minimize": window?.performMiniaturize(nil)
            default: window?.performZoom(nil)
            }
        }
    }

    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {}
}

/// Rounded on top, with feet that curve outward past the frame at the bottom.
private struct TabShape: Shape {
    func path(in rect: CGRect) -> Path {
        let top: CGFloat = 9, foot: CGFloat = 8
        return Path { path in
            path.move(to: CGPoint(x: rect.minX - foot, y: rect.maxY))
            path.addQuadCurve(to: CGPoint(x: rect.minX, y: rect.maxY - foot), control: CGPoint(x: rect.minX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.minY + top))
            path.addQuadCurve(to: CGPoint(x: rect.minX + top, y: rect.minY), control: CGPoint(x: rect.minX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX - top, y: rect.minY))
            path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + top), control: CGPoint(x: rect.maxX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - foot))
            path.addQuadCurve(to: CGPoint(x: rect.maxX + foot, y: rect.maxY), control: CGPoint(x: rect.maxX, y: rect.maxY))
            path.closeSubpath()
        }
    }
}

private struct MarketStatus: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let error = model.marketError {
            Notice(text: error).lineLimit(1)
        } else if let updated = model.quotesUpdated {
            HStack(spacing: 6) {
                ForEach(StockMarket.allCases) { market in
                    if let open = model.isOpen(market) { MarketButton(market: market, open: open, updated: updated) }
                }
            }
        }
    }
}

/// A market's pill. Clicking it says how long until the market opens, or closes.
private struct MarketButton: View {
    let market: StockMarket
    let open: Bool
    let updated: Date
    @State private var showing = false

    var body: some View {
        Button { showing.toggle() } label: { MarketPill(open: open, title: "\(market.rawValue) \(open ? "open" : "closed")") }
            .buttonStyle(.plain)
            .help(open ? "When \(market.rawValue) closes" : "When \(market.rawValue) opens")
            .popover(isPresented: $showing, arrowEdge: .bottom) {
                TimelineView(.periodic(from: .now, by: 15)) { context in
                    MarketTimes(market: market, open: open, now: context.date, updated: updated)
                }
            }
    }
}

private struct MarketTimes: View {
    let market: StockMarket
    let open: Bool
    let now: Date
    let updated: Date

    var body: some View {
        // The pill says whether it's open today, which covers holidays. The hours give the time.
        let next = open ? market.close(after: now) : market.nextOpen(after: now)
        VStack(alignment: .leading, spacing: 6) {
            Text(open ? "\(market.rawValue) closes in" : "\(market.rawValue) opens in").sans(13).foregroundStyle(Theme.muted)
            Text(Self.span(from: now, to: next)).serif(30).foregroundStyle(Theme.ink)
            Text(next.formatted(.dateTime.weekday(.wide).hour().minute()) + " your time")
                .sans(13, .medium).foregroundStyle(Theme.ink)
            if !open {
                Text("This doesn’t know about public holidays, so check before one.")
                    .sans(12).foregroundStyle(Theme.muted).fixedSize(horizontal: false, vertical: true)
            }
            Rule().padding(.vertical, 4)
            Text("Prices updated \(updated.formatted(date: .omitted, time: .shortened))").sans(12).foregroundStyle(Theme.muted)
        }
        .padding(18)
        .frame(width: 250, alignment: .leading)
        .background(Theme.paper)
    }

    /// "17h 42m", or "42m" under an hour.
    static func span(from start: Date, to end: Date) -> String {
        let minutes = max(0, Int((end.timeIntervalSince(start) / 60).rounded(.up)))
        let days = minutes / 1440, hours = minutes / 60 % 24, rest = minutes % 60
        if days > 0 { return "\(days)d \(hours)h \(rest)m" }
        return hours > 0 ? "\(hours)h \(rest)m" : "\(rest)m"
    }
}

struct MarketPill: View {
    let open: Bool
    let title: String

    var body: some View {
        let light = open ? Theme.openLight : Theme.closedLight
        HStack(spacing: 9) {
            Circle()
                .fill(light)
                .frame(width: 8, height: 8)
                .background { Circle().fill(.white.opacity(0.35)).padding(-3) }
            Text(title)
        }
        .sans(13, .medium)
        .foregroundStyle(open ? Theme.openText : Theme.closedText)
        .padding(.leading, 13)
        .padding(.trailing, 14)
        .frame(height: 30)
        .background((open ? Theme.openPill : Theme.closedPill).opacity(0.5), in: .capsule)
        .overlay { Capsule(style: .circular).strokeBorder(light.opacity(0.3)) }
    }
}
