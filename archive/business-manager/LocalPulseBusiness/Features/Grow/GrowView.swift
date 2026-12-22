import SwiftUI

struct EditingDesign: Identifiable {
    let campaign: Campaign
    let isNew: Bool
    var id: String { campaign.id }
}

struct GrowView: View {
    @Environment(MerchantSession.self) private var session
    @State private var editing: EditingDesign?
    @State private var pendingDelete: Campaign?
    @State private var errorMessage: String?

    private var ideas: [CampaignIdea] {
        (TemplateLibrary.template(id: session.profile.templateId)?.ideas ?? []) + TemplateLibrary.commonIdeas
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    formatsSection
                    ideasSection
                    campaignsSection
                        .padding(.horizontal, 16)
                }
                .padding(.vertical, 16)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Grow")
            .refreshable { await session.refreshCampaigns() }
            .sheet(item: $editing) { item in
                NavigationStack {
                    DesignEditorView(campaign: item.campaign, isNew: item.isNew)
                }
                .interactiveDismissDisabled()
            }
            .confirmationDialog("Delete this campaign?", isPresented: Binding(
                get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }
            ), titleVisibility: .visible, presenting: pendingDelete) { campaign in
                Button("Delete", role: .destructive) {
                    Task {
                        do { try await session.deleteCampaign(campaign) } catch { errorMessage = error.userMessage }
                    }
                }
            } message: { _ in
                Text("Sales tagged with it keep their amounts.")
            }
            .errorAlert(message: $errorMessage)
        }
        #if DEBUG
        .onChange(of: session.hasLoaded, initial: true) { _, loaded in
            guard loaded else { return }
            if DebugLaunch.screen == "editor",
               let campaign = session.campaigns.first(where: { $0.format == .banner }) ?? session.campaigns.first {
                editing = EditingDesign(campaign: campaign, isNew: false)
            }
        }
        #endif
    }

    private func newDesign(_ format: DesignFormat) -> Campaign {
        var campaign = Campaign.blank(format: format, style: .boldOffer)
        campaign.headline = "Special Offer"
        campaign.subheadline = session.profile.tagline
        campaign.offerText = "20% OFF"
        campaign.callToAction = "Visit us today"
        return campaign
    }

    // MARK: Sections

    private var formatsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Create a design", subtitle: "Posters, social posts and hoardings with your brand.")
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(DesignFormat.allCases) { format in
                        Button { editing = EditingDesign(campaign: newDesign(format), isNew: true) } label: {
                            FormatCard(format: format)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    private var ideasSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Ideas for \(session.profile.category.title.lowercased())s", subtitle: "Ready-made campaigns. Tap one to make it yours.")
                .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .top, spacing: 12) {
                    ForEach(ideas) { idea in
                        let campaign = idea.makeCampaign()
                        Button { editing = EditingDesign(campaign: idea.makeCampaign(), isNew: true) } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                DesignThumbnail(context: session.designContext(for: campaign, includeStoredPhoto: false), height: 150)
                                Text(idea.title).font(.subheadline.weight(.semibold))
                                Text(idea.format.title).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(idea.title), \(idea.format.title)")
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    @ViewBuilder
    private var campaignsSection: some View {
        let groups: [(CampaignStatus, [Campaign])] = [CampaignStatus.live, .scheduled, .ended].map { status in
            (status, session.campaigns.filter { $0.status() == status })
        }
        VStack(alignment: .leading, spacing: 10) {
            SectionTitle(title: "Your campaigns", subtitle: "Tag sales with a campaign to see what it brings in.")
            if session.campaigns.isEmpty {
                Text("Nothing yet. Pick a format or an idea above to make your first design.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .card()
            }
            ForEach(groups, id: \.0) { status, campaigns in
                if !campaigns.isEmpty {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(status.title.uppercased())
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.bottom, 6)
                        VStack(spacing: 0) {
                            ForEach(campaigns) { campaign in
                                Button { editing = EditingDesign(campaign: campaign, isNew: false) } label: {
                                    CampaignRow(campaign: campaign)
                                }
                                .buttonStyle(.plain)
                                .contextMenu {
                                    Button("Delete", systemImage: "trash", role: .destructive) { pendingDelete = campaign }
                                }
                                if campaign.id != campaigns.last?.id { Divider().padding(.leading, 84) }
                            }
                        }
                        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
            }
        }
    }
}

private struct SectionTitle: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.title3.weight(.bold))
            if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(.secondary) }
        }
    }
}

private struct FormatCard: View {
    let format: DesignFormat

    var body: some View {
        let isHoarding = format == .banner
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 4)
                    .fill(TintShapeStyle().opacity(0.18))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TintShapeStyle(), lineWidth: 1.5))
                    .aspectRatio(format.canvasSize.width / format.canvasSize.height, contentMode: .fit)
                    .frame(maxWidth: 70, maxHeight: 52)
            }
            .frame(height: 56)
            Text(format.title).font(.subheadline.weight(.semibold)).lineLimit(1)
            Text(format.usage).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            Text(isHoarding ? "Print-ready 3600×1200" : format.ratioText)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.tint)
        }
        .frame(width: 128, height: 150, alignment: .topLeading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay {
            if isHoarding {
                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(TintShapeStyle().opacity(0.6), lineWidth: 1.5)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

private struct CampaignRow: View {
    @Environment(MerchantSession.self) private var session
    let campaign: Campaign

    var body: some View {
        HStack(spacing: 12) {
            DesignThumbnail(context: session.designContext(for: campaign), height: 54)
                .frame(width: 60, alignment: .center)
            VStack(alignment: .leading, spacing: 3) {
                Text(campaign.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(campaign.format.title) · \(campaign.startDate.formatted(.dateTime.day().month(.abbreviated)))–\(campaign.endDate.formatted(.dateTime.day().month(.abbreviated)))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if !campaign.placement.isEmpty {
                    Label(campaign.placement, systemImage: "mappin")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .padding(12)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
