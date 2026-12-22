import XCTest
@testable import Riberta

/// Runs the real anonymous sign-in and `RealtimeMerchantStore` against the Auth and Realtime
/// Database emulators, with the real security rules loaded, and saves every template through
/// them. Skipped unless the emulators are running and the test is started with
/// `TEST_RUNNER_RB_DATABASE_EMULATOR=127.0.0.1:9000` and `TEST_RUNNER_RB_AUTH_EMULATOR=127.0.0.1:9099`
/// (see README → Tests).
@MainActor
final class RealtimeStoreIntegrationTests: XCTestCase {
    private var emulator: (host: String, port: Int)!
    private var namespace: String!

    override func setUp() async throws {
        // The app starts Firebase from its launch task; make sure it has, whichever runs first.
        _ = FirebaseBootstrap.configureIfAvailable()
        guard let emulator = FirebaseBootstrap.databaseEmulator, FirebaseBootstrap.authEmulator != nil,
              let namespace = FirebaseBootstrap.databaseNamespace else {
            throw XCTSkip("Set TEST_RUNNER_RB_DATABASE_EMULATOR=127.0.0.1:9000 and TEST_RUNNER_RB_AUTH_EMULATOR=127.0.0.1:9099, and start the emulators, to run these.")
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
        var request = URLRequest(url: URL(string: "http://\(emulator.host):\(emulator.port)/.settings/rules.json?ns=\(namespace!)")!)
        request.httpMethod = "PUT"
        request.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        request.httpBody = try Data(contentsOf: RulesChecker.fileURL)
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

    private func profile(language: String = "mr") -> BusinessProfile {
        BusinessProfile(name: "Shree Krishna Sweets", phone: "98220 12345", address: "FC Road, Pune", handle: "@shreekrishna",
                        brandColor: "#C2410C", country: "IN", region: "MH", language: language)
    }

    // MARK: - The whole flow

    func testBusinessAndDesignsAgainstTheRealRules() async throws {
        // Anonymous sign-in, as on first launch; signing in again keeps the same account.
        XCTAssertNil(Account.currentUserId)
        let uid = try await Account.signInAnonymously()
        let again = try await Account.signInAnonymously()
        XCTAssertEqual(again, uid, "An existing session is reused, not replaced")

        let store = RealtimeMerchantStore(userId: uid)
        let missing = try await store.loadProfile()
        XCTAssertNil(missing)

        // One-screen setup: just a name. The app fills in colour, country and language.
        let created = BusinessProfile(name: "Shree Krishna Sweets", country: "IN", region: "MH").sanitized()
        try await store.createBusiness(profile: created)
        let loaded = try await store.loadProfile()
        XCTAssertEqual(loaded?.name, "Shree Krishna Sweets")
        XCTAssertEqual(loaded?.language, "mr")

        // The brand kit.
        try await store.saveProfile(profile().sanitized())
        let branded = try await store.loadProfile()
        XCTAssertEqual(branded?.phone, "98220 12345")
        XCTAssertEqual(branded?.brandColor, "#C2410C")

        try await store.saveSession(SessionInfo.current(signedInAt: Account.createdAt))
        let session = try await admin("GET", "users/\(uid)/session") as? [String: Any]
        XCTAssertNotNil(session?["lastOpenedAt"] as? NSNumber)

        // Every generic template and one of each festival style, across sizes and languages,
        // is accepted by the real rules and reads back unchanged.
        let languages = TemplateLanguage.all.map(\.code)
        var templates = TemplateLibrary.generic
        for (index, festival) in Festivals.all.enumerated() {
            templates.append(TemplateLibrary.templates(for: festival)[index % FestivalTemplates.styles.count])
        }
        var expected: [String: Design] = [:]
        for (index, template) in templates.enumerated() {
            let format = DesignFormat.allCases[index % DesignFormat.allCases.count]
            let language = languages[index % languages.count]
            let ctx = TemplateContext(format: format, language: language, brand: profile(language: language), hasLogo: index.isMultiple(of: 2))
            let design = template.makeDesign(ctx).sanitized()
            do {
                try await store.saveDesign(design)
            } catch {
                XCTFail("\(template.id) \(format) \(language) was refused: \(error)")
            }
            expected[design.id] = design
        }
        let designs = try await store.designs()
        XCTAssertEqual(designs.count, expected.count)
        for design in designs {
            let original = try XCTUnwrap(expected[design.id])
            XCTAssertEqual(design.layers, original.layers, "\(original.templateId ?? "") layers changed on the way back")
            XCTAssertEqual(design.background, original.background)
            XCTAssertEqual(design.name, original.name)
            XCTAssertEqual(design.format, original.format)
            XCTAssertEqual(design.language, original.language)
        }

        // Editing: move a layer, change text, save again.
        var edited = try XCTUnwrap(designs.first)
        edited.layers[0].x += 25
        if let text = edited.layers.firstIndex(where: { $0.kind == .text }) { edited.layers[text].text = "आजच भेट द्या" }
        try await store.saveDesign(edited.sanitized())
        let reloaded = try await store.designs().first { $0.id == edited.id }
        XCTAssertEqual(reloaded?.layers, edited.layers)

        // A blank design with no layers.
        let blank = TemplateLibrary.blank(format: .banner, language: "en")
        try await store.saveDesign(blank.sanitized())

        // The rules refuse what the app must never write, and the store says so clearly.
        await expectRefused("An invalid colour is refused") {
            var bad = blank
            bad.background.color = "red"
            try await store.saveDesign(bad)
        }
        await expectRefused("A broken layer is refused") {
            var bad = blank
            bad.layers = [DesignLayer(kind: .shape, x: 1, y: 1, width: 0, height: 1)]
            try await store.saveDesign(bad)
        }

        // Deleting one design, then the whole business.
        try await store.deleteDesign(id: blank.id)
        let afterDelete = try await store.designs()
        XCTAssertFalse(afterDelete.contains { $0.id == blank.id })
        XCTAssertEqual(afterDelete.count, expected.count)

        try await store.deleteEverything()
        let gone = try await store.loadProfile()
        XCTAssertNil(gone)
        let everything = try await admin("GET", "users/\(uid)")
        XCTAssertTrue(everything is NSNull)
    }

    /// One anonymous user can never read or change another user's business or designs.
    func testAnotherUserCantSeeTheBusiness() async throws {
        let owner = try await Account.signInAnonymously()
        let ownerStore = RealtimeMerchantStore(userId: owner)
        try await ownerStore.createBusiness(profile: profile().sanitized())
        let design = TemplateLibrary.megaSale.makeDesign(TemplateContext(format: .square, language: "mr", brand: profile())).sanitized()
        try await ownerStore.saveDesign(design)

        Account.signOut()
        let intruder = try await Account.signInAnonymously()
        XCTAssertNotEqual(intruder, owner, "Each install gets its own anonymous account")
        let snooping = RealtimeMerchantStore(userId: owner)
        await expectRefused("Reading another user's business must be refused") { _ = try await snooping.loadProfile() }
        await expectRefused("Reading another user's designs must be refused") { _ = try await snooping.designs() }
        await expectRefused("Changing another user's design must be refused") {
            var hijacked = design
            hijacked.name = "Hijacked"
            try await snooping.saveDesign(hijacked)
        }
        await expectRefused("Deleting another user's business must be refused") { try await snooping.deleteEverything() }
        let stillThere = try await admin("GET", "users/\(owner)/designs/\(design.id)/name") as? String
        XCTAssertEqual(stillThere, design.name)
    }

    func testBusinessesCantBeListed() async throws {
        let request = URLRequest(url: URL(string: "http://\(emulator.host):\(emulator.port)/users.json?shallow=true&ns=\(namespace!)")!)
        let (_, response) = try await URLSession.shared.data(for: request)
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 401, "Unauthenticated listing is denied")
    }
}
