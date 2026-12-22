import SwiftUI
import Charts

struct HomeView: View {
    @Environment(MerchantSession.self) private var session
    @Binding var tab: AppTab
    @State private var sheet: HomeSheet?

    enum HomeSheet: String, Identifiable {
        case recordSale, addExpense, addCustomer
        var id: String { rawValue }
    }

    var body: some View {
        let now = Date.now
        let report = session.weekReport(now: now)
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    header
                    if session.isDemo { DemoBanner() }
                    if let error = session.loadError { loadErrorCard(error) }
                    TodayCard(now: now)
                    quickActions
                    WeekCard(report: report) { tab = .insights }
                    if !report.tips.isEmpty { tipsCard(report.tips) }
                    campaignsCard
                }
                .padding(16)
            }
            .background(Color(.systemGroupedBackground))
            .refreshable { await session.refresh() }
            .navigationTitle("Home")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink { CatalogueView() } label: {
                        Label("Catalogue", systemImage: "list.bullet.rectangle")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink { SettingsView() } label: {
                        Label("Settings", systemImage: "gearshape")
                    }
                }
            }
            .sheet(item: $sheet) { sheet in
                switch sheet {
                case .recordSale: RecordSaleSheet()
                case .addExpense: ExpenseSheet(expense: nil)
                case .addCustomer: CustomerFormSheet(customer: nil)
                }
            }
        }
        #if DEBUG
        .onAppear {
            if DebugLaunch.screen == "record" { sheet = .recordSale }
        }
        #endif
    }

    private var header: some View {
        HStack(spacing: 12) {
            BusinessAvatar(profile: session.profile, logo: session.logo, size: 48)
            VStack(alignment: .leading, spacing: 2) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(session.profile.name)
                    .font(.title2.weight(.bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer()
        }
    }

    private func loadErrorCard(_ message: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "wifi.exclamationmark").foregroundStyle(.orange)
            Text(message).font(.subheadline)
            Spacer()
            Button("Retry") { Task { await session.refresh() } }
                .font(.subheadline.weight(.semibold))
        }
        .card(padding: 14)
    }

    private var quickActions: some View {
        HStack(spacing: 10) {
            QuickAction(title: "Record sale", symbol: "plus.circle.fill") { sheet = .recordSale }
            QuickAction(title: "Expense", symbol: "arrow.down.circle.fill") { sheet = .addExpense }
            QuickAction(title: "Customer", symbol: "person.crop.circle.badge.plus") { sheet = .addCustomer }
            QuickAction(title: "Design", symbol: "paintbrush.pointed.fill") { tab = .grow }
        }
    }

    private func tipsCard(_ tips: [InsightTip]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("This week's insights").font(.headline)
                Spacer()
                Button("See all") { tab = .insights }.font(.subheadline)
            }
            ForEach(tips.prefix(3)) { tip in
                TipRow(tip: tip)
            }
        }
        .card()
    }

    @ViewBuilder
    private var campaignsCard: some View {
        let live = session.liveCampaigns()
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Live campaigns").font(.headline)
                Spacer()
                Button(live.isEmpty ? "Create one" : "Manage") { tab = .grow }.font(.subheadline)
            }
            if live.isEmpty {
                Text("Make a poster, post or hoarding in Grow. Live ones show up here.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(live.prefix(3)) { campaign in
                    HStack(spacing: 12) {
                        DesignThumbnail(context: session.designContext(for: campaign), height: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(campaign.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Text("Ends \(campaign.endDate.formatted(.dateTime.day().month(.abbreviated)))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .card()
    }
}

private struct QuickAction: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.title2)
                Text(title).font(.caption.weight(.medium)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.tint)
    }
}

/// Today so far, compared with yesterday up to the same time (a fair comparison mid-day).
private struct TodayCard: View {
    @Environment(MerchantSession.self) private var session
    let now: Date

    var body: some View {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        let startOfYesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday) ?? startOfToday
        let sameTimeYesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now
        let today = session.recentSales.filter { $0.date >= startOfToday && $0.date <= now }
        let yesterday = session.recentSales.filter { $0.date >= startOfYesterday && $0.date <= sameTimeYesterday }
        let revenue = today.reduce(0) { $0 + $1.total }
        let yesterdayRevenue = yesterday.reduce(0) { $0 + $1.total }
        let expenses = session.recentExpenses.filter { $0.date >= startOfToday }.reduce(0) { $0 + $1.amount }

        VStack(alignment: .leading, spacing: 12) {
            Text("Today so far").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Text(revenue.money(session.currency))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            ChangeBadge(change: InsightsReport.change(revenue, yesterdayRevenue),
                        caption: yesterdayRevenue > 0 ? "vs yesterday by now" : "No sales by this time yesterday")
            Divider()
            HStack {
                MiniStat(title: "Sales", value: "\(today.count)")
                MiniStat(title: "Avg. bill", value: today.isEmpty ? "–" : (revenue / Double(today.count)).money(session.currency))
                MiniStat(title: "Expenses", value: expenses.money(session.currency))
            }
        }
        .card()
    }
}

private struct MiniStat: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.subheadline.weight(.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Last 7 days of revenue: one series, one hue, no legend.
private struct WeekCard: View {
    @Environment(MerchantSession.self) private var session
    let report: InsightsReport
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Last 7 days").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                        Text(report.revenue.money(session.currency))
                            .font(.title2.weight(.bold)).monospacedDigit()
                    }
                    Spacer()
                    ChangeBadge(change: report.revenueChange, caption: "vs week before")
                }
                Chart(report.daily) { point in
                    DataEndBar(x: .value("Day", point.date, unit: .day), value: point.revenue, width: .fixed(22))
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day)) { _ in
                        AxisValueLabel(format: .dateTime.weekday(.narrow), centered: true)
                    }
                }
                .chartYAxis { ChartAxes.money(session.currency, desiredCount: 3) }
                .frame(height: 120)
                .accessibilityLabel("Revenue for the last 7 days")
                .accessibilityValue(report.daily.map { "\($0.date.formatted(.dateTime.weekday(.wide))) \($0.revenue.money(session.currency))" }.joined(separator: ", "))
            }
            .card()
        }
        .buttonStyle(.plain)
    }
}
