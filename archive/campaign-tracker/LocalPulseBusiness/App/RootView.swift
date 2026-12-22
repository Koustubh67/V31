import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                LaunchView()
            case .onboarding:
                OnboardingFlow()
            case .ready(let session):
                MainTabView()
                    .environment(session)
                    .id(ObjectIdentifier(session))
            case .failed(let message):
                LaunchFailedView(message: message)
            }
        }
        // Hide business numbers from the app switcher snapshot.
        .overlay {
            if scenePhase != .active {
                PrivacyCover().transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: scenePhase)
        .task { await model.start() }
        .onChange(of: scenePhase) { _, phase in
            // Keep the session's "last opened" time current when the app comes back.
            if phase == .active, case .ready(let session) = model.phase {
                session.recordSessionOpened()
            }
        }
    }
}

private struct LaunchView: View {
    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 72, height: 72)
                .background(LinearGradient(colors: Theme.heroColors, startPoint: .topLeading, endPoint: .bottomTrailing),
                            in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            ProgressView()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.background)
    }
}

private struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Rectangle().fill(.ultraThickMaterial)
            VStack(spacing: 10) {
                Image(systemName: "lock.fill").font(.largeTitle)
                Text("LocalPulse").font(.headline)
            }
            .foregroundStyle(.secondary)
        }
        .ignoresSafeArea()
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
    case overview, campaigns, settings
}

struct MainTabView: View {
    @Environment(MerchantSession.self) private var session
    @State private var tab: AppTab = .overview

    var body: some View {
        TabView(selection: $tab) {
            OverviewView(tab: $tab)
                .tabItem { Label("Overview", systemImage: "chart.pie.fill") }
                .tag(AppTab.overview)
            CampaignsView()
                .tabItem { Label("Campaigns", systemImage: "megaphone.fill") }
                .tag(AppTab.campaigns)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(AppTab.settings)
        }
        .tint(Theme.brand)
        .overlay(alignment: .top) {
            if let toast = session.toast {
                ToastView(toast: toast)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .id(toast.id)
                    .task(id: toast.id) {
                        try? await Task.sleep(for: .seconds(2.2))
                        if session.toast?.id == toast.id { session.toast = nil }
                    }
                    .onTapGesture { session.toast = nil }
            }
        }
        .animation(.spring(duration: 0.4), value: session.toast)
        .task {
            #if DEBUG
            if let raw = UserDefaults.standard.string(forKey: "LPTab"), let initial = AppTab(rawValue: raw) {
                tab = initial
            }
            #endif
            await session.loadAll()
        }
    }
}

#if DEBUG
/// Debug-only launch hooks for screenshots: `-LPScreen record|new|campaign`.
enum DebugLaunch {
    static var screen: String? { UserDefaults.standard.string(forKey: "LPScreen") }
}
#endif
