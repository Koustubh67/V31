import XCTest
@testable import LocalPulseBusiness

/// `firebase/database.rules.json` whitelists every record's fields (`"$other": false`) and enum
/// values. If a model gains a field or case the rules don't know, writes would be rejected on
/// merchants' phones, so these tests fail first. Update both together.
final class DatabaseShapeTests: XCTestCase {
    /// Exactly what `RealtimeMerchantStore` writes (nil optionals are left out).
    private func keys<T: Encodable>(_ value: T) throws -> Set<String> {
        guard let object = try DatabaseCoding.encode(value) as? [String: Any] else { return [] }
        return Set(object.keys)
    }

    private func assertAllowed<T: Encodable>(_ value: T, _ allowed: Set<String>, file: StaticString = #filePath, line: UInt = #line) throws {
        let extra = try keys(value).subtracting(allowed)
        XCTAssertTrue(extra.isEmpty, "\(T.self) writes fields the rules reject: \(extra.sorted())", file: file, line: line)
    }

    private func profile() -> BusinessProfile {
        BusinessProfile(name: "Test Café", category: .cafe, tagline: "Hi", phone: "9876543210",
                        address: "1 Main Road", city: "Pune", openingHours: "9–5", accentColor: "#B45309", currency: "INR",
                        templateId: "cafe", createdAt: .now, updatedAt: .now)
    }

    func testProfile() throws {
        let profile = profile()
        try assertAllowed(profile, ["name", "category", "tagline", "phone", "address", "city", "openingHours",
                                    "accentColor", "currency", "templateId", "createdAt", "updatedAt"])
        XCTAssertNotNil(profile.accentColor.range(of: "^#[0-9A-Fa-f]{6}$", options: .regularExpression))
    }

    /// Profiles saved by an older version (WhatsApp, time zone, web address) still open.
    func testOlderProfileStillDecodes() throws {
        var object = try XCTUnwrap(DatabaseCoding.encode(profile()) as? [String: Any])
        object["whatsapp"] = "9876543210"
        object["timeZone"] = "Asia/Kolkata"
        object["publicSlug"] = "abcdefghij"
        XCTAssertEqual(try DatabaseCoding.decode(BusinessProfile.self, from: object).name, "Test Café")
    }

    /// Only the name is needed; everything else fills in.
    func testProfileWithJustANameDecodes() throws {
        let decoded = try DatabaseCoding.decode(BusinessProfile.self, from: ["name": "Sharma Tea Stall"])
        XCTAssertEqual(decoded.name, "Sharma Tea Stall")
        XCTAssertEqual(decoded.phone, "")
        XCTAssertEqual(decoded.currency, "INR")
    }

    @MainActor
    func testSession() throws {
        let session = SessionInfo.current(signedInAt: .now.addingTimeInterval(-86_400))
        try assertAllowed(session, ["signedInAt", "lastOpenedAt", "appVersion", "osVersion", "device"])
        let object = try XCTUnwrap(DatabaseCoding.encode(session) as? [String: Any])
        XCTAssertNotNil(object["signedInAt"] as? NSNumber, "Dates are stored as numbers")
        XCTAssertNotNil(object["lastOpenedAt"] as? NSNumber)
        XCTAssertLessThanOrEqual(session.appVersion.count, 40)
        XCTAssertLessThanOrEqual(session.osVersion.count, 40)
        XCTAssertLessThanOrEqual(session.device.count, 60)
        XCTAssertEqual(try DatabaseCoding.decode(SessionInfo.self, from: object).device, session.device)
    }

    func testDatesAreStoredAsWholeMilliseconds() throws {
        let date = Date(timeIntervalSince1970: 1_773_558_000.123_456)
        let sale = Sale(date: date, items: [SaleItem(productId: nil, name: "Tea", quantity: 1, unitPrice: 20, unitCost: nil)],
                        paymentMethod: .cash)
        let object = try XCTUnwrap(DatabaseCoding.encode(sale) as? [String: Any])
        let stored = try XCTUnwrap(object["date"] as? NSNumber)
        XCTAssertEqual(stored.int64Value, 1_773_558_000_123)
        XCTAssertEqual(DatabaseCoding.milliseconds(date), 1_773_558_000_123)
        let decoded = try DatabaseCoding.decode(Sale.self, from: object)
        XCTAssertEqual(decoded.date.timeIntervalSince1970, 1_773_558_000.123, accuracy: 0.000_5)
        XCTAssertEqual(decoded, Sale(id: sale.id, date: decoded.date, items: sale.items, paymentMethod: .cash))
    }

    /// The Realtime Database drops empty lists and maps, so records must still load without them.
    func testRecordsLoadWhenEmptyCollectionsAreMissing() throws {
        var campaign = try XCTUnwrap(DatabaseCoding.encode(Campaign.blank(format: .poster, style: .festive)) as? [String: Any])
        campaign.removeValue(forKey: "featuredProductIds")
        campaign.removeValue(forKey: "details")
        XCTAssertNoThrow(try DatabaseCoding.decode(Campaign.self, from: campaign))

        var expense = try XCTUnwrap(DatabaseCoding.encode(Expense(id: "E1", date: .now, amount: 5, category: .rent, note: "")) as? [String: Any])
        expense.removeValue(forKey: "note")
        XCTAssertEqual(try DatabaseCoding.decode(Expense.self, from: expense).note, "")
    }

    func testCatalogue() throws {
        let allowed: Set = ["id", "name", "category", "price", "cost", "kind", "durationMinutes", "isActive", "sortOrder", "createdAt"]
        for template in TemplateLibrary.businessTemplates {
            for product in template.makeProducts() {
                try assertAllowed(product, allowed)
            }
        }
        XCTAssertEqual(Set(ProductKind.allCases.map(\.rawValue)), ["product", "service"])
    }

    func testSalesExpensesAndCustomers() throws {
        let sale = Sale(date: .now, items: [SaleItem(productId: "P1", name: "Tea", quantity: 2, unitPrice: 20, unitCost: 5)],
                        discount: 5, paymentMethod: .upi, customerId: UUID().uuidString, campaignId: UUID().uuidString, note: "Hi")
        try assertAllowed(sale, ["id", "date", "items", "discount", "total", "paymentMethod", "customerId", "campaignId", "note"])
        XCTAssertEqual(Set(PaymentMethod.allCases.map(\.rawValue)), ["cash", "upi", "card", "other"])

        let expense = Expense(id: UUID().uuidString, date: .now, amount: 100, category: .rent, note: "")
        try assertAllowed(expense, ["id", "date", "amount", "category", "note"])
        XCTAssertEqual(Set(ExpenseCategory.allCases.map(\.rawValue)),
                       ["stock", "rent", "salaries", "utilities", "marketing", "maintenance", "other"])

        let customer = Customer(name: "Asha", birthday: .now, lastVisitAt: .now)
        try assertAllowed(customer, ["id", "name", "phone", "note", "birthday", "createdAt", "visitCount", "totalSpend", "lastVisitAt"])
    }

    func testCampaign() throws {
        let campaign = Campaign.blank(format: .banner, style: .priceBoard)
        try assertAllowed(campaign, ["id", "title", "format", "style", "palette", "headline", "subheadline", "offerText", "details",
                                     "callToAction", "featuredProductIds", "showContact", "startDate", "endDate",
                                     "placement", "spend", "createdAt", "updatedAt"])
        XCTAssertTrue(try keys(campaign).isSuperset(of: ["id", "format", "style", "palette", "showContact", "startDate", "endDate",
                                                         "spend", "createdAt", "updatedAt"]), "Fields the rules require")
        XCTAssertEqual(Set(DesignFormat.allCases.map(\.rawValue)), ["poster", "story", "square", "banner", "landscape"])
        XCTAssertEqual(Set(DesignStyle.allCases.map(\.rawValue)),
                       ["boldOffer", "festive", "minimal", "spotlight", "grandOpening", "priceBoard"])
        XCTAssertEqual(Set(DesignPaletteID.allCases.map(\.rawValue)),
                       ["brand", "sunset", "ocean", "forest", "midnight", "festive", "clean"])
    }
}
