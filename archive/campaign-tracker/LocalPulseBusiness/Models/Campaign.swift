import Foundation

/// Where the campaign ran. Only used for its name and icon.
enum CampaignChannel: String, Codable, CaseIterable, Identifiable {
    case poster, hoarding, flyers, newspaper, socialMedia, onlineAds, radio, event, other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .poster: "Poster"
        case .hoarding: "Hoarding"
        case .flyers: "Flyers"
        case .newspaper: "Newspaper"
        case .socialMedia: "Social media"
        case .onlineAds: "Online ads"
        case .radio: "Radio"
        case .event: "Event"
        case .other: "Other"
        }
    }

    var symbol: String {
        switch self {
        case .poster: "doc.richtext.fill"
        case .hoarding: "rectangle.on.rectangle.angled.fill"
        case .flyers: "doc.on.doc.fill"
        case .newspaper: "newspaper.fill"
        case .socialMedia: "bubble.left.and.text.bubble.right.fill"
        case .onlineAds: "globe"
        case .radio: "radio.fill"
        case .event: "party.popper.fill"
        case .other: "megaphone.fill"
        }
    }
}

extension CampaignChannel {
    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        self = CampaignChannel(rawValue: raw) ?? .other
    }
}

enum CampaignStatus: String {
    case scheduled, live, ended

    var title: String {
        switch self {
        case .scheduled: "Upcoming"
        case .live: "Live"
        case .ended: "Ended"
        }
    }
}

/// `users/{uid}/campaigns/{id}`. One campaign: what was invested in it and what it promotes.
///
/// There are no estimates here. Performance comes only from the sales the merchant records
/// against the campaign (`Sale.campaignId`).
struct Campaign: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var channel: CampaignChannel
    /// Everything paid to run it: printing, ad space, boosting, rent.
    var investment: Double
    var startDate: Date
    /// The last day it runs, or nil while it's open-ended.
    var endDate: Date?
    /// The products and services it promotes (`users/{uid}/items`).
    var productIds: [String]
    var createdAt: Date
    var updatedAt: Date

    init(id: String = UUID().uuidString, name: String, channel: CampaignChannel = .other, investment: Double,
         startDate: Date, endDate: Date? = nil, productIds: [String] = [], createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id
        self.name = name
        self.channel = channel
        self.investment = investment
        self.startDate = startDate
        self.endDate = endDate
        self.productIds = productIds
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    func status(at date: Date = .now, calendar: Calendar = .current) -> CampaignStatus {
        if date < calendar.startOfDay(for: startDate) { return .scheduled }
        if let endDate, let dayAfterEnd = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: endDate)),
           date >= dayAfterEnd {
            return .ended
        }
        return .live
    }

    /// "12 Oct – 30 Oct" or "From 12 Oct".
    var dateRangeText: String {
        let start = startDate.formatted(.dateTime.day().month(.abbreviated))
        guard let endDate else { return "From \(start)" }
        return "\(start) – \(endDate.formatted(.dateTime.day().month(.abbreviated)))"
    }

    /// Whole days it has run so far (at least 1 once started), counting today.
    func daysRunning(at date: Date = .now, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: startDate)
        var last = calendar.startOfDay(for: date)
        if let endDate { last = min(last, calendar.startOfDay(for: endDate)) }
        guard last >= start else { return 0 }
        return (calendar.dateComponents([.day], from: start, to: last).day ?? 0) + 1
    }
}

extension Campaign {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        channel = (try? c.decode(CampaignChannel.self, forKey: .channel)) ?? .other
        investment = try c.decodeIfPresent(Double.self, forKey: .investment) ?? 0
        startDate = try c.decode(Date.self, forKey: .startDate)
        endDate = try c.decodeIfPresent(Date.self, forKey: .endDate)
        // The Realtime Database drops empty lists.
        productIds = try c.decodeIfPresent([String].self, forKey: .productIds) ?? []
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }
}

/// `users/{uid}/sales/{id}`. One real sale: which product, how many, at what price, on which day.
struct Sale: Identifiable, Codable, Hashable {
    var id: String
    var campaignId: String
    var productId: String?
    /// Copied at the time of sale, so history reads right even if the product is renamed or deleted.
    var productName: String
    var unitPrice: Double
    var quantity: Int
    /// What one unit cost the merchant, copied from the product when known. Enables profit.
    var unitCost: Double?
    var date: Date
    /// `unitPrice × quantity`.
    var total: Double
    var createdAt: Date

    init(id: String = UUID().uuidString, campaignId: String, productId: String?, productName: String,
         unitPrice: Double, quantity: Int, unitCost: Double? = nil, date: Date, createdAt: Date = .now) {
        self.id = id
        self.campaignId = campaignId
        self.productId = productId
        self.productName = productName
        self.unitPrice = max(0, unitPrice)
        self.quantity = max(1, quantity)
        self.unitCost = unitCost.map { max(0, $0) }
        self.date = date
        self.total = self.unitPrice * Double(self.quantity)
        self.createdAt = createdAt
    }

    /// Cost of the units sold, when the unit cost is known.
    var cost: Double? { unitCost.map { $0 * Double(quantity) } }
}

extension Sale {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        campaignId = try c.decode(String.self, forKey: .campaignId)
        productId = try c.decodeIfPresent(String.self, forKey: .productId)
        productName = try c.decode(String.self, forKey: .productName)
        unitPrice = try c.decode(Double.self, forKey: .unitPrice)
        quantity = try c.decode(Int.self, forKey: .quantity)
        unitCost = try c.decodeIfPresent(Double.self, forKey: .unitCost)
        date = try c.decode(Date.self, forKey: .date)
        total = try c.decodeIfPresent(Double.self, forKey: .total) ?? unitPrice * Double(quantity)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? date
    }
}
