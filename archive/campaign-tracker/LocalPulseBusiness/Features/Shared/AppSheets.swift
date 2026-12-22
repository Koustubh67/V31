import SwiftUI

/// The sheets any screen can open: record or edit a sale, create or edit a campaign.
enum AppSheet: Identifiable {
    case recordSale(campaignId: String?)
    case editSale(Sale)
    case newCampaign
    case editCampaign(Campaign)

    var id: String {
        switch self {
        case .recordSale(let campaignId): "record-\(campaignId ?? "any")"
        case .editSale(let sale): "sale-\(sale.id)"
        case .newCampaign: "new-campaign"
        case .editCampaign(let campaign): "campaign-\(campaign.id)"
        }
    }
}

extension View {
    func appSheet(_ item: Binding<AppSheet?>) -> some View {
        sheet(item: item) { sheet in
            switch sheet {
            case .recordSale(let campaignId):
                RecordSaleSheet(campaignId: campaignId)
            case .editSale(let sale):
                RecordSaleSheet(campaignId: sale.campaignId, editing: sale)
            case .newCampaign:
                CampaignEditorView(campaign: nil)
            case .editCampaign(let campaign):
                CampaignEditorView(campaign: campaign)
            }
        }
    }
}

/// Lays children out in rows, wrapping to the next line when a row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(subviews, width: proposal.width ?? .infinity)
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        let width = rows.map(\.width).max() ?? 0
        return CGSize(width: proposal.width ?? width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(subviews, width: bounds.width) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row {
        var indices: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func arrange(_ subviews: Subviews, width: CGFloat) -> [Row] {
        var rows: [Row] = [Row()]
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = rows[rows.count - 1].indices.isEmpty ? size.width : rows[rows.count - 1].width + spacing + size.width
            if needed > width, !rows[rows.count - 1].indices.isEmpty {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width = row.indices.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows.filter { !$0.indices.isEmpty }
    }
}
