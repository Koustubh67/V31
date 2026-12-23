import SwiftUI

/// Splash while the app starts, then the company page when it's switched on (see
/// `PortalService`), then the intro (once per install), then setup or the shop.
///
/// The splash is one layer on top. When there's a company page, it loads behind the splash, and
/// the splash stays until the page has finished loading (or `AppModel.portalLoadWait` runs out),
/// so the page appears ready instead of as a spinner.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    /// The three intro screens have been seen on this install. Existing shops see them once too,
    /// e.g. after reinstalling (the guest login survives that, so setup is skipped).
    @AppStorage("RBIntroSeen") private var introSeen = false
    /// Light, Dark or System, chosen in Brand → Appearance.
    @AppStorage(AppearanceMode.storageKey) private var appearance: AppearanceMode = .system
    /// The intro's or the company page's own look while it shows (see `screenColorScheme`).
    @State private var screenScheme: ColorScheme?

    private var showsIntro: Bool {
        switch model.phase {
        case .onboarding, .ready: !introSeen
        case .loading, .failed: false
        }
    }

    /// While the app starts, and then while the company page loads behind it.
    private var showsSplash: Bool {
        if case .loading = model.phase { return true }
        return model.portal != nil && !model.portalLoaded
    }

    var body: some View {
        ZStack {
            Group {
                if let portal = model.portal {
                    PortalView(route: portal, loaded: { model.portalDidLoad() }) { model.closePortal() }
                        .transition(.opacity)
                } else if showsIntro {
                    IntroPager { introSeen = true }
                        .transition(.opacity)
                } else {
                    screen
                }
            }
            .accessibilityHidden(showsSplash)
            if showsSplash {
                SplashView()
                    .transition(.opacity)
                    .zIndex(1)
            }
        }
        .onPreferenceChange(ScreenColorSchemeKey.self) { screenScheme = $0 }
        .background(WindowAppearance(mode: appearance, screen: screenScheme))
        .animation(.easeInOut(duration: 0.35), value: model.phase.key)
        .animation(.easeInOut(duration: 0.35), value: model.portal)
        .animation(.easeInOut(duration: 0.35), value: showsSplash)
        .animation(.easeInOut(duration: 0.35), value: introSeen)
        .task { await model.start() }
        .onChange(of: scenePhase) { _, phase in
            // Keep the session's "last opened" time current when the app comes back.
            if phase == .active, case .ready(let session) = model.phase {
                session.recordSessionOpened()
            }
        }
    }

    @ViewBuilder
    private var screen: some View {
        switch model.phase {
        case .loading:
            // The splash is the layer on top (see `body`).
            Color.clear
        case .onboarding:
            OnboardingFlow()
                .transition(.opacity)
        case .ready(let session):
            MainTabView()
                .environment(session)
                .id(ObjectIdentifier(session))
                .transition(.opacity)
        case .failed(let message):
            LaunchFailedView(message: message)
                .transition(.opacity)
        }
    }
}

private extension AppModel.Phase {
    /// Identifies the screen, so switching between them can animate.
    var key: String {
        switch self {
        case .loading: "loading"
        case .onboarding: "onboarding"
        case .ready(let session): "ready-\(ObjectIdentifier(session).hashValue)"
        case .failed: "failed"
        }
    }
}

private struct LaunchFailedView: View {
    @Environment(AppModel.self) private var model
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label("Couldn't open your business", systemImage: "wifi.exclamationmark")
        } description: {
            Text(message)
        } actions: {
            Button("Try again") { Task { await model.retry() } }
                .buttonStyle(.borderedProminent)
        }
    }
}

enum AppTab: String, Hashable {
    case create, designs, brand
}

struct MainTabView: View {
    @Environment(MerchantSession.self) private var session
    @State private var tab: AppTab = .create
    @State private var editing: Design?

    var body: some View {
        TabView(selection: $tab) {
            HomeView(tab: $tab, open: open)
                .tabItem { Label("Create", systemImage: "sparkles.rectangle.stack.fill") }
                .tag(AppTab.create)
            MyDesignsView(open: open)
                .tabItem { Label("My designs", systemImage: "square.grid.2x2.fill") }
                .tag(AppTab.designs)
            SettingsView()
                .tabItem { Label("Brand", systemImage: "storefront.fill") }
                .tag(AppTab.brand)
        }
        .tint(Theme.brand)
        .toastOverlay(session)
        .fullScreenCover(item: $editing) { design in
            EditorView(design: design, session: session)
                .environment(session)
        }
        .task {
            #if DEBUG
            if let raw = UserDefaults.standard.string(forKey: "RBTab"), let initial = AppTab(rawValue: raw) {
                tab = initial
            }
            #endif
            // Usually loaded behind the splash already; a new business starts empty.
            if !session.hasLoaded { await session.loadAll() }
            #if DEBUG
            DebugLaunch.openIfRequested(session: session, open: open)
            #endif
        }
    }

    /// Opens a design in the editor. A new one (from a template or blank) isn't saved yet: it joins
    /// My designs once it's changed or shared, so just looking at a template leaves nothing behind.
    private func open(_ design: Design) {
        editing = design
    }
}

#if DEBUG
/// Debug-only launch hooks for screenshots: `-RBScreen editor|editor-text|gallery`.
enum DebugLaunch {
    static var screen: String? { UserDefaults.standard.string(forKey: "RBScreen") }

    @MainActor
    static func openIfRequested(session: MerchantSession, open: (Design) -> Void) {
        guard let screen, screen.hasPrefix("editor"), let design = session.designs.first else { return }
        open(design)
    }
}
#endif
