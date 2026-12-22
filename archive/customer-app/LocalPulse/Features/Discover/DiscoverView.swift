import SwiftUI
import SwiftData

struct DiscoverView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(Router.self) private var router
    @Query(sort: \FavoriteBusiness.addedAt, order: .reverse) private var favorites: [FavoriteBusiness]
    @State private var model = DiscoverViewModel()
    @State private var showPrivacy = false

    var body: some View {
        @Bindable var router = router
        @Bindable var model = model

        NavigationStack(path: $router.discoverPath) {
            content
                .navigationTitle("Discover")
                .searchable(text: $model.searchText, prompt: "Cafés, salons, clinics…")
                .refreshable { await model.load(using: environment.service) }
                .task {
                    if model.state == .idle { await model.load(using: environment.service) }
                }
                .toolbar {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { showPrivacy = true } label: {
                            Image(systemName: "hand.raised.fill")
                        }
                        .accessibilityLabel("Privacy")
                    }
                }
                .sheet(isPresented: $showPrivacy) { PrivacyView() }
                .navigationDestination(for: StorefrontRoute.self) { route in
                    StorefrontView(route: route)
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if model.businesses.isEmpty {
            switch model.state {
            case .failed(let message):
                ContentUnavailableView {
                    Label("Couldn't load businesses", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try again") { Task { await model.load(using: environment.service) } }
                        .buttonStyle(.borderedProminent)
                }
            case .loaded:
                ContentUnavailableView("No businesses yet", systemImage: "storefront",
                                       description: Text("New local storefronts are on their way."))
            case .idle, .loading:
                ProgressView("Finding local businesses…")
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    if environment.isDemoMode { DemoModeBanner() }
                    categoryChips
                    if !model.isSearching && model.category == nil {
                        flashDrops
                        favoritesRow
                    }
                    directory
                }
                .padding(.vertical, 8)
            }
            .background(Color(.systemGroupedBackground))
        }
    }

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: "All", isSelected: model.category == nil) { model.category = nil }
                ForEach(model.categories) { category in
                    FilterChip(title: category.title, symbol: category.symbol, isSelected: model.category == category) {
                        model.category = model.category == category ? nil : category
                    }
                }
            }
            .padding(.horizontal)
        }
    }

    @ViewBuilder
    private var flashDrops: some View {
        let drops = model.liveOffers
        if !drops.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading(title: "Flash drops", subtitle: "Limited offers, ending soon")
                    .padding(.horizontal)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(drops, id: \.offer.id) { drop in
                            NavigationLink(value: StorefrontRoute(businessId: drop.business.id, preview: drop.business,
                                                                  initialSection: .offers)) {
                                FlashDropTile(offer: drop.offer, business: drop.business)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }

    @ViewBuilder
    private var favoritesRow: some View {
        let saved = favorites.compactMap { model.business(id: $0.businessId) }
        if !saved.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeading(title: "Your favourites").padding(.horizontal)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 16) {
                        ForEach(saved) { business in
                            NavigationLink(value: StorefrontRoute(businessId: business.id, preview: business)) {
                                VStack(spacing: 6) {
                                    BusinessLogo(business: business, size: 60)
                                    Text(business.name)
                                        .font(.caption)
                                        .lineLimit(2)
                                        .multilineTextAlignment(.center)
                                        .frame(width: 76)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                }
            }
        }
    }

    @ViewBuilder
    private var directory: some View {
        let results = model.filteredBusinesses
        VStack(alignment: .leading, spacing: 12) {
            SectionHeading(title: model.isSearching ? "Results" : (model.category?.title ?? "Near you"))
            if results.isEmpty {
                ContentUnavailableView.search(text: model.searchText)
            } else {
                ForEach(results) { business in
                    NavigationLink(value: StorefrontRoute(businessId: business.id, preview: business)) {
                        BusinessCard(business: business)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.horizontal)
    }
}

private struct FlashDropTile: View {
    let offer: FlashOffer
    let business: Business

    var body: some View {
        let accent = Color(hex: business.accentColor)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                BusinessLogo(business: business, size: 28)
                Text(business.name).font(.caption.weight(.semibold)).lineLimit(1)
            }
            Text(offer.title)
                .font(.headline)
                .lineLimit(2, reservesSpace: true)
            HStack {
                Label { CountdownText(deadline: offer.expiresAt, prefix: "") } icon: { Image(systemName: "timer") }
                Spacer()
                Text("\(offer.remainingCount) left")
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(accent)
        }
        .padding(14)
        .frame(width: 230, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(accent.opacity(0.35)))
    }
}

struct BusinessCard: View {
    let business: Business

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BusinessBanner(business: business, height: 96)
            HStack(alignment: .top, spacing: 12) {
                BusinessLogo(business: business, size: 52)
                    .offset(y: -26)
                    .padding(.bottom, -26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(business.name).font(.headline)
                    Text(business.tagline).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            HStack(spacing: 6) {
                if business.modules.menu { capability("Order ahead", "bag") }
                if business.modules.bookings { capability("Book", "calendar") }
                if business.modules.loyalty { capability("Rewards", "star") }
            }
            .padding(12)
        }
        .background(Color(.secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
    }

    private func capability(_ title: String, _ symbol: String) -> some View {
        Label(title, systemImage: symbol)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.fill.tertiary, in: Capsule())
    }
}
