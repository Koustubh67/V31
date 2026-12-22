import Foundation

/// A participating local business. Read-only for the app; maintained by admins
/// in the Firebase console / admin tooling (`firebase/seed`).
///
/// Firestore: `businesses/{businessId}`
struct Business: Identifiable, Hashable, Codable {
    var id: String
    var name: String
    var tagline: String
    var category: BusinessCategory
    var accentColor: String
    var logoUrl: String?
    var bannerUrl: String?
    var address: String
    var phone: String?
    var openingHours: String
    var currency: String
    /// IANA identifier, e.g. "Asia/Kolkata". Booking slots are computed in this zone.
    var timeZone: String?
    var modules: BusinessModules
    var loyalty: LoyaltyProgram?
    var booking: BookingConfig?
    var isActive: Bool

    var logoURL: URL? { logoUrl.flatMap(URL.init(string:)) }
    var bannerURL: URL? { bannerUrl.flatMap(URL.init(string:)) }
    var resolvedTimeZone: TimeZone { timeZone.flatMap(TimeZone.init(identifier:)) ?? .current }
}

extension Business {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        tagline = try c.decodeIfPresent(String.self, forKey: .tagline) ?? ""
        category = try c.decodeIfPresent(BusinessCategory.self, forKey: .category) ?? .other
        accentColor = try c.decodeIfPresent(String.self, forKey: .accentColor) ?? "#4F46E5"
        logoUrl = try c.decodeIfPresent(String.self, forKey: .logoUrl)
        bannerUrl = try c.decodeIfPresent(String.self, forKey: .bannerUrl)
        address = try c.decodeIfPresent(String.self, forKey: .address) ?? ""
        phone = try c.decodeIfPresent(String.self, forKey: .phone)
        openingHours = try c.decodeIfPresent(String.self, forKey: .openingHours) ?? ""
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "INR"
        timeZone = try c.decodeIfPresent(String.self, forKey: .timeZone)
        modules = try c.decodeIfPresent(BusinessModules.self, forKey: .modules) ?? BusinessModules()
        loyalty = try c.decodeIfPresent(LoyaltyProgram.self, forKey: .loyalty)
        booking = try c.decodeIfPresent(BookingConfig.self, forKey: .booking)
        isActive = try c.decodeIfPresent(Bool.self, forKey: .isActive) ?? false
    }
}

enum BusinessCategory: String, Codable, CaseIterable, Hashable, Identifiable {
    case cafe, restaurant, bakery, salon, clinic, retail, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cafe: "Cafés"
        case .restaurant: "Restaurants"
        case .bakery: "Bakeries"
        case .salon: "Salons"
        case .clinic: "Clinics"
        case .retail: "Shops"
        case .other: "Other"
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
        case .other: "storefront.fill"
        }
    }
}

extension BusinessCategory {
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = BusinessCategory(rawValue: raw.lowercased()) ?? .other
    }
}

/// Which storefront modules a business has switched on. Navigation adapts to these.
struct BusinessModules: Codable, Hashable {
    var menu = false
    var bookings = false
    var loyalty = false
    var offers = false
}

extension BusinessModules {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        menu = try c.decodeIfPresent(Bool.self, forKey: .menu) ?? false
        bookings = try c.decodeIfPresent(Bool.self, forKey: .bookings) ?? false
        loyalty = try c.decodeIfPresent(Bool.self, forKey: .loyalty) ?? false
        offers = try c.decodeIfPresent(Bool.self, forKey: .offers) ?? false
    }
}

struct LoyaltyProgram: Codable, Hashable {
    var requiredStamps: Int
    var reward: String
}

struct BookingConfig: Codable, Hashable {
    /// "HH:mm" in the business time zone.
    var openTime: String
    var closeTime: String
    var slotMinutes: Int
    var daysAhead: Int
    /// `Calendar` weekday numbers the business is closed (1 = Sunday … 7 = Saturday).
    var closedWeekdays: [Int]
    var services: [BookableService]
}

extension BookingConfig {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        openTime = try c.decodeIfPresent(String.self, forKey: .openTime) ?? "09:00"
        closeTime = try c.decodeIfPresent(String.self, forKey: .closeTime) ?? "18:00"
        slotMinutes = max(5, try c.decodeIfPresent(Int.self, forKey: .slotMinutes) ?? 30)
        daysAhead = min(60, max(1, try c.decodeIfPresent(Int.self, forKey: .daysAhead) ?? 7))
        closedWeekdays = try c.decodeIfPresent([Int].self, forKey: .closedWeekdays) ?? []
        services = try c.decodeIfPresent([BookableService].self, forKey: .services) ?? []
    }
}

struct BookableService: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var durationMinutes: Int
    var price: Double
}
