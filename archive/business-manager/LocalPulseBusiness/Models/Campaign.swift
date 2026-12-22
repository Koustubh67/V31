import Foundation
import CoreGraphics

/// Output size of a design.
enum DesignFormat: String, Codable, CaseIterable, Identifiable {
    case poster, story, square, banner, landscape

    var id: String { rawValue }

    var title: String {
        switch self {
        case .poster: "Poster"
        case .story: "Story"
        case .square: "Square post"
        case .banner: "Hoarding / banner"
        case .landscape: "Landscape"
        }
    }

    var ratioText: String {
        switch self {
        case .poster: "4:5"
        case .story: "9:16"
        case .square: "1:1"
        case .banner: "3:1"
        case .landscape: "16:9"
        }
    }

    var usage: String {
        switch self {
        case .poster: "Flyers, counter posters, Instagram feed"
        case .story: "WhatsApp status, Instagram stories"
        case .square: "Instagram, Facebook and WhatsApp posts"
        case .banner: "Shop-front hoardings, flex banners, website headers"
        case .landscape: "TV screens, YouTube, presentations"
        }
    }

    var symbol: String {
        switch self {
        case .poster: "rectangle.portrait"
        case .story: "iphone"
        case .square: "square"
        case .banner: "rectangle.ratio.16.to.9"
        case .landscape: "tv"
        }
    }

    /// Layout size in points. Everything is designed at this size, then exported at `exportScale`.
    var canvasSize: CGSize {
        switch self {
        case .poster: CGSize(width: 360, height: 450)
        case .story: CGSize(width: 360, height: 640)
        case .square: CGSize(width: 360, height: 360)
        case .banner: CGSize(width: 600, height: 200)
        case .landscape: CGSize(width: 480, height: 270)
        }
    }

    /// Poster/story/square export at 1080 px wide; hoardings at 3600×1200 for print shops.
    var exportScale: CGFloat {
        switch self {
        case .poster, .story, .square: 3
        case .banner: 6
        case .landscape: 4
        }
    }

    var exportPixelSize: CGSize {
        CGSize(width: canvasSize.width * exportScale, height: canvasSize.height * exportScale)
    }

    var isWide: Bool { canvasSize.width / canvasSize.height > 1.4 }
}

/// Visual template for a design.
enum DesignStyle: String, Codable, CaseIterable, Identifiable {
    case boldOffer, festive, minimal, spotlight, grandOpening, priceBoard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .boldOffer: "Bold offer"
        case .festive: "Festive"
        case .minimal: "Minimal"
        case .spotlight: "Spotlight"
        case .grandOpening: "Grand opening"
        case .priceBoard: "Price list"
        }
    }

    var summary: String {
        switch self {
        case .boldOffer: "Big discount front and centre"
        case .festive: "Diwali, Eid, Christmas, New Year greetings"
        case .minimal: "Clean and classy"
        case .spotlight: "Show off one product or service with a photo"
        case .grandOpening: "Launches, new branches, re-openings"
        case .priceBoard: "Menu board or rate card from your catalogue"
        }
    }
}

enum DesignPaletteID: String, Codable, CaseIterable, Identifiable {
    case brand, sunset, ocean, forest, midnight, festive, clean

    var id: String { rawValue }

    var title: String {
        switch self {
        case .brand: "Brand"
        case .sunset: "Sunset"
        case .ocean: "Ocean"
        case .forest: "Forest"
        case .midnight: "Midnight"
        case .festive: "Festive"
        case .clean: "Clean"
        }
    }
}

enum CampaignStatus: String {
    case scheduled, live, ended

    var title: String {
        switch self {
        case .scheduled: "Scheduled"
        case .live: "Live"
        case .ended: "Ended"
        }
    }
}

/// `users/{uid}/campaigns/{id}`. A poster, social post or hoarding/banner ad.
///
/// To see what a campaign brings in, the merchant tags sales with it ("Came from") when
/// recording them; Insights compares that revenue with `spend`.
struct Campaign: Identifiable, Codable, Hashable {
    var id: String
    var title: String
    var format: DesignFormat
    var style: DesignStyle
    var palette: DesignPaletteID
    var headline: String
    var subheadline: String
    var offerText: String
    var details: String
    var callToAction: String
    var featuredProductIds: [String]
    var showContact: Bool
    var startDate: Date
    var endDate: Date
    var placement: String
    /// What the merchant paid to run it (printing, hoarding rent, ads), compared with the
    /// sales it brought in.
    var spend: Double
    var createdAt: Date
    var updatedAt: Date

    func status(at date: Date = .now) -> CampaignStatus {
        if date < startDate { return .scheduled }
        if date > endDate { return .ended }
        return .live
    }

    static func blank(format: DesignFormat, style: DesignStyle, now: Date = .now) -> Campaign {
        Campaign(
            id: UUID().uuidString, title: "", format: format, style: style, palette: .brand,
            headline: "", subheadline: "", offerText: "", details: "", callToAction: "",
            featuredProductIds: [], showContact: true,
            startDate: Calendar.current.startOfDay(for: now),
            endDate: Calendar.current.date(byAdding: .day, value: 14, to: Calendar.current.startOfDay(for: now)) ?? now,
            placement: "", spend: 0, createdAt: now, updatedAt: now
        )
    }
}

extension Campaign {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        format = (try? c.decode(DesignFormat.self, forKey: .format)) ?? .poster
        style = (try? c.decode(DesignStyle.self, forKey: .style)) ?? .boldOffer
        palette = (try? c.decode(DesignPaletteID.self, forKey: .palette)) ?? .brand
        headline = try c.decodeIfPresent(String.self, forKey: .headline) ?? ""
        subheadline = try c.decodeIfPresent(String.self, forKey: .subheadline) ?? ""
        offerText = try c.decodeIfPresent(String.self, forKey: .offerText) ?? ""
        details = try c.decodeIfPresent(String.self, forKey: .details) ?? ""
        callToAction = try c.decodeIfPresent(String.self, forKey: .callToAction) ?? ""
        featuredProductIds = try c.decodeIfPresent([String].self, forKey: .featuredProductIds) ?? []
        showContact = try c.decodeIfPresent(Bool.self, forKey: .showContact) ?? true
        startDate = try c.decodeIfPresent(Date.self, forKey: .startDate) ?? .now
        endDate = try c.decodeIfPresent(Date.self, forKey: .endDate) ?? .now
        placement = try c.decodeIfPresent(String.self, forKey: .placement) ?? ""
        spend = try c.decodeIfPresent(Double.self, forKey: .spend) ?? 0
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }
}
