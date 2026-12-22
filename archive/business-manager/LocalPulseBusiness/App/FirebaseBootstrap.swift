import Foundation
import FirebaseCore
import FirebaseAppCheck
import FirebaseAuth
import FirebaseDatabase

/// Configures Firebase: anonymous Authentication, the Realtime Database and App Check.
///
/// Security model:
/// - The merchant signs in **anonymously** (no email, password or phone). Firebase keeps the
///   session in the Keychain, so it survives app restarts.
/// - All of a business's data lives under `users/{uid}`, and the rules only let the signed-in
///   user with that uid read or write it. No one can list, find or read another business.
/// - App Check (App Attest on device) can additionally prove requests come from the genuine
///   app. It's optional: turn on enforcement in the Firebase console once the app is registered.
/// - No Analytics, Crashlytics or Messaging SDKs are linked, and no listeners are attached:
///   every read is a one-shot `getData()`.
enum FirebaseBootstrap {
    /// Set when a business is deleted from this iPhone; the offline cache is wiped on next launch.
    private static let wipeCacheKey = "LPWipeDatabaseCache"

    /// Returns `false` when no `GoogleService-Info.plist` is bundled.
    static func configureIfAvailable() -> Bool {
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            return false
        }
        if UserDefaults.standard.bool(forKey: wipeCacheKey) {
            wipeCacheDirectory()
            UserDefaults.standard.removeObject(forKey: wipeCacheKey)
        }
        let emulator = databaseEmulator
        if emulator == nil {
            AppCheck.setAppCheckProviderFactory(LocalPulseAppCheckProviderFactory())
        }
        FirebaseApp.configure()
        if let auth = authEmulator {
            Auth.auth().useEmulator(withHost: auth.host, port: auth.port)
        }
        if let emulator {
            Database.database().useEmulator(withHost: emulator.host, port: emulator.port)
        } else {
            // Keeps queued writes (e.g. sales recorded with no signal) across app restarts.
            Database.database().isPersistenceEnabled = true
        }
        return true
    }

    /// Debug builds only: `LP_DATABASE_EMULATOR=127.0.0.1:9000` points the app at the local
    /// Realtime Database emulator (used by the integration tests). Release builds ignore it.
    static var databaseEmulator: (host: String, port: Int)? {
        emulatorAddress("LP_DATABASE_EMULATOR")
    }

    /// Debug builds only: `LP_AUTH_EMULATOR=127.0.0.1:9099` for the local Auth emulator.
    static var authEmulator: (host: String, port: Int)? {
        emulatorAddress("LP_AUTH_EMULATOR")
    }

    private static func emulatorAddress(_ variable: String) -> (host: String, port: Int)? {
        #if DEBUG
        guard let value = ProcessInfo.processInfo.environment[variable],
              let separator = value.lastIndex(of: ":"),
              let port = Int(value[value.index(after: separator)...]) else { return nil }
        return (String(value[..<separator]), port)
        #else
        return nil
        #endif
    }

    /// The database namespace (instance name) the app talks to, from GoogleService-Info.plist.
    static var databaseNamespace: String? {
        guard let url = FirebaseApp.app()?.options.databaseURL, let host = URL(string: url)?.host else { return nil }
        return host.components(separatedBy: ".").first
    }

    /// Called when a business is deleted from this iPhone. The database keeps its cache open
    /// while the app runs, so the files are deleted at the next launch, before Firebase starts.
    static func clearLocalCache() {
        UserDefaults.standard.set(true, forKey: wipeCacheKey)
    }

    /// The Realtime Database SDK keeps its offline cache in Documents/firebase.
    private static func wipeCacheDirectory() {
        guard let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first else { return }
        let cache = documents.appending(path: "firebase", directoryHint: .isDirectory)
        do {
            if FileManager.default.fileExists(atPath: cache.path(percentEncoded: false)) {
                try FileManager.default.removeItem(at: cache)
            }
        } catch {
            #if DEBUG
            print("⚠️ Couldn't clear the database cache: \(error)")
            #endif
        }
    }
}

final class LocalPulseAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
    func createProvider(with app: FirebaseApp) -> AppCheckProvider? {
        #if DEBUG || targetEnvironment(simulator)
        // Prints a debug token to the Xcode console on first launch. Only needed if you turn on
        // App Check enforcement: register it under App Check > Apps > Manage debug tokens.
        return AppCheckDebugProvider(app: app)
        #else
        return AppAttestProvider(app: app)
        #endif
    }
}
