import Foundation

/// Everything the app reads and writes for one business (`users/{uid}`).
///
/// One-shot reads and writes only: no real-time listeners. Screens load on appear and on
/// pull-to-refresh. The Realtime Database implementation is offline-first: writes land in the
/// local cache immediately and sync when the network returns.
protocol MerchantStore {
    func loadProfile() async throws -> BusinessProfile?
    func createBusiness(profile: BusinessProfile, products: [Product]) async throws
    func saveProfile(_ profile: BusinessProfile) async throws

    func products() async throws -> [Product]
    func saveProduct(_ product: Product) async throws
    func deleteProduct(id: String) async throws

    func sales(from start: Date, to end: Date) async throws -> [Sale]
    func sales(forCustomer customerId: String) async throws -> [Sale]
    /// Saves the sale and atomically bumps the linked customer's counters.
    func recordSale(_ sale: Sale, customerLastVisit: Date?) async throws
    func deleteSale(_ sale: Sale) async throws

    func expenses(from start: Date, to end: Date) async throws -> [Expense]
    func saveExpense(_ expense: Expense) async throws
    func deleteExpense(id: String) async throws

    func customers() async throws -> [Customer]
    func createCustomer(_ customer: Customer) async throws
    /// Updates name/phone/note/birthday only; never the visit counters.
    func updateCustomerDetails(_ customer: Customer) async throws
    func deleteCustomer(id: String) async throws

    func campaigns() async throws -> [Campaign]
    func saveCampaign(_ campaign: Campaign) async throws
    func deleteCampaign(id: String) async throws

    /// Saves this iPhone's session details (`users/{uid}/session`).
    func saveSession(_ session: SessionInfo) async throws

    /// Permanently deletes everything stored for this business (needs a connection).
    func deleteEverything() async throws
}

enum MerchantError: LocalizedError, Equatable {
    case offline
    case notAllowed
    case signInUnavailable
    case invalid(String)
    case unknown(String)

    var errorDescription: String? {
        switch self {
        case .offline:
            "You're offline. Connect to the internet and try again."
        case .notAllowed:
            "The server didn't accept this change. Please try again in a moment." + Self.hint(
                "Debug: deploy firebase/database.rules.json (cd firebase && npm run deploy).")
        case .signInUnavailable:
            "We couldn't set up your account just now. Please try again in a moment." + Self.hint(
                "Debug: turn on Anonymous in Firebase console → Authentication → Sign-in method.")
        case .invalid(let message), .unknown(let message):
            message
        }
    }

    /// Setup hints for developers, shown in Debug builds only.
    private static func hint(_ text: String) -> String {
        #if DEBUG
        "\n\n" + text
        #else
        ""
        #endif
    }
}

extension Error {
    var userMessage: String {
        (self as? LocalizedError)?.errorDescription ?? localizedDescription
    }
}
