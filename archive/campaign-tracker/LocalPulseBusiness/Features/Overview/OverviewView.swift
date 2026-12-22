import SwiftUI

/// The dashboard: how all campaigns together are doing, which ones pay off, and recent sales.
struct OverviewView: View {
    @Environment(MerchantSession.self) private var session
    @Binding var tab: AppTab
    @State private var sheet: AppSheet?
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(spacing: 26) {
                    header
                    if session.isDemo { DemoBanner() }
                    if let error = session.loadError { LoadErrorCard(message: error) }
                    if !session.hasLoaded {
                        ProgressView().padding(.top, 80)
                    } else if session.campaigns.isEmpty {
                        WelcomeCard { sheet = .newCampaign }
                    } else {
                        dashboard
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 8)
                .padding(.bottom, 110)
            }
            .background(Theme.background)
            // The navigation bar is hidden, so cover the status bar ourselves.
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear.frame(height: 0).background(Theme.background)
            }
            .refreshable { await session.refresh() }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: String.self) { CampaignDetailView(campaignId: $0) }
            .overlay(alignment: .bottomTrailing) {
                if !session.campaigns.isEmpty {
                    RecordSaleButton { sheet = .recordSale(campaignId: session.suggestedCampaign?.id) }
                }
            }
            .appSheet($sheet)
            #if DEBUG
            .onChange(of: session.hasLoaded, initial: true) { _, loaded in
                guard loaded else { return }
                switch DebugLaunch.screen {
                case "record": sheet = .recordSale(campaignId: session.suggestedCampaign?.id)
                case "new": sheet = .newCampaign
                case "campaign": if let first = session.sortedCampaigns.first { path = [first.id] }
                default: break
                }
            }
            #endif
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                    .font(.footnote.weight(.semibold))
                    .textCase(.uppercase)
                    .kerning(0.6)
                    .foregroundStyle(.secondary)
                Text(session.profile.name)
                    .font(.system(size: 30, weight: .bold))
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 8)
            BusinessAvatar(name: session.profile.name, size: 46)
        }
        .padding(.top, 12)
    }

    // MARK: - Dashboard

    @ViewBuilder
    private var dashboard: some View {
        let overall = session.overall
        PerformanceHero(performance: overall, currency: session.currency) {
            HStack {
                Label("All campaigns", systemImage: "square.stack.3d.up.fill")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(session.campaigns.count) \(session.campaigns.count == 1 ? "campaign" : "campaigns")")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.12), in: Capsule())
            }
        }

        PerformanceGrid(performance: overall, currency: session.currency)

        if overall.hasSales { revenueTrend }

        leaderboard

        if !session.sales.isEmpty { recentSales }
    }

    private var revenueTrend: some View {
        let calendar = Calendar.current
        let end = calendar.startOfDay(for: .now)
        let start = calendar.date(byAdding: .day, value: -29, to: end) ?? end
        let recent = session.sales.filter { $0.date >= start }
        let points = PerformanceSeries.daily(recent, from: start, to: end, profitBased: false)
        let total = recent.reduce(0) { $0 + $1.total }
        return VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Last 30 days").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                Text(total.money(session.currency))
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            DailyRevenueChart(points: points, currency: session.currency)
        }
        .card()
    }

    private var leaderboard: some View {
        let ranked = session.campaigns
            .map { RankedCampaign(campaign: $0, performance: session.performance(for: $0)) }
            .sorted(by: RankedCampaign.byReturn)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                SectionHeader(title: "Campaigns", subtitle: "Ranked by return on investment")
                Button("See all") { tab = .campaigns }
                    .font(.subheadline.weight(.semibold))
                    .tint(Theme.brand)
            }
            VStack(spacing: 0) {
                ForEach(Array(ranked.prefix(5).enumerated()), id: \.element.id) { index, entry in
                    if index > 0 { Divider().padding(.leading, 56) }
                    NavigationLink(value: entry.campaign.id) {
                        LeaderboardRow(campaign: entry.campaign, performance: entry.performance, currency: session.currency)
                    }
                    .buttonStyle(.plain)
                }
            }
            .card(padding: 14)
        }
    }

    private var recentSales: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader(title: "Recent sales")
            VStack(spacing: 0) {
                ForEach(Array(session.sales.prefix(5).enumerated()), id: \.element.id) { index, sale in
                    if index > 0 { Divider().padding(.leading, 56) }
                    Button { sheet = .editSale(sale) } label: {
                        SaleRow(sale: sale, currency: session.currency, campaignName: session.campaign(id: sale.campaignId)?.name)
                            .padding(.vertical, 10)
                    }
                    .buttonStyle(.plain)
                }
            }
            .card(padding: 14)
        }
    }
}

struct RankedCampaign: Identifiable {
    let campaign: Campaign
    let performance: Performance
    var id: String { campaign.id }

    /// Campaigns with sales first, highest ROI first; free campaigns (no investment) lead.
    static func byReturn(_ lhs: RankedCampaign, _ rhs: RankedCampaign) -> Bool {
        let a = lhs.performance, b = rhs.performance
        if a.hasSales != b.hasSales { return a.hasSales }
        let roiA = a.roi ?? .infinity, roiB = b.roi ?? .infinity
        if roiA != roiB { return roiA > roiB }
        return a.revenue > b.revenue
    }
}

/// A campaign in the ranking: name, ROI, and a bar for how much of the investment is back.
private struct LeaderboardRow: View {
    let campaign: Campaign
    let performance: Performance
    let currency: String

    var body: some View {
        HStack(spacing: 12) {
            ChannelIcon(channel: campaign.channel, size: 44)
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline) {
                    Text(campaign.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(roiText)
                        .font(.system(.subheadline, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                }
                MeterBar(value: performance.payback ?? (performance.hasSales ? 1 : 0),
                         tint: performance.isPaidBack ? Theme.gain : Theme.brand, height: 6)
                Text("\(performance.revenue.money(currency)) revenue · \(performance.investment.money(currency)) invested")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Image(systemName: "chevron.right")
                .font(.caption.weight(.bold))
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(campaign.name). Return \(roiText). Revenue \(performance.revenue.money(currency)), invested \(performance.investment.money(currency)).")
        .accessibilityAddTraits(.isButton)
    }

    private var roiText: String {
        guard performance.hasSales else { return "No sales" }
        return performance.roi?.signedPercent ?? "—"
    }
}

/// First run: what the app does, in four steps, and one button.
struct WelcomeCard: View {
    let start: () -> Void

    private let steps: [(String, String, String)] = [
        ("banknote.fill", "Add a campaign", "Its name and how much you invested."),
        ("megaphone.fill", "Run it", "Poster, hoarding, flyers, ads. Anything."),
        ("cart.fill.badge.plus", "Record real sales", "Product, price and quantity. Takes seconds."),
        ("chart.line.uptrend.xyaxis", "See your return", "Revenue, average price, profit and ROI, worked out for you."),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 8) {
                Text("Know what every campaign really earns")
                    .font(.title2.weight(.bold))
                Text("No guesses or estimates. Just what you spent and what you sold.")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.75))
            }
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    HStack(alignment: .top, spacing: 14) {
                        Image(systemName: step.0)
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 38, height: 38)
                            .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(index + 1). \(step.1)").font(.subheadline.weight(.semibold))
                            Text(step.2).font(.footnote).foregroundStyle(.white.opacity(0.72))
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Button(action: start) {
                Label("Create your first campaign", systemImage: "plus")
                    .font(.headline)
                    .foregroundStyle(Color(rgb: 0x2F2A8C))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(PressableButtonStyle())
        }
        .padding(22)
        .foregroundStyle(.white)
        .background { HeroBackground() }
    }
}

struct LoadErrorCard: View {
    @Environment(MerchantSession.self) private var session
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "wifi.exclamationmark")
                .foregroundStyle(ChartPalette.warning)
            VStack(alignment: .leading, spacing: 6) {
                Text("Couldn't refresh").font(.subheadline.weight(.semibold))
                Text(message).font(.footnote).foregroundStyle(.secondary)
                Button("Try again") { Task { await session.refresh() } }
                    .font(.footnote.weight(.semibold))
                    .tint(Theme.brand)
            }
        }
        .card(padding: 14)
    }
}
