import Foundation

enum SiteStyle: String, Codable, CaseIterable, Identifiable {
    case classic, bold, minimal

    var id: String { rawValue }

    var title: String {
        switch self {
        case .classic: "Classic"
        case .bold: "Bold"
        case .minimal: "Minimal"
        }
    }

    var summary: String {
        switch self {
        case .classic: "Colour header, friendly cards"
        case .bold: "Full-colour page, big type"
        case .minimal: "White page, brand-colour accents"
        }
    }
}

/// `users/{uid}/site/page`. The merchant's digital storefront page.
///
/// When published, the app writes `snapshot`, the exact public content. A Cloud Function
/// copies it (sanitised) to the public collection served at `/p/{publicSlug}`. Nothing else
/// from the business ever becomes public.
struct SitePage: Codable, Hashable {
    var style: SiteStyle
    var headline: String
    var about: String
    var featuredProductIds: [String]
    var showPrices: Bool
    var showHours: Bool
    var showContact: Bool
    var showOffers: Bool
    var isPublished: Bool
    var publishedAt: Date?
    var updatedAt: Date
    var snapshot: PublicPageSnapshot?

    static func starter(for profile: BusinessProfile, products: [Product]) -> SitePage {
        SitePage(
            style: .classic,
            headline: profile.tagline.isEmpty ? "Welcome to \(profile.name)" : profile.tagline,
            about: "",
            featuredProductIds: Array(products.filter(\.isActive).prefix(12).map(\.id)),
            showPrices: true, showHours: true, showContact: true, showOffers: true,
            isPublished: false, publishedAt: nil, updatedAt: .now, snapshot: nil
        )
    }
}

struct PublicPageSnapshot: Codable, Hashable {
    struct Item: Codable, Hashable {
        var name: String
        var price: Double?
        var detail: String?
    }

    struct Offer: Codable, Hashable {
        var headline: String
        var offerText: String
        var details: String
        var validUntil: Date
    }

    var style: SiteStyle
    var businessName: String
    var tagline: String
    var category: String
    var accentColor: String
    var headline: String
    var about: String
    var phone: String
    var address: String
    var city: String
    var openingHours: String
    var currency: String
    var items: [Item]
    var offers: [Offer]
}

extension PublicPageSnapshot {
    /// Builds exactly what visitors will see. Only fields chosen here are ever published.
    static func make(page: SitePage, profile: BusinessProfile, products: [Product],
                     campaigns: [Campaign], now: Date = .now) -> PublicPageSnapshot {
        let byId = Dictionary(products.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let items = page.featuredProductIds.compactMap { byId[$0] }.filter(\.isActive).prefix(40).map {
            Item(name: $0.name, price: page.showPrices ? $0.price : nil, detail: $0.detailText)
        }
        let offers: [Offer] = page.showOffers
            ? campaigns.filter { $0.status(at: now) == .live && !$0.headline.trimmed.isEmpty }
                .prefix(5)
                .map { Offer(headline: $0.headline, offerText: $0.offerText, details: $0.details, validUntil: $0.endDate) }
            : []
        return PublicPageSnapshot(
            style: page.style,
            businessName: profile.name,
            tagline: profile.tagline,
            category: profile.category.title,
            accentColor: profile.accentColor,
            headline: page.headline,
            about: page.about,
            phone: page.showContact ? profile.phone : "",
            address: page.showContact ? profile.address : "",
            city: profile.city,
            openingHours: page.showHours ? profile.openingHours : "",
            currency: profile.currency,
            items: Array(items),
            offers: offers
        )
    }
}

/// `users/{uid}/stats/site`. Written only by the server when the public page is viewed.
struct SiteStats: Codable, Hashable {
    var views: Int = 0
    var viewsByDay: [String: Int] = [:]
}

// The Realtime Database drops empty lists and maps, so missing values decode as empty.

extension SitePage {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        style = (try? c.decode(SiteStyle.self, forKey: .style)) ?? .classic
        headline = try c.decodeIfPresent(String.self, forKey: .headline) ?? ""
        about = try c.decodeIfPresent(String.self, forKey: .about) ?? ""
        featuredProductIds = try c.decodeIfPresent([String].self, forKey: .featuredProductIds) ?? []
        showPrices = try c.decodeIfPresent(Bool.self, forKey: .showPrices) ?? true
        showHours = try c.decodeIfPresent(Bool.self, forKey: .showHours) ?? true
        showContact = try c.decodeIfPresent(Bool.self, forKey: .showContact) ?? true
        showOffers = try c.decodeIfPresent(Bool.self, forKey: .showOffers) ?? true
        isPublished = try c.decodeIfPresent(Bool.self, forKey: .isPublished) ?? false
        publishedAt = try c.decodeIfPresent(Date.self, forKey: .publishedAt)
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
        snapshot = try c.decodeIfPresent(PublicPageSnapshot.self, forKey: .snapshot)
    }
}

extension PublicPageSnapshot {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func text(_ key: CodingKeys) throws -> String { try c.decodeIfPresent(String.self, forKey: key) ?? "" }
        style = (try? c.decode(SiteStyle.self, forKey: .style)) ?? .classic
        businessName = try text(.businessName)
        tagline = try text(.tagline)
        category = try text(.category)
        accentColor = try c.decodeIfPresent(String.self, forKey: .accentColor) ?? "#4F46E5"
        headline = try text(.headline)
        about = try text(.about)
        phone = try text(.phone)
        address = try text(.address)
        city = try text(.city)
        openingHours = try text(.openingHours)
        currency = try c.decodeIfPresent(String.self, forKey: .currency) ?? "INR"
        items = try c.decodeIfPresent([Item].self, forKey: .items) ?? []
        offers = try c.decodeIfPresent([Offer].self, forKey: .offers) ?? []
    }
}

extension SiteStats {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        views = try c.decodeIfPresent(Int.self, forKey: .views) ?? 0
        viewsByDay = try c.decodeIfPresent([String: Int].self, forKey: .viewsByDay) ?? [:]
    }
}
