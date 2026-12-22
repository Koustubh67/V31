import Foundation

/// Everything the app reads from or writes to the backend.
///
/// There are no real-time listeners: every call is a one-shot fetch or a
/// transactional write, and screens refresh on appear and on pull-to-refresh.
protocol LocalPulseService {
    // Public catalogue (read-only)
    func businesses() async throws -> [Business]
    func business(id: String) async throws -> Business?
    func menu(for businessId: String) async throws -> [MenuItem]
    func offers(for businessId: String) async throws -> [FlashOffer]
    /// Unexpired flash offers across all businesses.
    func liveOffers() async throws -> [FlashOffer]
    /// "HHmm" keys of slots already taken on `dateKey` ("yyyy-MM-dd"). Contains no personal data.
    func bookedTimes(businessId: String, dateKey: String) async throws -> Set<String>

    // Customer actions (write-only personal data)
    func placeOrder(_ draft: OrderDraft) async throws
    func orderStatus(id: String) async throws -> RemoteOrderStatus
    func book(_ draft: BookingDraft) async throws
    func bookingStatus(id: String) async throws -> RemoteBookingStatus
    func claim(_ offer: FlashOffer) async throws -> VoucherReceipt
}

enum LocalPulseError: LocalizedError, Equatable {
    case slotTaken
    case offerSoldOut
    case offerExpired
    case itemsUnavailable([String])
    case notFound
    case notAllowed
    case offline
    case invalidInput(String)
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .slotTaken:
            "Someone just booked that time. Please pick another slot."
        case .offerSoldOut:
            "This offer has been fully claimed."
        case .offerExpired:
            "This offer has ended."
        case .itemsUnavailable(let names):
            "Just sold out: \(names.joined(separator: ", ")). We've removed them from your cart."
        case .notFound:
            "We couldn't find that. It may have been removed."
        case .notAllowed:
            "That request wasn't accepted. Please refresh and try again."
        case .offline:
            "You appear to be offline. Check your connection and try again."
        case .invalidInput(let message):
            message
        case .unknown(let message):
            message
        }
    }

    // Transaction blocks report failures through NSError; these codes round-trip them.
    static let domain = "LocalPulse"

    var nsError: NSError {
        let code: Int = switch self {
        case .slotTaken: 1
        case .offerSoldOut: 2
        case .offerExpired: 3
        default: 99
        }
        return NSError(domain: Self.domain, code: code, userInfo: [NSLocalizedDescriptionKey: errorDescription ?? ""])
    }

    init?(nsError: NSError) {
        guard nsError.domain == Self.domain else { return nil }
        switch nsError.code {
        case 1: self = .slotTaken
        case 2: self = .offerSoldOut
        case 3: self = .offerExpired
        default: self = .unknown(nsError.localizedDescription)
        }
    }
}

extension Error {
    /// A message suitable for showing to the customer.
    var customerMessage: String {
        (self as? LocalizedError)?.errorDescription ?? localizedDescription
    }
}
