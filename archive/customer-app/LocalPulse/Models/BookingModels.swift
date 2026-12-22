import Foundation

enum BookingStatus: String, CaseIterable {
    case booked, confirmed, completed, cancelled
    case noShow = "no-show"
    case unknown

    init(raw: String?) {
        self = raw.flatMap(BookingStatus.init(rawValue:)) ?? .unknown
    }

    var title: String {
        switch self {
        case .booked: "Booked"
        case .confirmed: "Confirmed"
        case .completed: "Completed"
        case .cancelled: "Cancelled"
        case .noShow: "Missed"
        case .unknown: "Status unavailable"
        }
    }

    var isFinal: Bool { self == .completed || self == .cancelled || self == .noShow }
}

/// A bookable time slot in the business's time zone.
struct TimeSlot: Identifiable, Hashable {
    /// "yyyy-MM-dd"
    let dateKey: String
    /// "HHmm"
    let timeKey: String
    let start: Date

    var id: String { "\(dateKey)_\(timeKey)" }

    /// Public lock document ID: `slots/{businessId}_{yyyy-MM-dd}_{HHmm}`.
    /// Creating it is atomic, so two customers can never book the same slot.
    func slotId(businessId: String) -> String { "\(businessId)_\(dateKey)_\(timeKey)" }
}

struct BookingDraft {
    /// Random v4 UUID; see `OrderDraft.orderId`.
    let bookingId: String
    let businessId: String
    let businessName: String
    let service: BookableService
    let slot: TimeSlot
    let customerName: String
    let customerPhone: String

    var slotId: String { slot.slotId(businessId: businessId) }
}

struct RemoteBookingStatus: Hashable {
    let status: BookingStatus
}
