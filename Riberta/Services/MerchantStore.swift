import Foundation

/// Everything the app reads and writes for one business (`users/{uid}`).
///
/// One-shot reads and writes only: no real-time listeners. The Realtime Database implementation
/// is offline-first: writes land in the local cache immediately and sync when the network returns.
protocol MerchantStore {
    func loadProfile() async throws -> BusinessProfile?
    func createBusiness(profile: BusinessProfile) async throws
    func saveProfile(_ profile: BusinessProfile) async throws

    func designs() async throws -> [Design]
    /// Adds a design, or replaces it when one with the same ID exists.
    func saveDesign(_ design: Design) async throws
    func deleteDesign(id: String) async throws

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

/// Keeps everything in memory: Debug builds without Firebase, sample data, and tests.
final class DemoMerchantStore: MerchantStore {
    private var profile: BusinessProfile?
    private var stored: [String: Design] = [:]

    init(profile: BusinessProfile? = nil, designs: [Design] = []) {
        self.profile = profile
        for design in designs { stored[design.id] = design }
    }

    func loadProfile() async throws -> BusinessProfile? { profile }
    func createBusiness(profile: BusinessProfile) async throws { self.profile = profile }
    func saveProfile(_ profile: BusinessProfile) async throws { self.profile = profile }

    func designs() async throws -> [Design] {
        stored.values.sorted { $0.updatedAt > $1.updatedAt }
    }

    func saveDesign(_ design: Design) async throws { stored[design.id] = design }
    func deleteDesign(id: String) async throws { stored[id] = nil }
    func saveSession(_ session: SessionInfo) async throws {}

    func deleteEverything() async throws {
        profile = nil
        stored = [:]
    }
}
