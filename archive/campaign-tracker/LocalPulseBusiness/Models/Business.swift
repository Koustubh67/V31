import Foundation

/// `users/{uid}/profile`. Only the name is needed.
struct BusinessProfile: Codable, Hashable {
    var name: String
    var currency: String
    var createdAt: Date
    var updatedAt: Date

    init(name: String, currency: String = BusinessProfile.defaultCurrency, createdAt: Date = .now, updatedAt: Date = .now) {
        self.name = name
        self.currency = currency
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    /// The iPhone's own currency when it's one we list, otherwise rupees.
    static var defaultCurrency: String {
        let code = Locale.current.currency?.identifier ?? "INR"
        return Currencies.common.contains(code) ? code : "INR"
    }
}

extension BusinessProfile {
    // Profiles saved by earlier versions carry more fields (tagline, phone, colours…); they're ignored.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        let currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "INR"
        self.currency = currency.count == 3 ? currency : "INR"
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }
}

enum Currencies {
    static let common = ["INR", "USD", "EUR", "GBP", "AED", "SGD", "AUD", "CAD", "NPR", "LKR", "BDT"]

    static func name(_ code: String) -> String {
        "\(code) · \(Locale.current.localizedString(forCurrencyCode: code) ?? code)"
    }
}

enum ProductKind: String, Codable, CaseIterable, Identifiable {
    case product, service

    var id: String { rawValue }
    var title: String { self == .product ? "Product" : "Service" }
    var symbol: String { self == .product ? "shippingbox.fill" : "sparkles" }
}

extension ProductKind {
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ProductKind(rawValue: raw) ?? .product
    }
}

/// `users/{uid}/items/{id}`. A product or service the merchant promotes and sells.
/// The merchant adds their own; nothing is predefined.
struct Product: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    /// The usual selling price. Each sale can use a different price.
    var price: Double
    /// What one unit costs the merchant. Optional; when known, profit can be shown.
    var cost: Double?
    var kind: ProductKind
    var createdAt: Date

    init(id: String = UUID().uuidString, name: String, price: Double, cost: Double? = nil,
         kind: ProductKind = .product, createdAt: Date = .now) {
        self.id = id
        self.name = name
        self.price = price
        self.cost = cost
        self.kind = kind
        self.createdAt = createdAt
    }
}

extension Product {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        price = try c.decodeIfPresent(Double.self, forKey: .price) ?? 0
        cost = try c.decodeIfPresent(Double.self, forKey: .cost)
        kind = try c.decodeIfPresent(ProductKind.self, forKey: .kind) ?? .product
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
    }
}
