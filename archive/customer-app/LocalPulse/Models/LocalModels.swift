import Foundation
import SwiftData

// On-device records. Everything personal about the customer lives here, on their
// iPhone, rather than in a server-side account. Nothing syncs to iCloud.

@Model
final class FavoriteBusiness {
    @Attribute(.unique) var businessId: String
    var name: String
    var category: String
    var accentColor: String
    var addedAt: Date

    init(business: Business, addedAt: Date = .now) {
        businessId = business.id
        name = business.name
        category = business.category.rawValue
        accentColor = business.accentColor
        self.addedAt = addedAt
    }
}

@Model
final class LocalOrder {
    @Attribute(.unique) var orderId: String
    var businessId: String
    var businessName: String
    var accentColor: String
    var itemsSummary: String
    var total: Double
    var currency: String
    var fulfilmentRaw: String
    var tableNumber: String?
    var statusRaw: String
    var etaMinutes: Int?
    var createdAt: Date
    var lastCheckedAt: Date?
    var stampAwarded: Bool

    init(draft: OrderDraft, accentColor: String, createdAt: Date = .now) {
        orderId = draft.orderId
        businessId = draft.businessId
        businessName = draft.businessName
        self.accentColor = accentColor
        itemsSummary = draft.itemsSummary
        total = draft.total
        currency = draft.currency
        fulfilmentRaw = draft.fulfilment.rawValue
        tableNumber = draft.tableNumber
        statusRaw = OrderStatus.placed.rawValue
        etaMinutes = nil
        self.createdAt = createdAt
        lastCheckedAt = nil
        stampAwarded = false
    }

    var status: OrderStatus {
        get { OrderStatus(raw: statusRaw) }
        set { statusRaw = newValue.rawValue }
    }

    /// Short reference the customer can read out at the counter.
    var reference: String { String(orderId.prefix(6)) }
}

@Model
final class LocalBooking {
    @Attribute(.unique) var bookingId: String
    var businessId: String
    var businessName: String
    var businessAddress: String
    var accentColor: String
    var serviceName: String
    var durationMinutes: Int
    var startDate: Date
    var statusRaw: String
    var createdAt: Date
    var lastCheckedAt: Date?
    var stampAwarded: Bool

    init(draft: BookingDraft, address: String, accentColor: String, createdAt: Date = .now) {
        bookingId = draft.bookingId
        businessId = draft.businessId
        businessName = draft.businessName
        businessAddress = address
        self.accentColor = accentColor
        serviceName = draft.service.name
        durationMinutes = draft.service.durationMinutes
        startDate = draft.slot.start
        statusRaw = BookingStatus.booked.rawValue
        self.createdAt = createdAt
        lastCheckedAt = nil
        stampAwarded = false
    }

    var status: BookingStatus {
        get { BookingStatus(raw: statusRaw) }
        set { statusRaw = newValue.rawValue }
    }

    var endDate: Date { startDate.addingTimeInterval(TimeInterval(durationMinutes * 60)) }
    var reference: String { String(bookingId.prefix(6)) }
}

@Model
final class ClaimedVoucher {
    @Attribute(.unique) var claimId: String
    var code: String
    var offerId: String
    var businessId: String
    var businessName: String
    var accentColor: String
    var title: String
    var claimedAt: Date
    var expiresAt: Date
    var isUsed: Bool

    init(receipt: VoucherReceipt, offer: FlashOffer, business: Business, claimedAt: Date = .now) {
        claimId = receipt.claimId
        code = receipt.code
        offerId = offer.id
        businessId = business.id
        businessName = business.name
        accentColor = business.accentColor
        title = offer.title
        self.claimedAt = claimedAt
        expiresAt = offer.expiresAt
        isUsed = false
    }

    func isActive(at date: Date = .now) -> Bool { !isUsed && expiresAt > date }

    /// Encoded in the voucher QR. Staff can look up `offerClaims/{claimId}` in the console.
    var qrPayload: String { "localpulse:voucher/\(claimId)?code=\(code)" }
}

@Model
final class LoyaltyCard {
    @Attribute(.unique) var businessId: String
    var businessName: String
    var accentColor: String
    var stamps: Int
    var requiredStamps: Int
    var reward: String
    /// References ("Order #A1B2C3") of the completed visits that earned the current stamps.
    var earnedFrom: [String]
    var rewardsRedeemed: Int
    var updatedAt: Date

    init(business: Business, program: LoyaltyProgram) {
        businessId = business.id
        businessName = business.name
        accentColor = business.accentColor
        stamps = 0
        requiredStamps = max(1, program.requiredStamps)
        reward = program.reward
        earnedFrom = []
        rewardsRedeemed = 0
        updatedAt = .now
    }

    var isRewardReady: Bool { stamps >= requiredStamps }
}

enum LocalStore {
    static let models: [any PersistentModel.Type] = [
        FavoriteBusiness.self, LocalOrder.self, LocalBooking.self, ClaimedVoucher.self, LoyaltyCard.self,
    ]

    static let container: ModelContainer = makeContainer(inMemory: false)

    static func makeContainer(inMemory: Bool) -> ModelContainer {
        let schema = Schema(models)
        // `.none`: never sync personal records to iCloud.
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        do {
            return try ModelContainer(for: schema, configurations: configuration)
        } catch {
            fatalError("Could not open the local store: \(error)")
        }
    }

    /// Removes every LocalPulse record from this device.
    @MainActor
    static func eraseAll(in context: ModelContext) throws {
        try context.delete(model: FavoriteBusiness.self)
        try context.delete(model: LocalOrder.self)
        try context.delete(model: LocalBooking.self)
        try context.delete(model: ClaimedVoucher.self)
        try context.delete(model: LoyaltyCard.self)
        try context.save()
    }
}
