import SwiftUI

struct CampaignsView: View {
    @Environment(MerchantSession.self) private var session
    @State private var filter: Filter = .all
    @State private var sheet: AppSheet?

    enum Filter: String, CaseIterable, Identifiable {
        case all, live, scheduled, ended
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: "All"
            case .live: "Live"
            case .scheduled: "Upcoming"
            case .ended: "Ended"
            }
        }
        func matches(_ campaign: Campaign) -> Bool {
            switch self {
            case .all: true
            case .live: campaign.status() == .live
            case .scheduled: campaign.status() == .scheduled
            case .ended: campaign.status() == .ended
            }
        }
    }

    private var visible: [Campaign] { session.sortedCampaigns.filter(filter.matches) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    if session.campaigns.isEmpty {
                        if session.hasLoaded {
                            WelcomeCard { sheet = .newCampaign }
                        } else {
                            ProgressView().padding(.top, 80)
                        }
                    } else {
                        filters
                        ForEach(visible) { campaign in
                            NavigationLink(value: campaign.id) {
                                CampaignCard(campaign: campaign, performance: session.performance(for: campaign),
                                             currency: session.currency)
                            }
                            .buttonStyle(PressableButtonStyle())
                        }
                        if visible.isEmpty {
                            Text("No \(filter.title.lowercased()) campaigns.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .padding(.top, 40)
                        }
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 4)
                .padding(.bottom, 110)
            }
            .background(Theme.background)
            .refreshable { await session.refresh() }
            .navigationTitle("Campaigns")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { sheet = .newCampaign } label: {
                        Image(systemName: "plus")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("New campaign")
                    .tint(Theme.brand)
                }
            }
            .navigationDestination(for: String.self) { CampaignDetailView(campaignId: $0) }
            .overlay(alignment: .bottomTrailing) {
                if !session.campaigns.isEmpty {
                    RecordSaleButton { sheet = .recordSale(campaignId: session.suggestedCampaign?.id) }
                }
            }
            .appSheet($sheet)
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Filter.allCases) { option in
                    let count = session.campaigns.filter(option.matches).count
                    if option == .all || count > 0 {
                        FilterChip(title: "\(option.title) \(count)", isSelected: filter == option) {
                            withAnimation(.snappy) { filter = option }
                        }
                    }
                }
            }
        }
        .scrollClipDisabled()
        .sensoryFeedback(.selection, trigger: filter)
    }
}

/// A campaign at a glance: ROI, revenue against investment, and how much is earned back.
struct CampaignCard: View {
    let campaign: Campaign
    let performance: Performance
    let currency: String

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                ChannelIcon(channel: campaign.channel, size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(campaign.name)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    Text("\(campaign.channel.title) · \(campaign.dateRangeText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                StatusPill(status: campaign.status())
            }

            HStack(alignment: .lastTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Return")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                    Text(roiText)
                        .font(.system(size: performance.hasSales ? 30 : 22, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                        .contentTransition(.numericText())
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(performance.revenue.money(currency))
                        .font(.system(.title3, design: .rounded).weight(.bold))
                        .monospacedDigit()
                        .foregroundStyle(.primary)
                    Text("revenue from \(performance.investment.money(currency))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                MeterBar(value: performance.payback ?? (performance.hasSales ? 1 : 0),
                         tint: performance.isPaidBack ? Theme.gain : Theme.brand)
                HStack {
                    paybackLabel
                    Spacer()
                    Text(unitsText)
                        .foregroundStyle(.secondary)
                }
                .font(.caption.weight(.medium))
            }
        }
        .card()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityAddTraits(.isButton)
    }

    private var roiText: String {
        guard performance.hasSales else { return "No sales yet" }
        return performance.roi?.signedPercent ?? "—"
    }

    @ViewBuilder
    private var paybackLabel: some View {
        if performance.investment == 0 {
            Text("No investment entered").foregroundStyle(.secondary)
        } else if performance.isPaidBack {
            Label("Paid back", systemImage: "checkmark.seal.fill").foregroundStyle(Theme.gain)
        } else {
            Text("Earned back \((performance.payback ?? 0).percentText)").foregroundStyle(.secondary)
        }
    }

    private var unitsText: String {
        guard let average = performance.averageSellingPrice else { return "0 sold" }
        return "\(performance.units) sold · avg \(average.money(currency))"
    }

    private var accessibilityText: String {
        "\(campaign.name), \(campaign.status().title). Return \(roiText). Revenue \(performance.revenue.money(currency)) from \(performance.investment.money(currency)) invested. \(unitsText)."
    }
}
