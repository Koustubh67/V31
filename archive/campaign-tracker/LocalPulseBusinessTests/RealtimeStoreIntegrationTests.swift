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

    private func admin(_ method: String, _ path: String, body: Any? = nil) async throws -> Any? {
        var request = URLRequest(url: URL(string: "http://\(emulator.host):\(emulator.port)/\(path).json?ns=\(namespace!)")!)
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

    private func expectRefused(_ message: String, _ work: () async throws -> Void) async {
        do {
            try await work()
            XCTFail(message)
        } catch {
            XCTAssertEqual(error as? MerchantError, .notAllowed, message)
        }
    }

    // MARK: - The whole flow: invest → record sales → performance

    func testCampaignLifecycleAgainstTheRealRules() async throws {
        // Anonymous sign-in, as on first launch; signing in again keeps the same account.
        XCTAssertNil(Account.currentUserId)
        let uid = try await Account.signInAnonymously()
        let again = try await Account.signInAnonymously()
        XCTAssertEqual(again, uid, "An existing session is reused, not replaced")

        let store = RealtimeMerchantStore(userId: uid)
        let missing = try await store.loadProfile()
        XCTAssertNil(missing)
        try await store.createBusiness(profile: BusinessProfile(name: "Roast & Crumb Café", currency: "INR"))
        let profile = try await store.loadProfile()
        XCTAssertEqual(profile?.name, "Roast & Crumb Café")

        // Session details
        try await store.saveSession(SessionInfo.current(signedInAt: Account.createdAt))
        let session = try await admin("GET", "users/\(uid)/session") as? [String: Any]
        XCTAssertNotNil(session?["lastOpenedAt"] as? NSNumber)

        // The merchant's own products: one with a cost, one without.
        let coffee = Product(name: "Cold coffee", price: 220, cost: 60)
        let brownie = Product(name: "Walnut brownie", price: 120, kind: .product)
        try await store.saveProduct(coffee)
        try await store.saveProduct(brownie)
        let products = try await store.products()
        XCTAssertEqual(products.map(\.name), ["Cold coffee", "Walnut brownie"])
        XCTAssertNil(products.last?.cost)

        // A campaign with its investment, open-ended, promoting one product.
        var campaign = Campaign(name: "Instagram reels", channel: .socialMedia, investment: 1_000,
                                startDate: Calendar.current.startOfDay(for: .now), productIds: [coffee.id])
        try await store.saveCampaign(campaign)
        var campaigns = try await store.campaigns()
        XCTAssertEqual(campaigns.map(\.id), [campaign.id])
        XCTAssertNil(campaigns.first?.endDate)
        XCTAssertEqual(campaigns.first?.productIds, [coffee.id])

        // Record real sales and read them back.
        let first = Sale(campaignId: campaign.id, productId: coffee.id, productName: coffee.name,
                         unitPrice: 220, quantity: 3, unitCost: coffee.cost, date: .now)
        let second = Sale(campaignId: campaign.id, productId: brownie.id, productName: brownie.name,
                          unitPrice: 100, quantity: 2, date: .now.addingTimeInterval(-3_600))
        try await store.saveSale(first)
        try await store.saveSale(second)
        var sales = try await store.sales()
        XCTAssertEqual(sales.map(\.id), [first.id, second.id], "Newest first")
        XCTAssertEqual(sales.first?.total, 660)
        XCTAssertEqual(sales.first?.unitCost, 60)
        var result = Performance(investment: campaign.investment, sales: sales)
        XCTAssertEqual(result.revenue, 860)
        XCTAssertEqual(result.units, 5)
        XCTAssertEqual(result.averageSellingPrice, 172)
        XCTAssertEqual(result.roi ?? 0, -0.14, accuracy: 0.0001, "On revenue, because the brownie has no cost")

        // Edit a sale: same ID, new quantity.
        let edited = Sale(id: second.id, campaignId: campaign.id, productId: brownie.id, productName: brownie.name,
                          unitPrice: 100, quantity: 6, date: second.date, createdAt: second.createdAt)
        try await store.saveSale(edited)
        sales = try await store.sales()
        XCTAssertEqual(sales.count, 2)
        result = Performance(investment: campaign.investment, sales: sales)
        XCTAssertEqual(result.revenue, 1_260)
        XCTAssertTrue(result.isPaidBack)

        // More investment later.
        campaign.investment = 1_500
        try await store.saveCampaign(campaign)
        campaigns = try await store.campaigns()
        XCTAssertEqual(campaigns.first?.investment, 1_500)

        // The rules refuse bad data, and the store reports it clearly.
        await expectRefused("A negative investment is refused") {
            var bad = campaign
            bad.investment = -5
            try await store.saveCampaign(bad)
        }
        await expectRefused("A sale must belong to a campaign") {
            var bad = first
            bad.campaignId = ""
            try await store.saveSale(bad)
        }

        // Delete one sale, then the campaign together with the rest.
        try await store.deleteSale(id: first.id)
        sales = try await store.sales()
        XCTAssertEqual(sales.map(\.id), [second.id])
        let otherCampaign = Campaign(name: "Flyers", channel: .flyers, investment: 300, startDate: .now)
        try await store.saveCampaign(otherCampaign)
        let keep = Sale(campaignId: otherCampaign.id, productId: nil, productName: "Tea", unitPrice: 20, quantity: 1, date: .now)
        try await store.saveSale(keep)
        try await store.deleteCampaign(id: campaign.id)
        sales = try await store.sales()
        XCTAssertEqual(sales.map(\.id), [keep.id], "Only the deleted campaign's sales go")
        campaigns = try await store.campaigns()
        XCTAssertEqual(campaigns.map(\.id), [otherCampaign.id])

        // Products can be deleted; sales keep their own copy of the name.
        try await store.deleteProduct(id: brownie.id)
        let remaining = try await store.products()
        XCTAssertEqual(remaining.map(\.id), [coffee.id])

        // Deleting the business removes everything.
        try await store.deleteEverything()
        let gone = try await store.loadProfile()
        XCTAssertNil(gone)
        let everything = try await admin("GET", "users/\(uid)")
        XCTAssertTrue(everything is NSNull)
    }

    /// One anonymous user can never read or change another user's business.
    func testAnotherUserCantSeeTheBusiness() async throws {
        let owner = try await Account.signInAnonymously()
        let ownerStore = RealtimeMerchantStore(userId: owner)
        try await ownerStore.createBusiness(profile: BusinessProfile(name: "Roast & Crumb Café", currency: "INR"))
        let campaign = Campaign(name: "Secret", investment: 5_000, startDate: .now)
        try await ownerStore.saveCampaign(campaign)

        Account.signOut()
        let intruder = try await Account.signInAnonymously()
        XCTAssertNotEqual(intruder, owner, "Each install gets its own anonymous account")
        let snooping = RealtimeMerchantStore(userId: owner)
        await expectRefused("Reading another user's business must be refused") { _ = try await snooping.loadProfile() }
        await expectRefused("Reading another user's campaigns must be refused") { _ = try await snooping.campaigns() }
        await expectRefused("Deleting another user's business must be refused") { try await snooping.deleteEverything() }
        let stillThere = try await admin("GET", "users/\(owner)/campaigns/\(campaign.id)/investment") as? NSNumber
        XCTAssertEqual(stillThere?.doubleValue, 5_000)
    }

    func testBusinessesCantBeListed() async throws {
        let request = URLRequest(url: URL(string: "http://\(emulator.host):\(emulator.port)/users.json?shallow=true&ns=\(namespace!)")!)
        let (_, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 401, "Unauthenticated listing is denied")
    }
}
