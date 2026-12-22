import Foundation
import FirebaseCore
import FirebaseAppCheck

/// Configures Firebase with App Check and nothing else.
///
/// Security model (there is no user login):
/// - App Check (App Attest on device) proves requests come from the genuine LocalPulse app.
///   Turn on App Check *enforcement* for Cloud Firestore in the Firebase console.
/// - Firestore security rules (`firebase/firestore.rules`) make customer data write-only:
///   no client can list or read other people's orders, bookings or voucher claims.
/// - No Analytics, Crashlytics, Messaging or Auth SDKs are linked.
enum FirebaseBootstrap {
    /// Returns `false` when no `GoogleService-Info.plist` is bundled.
    static func configureIfAvailable() -> Bool {
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            return false
        }
        AppCheck.setAppCheckProviderFactory(LocalPulseAppCheckProviderFactory())
        FirebaseApp.configure()
        return true
    }
}

final class LocalPulseAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        #if DEBUG || targetEnvironment(simulator)
        // Prints a debug token to the Xcode console on first launch.
        // Register it under App Check > Apps > Manage debug tokens. Never ship debug tokens.
        return AppCheckDebugProvider(app: app)
        #else
        return AppAttestProvider(app: app)
        #endif
    }
}
