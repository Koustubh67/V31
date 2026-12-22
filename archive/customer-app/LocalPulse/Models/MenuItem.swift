import Foundation

/// Firestore: `businesses/{businessId}/menuItems/{itemId}`
struct MenuItem: Identifiable, Hashable, Codable {
    var id: String
    var name: String
    var details: String
    var price: Double
    var category: String
    var inStock: Bool
    var dietary: [String]
    var imageUrl: String?
    var sortOrder: Int
    var modifierGroups: [ModifierGroup]

    var dietaryTags: [DietaryTag] { dietary.compactMap(DietaryTag.init(rawValue:)) }
    var imageURL: URL? { imageUrl.flatMap(URL.init(string:)) }
}

extension MenuItem {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        details = try c.decodeIfPresent(String.self, forKey: .details) ?? ""
        price = try c.decode(Double.self, forKey: .price)
        category = try c.decodeIfPresent(String.self, forKey: .category) ?? "Menu"
        inStock = try c.decodeIfPresent(Bool.self, forKey: .inStock) ?? true
        dietary = try c.decodeIfPresent([String].self, forKey: .dietary) ?? []
        imageUrl = try c.decodeIfPresent(String.self, forKey: .imageUrl)
        sortOrder = try c.decodeIfPresent(Int.self, forKey: .sortOrder) ?? 0
        modifierGroups = try c.decodeIfPresent([ModifierGroup].self, forKey: .modifierGroups) ?? []
    }
}

struct ModifierGroup: Identifiable, Hashable, Codable {
    var id: String
    var name: String
    var isRequired: Bool
    var allowsMultiple: Bool
    var options: [ModifierOption]
}

struct ModifierOption: Identifiable, Hashable, Codable {
    var id: String
    var name: String
    var priceDelta: Double
}

enum DietaryTag: String, CaseIterable, Identifiable, Hashable {
    case vegetarian
    case vegan
    case glutenFree = "gluten-free"
    case dairyFree = "dairy-free"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .vegetarian: "Vegetarian"
        case .vegan: "Vegan"
        case .glutenFree: "Gluten-free"
        case .dairyFree: "Dairy-free"
        }
    }

    var symbol: String {
        switch self {
        case .vegetarian: "leaf"
        case .vegan: "leaf.circle"
        case .glutenFree: "laurel.leading"
        case .dairyFree: "drop.triangle"
        }
    }
}
