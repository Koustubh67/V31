import SwiftUI

struct RootView: View {
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router

        TabView(selection: $router.selectedTab) {
            DiscoverView()
                .tabItem { Label("Discover", systemImage: "storefront") }
                .tag(AppTab.discover)

            ActivityView()
                .tabItem { Label("Activity", systemImage: "clock.arrow.circlepath") }
                .tag(AppTab.activity)

            WalletView()
                .tabItem { Label("Wallet", systemImage: "wallet.pass") }
                .tag(AppTab.wallet)
        }
        .onOpenURL { url in
            router.handle(url: url)
        }
        #if DEBUG
        // Automation hook for screenshots / UI checks:
        //   xcrun simctl launch <device> com.localpulse.app -LPOpenURL "localpulse://s/fade-factory?tab=book"
        .task {
            if let link = UserDefaults.standard.string(forKey: "LPOpenURL"), let url = URL(string: link) {
                router.handle(url: url)
            }
        }
        #endif
    }
}

/// Shown at the top of Discover in Debug builds running without a Firebase config.
struct DemoModeBanner: View {
    var body: some View {
        Label("Demo data. Add GoogleService-Info.plist to connect Firebase.", systemImage: "info.circle")
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(.yellow.opacity(0.22), in: RoundedRectangle(cornerRadius: 10))
            .padding(.horizontal)
    }
}
