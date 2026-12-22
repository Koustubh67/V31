import XCTest
@testable import LocalPulseBusiness

/// Runs the real anonymous sign-in and `RealtimeMerchantStore` against the Auth and Realtime
/// Database emulators, with the real security rules loaded. Skipped unless the emulators are
/// running and the test is started with `TEST_RUNNER_LP_DATABASE_EMULATOR=127.0.0.1:9000` and
/// `TEST_RUNNER_LP_AUTH_EMULATOR=127.0.0.1:9099` (see README → Tests).
@MainActor
final class RealtimeStoreIntegrationTests: XCTestCase {
    private var emulator: (host: String, port: Int)!
    private var namespace: String!

    override func setUp() async throws {
        guard let emulator = FirebaseBootstrap.databaseEmulator, FirebaseBootstrap.authEmulator != nil,
              let namespace = FirebaseBootstrap.databaseNamespace else {
            throw XCTSkip("Set TEST_RUNNER_LP_DATABASE_EMULATOR=127.0.0.1:9000 and TEST_RUNNER_LP_AUTH_EMULATOR=127.0.0.1:9099, and start the emulators, to run these.")
        }
        self.emulator = emulator
        self.namespace = namespace
        try await loadRules()
        Account.signOut()
    }

    override func tearDown() async throws {
        Account.signOut()
    }

    // MARK: - Emulator admin access (bypasses the rules, to check what was stored)

    private func adminURL(_ path: String) -> URL {
        URL(string: "http://\(emulator.host):\(emulator.port)/\(path).json?ns=\(namespace!)")!
    }

    private func admin(_ method: String, _ path: String, body: Any? = nil) async throws -> Any? {
        var request = URLRequest(url: adminURL(path))
        request.httpMethod = method
        request.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        if let body { request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [.fragmentsAllowed]) }
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, String(decoding: data, as: UTF8.self))
        return try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
    }

    private func loadRules() async throws {
        // LocalPulseBusinessTests/ -> project root -> firebase/database.rules.json
        let rulesURL = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "firebase/database.rules.json")
        var request = URLRequest(url: URL(string: "http://\(emulator.host):\(emulator.port)/.settings/rules.json?ns=\(namespace!)")!)
        request.httpMethod = "PUT"
        request.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        request.httpBody = try Data(contentsOf: rulesURL)
        let (data, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, String(decoding: data, as: UTF8.self))
    }

    private func profile() -> BusinessProfile {
        BusinessProfile(name: "Roast & Crumb Café", category: .cafe, tagline: "", phone: "9876543210",
                        address: "12, 4th Cross", city: "Bengaluru", openingHours: "8–10", accentColor: "#B45309",
                        currency: "INR", templateId: "cafe",
                        createdAt: .now, updatedAt: .now)
    }

    // MARK: - The whole lifecycle of a business

    func testBusinessLifecycleAgainstTheRealRules() async throws {
        // Anonymous sign-in, as on first launch; signing in again keeps the same account.
        XCTAssertNil(Account.currentUserId)
        let uid = try await Account.signInAnonymously()
        XCTAssertEqual(Account.currentUserId, uid)
        let again = try await Account.signInAnonymously()
        XCTAssertEqual(again, uid, "An existing session is reused, not replaced")
        XCTAssertNotNil(Account.createdAt)

        let store = RealtimeMerchantStore(userId: uid)
        let products = TemplateLibrary.template(id: "cafe")!.makeProducts()
        let profile = profile()

        // Create and reopen
        let missing = try await store.loadProfile()
        XCTAssertNil(missing)
        try await store.createBusiness(profile: profile, products: products)
        let loaded = try await store.loadProfile()
        XCTAssertEqual(loaded?.name, profile.name)
        XCTAssertEqual(loaded?.tagline, "")
        XCTAssertEqual(loaded?.phone, profile.phone)
        let catalogue = try await store.products()
        XCTAssertEqual(catalogue.count, products.count)
        XCTAssertEqual(Set(catalogue.map(\.id)), Set(products.map(\.id)))
        XCTAssertEqual(catalogue.first { $0.cost != nil }?.isActive, true, "Booleans survive the round trip")

        // Session details
        let session = SessionInfo.current(signedInAt: Account.createdAt)
        try await store.saveSession(session)
        let storedSession = try await admin("GET", "users/\(uid)/session") as? [String: Any]
        XCTAssertEqual(storedSession?["device"] as? String, session.device)
        XCTAssertEqual(storedSession?["appVersion"] as? String, session.appVersion)
        XCTAssertNotNil(storedSession?["lastOpenedAt"] as? NSNumber)

        // Catalogue edits
        var edited = catalogue[0]
        edited.price = 199.5
        try await store.saveProduct(edited)
        try await store.deleteProduct(id: catalogue[1].id)
        let afterEdits = try await store.products()
        XCTAssertEqual(afterEdits.first { $0.id == edited.id }?.price, 199.5)
        XCTAssertEqual(afterEdits.count, products.count - 1)

        // Customers and sales: counters move atomically with the sale
        let customer = Customer(name: "Asha", phone: "9000000000")
        try await store.createCustomer(customer)
        let now = Date.now
        let sale = Sale(date: now, items: [SaleItem(productId: edited.id, name: edited.name, quantity: 2,
                                                    unitPrice: edited.price, unitCost: edited.cost)],
                        discount: 9, paymentMethod: .upi, customerId: customer.id, note: "Came from the hoarding")
        try await store.recordSale(sale, customerLastVisit: now)
        let oldSale = Sale(date: now.addingTimeInterval(-40 * 86_400), items: [SaleItem(productId: nil, name: "Custom", quantity: 1, unitPrice: 50, unitCost: nil)],
                           paymentMethod: .cash)
        try await store.recordSale(oldSale, customerLastVisit: nil)

        let recent = try await store.sales(from: now.addingTimeInterval(-86_400), to: now.addingTimeInterval(60))
        XCTAssertEqual(recent.map(\.id), [sale.id], "The date range query excludes the old sale")
        XCTAssertEqual(recent.first?.total, 390)
        XCTAssertEqual(recent.first?.items.first?.quantity, 2)
        XCTAssertEqual(recent.first?.date.timeIntervalSince1970 ?? 0, now.timeIntervalSince1970, accuracy: 0.001)
        let bought = try await store.sales(forCustomer: customer.id)
        XCTAssertEqual(bought.map(\.id), [sale.id])
        var customers = try await store.customers()
        XCTAssertEqual(customers.first?.visitCount, 1)
        XCTAssertEqual(customers.first?.totalSpend, 390)
        XCTAssertNotNil(customers.first?.lastVisitAt)

        var renamed = customer
        renamed.name = "Asha K"
        renamed.birthday = now
        try await store.updateCustomerDetails(renamed)
        customers = try await store.customers()
        XCTAssertEqual(customers.first?.name, "Asha K")
        XCTAssertEqual(customers.first?.visitCount, 1, "Editing details keeps the counters")

        try await store.deleteSale(sale)
        customers = try await store.customers()
        XCTAssertEqual(customers.first?.visitCount, 0)
        XCTAssertEqual(customers.first?.totalSpend, 0)

        // Expenses
        let expense = Expense(id: UUID().uuidString, date: now, amount: 2500, category: .rent, note: "")
        try await store.saveExpense(expense)
        let expenses = try await store.expenses(from: now.addingTimeInterval(-60), to: now.addingTimeInterval(60))
        XCTAssertEqual(expenses.map(\.id), [expense.id])
        XCTAssertEqual(expenses.first?.note, "")
        try await store.deleteExpense(id: expense.id)

        // Campaigns
        var campaign = Campaign.blank(format: .banner, style: .boldOffer)
        campaign.headline = "Weekend Special"
        campaign.offerText = "20% OFF"
        try await store.saveCampaign(campaign)
        var campaigns = try await store.campaigns()
        XCTAssertEqual(campaigns.map(\.id), [campaign.id])
        XCTAssertEqual(campaigns.first?.headline, "Weekend Special")
        XCTAssertEqual(campaigns.first?.featuredProductIds, [])

        campaign.spend = 12_000
        try await store.saveCampaign(campaign)
        campaigns = try await store.campaigns()
        XCTAssertEqual(campaigns.first?.spend, 12_000)

        // The rules refuse bad data, and the store reports it clearly.
        var negative = campaign
        negative.spend = -5
        do {
            try await store.saveCampaign(negative)
            XCTFail("A negative spend must be refused")
        } catch {
            XCTAssertEqual(error as? MerchantError, .notAllowed)
        }

        // Deleting a campaign, then the whole business, removes everything.
        try await store.deleteCampaign(id: campaign.id)
        let campaignsAfterDelete = try await store.campaigns()
        XCTAssertTrue(campaignsAfterDelete.isEmpty)

        try await store.deleteEverything()
        let gone = try await store.loadProfile()
        XCTAssertNil(gone)
        let everything = try await admin("GET", "users/\(uid)")
        XCTAssertTrue(everything is NSNull)
    }

    /// One anonymous user can never read or change another user's business.
    func testAnotherUserCantSeeTheBusiness() async throws {
        let owner = try await Account.signInAnonymously()
        try await RealtimeMerchantStore(userId: owner).createBusiness(profile: profile(), products: [])

        Account.signOut()
        let intruder = try await Account.signInAnonymously()
        XCTAssertNotEqual(intruder, owner, "Each install gets its own anonymous account")
        let snooping = RealtimeMerchantStore(userId: owner)
        do {
            _ = try await snooping.loadProfile()
            XCTFail("Reading another user's business must be refused")
        } catch {
            XCTAssertEqual(error as? MerchantError, .notAllowed)
        }
        do {
            try await snooping.deleteEverything()
            XCTFail("Deleting another user's business must be refused")
        } catch {
            XCTAssertEqual(error as? MerchantError, .notAllowed)
        }
        let stillThere = try await admin("GET", "users/\(owner)/profile/name") as? String
        XCTAssertEqual(stillThere, "Roast & Crumb Café")
    }

    func testBusinessesCantBeListed() async throws {
        var request = URLRequest(url: URL(string: "http://\(emulator.host):\(emulator.port)/users.json?shallow=true&ns=\(namespace!)")!)
        request.httpMethod = "GET"
        let (_, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 401, "Unauthenticated listing is denied")
    }
}
