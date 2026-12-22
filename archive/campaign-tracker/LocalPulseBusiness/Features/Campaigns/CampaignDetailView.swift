import SwiftUI

/// One campaign: its return, the numbers behind it, how the investment is being earned back,
/// which products sold, and every sale recorded for it.
struct CampaignDetailView: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let campaignId: String

    @State private var sheet: AppSheet?
    @State private var chartMode: ChartMode = .payback
    @State private var confirmDelete = false
    @State private var saleToDelete: Sale?
    @State private var errorMessage: String?
    @State private var showsAllSales = false

    private static let salesPageSize = 25

    enum ChartMode: String, CaseIterable, Identifiable {
        case payback, daily
        var id: String { rawValue }
        var title: String { self == .payback ? "Running total" : "Per day" }
    }

    var body: some View {
        Group {
            if let campaign = session.campaign(id: campaignId) {
                content(campaign)
            } else {
                ContentUnavailableView("Campaign deleted", systemImage: "trash",
                                       description: Text("This campaign and its sales were removed."))
            }
        }
        .background(Theme.background)
        .appSheet($sheet)
        .errorAlert(message: $errorMessage)
    }

    private func content(_ campaign: Campaign) -> some View {
        let sales = session.sales(for: campaign)
        let performance = session.performance(for: campaign)
        return ScrollView {
            VStack(spacing: 26) {
                hero(campaign, performance)

                VStack(alignment: .leading, spacing: 14) {
                    SectionHeader(title: "Performance", subtitle: "From \(sales.count) recorded \(sales.count == 1 ? "sale" : "sales")")
                    PerformanceGrid(performance: performance, currency: session.currency,
                                    daysRunning: performance.hasSales ? campaign.daysRunning() : nil)
                }

                if performance.hasSales {
                    chartCard(campaign, sales: sales, performance: performance)
                    productsCard(sales)
                }

                promotedProducts(campaign, sales: sales)

                history(campaign, sales: sales)
            }
            .padding(.horizontal, Theme.gutter)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .refreshable { await session.refresh() }
        // The hero card carries the name.
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { sheet = .editCampaign(campaign) } label: { Label("Edit campaign", systemImage: "pencil") }
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete campaign", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Campaign options")
                .tint(Theme.brand)
            }
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Record sale", symbol: "plus") { sheet = .recordSale(campaignId: campaign.id) }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 10)
                .padding(.bottom, 6)
                .background(.bar)
        }
        .confirmationDialog("Delete \(campaign.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete campaign and \(sales.count) \(sales.count == 1 ? "sale" : "sales")", role: .destructive) {
                Task { await delete(campaign) }
            }
        } message: {
            Text("The campaign and every sale recorded for it will be removed. This can't be undone.")
        }
        .confirmationDialog("Delete this sale?", isPresented: Binding(get: { saleToDelete != nil }, set: { if !$0 { saleToDelete = nil } }),
                            titleVisibility: .visible, presenting: saleToDelete) { sale in
            Button("Delete \(sale.quantity) × \(sale.productName)", role: .destructive) {
                Task { await deleteSale(sale) }
            }
        }
    }

    // MARK: - Hero

    private func hero(_ campaign: Campaign, _ performance: Performance) -> some View {
        PerformanceHero(performance: performance, currency: session.currency) {
            HStack(alignment: .top, spacing: 12) {
                ChannelIcon(channel: campaign.channel, size: 46, onHero: true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(campaign.name)
                        .font(.title3.weight(.bold))
                        .lineLimit(2)
                    Text(subtitle(campaign))
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.72))
                }
                Spacer(minLength: 6)
                StatusPill(status: campaign.status(), onHero: true)
            }
        }
    }

    private func subtitle(_ campaign: Campaign) -> String {
        var parts = [campaign.channel.title, campaign.dateRangeText]
        let days = campaign.daysRunning()
        switch campaign.status() {
        case .live: if days > 0 { parts.append("Day \(days)") }
        case .scheduled: parts.append("Starts \(campaign.startDate.formatted(.relative(presentation: .named)))")
        case .ended: parts.append("Ran \(days) \(days == 1 ? "day" : "days")")
        }
        return parts.joined(separator: " · ")
    }

    // MARK: - Chart

    private func chartCard(_ campaign: Campaign, sales: [Sale], performance: Performance) -> some View {
        // From the start (or the first sale, if earlier) to today, or to the end date if it has
        // passed, extended to the latest sale recorded after it.
        let start = min(campaign.startDate, sales.last?.date ?? campaign.startDate)
        let newest = sales.first?.date ?? start
        let end = min(Date.now, max(campaign.endDate ?? .now, newest))
        let points = PerformanceSeries.daily(sales, from: start, to: max(end, start), profitBased: performance.isProfitBased)
        let measure = performance.isProfitBased ? "Profit" : "Revenue"
        let paidBackOn = PerformanceSeries.paybackDate(points, investment: performance.investment)

        return VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Earning back the investment", subtitle: paybackSubtitle(performance, paidBackOn: paidBackOn))
            VStack(alignment: .leading, spacing: 14) {
                Picker("Chart", selection: $chartMode) {
                    ForEach(ChartMode.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                switch chartMode {
                case .payback:
                    PaybackChart(points: points, investment: performance.investment, currency: session.currency, measure: measure)
                case .daily:
                    DailyRevenueChart(points: points, currency: session.currency)
                }
                Text(chartMode == .payback
                     ? "\(measure) adds up day by day. Where the line crosses the dashed line, the campaign has paid for itself."
                     : "Revenue on each day. Drag across the chart to see a day.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .card()
        }
    }

    private func paybackSubtitle(_ performance: Performance, paidBackOn: Date?) -> String {
        guard performance.investment > 0 else { return "No investment entered" }
        if let paidBackOn { return "Paid back on \(paidBackOn.formatted(.dateTime.day().month(.wide)))" }
        let remaining = performance.investment - performance.earned
        return "\(remaining.money(session.currency)) still to earn back"
    }

    // MARK: - Products

    private func productsCard(_ sales: [Sale]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "What sold", subtitle: "By revenue")
            ProductBreakdown(products: PerformanceSeries.products(sales), currency: session.currency)
                .card()
        }
    }

    /// Products the campaign promotes that haven't sold yet.
    @ViewBuilder
    private func promotedProducts(_ campaign: Campaign, sales: [Sale]) -> some View {
        let sold = Set(sales.compactMap(\.productId))
        let waiting = session.products(for: campaign).filter { !sold.contains($0.id) }
        if !waiting.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: sales.isEmpty ? "Promoting" : "Not sold yet")
                FlowLayout(spacing: 8) {
                    ForEach(waiting) { product in
                        Text("\(product.name) · \(product.price.money(session.currency))")
                            .font(.footnote.weight(.medium))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Theme.surface, in: Capsule())
                            .overlay { Capsule().strokeBorder(Theme.hairline, lineWidth: 1) }
                    }
                }
            }
        }
    }

    // MARK: - History

    @ViewBuilder
    private func history(_ campaign: Campaign, sales: [Sale]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Sales history", subtitle: sales.isEmpty ? nil : "Tap a sale to change it")
            if sales.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "cart.badge.plus")
                        .font(.system(size: 30, weight: .semibold))
                        .foregroundStyle(Theme.brand)
                    Text("No sales yet").font(.headline)
                    Text("Every time someone buys because of this campaign, tap Record sale. Revenue, average price and ROI update instantly.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .card()
            } else {
                let shown = showsAllSales ? sales : Array(sales.prefix(Self.salesPageSize))
                let days = Dictionary(grouping: shown) { Calendar.current.startOfDay(for: $0.date) }
                    .sorted { $0.key > $1.key }
                VStack(spacing: 18) {
                    ForEach(days, id: \.key) { day, daySales in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text(day.dayTitle).font(.subheadline.weight(.semibold))
                                Spacer()
                                Text(daySales.reduce(0) { $0 + $1.total }.money(session.currency))
                                    .font(.subheadline.weight(.semibold))
                                    .monospacedDigit()
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 4)
                            VStack(spacing: 0) {
                                ForEach(Array(daySales.enumerated()), id: \.element.id) { index, sale in
                                    if index > 0 { Divider().padding(.leading, 56) }
                                    Button { sheet = .editSale(sale) } label: {
                                        SaleRow(sale: sale, currency: session.currency, showsDate: false).padding(.vertical, 10)
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button { sheet = .editSale(sale) } label: { Label("Edit", systemImage: "pencil") }
                                        Button(role: .destructive) { saleToDelete = sale } label: { Label("Delete", systemImage: "trash") }
                                    }
                                }
                            }
                            .card(padding: 14)
                        }
                    }
                    if sales.count > shown.count {
                        Button {
                            withAnimation(.snappy) { showsAllSales = true }
                        } label: {
                            Text("Show all \(sales.count) sales")
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(Theme.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .foregroundStyle(Theme.brand)
                    }
                }
            }
        }
    }

    // MARK: - Actions

    private func delete(_ campaign: Campaign) async {
        do {
            try await session.deleteCampaign(campaign)
            session.showToast("Campaign deleted", symbol: "trash.fill")
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }

    private func deleteSale(_ sale: Sale) async {
        do {
            try await session.deleteSale(sale)
            session.showToast("Sale deleted", symbol: "trash.fill")
        } catch {
            errorMessage = error.userMessage
        }
    }
}
