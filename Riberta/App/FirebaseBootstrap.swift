import Foundation
import FirebaseCore
#if RB_APP_CHECK
import FirebaseAppCheck
#endif
import FirebaseAuth
import FirebaseCrashlytics
import FirebaseDatabase

/// Configures Firebase: anonymous Authentication, the Realtime Database, crash reports and App Check.
///
/// Security model:
/// - The merchant signs in **anonymously** (no email, password or phone). Firebase keeps the
///   session in the Keychain, so it survives app restarts.
/// - All of a business's data lives under `users/{uid}`, and the rules only let the signed-in
///   user with that uid read or write it. No one can list, find or read another business.
/// - App Check (App Attest on device) can additionally prove requests come from the genuine
///   app. It's **off** (not linked) until it's set up in the Firebase console: the project's App
///   Check API is disabled, so every token request would fail, and in Debug builds the SDK would
///   print a debug token to the console. To turn it on, see "App Check" in the README
///   (link FirebaseAppCheck and set the `RB_APP_CHECK` build flag in project.yml).
/// - Crash reports (Crashlytics) are on in Release builds: the stack trace, device model and iOS
///   version, under a random install ID. They're not linked to the account (no user ID is set).
///   Debug builds don't send them unless `-RBCrashReports YES` is passed.
/// - No Analytics or Messaging SDKs are linked, and no listeners are attached: every read is a
///   one-shot `getData()`.
enum FirebaseBootstrap {
    /// Set when a business is deleted from this iPhone; the offline cache is wiped on next launch.
    private static let wipeCacheKey = "RBWipeDatabaseCache"

    /// Starts Firebase the first time it's called and returns whether it's set up (`false` when no
    /// `GoogleService-Info.plist` is bundled). Later calls just return the same answer.
    ///
    /// The app calls it from `AppModel.start()`, once the splash logo is on screen, so Firebase
    /// starts behind the splash instead of holding up the first frame.
    static func configureIfAvailable() -> Bool { configuredOnce }

    /// Swift runs this once, on first use (thread-safe).
    private static let configuredOnce: Bool = configure()

    private static func configure() -> Bool {
        guard Bundle.main.path(forResource: "GoogleService-Info", ofType: "plist") != nil else {
            return false
        }
        #if DEBUG
        // `-RBOffline YES` runs as if there were no Firebase file: no sign-in, and a shop set up
        // now stays in memory (the video and screenshot schemes use it, so nothing reaches the
        // live project).
        if UserDefaults.standard.bool(forKey: "RBOffline") { return false }
        #endif
        if UserDefaults.standard.bool(forKey: wipeCacheKey) {
            wipeCacheDirectory()
            UserDefaults.standard.removeObject(forKey: wipeCacheKey)
        }
        let emulator = databaseEmulator
        #if RB_APP_CHECK
        if emulator == nil {
            AppCheck.setAppCheckProviderFactory(RibertaAppCheckProviderFactory())
        }
        #endif
        #if !DEBUG
        // Release builds keep Firebase's console messages to errors, without request details.
        FirebaseConfiguration.shared.setLoggerLevel(.error)
        #endif
        FirebaseApp.configure()
        configureCrashReports()
        if let auth = authEmulator {
            Auth.auth().useEmulator(withHost: auth.host, port: auth.port)
        }
        if let emulator {
            Database.database().useEmulator(withHost: emulator.host, port: emulator.port)
        } else {
            // Keeps queued writes (e.g. designs saved with no signal) across app restarts.
            Database.database().isPersistenceEnabled = true
        }
        return true
    }

    /// Crash reports go to Firebase Crashlytics in Release builds (App Store and TestFlight).
    /// Debug builds keep them off, so development and test runs don't fill the dashboard.
    ///
    /// The SDK remembers the last setting across launches, so it's set on every launch: otherwise
    /// a TestFlight build installed over a Debug build would inherit "off".
    private static func configureCrashReports() {
        let crashlytics = Crashlytics.crashlytics()
        #if DEBUG
        // `-RBCrashReports YES` sends this run's reports, to check the setup. They're tagged
        // build=debug so they're easy to tell apart (and close) in the console.
        let enabled = UserDefaults.standard.bool(forKey: "RBCrashReports")
        crashlytics.setCrashlyticsCollectionEnabled(enabled)
        crashlytics.setCustomValue("debug", forKey: "build")
        if enabled && UserDefaults.standard.bool(forKey: "RBTestCrash") {
            // `-RBTestCrash YES`: crash 3 seconds after launch. Launch without the debugger
            // (a debugger catches the crash first), then open the app again to send the report.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                fatalError("Riberta test crash (-RBTestCrash)")
            }
        }
        #else
        crashlytics.setCrashlyticsCollectionEnabled(true)
        #endif
    }

    /// Debug builds only: `RB_DATABASE_EMULATOR=127.0.0.1:9000` points the app at the local
    /// Realtime Database emulator (used by the integration tests). Release builds ignore it.
    static var databaseEmulator: (host: String, port: Int)? {
        emulatorAddress("RB_DATABASE_EMULATOR")
    }

    /// Debug builds only: `RB_AUTH_EMULATOR=127.0.0.1:9099` for the local Auth emulator.
    static var authEmulator: (host: String, port: Int)? {
        emulatorAddress("RB_AUTH_EMULATOR")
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

#if RB_APP_CHECK
final class RibertaAppCheckProviderFactory: NSObject, AppCheckProviderFactory {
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
#endif
