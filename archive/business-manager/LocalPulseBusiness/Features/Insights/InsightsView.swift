import SwiftUI
import Charts

struct InsightsView: View {
    @Environment(MerchantSession.self) private var session
    @State private var period: InsightPeriod = .month
    @State private var report: InsightsReport?
    @State private var state: LoadState = .idle

    private struct LoadKey: Equatable {
        let period: InsightPeriod
        let version: Int
    }

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 16) {
                    Picker("Period", selection: $period) {
                        ForEach(InsightPeriod.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if let report {
                        if report.hasData || !report.campaignResults.isEmpty {
                            content(report)
                        } else {
                            emptyState(report)
                        }
                    } else if case .failed(let message) = state {
                        ContentUnavailableView {
                            Label("Couldn't load insights", systemImage: "wifi.exclamationmark")
                        } description: {
                            Text(message)
                        } actions: {
                            Button("Try again") { Task { await load() } }
                        }
                    } else {
                        ProgressView().frame(maxWidth: .infinity, minHeight: 300)
                    }
                }
                .padding(16)
                .opacity(state == .loading && report != nil ? 0.6 : 1)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Insights")
            .refreshable { await load() }
            .task(id: LoadKey(period: period, version: session.ledgerVersion)) { await load() }
            #if DEBUG
            .onChange(of: state) { _, newValue in
                // Screenshot hook: `-LPScroll daily` etc.
                guard newValue == .loaded, let target = UserDefaults.standard.string(forKey: "LPScroll") else { return }
                if let raw = UserDefaults.standard.string(forKey: "LPPeriod"), let days = Int(raw), let chosen = InsightPeriod(rawValue: days), chosen != period {
                    period = chosen
                    return
                }
                Task {
                    try? await Task.sleep(for: .milliseconds(300))
                    proxy.scrollTo(target, anchor: .top)
                }
            }
            #endif
            }
        }
    }

    private func load() async {
        state = .loading
        do {
            report = try await session.insights(for: period)
            state = .loaded
        } catch {
            if report == nil { state = .failed(error.userMessage) } else { state = .loaded }
        }
    }

    @ViewBuilder
    private func content(_ report: InsightsReport) -> some View {
        if !report.tips.isEmpty {
            VStack(alignment: .leading, spacing: 14) {
                Text("What to do next").font(.headline)
                ForEach(report.tips) { TipRow(tip: $0) }
            }
            .card()
        }
        KPIGrid(report: report).id("kpis")
        DailyRevenueCard(report: report).id("daily")
        if !report.hourly.isEmpty { HoursCard(report: report).id("hours") }
        if report.salesCount > 0 { WeekdaysCard(report: report).id("weekdays") }
        if !report.topProducts.isEmpty { TopProductsCard(report: report).id("products") }
        if !report.payments.isEmpty { PaymentSplitCard(report: report).id("payments") }
        CustomersCard(report: report).id("customers")
        MarketingCard(report: report).id("marketing")
    }

    private func emptyState(_ report: InsightsReport) -> some View {
        VStack(spacing: 16) {
            ContentUnavailableView {
                Label("No sales in the last \(report.period.title)", systemImage: "chart.bar.xaxis")
            } description: {
                Text("Record sales and expenses and your insights appear here: best sellers, busy hours, regulars, and which campaigns work.")
            }
            ForEach(report.tips) { TipRow(tip: $0) }
        }
        .card()
    }
}

// MARK: - KPIs

private struct KPIGrid: View {
    @Environment(MerchantSession.self) private var session
    let report: InsightsReport

    var body: some View {
        let currency = session.currency
        let coverageNote: String = report.costCoverage < 0.99
            ? "Costs known for \(report.costCoverage.percentText) of sales"
            : "After costs & expenses"
        let previousAverage = report.previousSalesCount > 0 ? report.previousRevenue / Double(report.previousSalesCount) : 0
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            GridRow {
                StatTile(title: "Revenue", value: report.revenue.money(currency), symbol: "indianrupeesign.circle", change: report.revenueChange)
                StatTile(title: "Sales", value: "\(report.salesCount)", symbol: "cart", change: report.salesChange)
            }
            GridRow {
                StatTile(title: "Average bill", value: report.averageTicket.money(currency), symbol: "receipt",
                         change: InsightsReport.change(report.averageTicket, previousAverage))
                StatTile(title: "Expenses", value: report.expenses.money(currency), symbol: "arrow.down.circle",
                         change: report.expensesChange, increaseIsGood: false)
            }
            GridRow {
                StatTile(title: "Profit", value: report.netProfit.money(currency), symbol: "chart.line.uptrend.xyaxis",
                         footnote: coverageNote)
                StatTile(title: "Customers", value: "\(report.activeCustomers)", symbol: "person.2",
                         footnote: report.newCustomers > 0 ? "\(report.newCustomers) new" : "Who visited")
            }
        }
    }
}

// MARK: - Daily revenue

/// One series, one hue, no legend. Bars up to 31 days; line + 10% area for 90 days.
private struct DailyRevenueCard: View {
    @Environment(MerchantSession.self) private var session
    let report: InsightsReport
    @State private var selectedDate: Date?
    @State private var showTable = false

    private var selected: InsightsReport.DayPoint? {
        guard let selectedDate else { return nil }
        return report.daily.first { Calendar.current.isDate($0.date, inSameDayAs: selectedDate) }
    }

    var body: some View {
        let currency = session.currency
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Revenue by day").font(.headline)
                Text("\(report.revenue.money(currency)) in \(report.period.title) · \((report.revenue / Double(max(1, report.daily.count))).money(currency)) a day")
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            Chart {
                ForEach(report.daily) { point in
                    if report.period == .quarter {
                        AreaMark(x: .value("Day", point.date, unit: .day), y: .value("Revenue", point.revenue))
                            .foregroundStyle(ChartPalette.series1.opacity(0.1))
                            .interpolationMethod(.monotone)
                        LineMark(x: .value("Day", point.date, unit: .day), y: .value("Revenue", point.revenue))
                            .foregroundStyle(ChartPalette.series1)
                            .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                            .interpolationMethod(.monotone)
                    } else {
                        DataEndBar(x: .value("Day", point.date, unit: .day), value: point.revenue,
                                   width: report.period == .week ? .fixed(24) : .ratio(0.7))
                    }
                }
                if let selected {
                    RuleMark(x: .value("Day", selected.date, unit: .day))
                        .foregroundStyle(ChartPalette.baseline)
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .annotation(position: .top, spacing: 4, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            ChartTooltip(title: selected.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)),
                                         value: selected.revenue.money(currency),
                                         detail: "\(selected.sales) sales")
                        }
                    if report.period == .quarter {
                        PointMark(x: .value("Day", selected.date, unit: .day), y: .value("Revenue", selected.revenue))
                            .foregroundStyle(ChartPalette.series1)
                            .symbolSize(64)
                    }
                }
            }
            .chartXSelection(value: $selectedDate)
            .chartYAxis { ChartAxes.money(currency) }
            .chartXAxis {
                switch report.period {
                case .week:
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                    }
                case .month:
                    AxisMarks(preset: .aligned, values: .stride(by: .day, count: 7)) { _ in
                        AxisTick(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(ChartPalette.baseline)
                        AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                    }
                case .quarter:
                    AxisMarks(preset: .aligned, values: .stride(by: .month)) { _ in
                        AxisTick(stroke: StrokeStyle(lineWidth: 0.5)).foregroundStyle(ChartPalette.baseline)
                        AxisValueLabel(format: .dateTime.month(.abbreviated))
                    }
                }
            }
            .frame(height: 200)
            .accessibilityLabel("Revenue by day")

            DisclosureGroup("Daily figures", isExpanded: $showTable) {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 6) {
                    GridRow {
                        Text("Day").gridColumnAlignment(.leading)
                        Text("Sales").gridColumnAlignment(.trailing)
                        Text("Revenue").gridColumnAlignment(.trailing)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    ForEach(report.daily.reversed()) { point in
                        GridRow {
                            Text(point.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                            Text("\(point.sales)").monospacedDigit()
                            Text(point.revenue.money(currency)).monospacedDigit()
                        }
                        .font(.caption)
                    }
                }
                .padding(.top, 8)
            }
            .font(.subheadline)
        }
        .card()
    }
}

// MARK: - Hours & weekdays

private struct HoursCard: View {
    let report: InsightsReport
    @State private var selectedLabel: String?

    var body: some View {
        let window = InsightsEngine.busiestWindow(report.hourly)
        let selected = report.hourly.first { $0.label == selectedLabel }
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Busiest hours").font(.headline)
                if let window {
                    Text("\(window.label) brings \(window.share.percentText) of your sales")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Chart {
                ForEach(report.hourly) { point in
                    DataEndBar(x: .value("Hour", point.label), value: Double(point.sales), width: .ratio(0.7), label: "Sales")
                }
                if let selected {
                    RuleMark(x: .value("Hour", selected.label))
                        .foregroundStyle(.clear)
                        .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            ChartTooltip(title: selected.label, value: "\(selected.sales) sales")
                        }
                }
            }
            .chartXSelection(value: $selectedLabel)
            .chartYAxis { ChartAxes.count(desiredCount: 3) }
            .chartXAxis {
                AxisMarks { value in
                    if let label = value.as(String.self), let index = report.hourly.firstIndex(where: { $0.label == label }), index.isMultiple(of: 3) {
                        AxisValueLabel(centered: true)
                    }
                }
            }
            .frame(height: 150)
            .accessibilityLabel("Sales by hour of day")
        }
        .card()
    }
}

private struct WeekdaysCard: View {
    @Environment(MerchantSession.self) private var session
    let report: InsightsReport
    @State private var selectedLabel: String?

    var body: some View {
        let best = report.weekdays.max { $0.revenue < $1.revenue }
        let selected = report.weekdays.first { $0.label == selectedLabel }
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Days of the week").font(.headline)
                if let best, best.revenue > 0 {
                    Text("\(Calendar.current.weekdaySymbols[best.weekday - 1]) is your best day")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
            }
            Chart {
                ForEach(report.weekdays) { point in
                    DataEndBar(x: .value("Day", point.label), value: point.revenue, width: .fixed(24))
                }
                if let selected {
                    RuleMark(x: .value("Day", selected.label))
                        .foregroundStyle(.clear)
                        .annotation(position: .top, spacing: 0, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                            ChartTooltip(title: selected.label, value: selected.revenue.money(session.currency))
                        }
                }
            }
            .chartXSelection(value: $selectedLabel)
            .chartYAxis { ChartAxes.money(session.currency, desiredCount: 3) }
            .chartXAxis { AxisMarks { _ in AxisValueLabel(centered: true) } }
            .frame(height: 150)
            .accessibilityLabel("Revenue by day of the week")
        }
        .card()
    }
}

// MARK: - Products

private struct TopProductsCard: View {
    @Environment(MerchantSession.self) private var session
    let report: InsightsReport

    var body: some View {
        let maxRevenue = report.topProducts.map(\.revenue).max() ?? 1
        VStack(alignment: .leading, spacing: 12) {
            Text("Best sellers").font(.headline)
            ForEach(report.topProducts) { product in
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(product.name).font(.subheadline).lineLimit(1)
                        Spacer()
                        Text(product.revenue.money(session.currency)).font(.subheadline.weight(.semibold)).monospacedDigit()
                    }
                    HStack(spacing: 8) {
                        GeometryReader { proxy in
                            UnevenRoundedRectangle(cornerRadii: .init(bottomTrailing: 4, topTrailing: 4))
                                .fill(ChartPalette.series1)
                                .frame(width: max(2, proxy.size.width * product.revenue / maxRevenue))
                        }
                        .frame(height: 10)
                        Text("\(product.quantity) sold")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                            .frame(width: 64, alignment: .trailing)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .card()
    }
}

// MARK: - Payment split

/// Part-to-whole in one stacked bar (2 pt surface gaps) with a legend that carries the values,
/// since orange, aqua and yellow need text labels to meet contrast.
private struct PaymentSplitCard: View {
    @Environment(MerchantSession.self) private var session
    let report: InsightsReport

    private func color(_ method: PaymentMethod) -> Color {
        ChartPalette.categorical(PaymentMethod.allCases.firstIndex(of: method) ?? 0)
    }

    var body: some View {
        let total = max(1, report.payments.reduce(0) { $0 + $1.revenue })
        VStack(alignment: .leading, spacing: 12) {
            Text("How customers pay").font(.headline)
            GeometryReader { proxy in
                let gaps = CGFloat(max(0, report.payments.count - 1)) * 2
                HStack(spacing: 2) {
                    ForEach(report.payments) { point in
                        Rectangle()
                            .fill(color(point.method))
                            .frame(width: max(2, (proxy.size.width - gaps) * point.revenue / total))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 4))
            }
            .frame(height: 16)
            .accessibilityHidden(true)
            VStack(spacing: 8) {
                ForEach(report.payments) { point in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2).fill(color(point.method)).frame(width: 10, height: 10)
                        Text(point.method.title).font(.subheadline)
                        Spacer()
                        Text((point.revenue / total).percentText)
                            .font(.subheadline.weight(.semibold)).monospacedDigit()
                        Text(point.revenue.money(session.currency))
                            .font(.subheadline).foregroundStyle(.secondary).monospacedDigit()
                            .frame(minWidth: 90, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .card()
    }
}

// MARK: - Customers

private struct CustomersCard: View {
    @Environment(MerchantSession.self) private var session
    let report: InsightsReport

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Customers").font(.headline)
            HStack(spacing: 0) {
                Figure(value: "\(report.activeCustomers)", title: "Visited")
                Figure(value: "\(report.returningCustomers)", title: "Came back")
                Figure(value: "\(report.newCustomers)", title: "New")
                Figure(value: report.identifiedSalesShare.percentText, title: "Sales named")
            }
            if !report.topCustomers.isEmpty {
                Divider()
                Text("Top customers").font(.subheadline.weight(.semibold))
                ForEach(report.topCustomers) { point in
                    NavigationLink { CustomerDetailView(customerId: point.customer.id) } label: {
                        HStack {
                            Text(point.customer.name).lineLimit(1)
                            Spacer()
                            Text("\(point.visits) visits").font(.caption).foregroundStyle(.secondary)
                            Text(point.spend.money(session.currency)).monospacedDigit().frame(minWidth: 80, alignment: .trailing)
                        }
                        .font(.subheadline)
                    }
                    .foregroundStyle(.primary)
                }
            }
            if !report.lapsedCustomers.isEmpty {
                Divider()
                NavigationLink {
                    LapsedCustomersView(customers: report.lapsedCustomers)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: "person.badge.clock").foregroundStyle(ChartPalette.warning)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(report.lapsedCustomers.count) customers haven't returned in \(InsightsEngine.lapsedAfterDays)+ days")
                                .font(.subheadline.weight(.semibold))
                            Text("Together they've spent \(report.lapsedCustomers.reduce(0) { $0 + $1.totalSpend }.money(session.currency)) with you.")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .multilineTextAlignment(.leading)
                }
                .foregroundStyle(.primary)
            }
        }
        .card()
    }
}

private struct Figure: View {
    let value: String
    let title: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value).font(.title3.weight(.bold)).monospacedDigit()
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

private struct LapsedCustomersView: View {
    @Environment(MerchantSession.self) private var session
    let customers: [Customer]
    @State private var messaging: Customer?

    var body: some View {
        List {
            Section {
                ForEach(customers) { customer in
                    HStack {
                        NavigationLink { CustomerDetailView(customerId: customer.id) } label: {
                            CustomerRow(customer: customer, currency: session.currency)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        if Links.whatsApp(customer.phone) != nil {
                            Button("Message", systemImage: "message") { messaging = customer }.tint(.green)
                        }
                    }
                }
            } footer: {
                Text("Swipe right on a customer to send a WhatsApp win-back offer.")
            }
        }
        .navigationTitle("Haven't returned")
        .sheet(item: $messaging) { MessageCustomerSheet(customer: $0) }
    }
}

// MARK: - Marketing

private struct MarketingCard: View {
    @Environment(MerchantSession.self) private var session
    let report: InsightsReport

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Posters & hoardings").font(.headline)
                Text("Sales tagged with each campaign in the last \(report.period.title)").font(.subheadline).foregroundStyle(.secondary)
            }
            if report.campaignResults.isEmpty {
                Text("No live campaigns. Make a poster or hoarding in Grow, then tag sales with it to see what it brings in.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
                    GridRow {
                        Text("Campaign")
                        Text("Sales").gridColumnAlignment(.trailing)
                        Text("Revenue").gridColumnAlignment(.trailing)
                        Text("vs cost").gridColumnAlignment(.trailing)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    ForEach(report.campaignResults) { result in
                        GridRow {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(result.campaign.title).font(.subheadline).lineLimit(1)
                                Text(result.campaign.format.title).font(.caption2).foregroundStyle(.secondary)
                            }
                            Text("\(result.sales)").monospacedDigit()
                            Text(result.sales > 0 ? result.revenue.compactMoney(session.currency) : "–").monospacedDigit()
                            Text(result.returnOnSpend.map { String(format: "%.1f×", $0) } ?? "–").monospacedDigit()
                        }
                        .font(.subheadline)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            Text("Tip: when you record a sale, pick the campaign under \"Came from\" to see which ads bring in money.")
                .font(.caption).foregroundStyle(.secondary)
        }
        .card()
    }
}
