import Foundation

enum BusinessCategory: String, Codable, CaseIterable, Identifiable, Hashable {
    case cafe, restaurant, bakery, salon, clinic, retail, fitness, coaching, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cafe: "Café"
        case .restaurant: "Restaurant"
        case .bakery: "Bakery"
        case .salon: "Salon & spa"
        case .clinic: "Clinic"
        case .retail: "Shop"
        case .fitness: "Fitness"
        case .coaching: "Coaching"
        case .other: "Business"
        }
    }

    var symbol: String {
        switch self {
        case .cafe: "cup.and.saucer.fill"
        case .restaurant: "fork.knife"
        case .bakery: "birthday.cake.fill"
        case .salon: "scissors"
        case .clinic: "cross.case.fill"
        case .retail: "bag.fill"
        case .fitness: "figure.strengthtraining.traditional"
        case .coaching: "book.fill"
        case .other: "storefront.fill"
        }
    }

    /// Whether the catalogue is mostly services (time-based) rather than products.
    var isServiceLed: Bool { [.salon, .clinic, .fitness, .coaching].contains(self) }
}

extension BusinessCategory {
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = BusinessCategory(rawValue: raw) ?? .other
    }
}

/// `users/{uid}/profile`. The business's details. Only the name is required.
struct BusinessProfile: Codable, Hashable {
    var name: String
    var category: BusinessCategory
    var tagline: String
    var phone: String
    var address: String
    var city: String
    var openingHours: String
    var accentColor: String
    var currency: String
    var templateId: String
    var createdAt: Date
    var updatedAt: Date
}

extension BusinessProfile {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        category = try c.decodeIfPresent(BusinessCategory.self, forKey: .category) ?? .other
        tagline = try c.decodeIfPresent(String.self, forKey: .tagline) ?? ""
        phone = try c.decodeIfPresent(String.self, forKey: .phone) ?? ""
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        city = try c.decodeIfPresent(String.self, forKey: .city) ?? ""
        openingHours = try c.decodeIfPresent(String.self, forKey: .openingHours) ?? ""
        accentColor = try c.decodeIfPresent(String.self, forKey: .accentColor) ?? "#4F46E5"
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "INR"
        templateId = try c.decodeIfPresent(String.self, forKey: .templateId) ?? "blank"
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }

    var contactLine: String {
        [phone, city].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

enum ProductKind: String, Codable, CaseIterable, Identifiable {
    case product, service

    var id: String { rawValue }
    var title: String { self == .product ? "Product" : "Service" }
}

extension ProductKind {
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = ProductKind(rawValue: raw) ?? .product
    }
}

/// `users/{uid}/products/{id}`. Catalogue items and services.
struct Product: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var category: String
    var price: Double
    /// What it costs the merchant, used for profit insights. Optional.
    var cost: Double?
    var kind: ProductKind
    var durationMinutes: Int?
    var isActive: Bool
    var sortOrder: Int
    var createdAt: Date

    var detailText: String? {
        guard kind == .service, let minutes = durationMinutes, minutes > 0 else { return nil }
        return minutes >= 60 && minutes % 60 == 0 ? "\(minutes / 60) hr" : "\(minutes) min"
    }
}

extension Product {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? ""
        price = try c.decodeIfPresent(Double.self, forKey: .price) ?? 0
        cost = try c.decodeIfPresent(Double.self, forKey: .cost)
        kind = try c.decodeIfPresent(ProductKind.self, forKey: .kind) ?? .product
        durationMinutes = try c.decodeIfPresent(Int.self, forKey: .durationMinutes)
        isActive = try c.decodeIfPresent(Bool.self, forKey: .isActive) ?? true
        sortOrder = try c.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
    }
}
