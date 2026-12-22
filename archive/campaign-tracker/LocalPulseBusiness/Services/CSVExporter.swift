import Foundation

/// Spreadsheet export of recorded sales and campaign results. CSV opens in Excel, Google
/// Sheets and Numbers.
enum CSVExporter {
    static func sales(_ sales: [Sale], campaigns: [Campaign], currency: String) -> String {
        let names = Dictionary(uniqueKeysWithValues: campaigns.map { ($0.id, $0.name) })
        var rows = [["Date", "Campaign", "Product or service", "Quantity", "Price each (\(currency))",
                     "Total (\(currency))", "Cost each (\(currency))"].map(text)]
        for sale in sales.sorted(by: { $0.date < $1.date }) {
            rows.append([
                text(day(sale.date)),
                text(names[sale.campaignId] ?? ""),
                text(sale.productName),
                String(sale.quantity),
                number(sale.unitPrice),
                number(sale.total),
                sale.unitCost.map(number) ?? "",
            ])
        }
        return rows.map { $0.joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    static func campaigns(_ campaigns: [Campaign], performance: (Campaign) -> Performance, currency: String) -> String {
        var rows = [["Campaign", "Type", "Start", "End", "Invested (\(currency))", "Revenue (\(currency))",
                     "Units sold", "Avg selling price (\(currency))", "Profit (\(currency))", "ROI (%)"].map(text)]
        for campaign in campaigns.sorted(by: { $0.startDate < $1.startDate }) {
            let result = performance(campaign)
            rows.append([
                text(campaign.name),
                text(campaign.channel.title),
                text(day(campaign.startDate)),
                text(campaign.endDate.map(day) ?? ""),
                number(result.investment),
                number(result.revenue),
                String(result.units),
                result.averageSellingPrice.map(number) ?? "",
                result.netProfit.map(number) ?? "",
                result.hasSales ? result.roi.map { String(format: "%.1f", $0 * 100) } ?? "" : "",
            ])
        }
        return rows.map { $0.joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    /// Quoted text. Values that a spreadsheet would run as a formula get a leading apostrophe.
    static func text(_ value: String) -> String {
        var value = value
        if let first = value.first, "=+-@\t\r".contains(first) { value = "'" + value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    static func number(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(format: "%.2f", value)
    }

    static func day(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// Writes to a temporary file for the share sheet.
    static func write(_ csv: String, name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try Data(csv.utf8).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}
