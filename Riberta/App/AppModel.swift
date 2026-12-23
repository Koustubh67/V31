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
    /// Whether Firebase is set up. Known once `start()` has started it, behind the splash.
    private(set) var isBackendConfigured = false
    /// The company page shown after the splash until Continue is tapped (see `PortalService`).
    private(set) var portal: PortalRoute?
    /// The company page is looked up once per launch, not again on Try again.
    private var portalChecked = false
    /// The company page has finished loading behind the splash (or the wait ran out), so the
    /// splash can go.
    private(set) var portalLoaded = false

    /// The longest the splash waits for the company page to finish loading behind it. After
    /// that the page shows with its own loading spinner (and Continue).
    static let portalLoadWait: Duration = .seconds(8)

    // MARK: - Launch

    /// Opens the business of the signed-in (anonymous) user behind the splash screen. Firebase
    /// restores the session from the Keychain, so returning merchants go straight in with nothing
    /// to type. Their designs are loaded before the splash goes away, so My designs is ready.
    func start() async {
        phase = .loading
        // Firebase starts here, with the splash logo already on screen, rather than before the
        // first frame: the app opens straight onto the logo, which stays up until Firebase is
        // ready and the shop has loaded. (Later calls, e.g. Try again, don't start it twice.)
        await Task.yield()
        isBackendConfigured = FirebaseBootstrap.configureIfAvailable()
        async let minimumSplash: Void = Self.holdSplash()
        // The company page's switch and links load alongside the shop, within a time limit.
        let checkPortal = !portalChecked
        portalChecked = true
        async let portalSettings = Self.portalSettings(check: checkPortal, backendConfigured: isBackendConfigured)
        let next = await launchPhase()
        await minimumSplash
        // Set before the phase, so the page replaces the splash without the intro flashing first.
        portal = await portalSettings?.route(country: Self.portalCountry(for: next))
        if portal != nil { holdSplashForPortal() }
        if case .ready(let session) = next {
            open(session)
        } else {
            phase = next
        }
    }

    /// Keeps the splash up long enough to be seen, even when everything loads at once. If loading
    /// takes longer (a slow connection), the splash stays until it's done.
    static let minimumSplash: Duration = .seconds(3)

    private nonisolated static func holdSplash() async {
        try? await Task.sleep(for: minimumSplash)
    }

    // MARK: - Company page

    private nonisolated static func portalSettings(check: Bool, backendConfigured: Bool) async -> PortalSettings? {
        guard check else { return nil }
        return await PortalService.load(backendConfigured: backendConfigured)
    }

    /// The shop's country picks the page's link; before a shop is set up, the iPhone's region.
    private static func portalCountry(for phase: Phase) -> String? {
        if case .ready(let session) = phase { return session.profile.country }
        return Locale.current.region?.identifier
    }

    /// Keeps the splash up while the page loads behind it, for at most `portalLoadWait`.
    private func holdSplashForPortal() {
        portalLoaded = false
        Task { [weak self] in
            try? await Task.sleep(for: Self.portalLoadWait)
            self?.portalDidLoad()
        }
    }

    /// The company page finished loading behind the splash.
    func portalDidLoad() {
        portalLoaded = true
    }

    /// Continue on the company page (or the page couldn't load): on to the app.
    func closePortal() {
        portal = nil
    }

    private func launchPhase() async -> Phase {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "RBShowIntro") {
            // Screenshots and UI tests: show the three intro screens again.
            UserDefaults.standard.removeObject(forKey: "RBIntroSeen")
        }
        if UserDefaults.standard.bool(forKey: "RBHoldSplash") {
            // Screenshots of the splash: stay on it.
            try? await Task.sleep(for: .seconds(3600))
        }
        if UserDefaults.standard.bool(forKey: "RBDemoSeed") {
            let session = sampleSession()
            await session.loadAll()
            return .ready(session)
        }
        if UserDefaults.standard.bool(forKey: "RBShowWelcome") {
            return .onboarding
        }
        #endif
        guard isBackendConfigured, let userId = Account.currentUserId else {
            // Never signed in on this iPhone (or a Debug build without Firebase): set up a business.
            return .onboarding
        }
        let store = RealtimeMerchantStore(userId: userId)
        do {
            guard let profile = try await store.loadProfile() else {
                // Signed in, but the business was never finished (or was deleted elsewhere).
                return .onboarding
            }
            let session = MerchantSession(store: store, profile: profile, isDemo: false)
            await session.loadAll()
            return .ready(session)
        } catch {
            return .failed(error.userMessage)
        }
    }

    private func open(_ session: MerchantSession) {
        phase = .ready(session)
        session.recordSessionOpened()
    }

    // MARK: - Onboarding

    /// Signs in anonymously (first time only), saves the business, and opens it.
    func createBusiness(profile: BusinessProfile) async throws {
        let profile = profile.sanitized()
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
    /// The in-memory sample shop (see `SampleData`). Debug builds only, and only with the
    /// `-RBDemoSeed YES` launch argument: there's no button for it, so it can't skip setup.
    private func sampleSession() -> MerchantSession {
        let sample = SampleData.shop()
        return MerchantSession(store: DemoMerchantStore(profile: sample.profile, designs: sample.designs),
                               profile: sample.profile, isDemo: true)
    }
    #endif

    /// Closes the sample business and returns to setup.
    func leaveSampleData() {
        #if DEBUG
        UserDefaults.standard.removeObject(forKey: "RBDemoSeed")
        #endif
        phase = .onboarding
    }

    // MARK: - Deleting

    /// Permanently deletes the business from the cloud, then this iPhone's photos and account.
    ///
    /// The shop stays on screen until `closeDeletedBusiness()`, so the delete sheet can slide
    /// away first. The intro that follows is always dark and takes the whole window with it, so
    /// switching straight to it turned the sheet dark on its way out in Light appearance.
    func deleteBusiness() async throws {
        guard case .ready(let session) = phase, !session.isDemo else { return }
        try await session.store.deleteEverything()
        await Account.deleteAndSignOut()
        FirebaseBootstrap.clearLocalCache()
        LocalMediaStore.deleteAll()
    }

    /// After `deleteBusiness()`, once its sheet has gone: back to the very start, the intro
    /// screens again, then setup.
    func closeDeletedBusiness() {
        guard case .ready(let session) = phase else { return }
        if session.isDemo {
            leaveSampleData()
            return
        }
        UserDefaults.standard.removeObject(forKey: "RBIntroSeen")
        phase = .onboarding
    }

    func retry() async {
        await start()
    }
}
