import Foundation

/// A time-limited "Flash Drop" with a limited number of claims.
///
/// Firestore: `businesses/{businessId}/flashOffers/{offerId}`
struct FlashOffer: Identifiable, Hashable, Codable {
    var id: String
    var businessId: String
    var title: String
    var details: String
    var expiresAt: Date
    var remainingCount: Int
    var totalCount: Int?

    func isExpired(at date: Date = .now) -> Bool { expiresAt <= date }
    var isSoldOut: Bool { remainingCount <= 0 }
    func isClaimable(at date: Date = .now) -> Bool { !isExpired(at: date) && !isSoldOut }
}

extension FlashOffer {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        businessId = try c.decode(String.self, forKey: .businessId)
        title = try c.decode(String.self, forKey: .title)
        details = try c.decodeIfPresent(String.self, forKey: .details) ?? ""
        expiresAt = try c.decode(Date.self, forKey: .expiresAt)
        remainingCount = try c.decodeIfPresent(Int.self, forKey: .remainingCount) ?? 0
        totalCount = try c.decodeIfPresent(Int.self, forKey: .totalCount)
    }
}

/// Returned after a successful claim. The code is shown at the counter;
/// the claim record in Firestore is unreadable by any client.
struct VoucherReceipt: Hashable {
    let claimId: String
    let code: String
}

enum VoucherCode {
    /// Unambiguous characters only (no 0/O, 1/I/L).
    private static let alphabet = Array("ABCDEFGHJKMNPQRSTUVWXYZ23456789")

    static func make(length: Int = 6) -> String {
        var generator = SystemRandomNumberGenerator()
        return String((0..<length).map { _ in alphabet.randomElement(using: &generator)! })
    }
}
