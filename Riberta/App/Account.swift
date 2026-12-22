import UIKit
import FirebaseAuth

/// The merchant's account: a Firebase **anonymous** sign-in. There's no email, password or
/// phone number. The first time a business is created the app signs in anonymously, and
/// Firebase keeps that session in the iPhone's Keychain, so the app opens straight into the
/// business on every launch after that.
///
/// The database rules only let a signed-in user read and write `users/{their uid}`, so no one
/// can see another business's data.
enum Account {
    /// The signed-in user's ID, or nil if this iPhone hasn't created a business yet.
    @MainActor
    static var currentUserId: String? { Auth.auth().currentUser?.uid }

    /// When this anonymous account was created.
    @MainActor
    static var createdAt: Date? { Auth.auth().currentUser?.metadata.creationDate }

    /// Returns the current user, signing in anonymously first if needed (needs a connection).
    @MainActor
    static func signInAnonymously() async throws -> String {
        if let user = Auth.auth().currentUser { return user.uid }
        do {
            return try await Auth.auth().signInAnonymously().user.uid
        } catch {
            throw map(error)
        }
    }

    /// A short-lived Firebase ID token for the signed-in user, refreshed by Firebase when needed.
    /// The AI ideas server only answers requests that carry one.
    @MainActor
    static func idToken() async throws -> String? {
        guard let user = Auth.auth().currentUser else { return nil }
        return try await user.getIDToken()
    }

    /// Ends the session on this iPhone (used by tests; the app itself never signs out, because an
    /// anonymous account can't be signed back into).
    @MainActor
    static func signOut() {
        try? Auth.auth().signOut()
    }

    /// Signs out and deletes the anonymous account, after its business has been deleted.
    @MainActor
    static func deleteAndSignOut() async {
        if let user = Auth.auth().currentUser {
            try? await user.delete()
        }
        try? Auth.auth().signOut()
    }

    private static func map(_ error: Error) -> Error {
        let nsError = error as NSError
        guard nsError.domain == AuthErrors.domain, let code = AuthErrorCode(rawValue: nsError.code) else { return error }
        switch code {
        case .networkError, .webNetworkRequestFailed:
            return MerchantError.offline
        case .operationNotAllowed, .adminRestrictedOperation:
            return MerchantError.signInUnavailable
        default:
            return error
        }
    }
}

/// `users/{uid}/session`. A small record of this iPhone's session, updated when the app opens.
/// It's private to the merchant like everything else under their account.
struct SessionInfo: Codable, Hashable {
    /// When the anonymous account was created (first sign-in on this iPhone).
    var signedInAt: Date
    /// The last time the app was opened.
    var lastOpenedAt: Date
    var appVersion: String
    var osVersion: String
    var device: String

    @MainActor
    static func current(signedInAt: Date?, now: Date = .now) -> SessionInfo {
        SessionInfo(
            signedInAt: signedInAt ?? now,
            lastOpenedAt: now,
            appVersion: String(AppConfig.appVersion.prefix(40)),
            osVersion: String("\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)".prefix(40)),
            device: String(UIDevice.current.model.prefix(60))
        )
    }
}
