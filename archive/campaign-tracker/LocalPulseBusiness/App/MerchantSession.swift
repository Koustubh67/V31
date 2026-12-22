import SwiftUI

/// The open business: its products, campaigns and every recorded sale, plus the performance
/// calculated from them. Lists are loaded once and then kept up to date locally as the
/// merchant changes things, so every screen updates the moment a sale is recorded.
@MainActor
@Observable
final class MerchantSession {
    let store: any MerchantStore
    let isDemo: Bool

    private(set) var profile: BusinessProfile
    private(set) var products: [Product] = []
    private(set) var campaigns: [Campaign] = []
    /// Every sale, newest first. Change it only through `setSales`, which keeps the index in step.
    private(set) var sales: [Sale] = []
    private(set) var salesByCampaign: [String: [Sale]] = [:]

    private func setSales(_ newValue: [Sale]) {
        sales = newValue
        salesByCampaign = Dictionary(grouping: newValue, by: \.campaignId)
    }

    private(set) var hasLoaded = false
    var loadError: String?

    /// A short confirmation shown at the top of the screen ("Sale recorded").
    var toast: Toast?

    /// This iPhone's session (account age, last opened, app and iOS version), shown in Settings.
    private(set) var sessionInfo: SessionInfo?
    @ObservationIgnored private var lastSessionWrite: Date?

    init(store: any MerchantStore, profile: BusinessProfile, isDemo: Bool) {
        self.store = store
        self.profile = profile
        self.isDemo = isDemo
    }

    var currency: String { profile.currency }

    // MARK: - Lookups

    func product(id: String?) -> Product? {
        guard let id else { return nil }
        return products.first { $0.id == id }
    }

    func campaign(id: String?) -> Campaign? {
        guard let id else { return nil }
        return campaigns.first { $0.id == id }
    }

    func sales(for campaign: Campaign) -> [Sale] { salesByCampaign[campaign.id] ?? [] }

    /// The products a campaign promotes, in the order they were added to it.
    func products(for campaign: Campaign) -> [Product] {
        campaign.productIds.compactMap { id in products.first { $0.id == id } }
    }

    /// Live first, then upcoming, then ended; newest first within each.
    var sortedCampaigns: [Campaign] {
        let order: [CampaignStatus: Int] = [.live: 0, .scheduled: 1, .ended: 2]
        let now = Date.now
        return campaigns.sorted {
            let a = order[$0.status(at: now)] ?? 3, b = order[$1.status(at: now)] ?? 3
            return a != b ? a < b : $0.startDate > $1.startDate
        }
    }

    /// The campaign a new sale most likely belongs to: the live one with the latest sale.
    var suggestedCampaign: Campaign? {
        let now = Date.now
        let live = campaigns.filter { $0.status(at: now) == .live }
        let pool = live.isEmpty ? campaigns : live
        return pool.max { (latestSale(for: $0) ?? $0.startDate) < (latestSale(for: $1) ?? $1.startDate) }
    }

    private func latestSale(for campaign: Campaign) -> Date? { salesByCampaign[campaign.id]?.first?.date }

    // MARK: - Performance

    func performance(for campaign: Campaign) -> Performance {
        Performance(investment: campaign.investment, sales: sales(for: campaign))
    }

    /// All campaigns together.
    var overall: Performance {
        Performance.combined(campaigns.map(performance(for:)))
    }

    // MARK: - Session

    /// Saves this iPhone's session details to `users/{uid}/session` when the app opens or
    /// comes back to the foreground (at most every 10 minutes). Fire-and-forget: offline, it's
    /// queued and synced later.
    func recordSessionOpened(now: Date = .now) {
        if let last = lastSessionWrite, now.timeIntervalSince(last) < 600 { return }
        lastSessionWrite = now
        guard !isDemo else {
            sessionInfo = SessionInfo.current(signedInAt: now, now: now)
            return
        }
        let info = SessionInfo.current(signedInAt: Account.createdAt, now: now)
        sessionInfo = info
        Task { try? await store.saveSession(info) }
    }

    // MARK: - Loading

    func loadAll() async {
        do {
            async let products = store.products()
            async let campaigns = store.campaigns()
            async let sales = store.sales()
            self.products = try await products
            self.campaigns = try await campaigns
            setSales(try await sales)
            if let profile = try? await store.loadProfile() { self.profile = profile }
            loadError = nil
        } catch {
            loadError = error.userMessage
        }
        hasLoaded = true
    }

    func refresh() async { await loadAll() }

    // MARK: - Profile

    func saveProfile(_ updated: BusinessProfile) async throws {
        var profile = updated
        profile.name = String(profile.name.trimmed.prefix(120))
        profile.updatedAt = .now
        try await store.saveProfile(profile)
        self.profile = profile
    }

    // MARK: - Products

    /// Saves a new or edited product and returns what was stored.
    @discardableResult
    func saveProduct(_ product: Product) async throws -> Product {
        var product = product
        product.name = String(product.name.trimmed.prefix(120))
        product.price = max(0, product.price)
        product.cost = product.cost.map { max(0, $0) }
        try await store.saveProduct(product)
        if let index = products.firstIndex(where: { $0.id == product.id }) {
            products[index] = product
        } else {
            products.append(product)
        }
        products.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return product
    }

    /// Removes it from the list and from campaigns. Recorded sales keep their own copy.
    func deleteProduct(_ product: Product) async throws {
        try await store.deleteProduct(id: product.id)
        products.removeAll { $0.id == product.id }
        for campaign in campaigns where campaign.productIds.contains(product.id) {
            var updated = campaign
            updated.productIds.removeAll { $0 == product.id }
            try? await saveCampaign(updated)
        }
    }

    // MARK: - Campaigns

    @discardableResult
    func saveCampaign(_ campaign: Campaign) async throws -> Campaign {
        var campaign = campaign
        campaign.name = String(campaign.name.trimmed.prefix(120))
        campaign.investment = max(0, campaign.investment)
        if let end = campaign.endDate, end < campaign.startDate { campaign.endDate = campaign.startDate }
        campaign.updatedAt = .now
        if let existing = self.campaign(id: campaign.id) { campaign.createdAt = existing.createdAt }
        try await store.saveCampaign(campaign)
        if let index = campaigns.firstIndex(where: { $0.id == campaign.id }) {
            campaigns[index] = campaign
        } else {
            campaigns.insert(campaign, at: 0)
        }
        return campaign
    }

    /// Deletes the campaign and all of its sales.
    func deleteCampaign(_ campaign: Campaign) async throws {
        try await store.deleteCampaign(id: campaign.id)
        campaigns.removeAll { $0.id == campaign.id }
        setSales(sales.filter { $0.campaignId != campaign.id })
    }

    // MARK: - Sales

    /// Records a new sale or saves an edited one. Performance everywhere updates at once.
    func saveSale(_ sale: Sale) async throws {
        try await store.saveSale(sale)
        var updated = sales.filter { $0.id != sale.id }
        let index = updated.firstIndex { $0.date < sale.date } ?? updated.endIndex
        updated.insert(sale, at: index)
        setSales(updated)

        // A product sold for a campaign becomes part of that campaign.
        if let productId = sale.productId, var campaign = campaign(id: sale.campaignId),
           !campaign.productIds.contains(productId), product(id: productId) != nil {
            campaign.productIds.append(productId)
            try? await saveCampaign(campaign)
        }
    }

    func deleteSale(_ sale: Sale) async throws {
        try await store.deleteSale(id: sale.id)
        setSales(sales.filter { $0.id != sale.id })
    }

    // MARK: - Feedback

    func showToast(_ title: String, symbol: String = "checkmark.circle.fill") {
        toast = Toast(title: title, symbol: symbol)
    }
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let symbol: String
}
