import Foundation
import Observation

@Observable
@MainActor
final class DiscoverViewModel {
    private(set) var businesses: [Business] = []
    private(set) var offers: [FlashOffer] = []
    private(set) var state: LoadState = .idle
    var searchText = ""
    var category: BusinessCategory?

    var categories: [BusinessCategory] {
        let present = Set(businesses.map(\.category))
        return BusinessCategory.allCases.filter(present.contains)
    }

    var isSearching: Bool { !searchText.trimmingCharacters(in: .whitespaces).isEmpty }

    var filteredBusinesses: [Business] {
        let query = searchText.trimmingCharacters(in: .whitespaces)
        return businesses.filter { business in
            (category == nil || business.category == category) &&
            (query.isEmpty
             || business.name.localizedCaseInsensitiveContains(query)
             || business.tagline.localizedCaseInsensitiveContains(query)
             || business.address.localizedCaseInsensitiveContains(query))
        }
    }

    /// Claimable offers paired with their (active) business.
    var liveOffers: [(offer: FlashOffer, business: Business)] {
        let byId = Dictionary(businesses.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return offers.compactMap { offer in
            guard offer.isClaimable(), let business = byId[offer.businessId], business.modules.offers else { return nil }
            return (offer, business)
        }
    }

    func business(id: String) -> Business? {
        businesses.first { $0.id == id }
    }

    func load(using service: any LocalPulseService) async {
        if businesses.isEmpty { state = .loading }
        do {
            async let fetchedBusinesses = service.businesses()
            async let fetchedOffers = service.liveOffers()
            businesses = try await fetchedBusinesses
            // Offers are a bonus; a failure here shouldn't hide the directory.
            offers = (try? await fetchedOffers) ?? []
            state = .loaded
        } catch {
            state = businesses.isEmpty ? .failed(error.customerMessage) : .loaded
        }
    }
}
