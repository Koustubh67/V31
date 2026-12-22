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
                    .tint(session.accent)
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
        VStack(spacing: 16) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 44, weight: .semibold))
                .foregroundStyle(.tint)
            ProgressView()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.systemGroupedBackground))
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
    case home, sales, customers, grow, insights
}

struct MainTabView: View {
    @Environment(MerchantSession.self) private var session
    @State private var tab: AppTab = .home

    var body: some View {
        TabView(selection: $tab) {
            HomeView(tab: $tab)
                .tabItem { Label("Home", systemImage: "house") }
                .tag(AppTab.home)
            SalesView()
                .tabItem { Label("Sales", systemImage: "indianrupeesign.circle") }
                .tag(AppTab.sales)
            CustomersView()
                .tabItem { Label("Customers", systemImage: "person.2") }
                .tag(AppTab.customers)
            GrowView()
                .tabItem { Label("Grow", systemImage: "megaphone") }
                .tag(AppTab.grow)
            InsightsView()
                .tabItem { Label("Insights", systemImage: "chart.xyaxis.line") }
                .tag(AppTab.insights)
        }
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
/// Debug-only launch hooks for screenshots, e.g. `-LPScreen editor`.
enum DebugLaunch {
    static var screen: String? { UserDefaults.standard.string(forKey: "LPScreen") }
}
#endif
