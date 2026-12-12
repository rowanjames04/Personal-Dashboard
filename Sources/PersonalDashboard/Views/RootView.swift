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

/// A strip of tabs level with the window buttons. The active tab shares the page's color and
/// flares out at the bottom, so it reads as part of the page.
struct TabStrip: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Page.allCases) { page in
                PageTab(page: page, active: model.page == page) { model.page = page }
            }
            Spacer()
            HStack(spacing: 10) {
                MarketStatus()
                Button { model.refreshAll() } label: {
                    Image(systemName: "arrow.clockwise").font(.system(size: 12, weight: .medium)).frame(width: 26, height: 26).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Theme.ink)
                .help("Refresh prices and news (⌘R)")
                .accessibilityLabel("Refresh")
            }
            .padding(.bottom, 5)
        }
        .padding(.leading, 88) // Clears the window buttons.
        .padding(.trailing, 14)
        .frame(height: 38, alignment: .bottom)
        .background(Theme.strip)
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
                .frame(width: 112, height: 32)
                .background {
                    if active {
                        TabShape().fill(Theme.paper)
                    } else if hovering {
                        RoundedRectangle(cornerRadius: 7).fill(Theme.ink.opacity(0.06)).padding(.vertical, 3).padding(.horizontal, 4)
                    }
                }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(active ? .isSelected : [])
    }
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
            MarketPill(open: model.anyMarketOpen)
                .help("Prices updated \(updated.formatted(date: .omitted, time: .shortened))")
        }
    }
}

struct MarketPill: View {
    let open: Bool

    var body: some View {
        let light = open ? Theme.openLight : Theme.closedLight
        HStack(spacing: 9) {
            Circle()
                .fill(light)
                .frame(width: 8, height: 8)
                .background { Circle().fill(.white.opacity(0.35)).padding(-3) }
            Text(open ? "Market open" : "Market closed")
        }
        .sans(12, .medium)
        .foregroundStyle(open ? Theme.openText : Theme.closedText)
        .padding(.leading, 11)
        .padding(.trailing, 12)
        .frame(height: 26)
        .background((open ? Theme.openPill : Theme.closedPill).opacity(0.5), in: .capsule)
        .overlay { Capsule(style: .circular).strokeBorder(light.opacity(0.3)) }
    }
}
