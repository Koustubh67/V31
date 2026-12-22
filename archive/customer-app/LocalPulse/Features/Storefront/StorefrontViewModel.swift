import Foundation
import Observation
import SwiftData

enum StorefrontSection: String, Hashable, Identifiable {
    case menu, book, offers, loyalty, info

    var id: String { rawValue }

    var title: String {
        switch self {
        case .menu: "Menu"
        case .book: "Book"
        case .offers: "Offers"
        case .loyalty: "Rewards"
        case .info: "Info"
        }
    }

    var symbol: String {
        switch self {
        case .menu: "menucard"
        case .book: "calendar.badge.plus"
        case .offers: "bolt.fill"
        case .loyalty: "star.circle"
        case .info: "info.circle"
        }
    }
}

@Observable
@MainActor
final class StorefrontViewModel {
    let businessId: String
    private(set) var business: Business?
    private(set) var menu: [MenuItem] = []
    private(set) var offers: [FlashOffer] = []
    private(set) var state: LoadState = .idle
    var section: StorefrontSection
    let cart = Cart()

    private let requestedSection: StorefrontSection?
    private var hasChosenSection = false

    init(route: StorefrontRoute) {
        businessId = route.businessId
        business = route.preview
        requestedSection = route.initialSection
        section = route.initialSection ?? .info
        if let preview = route.preview {
            section = Self.defaultSection(for: preview, requested: route.initialSection)
            hasChosenSection = true
        }
    }

    /// Tabs adapt to the business's enabled modules (a salon gets "Book", a café gets "Menu").
    var sections: [StorefrontSection] {
        guard let business else { return [] }
        var sections: [StorefrontSection] = []
        if business.modules.menu { sections.append(.menu) }
        if business.modules.bookings, business.booking != nil { sections.append(.book) }
        if business.modules.offers { sections.append(.offers) }
        if business.modules.loyalty, business.loyalty != nil { sections.append(.loyalty) }
        sections.append(.info)
        return sections
    }

    var menuCategories: [(name: String, items: [MenuItem])] {
        var order: [String] = []
        var groups: [String: [MenuItem]] = [:]
        for item in menu {
            if groups[item.category] == nil { order.append(item.category) }
            groups[item.category, default: []].append(item)
        }
        return order.map { ($0, groups[$0] ?? []) }
    }

    func load(using service: any LocalPulseService) async {
        if business == nil { state = .loading }
        do {
            guard let fresh = try await service.business(id: businessId) else {
                business = nil
                state = .failed("This business isn't available right now.")
                return
            }
            business = fresh
            async let fetchedMenu = fetchMenu(for: fresh, using: service)
            async let fetchedOffers = fetchOffers(for: fresh, using: service)
            menu = try await fetchedMenu
            offers = (try? await fetchedOffers) ?? offers
            cart.reprice(using: menu)
            state = .loaded

            if !hasChosenSection || !sections.contains(section) {
                section = Self.defaultSection(for: fresh, requested: requestedSection)
                hasChosenSection = true
            }
        } catch {
            state = business == nil ? .failed(error.customerMessage) : .loaded
        }
    }

    func reloadOffers(using service: any LocalPulseService) async {
        guard let business else { return }
        if let fresh = try? await fetchOffers(for: business, using: service) { offers = fresh }
    }

    func applyClaim(to offerId: String) {
        guard let index = offers.firstIndex(where: { $0.id == offerId }) else { return }
        offers[index].remainingCount = max(0, offers[index].remainingCount - 1)
    }

    /// Places the order after re-reading the menu from the server, so items that sold out
    /// since the screen loaded are caught (there are no live stock listeners).
    func placeOrder(
        customerName: String,
        fulfilment: Fulfilment,
        tableNumber: String?,
        note: String?,
        using service: any LocalPulseService,
        context: ModelContext
    ) async throws -> LocalOrder {
        guard let business else { throw LocalPulseError.notFound }
        guard let name = InputRules.cleanedName(customerName) else {
            throw LocalPulseError.invalidInput("Please enter your name (up to \(InputRules.maxNameLength) characters).")
        }
        let table = Self.cleaned(tableNumber, maxLength: InputRules.maxTableLength)
        if fulfilment == .table, table == nil {
            throw LocalPulseError.invalidInput("Please enter your table number.")
        }
        guard !cart.lines.isEmpty else { throw LocalPulseError.invalidInput("Your cart is empty.") }

        menu = try await service.menu(for: business.id)
        let unavailable = cart.removeUnavailable(using: menu)
        if !unavailable.isEmpty { throw LocalPulseError.itemsUnavailable(unavailable) }
        cart.reprice(using: menu)

        let draft = OrderDraft(
            orderId: UUID().uuidString,
            businessId: business.id,
            businessName: business.name,
            currency: business.currency,
            lines: cart.lines,
            customerName: name,
            fulfilment: fulfilment,
            tableNumber: fulfilment == .table ? table : nil,
            note: Self.cleaned(note, maxLength: InputRules.maxNoteLength)
        )
        try await service.placeOrder(draft)

        let order = LocalOrder(draft: draft, accentColor: business.accentColor)
        context.insert(order)
        LoyaltyLedger.ensureCard(for: business, in: context)
        try? context.save()
        cart.clear()
        return order
    }

    private func fetchMenu(for business: Business, using service: any LocalPulseService) async throws -> [MenuItem] {
        business.modules.menu ? try await service.menu(for: business.id) : []
    }

    private func fetchOffers(for business: Business, using service: any LocalPulseService) async throws -> [FlashOffer] {
        business.modules.offers ? try await service.offers(for: business.id) : []
    }

    /// Trims whitespace, returns nil when empty, and caps the length.
    private static func cleaned(_ text: String?, maxLength: Int) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return String(trimmed.prefix(maxLength))
    }

    private static func defaultSection(for business: Business, requested: StorefrontSection?) -> StorefrontSection {
        let available: [StorefrontSection] = [
            business.modules.menu ? .menu : nil,
            business.modules.bookings && business.booking != nil ? .book : nil,
            business.modules.offers ? .offers : nil,
            business.modules.loyalty && business.loyalty != nil ? .loyalty : nil,
            .info,
        ].compactMap { $0 }
        if let requested, available.contains(requested) { return requested }
        return available.first ?? .info
    }
}
