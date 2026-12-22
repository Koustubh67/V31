import Foundation

/// Spreadsheet exports of the merchant's own data. Files are written to the app's temporary
/// directory and handed to the share sheet; nothing is uploaded anywhere.
enum CSVExporter {
    static func sales(_ sales: [Sale], customers: [Customer], campaigns: [Campaign], currency: String) -> String {
        let customerNames = Dictionary(customers.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        let campaignNames = Dictionary(campaigns.map { ($0.id, $0.title) }, uniquingKeysWith: { first, _ in first })
        var rows = [["Date", "Items", "Quantity", "Discount", "Total", "Currency", "Payment", "Customer", "Came from", "Note"]
            .map(text).joined(separator: ",")]
        for sale in sales.sorted(by: { $0.date < $1.date }) {
            rows.append([
                text(timestamp(sale.date)),
                text(sale.summary),
                number(Double(sale.itemCount)),
                number(sale.discount),
                number(sale.total),
                text(currency),
                text(sale.paymentMethod.title),
                text(sale.customerId.flatMap { customerNames[$0] } ?? ""),
                text(sale.campaignId.flatMap { campaignNames[$0] } ?? ""),
                text(sale.note ?? ""),
            ].joined(separator: ","))
        }
        return rows.joined(separator: "\r\n") + "\r\n"
    }

    static func expenses(_ expenses: [Expense], currency: String) -> String {
        var rows = [["Date", "Category", "Amount", "Currency", "Note"].map(text).joined(separator: ",")]
        for expense in expenses.sorted(by: { $0.date < $1.date }) {
            rows.append([
                text(timestamp(expense.date)), text(expense.category.title), number(expense.amount), text(currency), text(expense.note),
            ].joined(separator: ","))
        }
        return rows.joined(separator: "\r\n") + "\r\n"
    }

    static func customers(_ customers: [Customer], currency: String) -> String {
        var rows = [["Name", "Phone", "Visits", "Total spent", "Currency", "Last visit", "Customer since", "Birthday", "Note"]
            .map(text).joined(separator: ",")]
        for customer in customers {
            rows.append([
                text(customer.name), text(customer.phone), number(Double(customer.visitCount)), number(customer.totalSpend),
                text(currency), text(customer.lastVisitAt.map(timestamp) ?? ""), text(timestamp(customer.createdAt)),
                text(customer.birthday.map(day) ?? ""), text(customer.note),
            ].joined(separator: ","))
        }
        return rows.joined(separator: "\r\n") + "\r\n"
    }

    /// Quotes a text cell. Cells that start with = + - @ (or a tab/CR) get a leading apostrophe
    /// so spreadsheets don't run them as formulas (CSV injection).
    static func text(_ value: String) -> String {
        var cell = value
        if let first = cell.first, "=+-@\t\r".contains(first) {
            cell = "'" + cell
        }
        return "\"" + cell.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    static func number(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(format: "%.2f", value)
    }

    static func timestamp(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        return String(format: "%04d-%02d-%02d %02d:%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0, parts.hour ?? 0, parts.minute ?? 0)
    }

    static func day(_ date: Date) -> String {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func write(_ csv: String, name: String) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("exports", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(name)
        // UTF-8 with BOM so Excel shows ₹ and non-English names correctly.
        try (Data([0xEF, 0xBB, 0xBF]) + Data(csv.utf8)).write(to: url, options: [.atomic, .completeFileProtection])
        return url
    }
}
