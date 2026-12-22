import Foundation
import SwiftData

/// On-device loyalty cards.
///
/// With no customer accounts there is nowhere server-side to keep a stamp balance, so the
/// card lives on this iPhone. A stamp is earned only when the *business* marks an order or
/// appointment `completed` in Firestore — a status clients are not allowed to write.
@MainActor
enum LoyaltyLedger {
    static func card(for businessId: String, in context: ModelContext) -> LoyaltyCard? {
        let descriptor = FetchDescriptor<LoyaltyCard>(predicate: #Predicate { $0.businessId == businessId })
        return try? context.fetch(descriptor).first
    }

    /// Creates (or refreshes) the card when a customer first orders or books.
    @discardableResult
    static func ensureCard(for business: Business, in context: ModelContext) -> LoyaltyCard? {
        guard business.modules.loyalty, let program = business.loyalty else { return nil }
        if let card = card(for: business.id, in: context) {
            card.businessName = business.name
            card.accentColor = business.accentColor
            card.requiredStamps = max(1, program.requiredStamps)
            card.reward = program.reward
            return card
        }
        let card = LoyaltyCard(business: business, program: program)
        context.insert(card)
        return card
    }

    static func awardStampIfEarned(for order: LocalOrder, in context: ModelContext) {
        guard order.status == .completed, !order.stampAwarded else { return }
        order.stampAwarded = true
        addStamp(businessId: order.businessId, reference: "Order #\(order.reference)", in: context)
    }

    static func awardStampIfEarned(for booking: LocalBooking, in context: ModelContext) {
        guard booking.status == .completed, !booking.stampAwarded else { return }
        booking.stampAwarded = true
        addStamp(businessId: booking.businessId, reference: "Visit #\(booking.reference)", in: context)
    }

    /// Spends one reward's worth of stamps.
    static func redeemReward(on card: LoyaltyCard) {
        guard card.isRewardReady else { return }
        card.stamps -= card.requiredStamps
        card.earnedFrom.removeFirst(min(card.requiredStamps, card.earnedFrom.count))
        card.rewardsRedeemed += 1
        card.updatedAt = .now
    }

    private static func addStamp(businessId: String, reference: String, in context: ModelContext) {
        guard let card = card(for: businessId, in: context) else { return }
        card.stamps += 1
        card.earnedFrom.append(reference)
        card.updatedAt = .now
    }
}

/// Pulls fresh order and booking statuses (no live listeners) and awards stamps.
@MainActor
enum ActivitySync {
    /// Returns `false` if any lookup failed (e.g. offline).
    @discardableResult
    static func refresh(
        orders: [LocalOrder],
        bookings: [LocalBooking],
        service: any LocalPulseService,
        context: ModelContext
    ) async -> Bool {
        var allSucceeded = true

        for order in orders where !order.status.isFinal {
            do {
                let remote = try await service.orderStatus(id: order.orderId)
                order.status = remote.status
                order.etaMinutes = remote.etaMinutes
                order.lastCheckedAt = .now
            } catch {
                allSucceeded = false
            }
            LoyaltyLedger.awardStampIfEarned(for: order, in: context)
        }

        for booking in bookings where !booking.status.isFinal {
            do {
                let remote = try await service.bookingStatus(id: booking.bookingId)
                booking.status = remote.status
                booking.lastCheckedAt = .now
            } catch {
                allSucceeded = false
            }
            LoyaltyLedger.awardStampIfEarned(for: booking, in: context)
        }

        try? context.save()
        return allSucceeded
    }
}
