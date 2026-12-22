import Foundation
import FirebaseDatabase

/// Firebase Realtime Database implementation of `MerchantStore`.
///
/// Everything lives under the signed-in (anonymous) user's ID:
///
///     users/{uid}/profile
///     users/{uid}/items/{id}       products and services the merchant added
///     users/{uid}/campaigns/{id}   campaigns and what was invested in them
///     users/{uid}/sales/{id}       sales recorded against a campaign
///     users/{uid}/session          this iPhone's session details
///
/// The rules only let the user with that uid read or write it. Reads are one-shot (`getData`);
/// no listeners are attached. Writes are offline-first: they apply locally at once and sync
/// when the network returns.
final class RealtimeMerchantStore: MerchantStore {
    private let root: DatabaseReference
    private let path: String
    private var workspace: DatabaseReference { root.child(path) }

    init(userId: String, database: Database = Database.database()) {
        root = database.reference()
        path = "users/\(userId)"
    }

    private func node(_ relativePath: String) -> DatabaseReference { workspace.child(relativePath) }
    private func absolute(_ relativePath: String) -> String { "\(path)/\(relativePath)" }

    // MARK: - Profile

    func loadProfile() async throws -> BusinessProfile? {
        let snapshot = try await read(node("profile"))
        guard snapshot.exists() else { return nil }
        return try DatabaseCoding.decode(BusinessProfile.self, from: snapshot.value)
    }

    func createBusiness(profile: BusinessProfile) async throws {
        let value = try DatabaseCoding.encode(profile)
        // This write must reach the server before we continue, so the merchant never starts
        // using a business that wasn't saved.
        try await confirmed { done in node("profile").setValue(value) { error, _ in done(error) } }
    }

    func saveProfile(_ profile: BusinessProfile) async throws {
        let value = try DatabaseCoding.encode(profile)
        try await send { done in node("profile").setValue(value) { error, _ in done(error) } }
    }

    // MARK: - Products and services

    func products() async throws -> [Product] {
        try await decodeChildren(of: node("items"), as: Product.self)
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func saveProduct(_ product: Product) async throws {
        let value = try DatabaseCoding.encode(product)
        try await send { done in node("items/\(product.id)").setValue(value) { error, _ in done(error) } }
    }

    func deleteProduct(id: String) async throws {
        try await send { done in node("items/\(id)").removeValue { error, _ in done(error) } }
    }

    // MARK: - Campaigns

    func campaigns() async throws -> [Campaign] {
        try await decodeChildren(of: node("campaigns"), as: Campaign.self)
            .sorted { $0.startDate > $1.startDate }
    }

    func saveCampaign(_ campaign: Campaign) async throws {
        let value = try DatabaseCoding.encode(campaign)
        try await send { done in node("campaigns/\(campaign.id)").setValue(value) { error, _ in done(error) } }
    }

    func deleteCampaign(id: String) async throws {
        // Find its sales on the server, then remove them and the campaign in one atomic update.
        let query = node("sales").queryOrdered(byChild: "campaignId").queryEqual(toValue: id)
        let snapshot = try await read(query)
        var values: [String: Any] = [absolute("campaigns/\(id)"): NSNull()]
        for case let child as DataSnapshot in snapshot.children {
            values[absolute("sales/\(child.key)")] = NSNull()
        }
        try await send { done in root.updateChildValues(values) { error, _ in done(error) } }
    }

    // MARK: - Sales

    func sales() async throws -> [Sale] {
        try await decodeChildren(of: node("sales"), as: Sale.self).sorted { $0.date > $1.date }
    }

    func saveSale(_ sale: Sale) async throws {
        let value = try DatabaseCoding.encode(sale)
        try await send { done in node("sales/\(sale.id)").setValue(value) { error, _ in done(error) } }
    }

    func deleteSale(id: String) async throws {
        try await send { done in node("sales/\(id)").removeValue { error, _ in done(error) } }
    }

    // MARK: - Session

    func saveSession(_ session: SessionInfo) async throws {
        let value = try DatabaseCoding.encode(session)
        try await send { done in node("session").setValue(value) { error, _ in done(error) } }
    }

    // MARK: - Delete everything

    func deleteEverything() async throws {
        try await confirmed { done in workspace.removeValue { error, _ in done(error) } }
    }

    // MARK: - Helpers

    private func read(_ query: DatabaseQuery) async throws -> DataSnapshot {
        do {
            return try await query.getData()
        } catch {
            throw Self.map(error)
        }
    }

    private func decodeChildren<T: Decodable>(of query: DatabaseQuery, as type: T.Type) async throws -> [T] {
        decodeChildren(of: try await read(query), as: type)
    }

    private func decodeChildren<T: Decodable>(of snapshot: DataSnapshot, as type: T.Type) -> [T] {
        snapshot.children.compactMap { child in
            guard let child = child as? DataSnapshot else { return nil }
            do {
                return try DatabaseCoding.decode(T.self, from: child.value)
            } catch {
                #if DEBUG
                print("⚠️ Skipping unreadable \(T.self) at \(child.ref.url): \(error)")
                #endif
                return nil
            }
        }
    }

    /// Sends a write and waits briefly for the server to confirm it. Offline, the write stays
    /// queued in the local cache and syncs later, so we stop waiting after a short grace period
    /// instead of hanging the UI.
    private func send(_ write: (@escaping (Error?) -> Void) -> Void) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let gate = ResumeOnce(continuation)
            write { error in gate.resume(with: error.map(Self.map)) }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { gate.resume(with: nil) }
        }
    }

    /// For writes that must reach the server (creating or deleting a business). If there's no
    /// connection in time, the queued write is dropped and the merchant is told they're offline.
    private func confirmed(timeout: TimeInterval = 20, _ write: (@escaping (Error?) -> Void) -> Void) async throws {
        let database = root.database
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            let gate = ResumeOnce(continuation)
            write { error in gate.resume(with: error.map(Self.map)) }
            DispatchQueue.main.asyncAfter(deadline: .now() + timeout) {
                if gate.resume(with: MerchantError.offline) {
                    database.purgeOutstandingWrites()
                }
            }
        }
    }

    private static func map(_ error: Error) -> Error {
        let nsError = error as NSError
        // A refused `getData()` is reported as "client offline …", with the server's actual
        // answer (e.g. "Permission denied") in the failure reason. Check that first.
        let reason = nsError.userInfo[NSLocalizedFailureReasonErrorKey] as? String ?? ""
        if reason.localizedCaseInsensitiveContains("permission") {
            return MerchantError.notAllowed
        }
        if nsError.localizedDescription.localizedCaseInsensitiveContains("offline") {
            return MerchantError.offline
        }
        guard nsError.domain == "com.firebase" else { return error }
        switch nsError.code {
        case 1: return MerchantError.notAllowed     // permission_denied
        case 2: return MerchantError.offline        // unavailable
        default: return error
        }
    }
}

/// Resumes a continuation exactly once, whichever callback fires first.
private final class ResumeOnce: @unchecked Sendable {
    private var continuation: CheckedContinuation<Void, Error>?
    private let lock = NSLock()

    init(_ continuation: CheckedContinuation<Void, Error>) {
        self.continuation = continuation
    }

    /// Returns true if this call was the one that resumed it.
    @discardableResult
    func resume(with error: Error?) -> Bool {
        lock.lock()
        let pending = continuation
        continuation = nil
        lock.unlock()
        guard let pending else { return false }
        if let error {
            pending.resume(throwing: error)
        } else {
            pending.resume()
        }
        return true
    }
}
