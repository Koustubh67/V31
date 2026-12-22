import Foundation
import FirebaseFirestore

/// Cloud Firestore implementation of `LocalPulseService`.
///
/// - Reads are one-shot `getDocuments` / `getDocument` calls (no snapshot listeners).
/// - All customer writes go through transactions. A transaction needs the server, so
///   an order can never sit in the offline queue and reach the business hours later.
/// - Orders, bookings and voucher claims use random UUID document IDs. Security rules
///   allow `get` by exact ID only (never `list`), so customer data cannot be enumerated.
final class FirestoreService: LocalPulseService {
    private let db: Firestore
    private let decoder = Firestore.Decoder()

    private enum Collection {
        static let businesses = "businesses"
        static let menuItems = "menuItems"
        static let flashOffers = "flashOffers"
        static let orders = "orders"
        static let bookings = "bookings"
        static let slots = "slots"
        static let offerClaims = "offerClaims"
    }

    init(db: Firestore = Firestore.firestore()) {
        self.db = db
    }

    // MARK: - Public catalogue

    func businesses() async throws -> [Business] {
        try await mapped {
            // The `isActive` filter is required by the security rules for list queries.
            let snapshot = try await db.collection(Collection.businesses)
                .whereField("isActive", isEqualTo: true)
                .getDocuments()
            return snapshot.documents
                .compactMap { try? decode(Business.self, from: $0) }
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        }
    }

    func business(id: String) async throws -> Business? {
        guard DeepLink.isValidIdentifier(id) else { return nil }
        do {
            let document = try await db.collection(Collection.businesses).document(id).getDocument()
            guard document.exists else { return nil }
            return try decode(Business.self, from: document)
        } catch let error as NSError where Self.isPermissionDenied(error) {
            // Rules deny reads of inactive or missing businesses.
            return nil
        } catch {
            throw Self.map(error)
        }
    }

    func menu(for businessId: String) async throws -> [MenuItem] {
        try await mapped {
            let snapshot = try await db.collection(Collection.businesses).document(businessId)
                .collection(Collection.menuItems)
                .getDocuments(source: .default)
            return snapshot.documents
                .compactMap { try? decode(MenuItem.self, from: $0) }
                .sorted { ($0.sortOrder, $0.name) < ($1.sortOrder, $1.name) }
        }
    }

    func offers(for businessId: String) async throws -> [FlashOffer] {
        try await mapped {
            let snapshot = try await db.collection(Collection.businesses).document(businessId)
                .collection(Collection.flashOffers)
                .whereField("expiresAt", isGreaterThan: Timestamp(date: Date()))
                .getDocuments(source: .server)
            return snapshot.documents
                .compactMap { try? decode(FlashOffer.self, from: $0, extra: ["businessId": businessId]) }
                .sorted { $0.expiresAt < $1.expiresAt }
        }
    }

    func liveOffers() async throws -> [FlashOffer] {
        try await mapped {
            let snapshot = try await db.collectionGroup(Collection.flashOffers)
                .whereField("expiresAt", isGreaterThan: Timestamp(date: Date()))
                .getDocuments()
            return snapshot.documents.compactMap { document -> FlashOffer? in
                guard let businessId = document.reference.parent.parent?.documentID else { return nil }
                return try? decode(FlashOffer.self, from: document, extra: ["businessId": businessId])
            }
            .sorted { $0.expiresAt < $1.expiresAt }
        }
    }

    func bookedTimes(businessId: String, dateKey: String) async throws -> Set<String> {
        try await mapped {
            let snapshot = try await db.collection(Collection.slots)
                .whereField("businessId", isEqualTo: businessId)
                .whereField("date", isEqualTo: dateKey)
                .getDocuments(source: .server)
            return Set(snapshot.documents.compactMap { $0.data()["time"] as? String })
        }
    }

    // MARK: - Orders

    func placeOrder(_ draft: OrderDraft) async throws {
        let orderRef = db.collection(Collection.orders).document(draft.orderId)
        var data: [String: Any] = [
            "businessId": draft.businessId,
            "items": draft.lines.map { line in
                [
                    "itemId": line.item.id,
                    "name": line.item.name,
                    "quantity": line.quantity,
                    "unitPrice": line.unitPrice,
                    "options": line.options.map(\.optionName),
                ] as [String: Any]
            },
            "total": draft.total,
            "currency": draft.currency,
            "customerName": draft.customerName,
            "fulfilment": draft.fulfilment.rawValue,
            "status": OrderStatus.placed.rawValue,
            "createdAt": FieldValue.serverTimestamp(),
            "expireAt": Timestamp(date: Date().addingTimeInterval(DataRetention.personalDataLifetime)),
        ]
        if let table = draft.tableNumber { data["tableNumber"] = table }
        if let note = draft.note { data["note"] = note }

        try await runTransaction { transaction in
            transaction.setData(data, forDocument: orderRef)
        }
    }

    func orderStatus(id: String) async throws -> RemoteOrderStatus {
        try await mapped {
            let document = try await db.collection(Collection.orders).document(id).getDocument(source: .server)
            guard let data = document.data() else { throw LocalPulseError.notFound }
            return RemoteOrderStatus(
                status: OrderStatus(raw: data["status"] as? String),
                etaMinutes: (data["etaMinutes"] as? NSNumber)?.intValue
            )
        }
    }

    // MARK: - Bookings

    func book(_ draft: BookingDraft) async throws {
        let slotRef = db.collection(Collection.slots).document(draft.slotId)
        let bookingRef = db.collection(Collection.bookings).document(draft.bookingId)

        // Public lock: no personal data, so anyone can see the slot is taken.
        let slotData: [String: Any] = [
            "businessId": draft.businessId,
            "date": draft.slot.dateKey,
            "time": draft.slot.timeKey,
            "createdAt": FieldValue.serverTimestamp(),
        ]
        // Private details: write-only for clients, readable by exact ID only.
        let bookingData: [String: Any] = [
            "businessId": draft.businessId,
            "slotId": draft.slotId,
            "date": draft.slot.dateKey,
            "time": draft.slot.timeKey,
            "serviceId": draft.service.id,
            "serviceName": draft.service.name,
            "customerName": draft.customerName,
            "customerPhone": draft.customerPhone,
            "status": BookingStatus.booked.rawValue,
            "createdAt": FieldValue.serverTimestamp(),
            "expireAt": Timestamp(date: draft.slot.start.addingTimeInterval(DataRetention.personalDataLifetime)),
        ]

        try await runTransaction { transaction in
            let existing = try transaction.getDocument(slotRef)
            if existing.exists { throw LocalPulseError.slotTaken }
            transaction.setData(slotData, forDocument: slotRef)
            transaction.setData(bookingData, forDocument: bookingRef)
        }
    }

    func bookingStatus(id: String) async throws -> RemoteBookingStatus {
        try await mapped {
            let document = try await db.collection(Collection.bookings).document(id).getDocument(source: .server)
            guard let data = document.data() else { throw LocalPulseError.notFound }
            return RemoteBookingStatus(status: BookingStatus(raw: data["status"] as? String))
        }
    }

    // MARK: - Flash offers

    func claim(_ offer: FlashOffer) async throws -> VoucherReceipt {
        let offerRef = db.collection(Collection.businesses).document(offer.businessId)
            .collection(Collection.flashOffers).document(offer.id)
        let receipt = VoucherReceipt(claimId: UUID().uuidString, code: VoucherCode.make())
        let claimRef = db.collection(Collection.offerClaims).document(receipt.claimId)

        try await runTransaction { transaction in
            let snapshot = try transaction.getDocument(offerRef)
            guard let data = snapshot.data() else { throw LocalPulseError.notFound }
            let remaining = (data["remainingCount"] as? NSNumber)?.intValue ?? 0
            let expiresAt = (data["expiresAt"] as? Timestamp)?.dateValue() ?? .distantPast
            guard expiresAt > Date() else { throw LocalPulseError.offerExpired }
            guard remaining > 0 else { throw LocalPulseError.offerSoldOut }

            // The rules require both writes together: the counter only drops by one
            // when a matching claim record is created in the same transaction.
            transaction.updateData(
                ["remainingCount": remaining - 1, "lastClaimId": receipt.claimId],
                forDocument: offerRef
            )
            transaction.setData([
                "businessId": offer.businessId,
                "offerId": offer.id,
                "code": receipt.code,
                "createdAt": FieldValue.serverTimestamp(),
            ], forDocument: claimRef)
        }
        return receipt
    }

    // MARK: - Helpers

    private func decode<T: Decodable>(_ type: T.Type, from document: DocumentSnapshot, extra: [String: Any] = [:]) throws -> T {
        guard var data = document.data() else { throw LocalPulseError.notFound }
        data["id"] = document.documentID
        for (key, value) in extra { data[key] = value }
        do {
            return try decoder.decode(T.self, from: data)
        } catch {
            #if DEBUG
            print("⚠️ Skipping malformed \(T.self) \(document.reference.path): \(error)")
            #endif
            throw error
        }
    }

    /// Runs a read-write transaction. Throwing inside `body` aborts it; `LocalPulseError`s
    /// thrown there come back out unchanged.
    private func runTransaction(_ body: @escaping (Transaction) throws -> Void) async throws {
        do {
            _ = try await db.runTransaction { transaction, errorPointer in
                do {
                    try body(transaction)
                } catch let error as LocalPulseError {
                    errorPointer?.pointee = error.nsError
                } catch {
                    errorPointer?.pointee = error as NSError
                }
                return nil
            }
        } catch {
            throw Self.map(error)
        }
    }

    private func mapped<T>(_ operation: () async throws -> T) async throws -> T {
        do {
            return try await operation()
        } catch {
            throw Self.map(error)
        }
    }

    private static func isPermissionDenied(_ error: NSError) -> Bool {
        error.domain == FirestoreErrorDomain && error.code == FirestoreErrorCode.permissionDenied.rawValue
    }

    private static func map(_ error: Error) -> Error {
        if error is LocalPulseError { return error }
        let nsError = error as NSError
        if let appError = LocalPulseError(nsError: nsError) { return appError }
        guard nsError.domain == FirestoreErrorDomain else { return error }
        switch FirestoreErrorCode.Code(rawValue: nsError.code) {
        case .permissionDenied, .failedPrecondition, .alreadyExists:
            return LocalPulseError.notAllowed
        case .notFound:
            return LocalPulseError.notFound
        case .unavailable, .deadlineExceeded:
            return LocalPulseError.offline
        default:
            return error
        }
    }
}
