import SwiftUI
import SwiftData

/// A single business's storefront, re-skinned with its brand colour and showing
/// only the modules it has enabled.
struct StorefrontView: View {
    @Environment(AppEnvironment.self) private var environment
    @Environment(\.modelContext) private var context
    @State private var model: StorefrontViewModel
    @State private var showCart = false
    @Query private var favoriteMatches: [FavoriteBusiness]

    init(route: StorefrontRoute) {
        _model = State(initialValue: StorefrontViewModel(route: route))
        let businessId = route.businessId
        _favoriteMatches = Query(filter: #Predicate<FavoriteBusiness> { $0.businessId == businessId })
    }

    var body: some View {
        Group {
            if let business = model.business {
                storefront(business)
            } else if case .failed(let message) = model.state {
                ContentUnavailableView {
                    Label("Storefront unavailable", systemImage: "storefront")
                } description: {
                    Text(message)
                } actions: {
                    Button("Try again") { Task { await model.load(using: environment.service) } }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task { await model.load(using: environment.service) }
    }

    private func storefront(_ business: Business) -> some View {
        let accent = Color(hex: business.accentColor)
        return ScrollView {
            LazyVStack(spacing: 0, pinnedViews: [.sectionHeaders]) {
                StorefrontHeader(business: business)
                Section {
                    sectionContent(business)
                        .padding()
                } header: {
                    SectionTabs(sections: model.sections, selection: $model.section, accent: accent)
                }
            }
        }
        .background(Color(.systemGroupedBackground))
        .refreshable { await model.load(using: environment.service) }
        .navigationTitle(business.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { toggleFavorite(business) } label: {
                    Image(systemName: isFavorite ? "heart.fill" : "heart")
                }
                .accessibilityLabel(isFavorite ? "Remove from favourites" : "Add to favourites")
            }
        }
        .safeAreaInset(edge: .bottom) {
            if model.section == .menu, !model.cart.isEmpty {
                CartBar(cart: model.cart, currency: business.currency) { showCart = true }
            }
        }
        .sheet(isPresented: $showCart) {
            CartSheet(model: model)
                .tint(accent)
        }
        .tint(accent)
    }

    @ViewBuilder
    private func sectionContent(_ business: Business) -> some View {
        switch model.section {
        case .menu:
            MenuSection(model: model)
        case .book:
            if let config = business.booking {
                BookingSection(business: business, config: config)
            }
        case .offers:
            OffersSection(model: model, business: business)
        case .loyalty:
            LoyaltySection(business: business)
        case .info:
            InfoSection(business: business)
        }
    }

    private var isFavorite: Bool { !favoriteMatches.isEmpty }

    private func toggleFavorite(_ business: Business) {
        if let existing = favoriteMatches.first {
            context.delete(existing)
        } else {
            context.insert(FavoriteBusiness(business: business))
        }
        try? context.save()
    }
}

private struct StorefrontHeader: View {
    let business: Business

    var body: some View {
        VStack(spacing: 0) {
            BusinessBanner(business: business, height: 150)
            VStack(spacing: 6) {
                BusinessLogo(business: business, size: 76)
                    .offset(y: -38)
                    .padding(.bottom, -38)
                Text(business.name)
                    .font(.title2.weight(.bold))
                    .multilineTextAlignment(.center)
                Text(business.tagline)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                if !business.openingHours.isEmpty {
                    Label(business.openingHours, systemImage: "clock")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                }
            }
            .padding(.horizontal)
            .padding(.bottom, 12)
        }
    }
}

private struct SectionTabs: View {
    let sections: [StorefrontSection]
    @Binding var selection: StorefrontSection
    let accent: Color

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(sections) { section in
                    FilterChip(title: section.title, symbol: section.symbol, isSelected: selection == section, tint: accent) {
                        withAnimation(.snappy) { selection = section }
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
        }
        .background(.bar)
    }
}

private struct CartBar: View {
    let cart: Cart
    let currency: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack {
                Text("\(cart.itemCount)")
                    .font(.subheadline.weight(.bold))
                    .frame(minWidth: 28, minHeight: 28)
                    .background(.white.opacity(0.25), in: Circle())
                Text("View cart").font(.headline)
                Spacer()
                Text(cart.total.currency(currency)).font(.headline).monospacedDigit()
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(.tint, in: RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain)
        .padding(.horizontal)
        .padding(.bottom, 8)
        .accessibilityLabel("View cart, \(cart.itemCount) items, \(cart.total.currency(currency))")
    }
}

struct InfoSection: View {
    let business: Business

    var body: some View {
        VStack(spacing: 12) {
            if !business.address.isEmpty {
                infoRow("Address", business.address, symbol: "mappin.and.ellipse", url: mapsURL)
            }
            if let phone = business.phone, !phone.isEmpty {
                infoRow("Phone", phone, symbol: "phone", url: URL(string: "tel:\(phone.filter { $0.isNumber || $0 == "+" })"))
            }
            if !business.openingHours.isEmpty {
                infoRow("Hours", business.openingHours, symbol: "clock", url: nil)
            }
            ShareLink(item: DeepLink.url(forBusiness: business.id),
                      subject: Text(business.name),
                      message: Text("Check out \(business.name) on LocalPulse")) {
                Label("Share storefront", systemImage: "square.and.arrow.up")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.bordered)
        }
    }

    private var mapsURL: URL? {
        var components = URLComponents(string: "https://maps.apple.com/")
        components?.queryItems = [URLQueryItem(name: "q", value: "\(business.name), \(business.address)")]
        return components?.url
    }

    @ViewBuilder
    private func infoRow(_ title: String, _ value: String, symbol: String, url: URL?) -> some View {
        let row = HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .frame(width: 24)
                .foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.caption).foregroundStyle(.secondary)
                Text(value).font(.body).foregroundStyle(.primary).multilineTextAlignment(.leading)
            }
            Spacer(minLength: 0)
            if url != nil {
                Image(systemName: "arrow.up.right").font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(14)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))

        if let url {
            Link(destination: url) { row }
        } else {
            row
        }
    }
}
