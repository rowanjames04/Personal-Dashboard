import DashboardCore
import SwiftUI

struct StocksView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false
    @FocusState private var listFocused: Bool

    var body: some View {
        @Bindable var model = model
        HStack(alignment: .top, spacing: 0) {
            VStack(spacing: 10) {
                Text("Watchlist")
                    .sans(18, .medium)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding([.horizontal, .top], 18)
                HStack(spacing: 0) {
                    PillPicker(options: [nil] + StockMarket.allCases.map(Optional.some), selection: $model.stockMarket) { $0?.rawValue ?? "All" }
                    Spacer(minLength: 8)
                    SortMenu(sort: $model.watchlistSort)
                }
                .padding(.horizontal, 18)
                if model.visibleWatchlist.isEmpty {
                    EmptyMessage(title: "No stocks here yet", detail: "Use Add ticker to start this list.")
                } else {
                    list
                }
                Button("Add ticker") { adding = true }
                    .buttonStyle(PillButton(kind: .ink))
                    .popover(isPresented: $adding, arrowEdge: .top) { AddTicker() }
                    .padding(.bottom, 16)
            }
            .frame(width: 350)
            .background(Theme.panel, in: .rect(cornerRadius: 16))
            .padding([.leading, .vertical], 20)
            if let symbol = model.visibleSymbol {
                StockDetail(symbol: symbol).id(symbol)
            } else {
                EmptyMessage(title: "Nothing selected", detail: "Pick a stock from your watchlist, or add a ticker.")
            }
        }
    }

    private var list: some View {
        ScrollView {
            VStack(spacing: 2) {
                ForEach(model.visibleWatchlist, id: \.self) { symbol in
                    let selected = symbol == model.visibleSymbol
                    Button {
                        model.selectedSymbol = symbol
                        listFocused = true
                    } label: {
                        QuoteRow(symbol: symbol, quote: model.quotes[symbol], selected: selected,
                                 showsAmount: model.watchlistSort == .moveAmount)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .contextMenu { Button("Remove from Watchlist", role: .destructive) { model.remove(symbol) } }
                }
            }
            .padding(10)
        }
        .focusable()
        .focusEffectDisabled()
        .focused($listFocused)
        .onMoveCommand { direction in
            let symbols = model.visibleWatchlist
            guard let current = model.visibleSymbol, let index = symbols.firstIndex(of: current) else { return }
            let next = direction == .up ? index - 1 : direction == .down ? index + 1 : index
            if symbols.indices.contains(next) { model.selectedSymbol = symbols[next] }
        }
        .onDeleteCommand { if let symbol = model.visibleSymbol { model.remove(symbol) } }
    }
}

private struct SortMenu: View {
    @Binding var sort: WatchlistSort

    var body: some View {
        Menu {
            Picker("Sort by", selection: $sort) {
                ForEach(WatchlistSort.allCases) { Text(title($0)).tag($0) }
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
        .help("Moves compare each price with its previous close")
        .accessibilityLabel("Sort by \(title(sort))")
    }

    private func title(_ sort: WatchlistSort) -> String {
        switch sort {
        case .alphabetical: "A to Z"
        case .movePercent: "Biggest move %"
        case .moveAmount: "Biggest move $"
        }
    }
}

private struct StockDetail: View {
    @Environment(AppModel.self) private var model
    let symbol: String

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 36) {
                PricePanel(symbol: symbol, chartHeight: 300)
                if let quote = model.quotes[symbol] { stats(quote) }
            }
            .padding(28)
            .frame(maxWidth: 900)
            .frame(maxWidth: .infinity)
        }
    }

    private func stats(_ quote: Quote) -> some View {
        let price = { (value: Double?) in value.map(quote.format) ?? "–" }
        let volume = quote.volume.map { $0.formatted(.number.notation(.compactName).precision(.significantDigits(3))) } ?? "–"
        return VStack(alignment: .leading, spacing: 16) {
            SectionTitle(title: "Stats")
            RangeBar(title: "Day range", low: quote.dayLow, high: quote.dayHigh, quote: quote)
            RangeBar(title: "52-week range", low: quote.yearLow, high: quote.yearHigh, quote: quote)
            ForEach([("Previous close", price(quote.baseline)), ("Volume", volume)], id: \.0) { label, value in
                Rule()
                HStack {
                    Text(label).foregroundStyle(Theme.muted)
                    Spacer()
                    Text(value).foregroundStyle(Theme.ink)
                }
                .sans(14)
            }
            Rule()
            Text("Last trade \(quote.asOf.formatted(date: .abbreviated, time: .shortened)), from \(model.market.name). Prices may be delayed.")
                .sans(12).foregroundStyle(Theme.muted)
        }
    }
}

/// Shows where the current price sits between a low and a high.
private struct RangeBar: View {
    let title: String
    let low: Double?
    let high: Double?
    let quote: Quote

    var body: some View {
        if let low, let high, high > low {
            let position = min(max((quote.price - low) / (high - low), 0), 1)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(quote.format(low))
                    Spacer()
                    Text(title).foregroundStyle(Theme.muted)
                    Spacer()
                    Text(quote.format(high))
                }
                .sans(14)
                .foregroundStyle(Theme.ink)
                GeometryReader { proxy in
                    Capsule().fill(Theme.line).frame(height: 4).frame(maxHeight: .infinity)
                    Circle().fill(Theme.ink).frame(width: 12, height: 12)
                        .overlay { Circle().strokeBorder(Theme.paper, lineWidth: 2) }
                        .offset(x: position * (proxy.size.width - 12))
                }
                .frame(height: 12)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

private struct AddTicker: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var matches: [SymbolMatch] = []
    @State private var message: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            SearchField(prompt: "Company or ticker", text: $text)
                .onSubmit { if let first = matches.first { choose(first) } }
            if let message { Text(message).sans(13).foregroundStyle(Theme.muted) }
            ScrollView {
                VStack(spacing: 0) {
                    ForEach(matches) { match in
                        Button { choose(match) } label: {
                            HStack(spacing: 10) {
                                Badge(text: match.symbol, size: 28)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(match.symbol).sans(14, .medium).foregroundStyle(Theme.ink)
                                    Text(match.name).sans(12).foregroundStyle(Theme.muted).lineLimit(1)
                                }
                                Spacer()
                                Text("\(match.kind), \(match.exchange)").sans(12).foregroundStyle(Theme.muted)
                            }
                            .padding(.vertical, 7)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(16)
        .frame(width: 360, height: 340, alignment: .top)
        .background(Theme.paper)
        .task(id: text) {
            let query = text.trimmingCharacters(in: .whitespaces)
            guard !query.isEmpty else { matches = []; message = nil; return }
            do {
                try await Task.sleep(for: .milliseconds(250))
                let found = try await model.market.search(query)
                try Task.checkCancellation()
                // Stocks from the open sub tab's market come first.
                let local = found.filter { model.stockMarket != nil && StockMarket(symbol: $0.symbol) == model.stockMarket }
                matches = local + found.filter { match in !local.contains { $0.id == match.id } }
                message = found.isEmpty ? "Nothing found for “\(query)”." : nil
            } catch {
                if !Task.isCancelled { message = "Search failed. \(error.localizedDescription)" }
            }
        }
    }

    private func choose(_ match: SymbolMatch) {
        model.add(match.symbol)
        dismiss()
    }
}

struct SearchField: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
            TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Theme.muted))
                .textFieldStyle(.plain)
                .foregroundStyle(Theme.ink)
                .accessibilityLabel(prompt)
            if !text.isEmpty {
                Button { text = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.muted) }
                    .buttonStyle(.plain).accessibilityLabel("Clear")
            }
        }
        .sans(14)
        .padding(.horizontal, 14)
        .frame(height: 36)
        .background(Theme.panel, in: .capsule)
    }
}
