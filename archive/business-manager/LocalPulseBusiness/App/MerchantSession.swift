import SwiftUI

/// The open business: its profile and the slowly-changing lists every tab shares
/// (catalogue, customers, campaigns). Sales and expenses are loaded per
/// screen for the date range it needs; `ledgerVersion` tells those screens to reload.
@MainActor
@Observable
final class MerchantSession {
    let store: any MerchantStore
    let isDemo: Bool

    var profile: BusinessProfile
    var products: [Product] = []
    var customers: [Customer] = []
    var campaigns: [Campaign] = []
    var logo: UIImage?

    /// Sales and expenses for the last `recentDays` days, kept up to date locally as the
    /// merchant records them, so Home and Sales don't re-read every sale from the server.
    private(set) var recentSales: [Sale] = []
    private(set) var recentExpenses: [Expense] = []
    private(set) var recentStart: Date = .distantFuture
    static let recentDays = 35

    private(set) var ledgerVersion = 0
    private(set) var hasLoaded = false
    var loadError: String?

    /// This iPhone's session (account age, last opened, app and iOS version), shown in Settings.
    private(set) var sessionInfo: SessionInfo?
    @ObservationIgnored private var lastSessionWrite: Date?

    init(store: any MerchantStore, profile: BusinessProfile, isDemo: Bool) {
        self.store = store
        self.profile = profile
        self.isDemo = isDemo
        logo = LocalMediaStore.load(LocalMediaStore.logoName)
    }

    // MARK: - Derived

    var currency: String { profile.currency }
    var accent: Color { Color(hex: profile.accentColor) }
    var activeProducts: [Product] { products.filter(\.isActive) }

    func customer(id: String?) -> Customer? {
        guard let id else { return nil }
        return customers.first { $0.id == id }
    }

    func campaign(id: String?) -> Campaign? {
        guard let id else { return nil }
        return campaigns.first { $0.id == id }
    }

    func liveCampaigns(at date: Date = .now) -> [Campaign] {
        campaigns.filter { $0.status(at: date) == .live }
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
            async let customers = store.customers()
            async let campaigns = store.campaigns()
            async let ledger: Void = loadRecentLedger()
            self.products = try await products
            self.customers = try await customers
            self.campaigns = try await campaigns
            try await ledger
            if let profile = try? await store.loadProfile() { self.profile = profile }
            loadError = nil
            hasLoaded = true
        } catch {
            loadError = error.userMessage
            hasLoaded = true
        }
    }

    func loadRecentLedger(now: Date = .now) async throws {
        let calendar = Calendar.current
        let start = calendar.date(byAdding: .day, value: -(Self.recentDays - 1), to: calendar.startOfDay(for: now)) ?? now
        let end = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now
        async let sales = store.sales(from: start, to: end)
        async let expenses = store.expenses(from: start, to: end)
        recentSales = try await sales
        recentExpenses = try await expenses
        recentStart = start
        ledgerVersion += 1
    }

    func refresh() async {
        await loadAll()
    }

    func refreshCampaigns() async {
        if let campaigns = try? await store.campaigns() { self.campaigns = campaigns }
    }

    func refreshCustomers() async throws {
        customers = try await store.customers()
    }

    // MARK: - Profile & catalogue

    func saveProfile(_ updated: BusinessProfile) async throws {
        var profile = updated
        profile.updatedAt = .now
        try await store.saveProfile(profile)
        self.profile = profile
    }

    func setLogo(_ image: UIImage?) {
        if let image {
            let square = image.resized(maxDimension: 800)
            LocalMediaStore.save(square, name: LocalMediaStore.logoName)
            logo = square
        } else {
            LocalMediaStore.delete(LocalMediaStore.logoName)
            logo = nil
        }
    }

    func saveProduct(_ product: Product) async throws {
        var product = product
        product.name = product.name.trimmed
        product.category = product.category.trimmed
        if !products.contains(where: { $0.id == product.id }) {
            product.sortOrder = (products.map(\.sortOrder).max() ?? -1) + 1
        }
        try await store.saveProduct(product)
        if let index = products.firstIndex(where: { $0.id == product.id }) {
            products[index] = product
        } else {
            products.append(product)
        }
    }

    func deleteProduct(_ product: Product) async throws {
        try await store.deleteProduct(id: product.id)
        products.removeAll { $0.id == product.id }
    }

    // MARK: - Sales & expenses

    func recordSale(_ sale: Sale) async throws {
        var lastVisit: Date?
        if let customer = customer(id: sale.customerId), sale.date > (customer.lastVisitAt ?? .distantPast) {
            lastVisit = sale.date
        }
        try await store.recordSale(sale, customerLastVisit: lastVisit)
        if let id = sale.customerId, let index = customers.firstIndex(where: { $0.id == id }) {
            customers[index].visitCount += 1
            customers[index].totalSpend += sale.total
            if let lastVisit { customers[index].lastVisitAt = lastVisit }
        }
        if sale.date >= recentStart {
            recentSales.append(sale)
            recentSales.sort { $0.date > $1.date }
        }
        ledgerVersion += 1
    }

    func deleteSale(_ sale: Sale) async throws {
        try await store.deleteSale(sale)
        if let id = sale.customerId, let index = customers.firstIndex(where: { $0.id == id }) {
            customers[index].visitCount = max(0, customers[index].visitCount - 1)
            customers[index].totalSpend = max(0, customers[index].totalSpend - sale.total)
        }
        recentSales.removeAll { $0.id == sale.id }
        ledgerVersion += 1
    }

    func saveExpense(_ expense: Expense) async throws {
        var expense = expense
        expense.note = expense.note.trimmed
        try await store.saveExpense(expense)
        recentExpenses.removeAll { $0.id == expense.id }
        if expense.date >= recentStart {
            recentExpenses.append(expense)
            recentExpenses.sort { $0.date > $1.date }
        }
        ledgerVersion += 1
    }

    func deleteExpense(_ expense: Expense) async throws {
        try await store.deleteExpense(id: expense.id)
        recentExpenses.removeAll { $0.id == expense.id }
        ledgerVersion += 1
    }

    /// A 7-day report from the local recent ledger (no extra reads), for the Home screen.
    func weekReport(now: Date = .now) -> InsightsReport {
        InsightsEngine.report(InsightsInput(
            period: .week, now: now, currency: currency,
            currentSales: recentSales, previousSales: recentSales,
            currentExpenses: recentExpenses, previousExpenses: recentExpenses,
            customers: customers, campaigns: campaigns
        ))
    }

    // MARK: - Customers

    func createCustomer(_ customer: Customer) async throws {
        var customer = customer
        customer.name = customer.name.trimmed
        customer.phone = customer.phone.trimmed
        try await store.createCustomer(customer)
        customers.append(customer)
        customers.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func updateCustomer(_ customer: Customer) async throws {
        var customer = customer
        customer.name = customer.name.trimmed
        customer.phone = customer.phone.trimmed
        try await store.updateCustomerDetails(customer)
        if let index = customers.firstIndex(where: { $0.id == customer.id }) {
            // Keep the counters we already have; edits never touch them.
            customers[index].name = customer.name
            customers[index].phone = customer.phone
            customers[index].note = customer.note
            customers[index].birthday = customer.birthday
        }
    }

    func deleteCustomer(_ customer: Customer) async throws {
        try await store.deleteCustomer(id: customer.id)
        customers.removeAll { $0.id == customer.id }
    }

    // MARK: - Campaigns

    func saveCampaign(_ campaign: Campaign) async throws {
        var campaign = campaign
        campaign.title = campaign.title.trimmed.isEmpty ? campaign.headline.trimmed : campaign.title.trimmed
        if campaign.title.isEmpty { campaign.title = campaign.format.title }
        if campaign.endDate < campaign.startDate { campaign.endDate = campaign.startDate }
        campaign.updatedAt = .now
        if let existing = campaigns.first(where: { $0.id == campaign.id }) {
            campaign.createdAt = existing.createdAt
        }
        try await store.saveCampaign(campaign)
        if let index = campaigns.firstIndex(where: { $0.id == campaign.id }) {
            campaigns[index] = campaign
        } else {
            campaigns.insert(campaign, at: 0)
        }
    }

    func deleteCampaign(_ campaign: Campaign) async throws {
        try await store.deleteCampaign(id: campaign.id)
        setPhoto(nil, for: campaign.id)
        campaigns.removeAll { $0.id == campaign.id }
    }

    // MARK: - Insights

    func insights(for period: InsightPeriod, now: Date = .now) async throws -> InsightsReport {
        let current = period.currentRange(now: now)
        let previous = period.previousRange(now: now)
        async let sales = store.sales(from: previous.lowerBound, to: current.upperBound)
        async let expenses = store.expenses(from: previous.lowerBound, to: current.upperBound)
        await refreshCampaigns()
        let allSales = try await sales
        let allExpenses = try await expenses
        return InsightsEngine.report(InsightsInput(
            period: period, now: now, currency: currency,
            currentSales: allSales, previousSales: allSales,
            currentExpenses: allExpenses, previousExpenses: allExpenses,
            customers: customers, campaigns: campaigns
        ))
    }

    /// Builds what a design needs. The stored photo is only read for spotlight designs.
    func designContext(for campaign: Campaign, includeStoredPhoto: Bool = true) -> DesignContext {
        let featured = campaign.featuredProductIds.compactMap { id in products.first { $0.id == id } }
        return DesignContext(
            campaign: campaign, profile: profile,
            priceItems: featured.isEmpty ? activeProducts : featured,
            logo: logo,
            photo: includeStoredPhoto && campaign.style == .spotlight ? storedPhoto(for: campaign.id) : nil
        )
    }

    @ObservationIgnored private var photoCache: [String: UIImage] = [:]
    @ObservationIgnored private var missingPhotos: Set<String> = []

    func storedPhoto(for campaignId: String) -> UIImage? {
        if let cached = photoCache[campaignId] { return cached }
        if missingPhotos.contains(campaignId) { return nil }
        if let image = LocalMediaStore.load(LocalMediaStore.campaignPhotoName(campaignId)) {
            photoCache[campaignId] = image
            return image
        }
        missingPhotos.insert(campaignId)
        return nil
    }

    func setPhoto(_ image: UIImage?, for campaignId: String) {
        let name = LocalMediaStore.campaignPhotoName(campaignId)
        if let image {
            LocalMediaStore.save(image, name: name)
            photoCache[campaignId] = image
            missingPhotos.remove(campaignId)
        } else {
            LocalMediaStore.delete(name)
            photoCache[campaignId] = nil
            missingPhotos.insert(campaignId)
        }
    }
}
