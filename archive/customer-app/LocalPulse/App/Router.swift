import SwiftUI
import Observation

enum AppTab: Hashable {
    case discover, activity, wallet
}

/// Navigation destination for a storefront. `preview` lets a list render the
/// header instantly while the full storefront loads.
struct StorefrontRoute: Hashable {
    let businessId: String
    var preview: Business?
    var initialSection: StorefrontSection?
}

@Observable
@MainActor
final class Router {
    var selectedTab: AppTab = .discover
    var discoverPath = NavigationPath()

    /// Handles `localpulse://s/{businessId}` and `https://<domain>/s/{businessId}` (QR / NFC tags).
    func handle(url: URL) {
        guard let businessId = DeepLink.businessId(from: url) else { return }
        openStorefront(StorefrontRoute(businessId: businessId, initialSection: DeepLink.section(from: url)))
    }

    func openStorefront(_ route: StorefrontRoute) {
        selectedTab = .discover
        var path = NavigationPath()
        path.append(route)
        discoverPath = path
    }
}
