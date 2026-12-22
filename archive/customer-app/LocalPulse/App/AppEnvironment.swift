import Foundation
import Observation

/// App-wide dependencies. There is deliberately no user/session object:
/// LocalPulse has no sign-in of any kind (not even anonymous auth).
@Observable
@MainActor
final class AppEnvironment {
    let service: any LocalPulseService
    let router = Router()
    /// True when running on bundled demo data (Debug builds without a Firebase config).
    let isDemoMode: Bool

    init(service: any LocalPulseService, isDemoMode: Bool) {
        self.service = service
        self.isDemoMode = isDemoMode
    }

    static func bootstrap() -> AppEnvironment {
        if FirebaseBootstrap.configureIfAvailable() {
            return AppEnvironment(service: FirestoreService(), isDemoMode: false)
        }
        #if DEBUG
        return AppEnvironment(service: DemoService(), isDemoMode: true)
        #else
        fatalError("GoogleService-Info.plist is missing. Add it to LocalPulse/Config/ before building for release.")
        #endif
    }
}
