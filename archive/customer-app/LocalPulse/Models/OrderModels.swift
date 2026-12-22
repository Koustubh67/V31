import Foundation

enum OrderStatus: String, CaseIterable {
    case placed, accepted, preparing, ready, completed, cancelled, unknown

    init(raw: String?) {
        self = raw.flatMap(OrderStatus.init(rawValue:)) ?? .unknown
    }

    var title: String {
        switch self {
        case .placed: "Order placed"
        case .accepted: "Accepted"
        case .preparing: "Being prepared"
        case .ready: "Ready for pickup"
        case .completed: "Completed"
        case .cancelled: "Cancelled"
        case .unknown: "Status unavailable"
        }
    }

    var symbol: String {
        switch self {
        case .placed: "paperplane.fill"
        case .accepted: "checkmark.circle.fill"
        case .preparing: "flame.fill"
        case .ready: "bell.fill"
        case .completed: "checkmark.seal.fill"
        case .cancelled: "xmark.octagon.fill"
        case .unknown: "questionmark.circle"
        }
    }

    /// No further status changes are expected; stop polling.
    var isFinal: Bool { self == .completed || self == .cancelled }

    /// Steps shown in the order progress tracker.
    static let progressSteps: [OrderStatus] = [.placed, .preparing, .ready, .completed]

    var progressIndex: Int {
        switch self {
        case .placed, .unknown: 0
        case .accepted, .preparing: 1
        case .ready: 2
        case .completed: 3
        case .cancelled: 0
        }
    }
}

enum Fulfilment: String, CaseIterable, Identifiable {
    case pickup, table

    var id: String { rawValue }
    var title: String { self == .pickup ? "Pickup" : "Table" }
}

struct SelectedOption: Hashable {
    let groupName: String
    let optionId: String
    let optionName: String
    let priceDelta: Double
}

struct CartLine: Identifiable, Hashable {
    let id: UUID
    var item: MenuItem
    var options: [SelectedOption]
    var quantity: Int

    init(id: UUID = UUID(), item: MenuItem, options: [SelectedOption], quantity: Int) {
        self.id = id
        self.item = item
        self.options = options
        self.quantity = quantity
    }

    var unitPrice: Double { item.price + options.reduce(0) { $0 + $1.priceDelta } }
    var lineTotal: Double { unitPrice * Double(quantity) }
    var optionsSummary: String { options.map(\.optionName).joined(separator: ", ") }

    /// Two lines are the same product when the item and chosen options match.
    func matches(item other: MenuItem, options otherOptions: [SelectedOption]) -> Bool {
        item.id == other.id && Set(options.map(\.optionId)) == Set(otherOptions.map(\.optionId))
    }
}

struct OrderDraft {
    /// Random v4 UUID. Acts as an unguessable bearer reference: Firestore rules allow
    /// `get` by exact ID but never `list`, so only this device can look the order up.
    let orderId: String
    let businessId: String
    let businessName: String
    let currency: String
    let lines: [CartLine]
    let customerName: String
    let fulfilment: Fulfilment
    let tableNumber: String?
    let note: String?

    var total: Double { lines.reduce(0) { $0 + $1.lineTotal } }
    var itemsSummary: String {
        lines.map { "\($0.quantity)× \($0.item.name)" }.joined(separator: ", ")
    }
}

struct RemoteOrderStatus: Hashable {
    let status: OrderStatus
    let etaMinutes: Int?
}

/// Personal data (names, phone numbers) written to Firestore carries an `expireAt`
/// timestamp. Enable a Firestore TTL policy on `expireAt` for `orders` and `bookings`
/// so it is deleted automatically.
enum DataRetention {
    static let personalDataDays = 30
    static var personalDataLifetime: TimeInterval { TimeInterval(personalDataDays * 24 * 60 * 60) }
}
