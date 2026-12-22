import Foundation

enum PaymentMethod: String, Codable, CaseIterable, Identifiable {
    case cash, upi, card, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cash: "Cash"
        case .upi: "UPI"
        case .card: "Card"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .cash: "banknote"
        case .upi: "qrcode"
        case .card: "creditcard"
        case .other: "ellipsis.circle"
        }
    }
}

extension PaymentMethod {
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = PaymentMethod(rawValue: raw) ?? .other
    }
}

struct SaleItem: Codable, Hashable {
    var productId: String?
    var name: String
    var quantity: Int
    var unitPrice: Double
    var unitCost: Double?

    var lineTotal: Double { unitPrice * Double(quantity) }
    var lineCost: Double? { unitCost.map { $0 * Double(quantity) } }
}

/// `users/{uid}/sales/{id}`. A sale the merchant recorded.
/// Sales are immutable once saved (delete and re-record to correct one).
struct Sale: Identifiable, Codable, Hashable {
    var id: String
    var date: Date
    var items: [SaleItem]
    var discount: Double
    var total: Double
    var paymentMethod: PaymentMethod
    var customerId: String?
    /// The banner/poster/hoarding that brought the customer in, if known.
    var campaignId: String?
    var note: String?

    init(id: String = UUID().uuidString, date: Date, items: [SaleItem], discount: Double = 0,
         paymentMethod: PaymentMethod, customerId: String? = nil, campaignId: String? = nil, note: String? = nil) {
        self.id = id
        self.date = date
        self.items = items
        self.discount = max(0, discount)
        self.total = max(0, items.reduce(0) { $0 + $1.lineTotal } - max(0, discount))
        self.paymentMethod = paymentMethod
        self.customerId = customerId
        self.campaignId = campaignId
        self.note = note
    }

    var itemCount: Int { items.reduce(0) { $0 + $1.quantity } }

    /// Cost of goods for lines that have a known cost.
    var knownCost: Double { items.compactMap(\.lineCost).reduce(0, +) }

    var summary: String {
        items.map { $0.quantity > 1 ? "\($0.quantity)× \($0.name)" : $0.name }.joined(separator: ", ")
    }
}

enum ExpenseCategory: String, Codable, CaseIterable, Identifiable {
    case stock, rent, salaries, utilities, marketing, maintenance, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .stock: "Stock & supplies"
        case .rent: "Rent"
        case .salaries: "Salaries"
        case .utilities: "Electricity & utilities"
        case .marketing: "Marketing & printing"
        case .maintenance: "Repairs & maintenance"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .stock: "shippingbox"
        case .rent: "building.2"
        case .salaries: "person.2"
        case .utilities: "bolt"
        case .marketing: "megaphone"
        case .maintenance: "wrench.and.screwdriver"
        case .other: "tray"
        }
    }
}

extension ExpenseCategory {
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ExpenseCategory(rawValue: raw) ?? .other
    }
}

/// `users/{uid}/expenses/{id}`
struct Expense: Identifiable, Codable, Hashable {
    var id: String
    var date: Date
    var amount: Double
    var category: ExpenseCategory
    var note: String
}

/// `users/{uid}/customers/{id}`. The merchant's own customer list.
///
/// `visitCount`, `totalSpend` and `lastVisitAt` are counters maintained atomically when
/// sales are recorded or deleted. Edits to a customer never overwrite them.
struct Customer: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var phone: String
    var note: String
    var birthday: Date?
    var createdAt: Date
    var visitCount: Int
    var totalSpend: Double
    var lastVisitAt: Date?

    init(id: String = UUID().uuidString, name: String, phone: String = "", note: String = "",
         birthday: Date? = nil, createdAt: Date = .now, visitCount: Int = 0, totalSpend: Double = 0,
         lastVisitAt: Date? = nil) {
        self.id = id
        self.name = name
        self.phone = phone
        self.note = note
        self.birthday = birthday
        self.createdAt = createdAt
        self.visitCount = visitCount
        self.totalSpend = totalSpend
        self.lastVisitAt = lastVisitAt
    }

    func daysSinceLastVisit(now: Date = .now) -> Int? {
        lastVisitAt.map { Calendar.current.dateComponents([.day], from: $0, to: now).day ?? 0 }
    }
}

extension Customer {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
        birthday = try c.decodeIfPresent(Date.self, forKey: .birthday)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        visitCount = try c.decodeIfPresent(Int.self, forKey: .visitCount) ?? 0
        totalSpend = try c.decodeIfPresent(Double.self, forKey: .totalSpend) ?? 0
        lastVisitAt = try c.decodeIfPresent(Date.self, forKey: .lastVisitAt)
    }
}

// The Realtime Database drops empty lists and may drop empty text, so missing values decode
// as empty rather than making the record unreadable.

extension Sale {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        date = try c.decode(Date.self, forKey: .date)
        items = try c.decodeIfPresent([SaleItem].self, forKey: .items) ?? []
        discount = try c.decodeIfPresent(Double.self, forKey: .discount) ?? 0
        total = try c.decode(Double.self, forKey: .total)
        paymentMethod = try c.decodeIfPresent(PaymentMethod.self, forKey: .paymentMethod) ?? .other
        customerId = try c.decodeIfPresent(String.self, forKey: .customerId)
        campaignId = try c.decodeIfPresent(String.self, forKey: .campaignId)
        note = try c.decodeIfPresent(String.self, forKey: .note)
    }
}

extension Expense {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        date = try c.decode(Date.self, forKey: .date)
        amount = try c.decode(Double.self, forKey: .amount)
        category = try c.decodeIfPresent(ExpenseCategory.self, forKey: .category) ?? .other
        note = try c.decodeIfPresent(String.self, forKey: .note) ?? ""
    }
}
