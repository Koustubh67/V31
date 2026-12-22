import SwiftUI

/// App-level state: which business (if any) is open on this iPhone.
@MainActor
@Observable
final class AppModel {
    enum Phase {
        case loading
        case onboarding
        case ready(MerchantSession)
        case failed(String)
    }

    private(set) var phase: Phase = .loading
    let isBackendConfigured: Bool

    init() {
        isBackendConfigured = FirebaseBootstrap.configureIfAvailable()
    }

    // MARK: - Launch

    /// Opens the business of the signed-in (anonymous) user. Firebase restores the session from
    /// the Keychain, so returning merchants go straight in with nothing to type.
    func start() async {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "LPDemoSeed") {
            loadSampleBusiness()
            return
        }
        if UserDefaults.standard.bool(forKey: "LPShowWelcome") {
            phase = .onboarding
            return
        }
        #endif
        phase = .loading
        guard isBackendConfigured, let userId = Account.currentUserId else {
            // Never signed in on this iPhone (or a Debug build without Firebase): set up a business.
            phase = .onboarding
            return
        }
        let store = RealtimeMerchantStore(userId: userId)
        do {
            guard let profile = try await store.loadProfile() else {
                // Signed in, but the business was never finished (or was deleted elsewhere).
                phase = .onboarding
                return
            }
            open(MerchantSession(store: store, profile: profile, isDemo: false))
        } catch {
            phase = .failed(error.userMessage)
        }
    }

    private func open(_ session: MerchantSession) {
        phase = .ready(session)
        session.recordSessionOpened()
    }

    // MARK: - Onboarding

    /// Signs in anonymously (first time only), saves the business, and opens it.
    func createBusiness(profile: BusinessProfile) async throws {
        let store: any MerchantStore
        let isDemo: Bool
        if isBackendConfigured {
            let userId = try await Account.signInAnonymously()
            store = RealtimeMerchantStore(userId: userId)
            isDemo = false
        } else {
            #if DEBUG
            store = DemoMerchantStore()
            isDemo = true
            #else
            throw MerchantError.unknown("This build is missing its Firebase configuration.")
            #endif
        }
        try await store.createBusiness(profile: profile)
        open(MerchantSession(store: store, profile: profile, isDemo: isDemo))
    }

    #if DEBUG
    /// Opens an in-memory café with five campaigns and their sales. Debug builds only.
    func loadSampleBusiness() {
        let sample = SampleData.cafe()
        open(MerchantSession(store: DemoMerchantStore(sample: sample), profile: sample.profile, isDemo: true))
    }
    #endif

    /// Closes the sample business and returns to setup.
    func leaveSampleData() {
        #if DEBUG
        UserDefaults.standard.removeObject(forKey: "LPDemoSeed")
        #endif
        phase = .onboarding
    }

    // MARK: - Deleting

    /// Permanently deletes the business from the cloud, then this iPhone's copy and account.
    func deleteBusiness() async throws {
        guard case .ready(let session) = phase else { return }
        if session.isDemo {
            leaveSampleData()
            return
        }
        try await session.store.deleteEverything()
        await Account.deleteAndSignOut()
        FirebaseBootstrap.clearLocalCache()
        phase = .onboarding
    }

    func retry() async {
        await start()
    }
}
