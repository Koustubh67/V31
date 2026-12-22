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

    private func assertShape<T: Encodable>(_ value: T, allowed: Set<String>, required: Set<String>,
                                           file: StaticString = #filePath, line: UInt = #line) throws {
        let written = try keys(value)
        XCTAssertTrue(written.subtracting(allowed).isEmpty, "\(T.self) writes fields the rules reject: \(written.subtracting(allowed).sorted())", file: file, line: line)
        XCTAssertTrue(required.isSubset(of: written), "\(T.self) misses fields the rules require: \(required.subtracting(written).sorted())", file: file, line: line)
    }

    func testProfile() throws {
        try assertShape(BusinessProfile(name: "Test Café", currency: "INR"),
                        allowed: ["name", "currency", "createdAt", "updatedAt"],
                        required: ["name", "createdAt", "updatedAt"])
    }

    /// Profiles saved by earlier versions (with phone, colours, templates…) still open.
    func testOlderProfileStillDecodes() throws {
        let object: [String: Any] = ["name": "Old Café", "category": "cafe", "whatsapp": "9876543210", "accentColor": "#B45309",
                                     "currency": "INR", "templateId": "cafe", "createdAt": 1_700_000_000_000, "updatedAt": 1_700_000_000_000]
        let profile = try DatabaseCoding.decode(BusinessProfile.self, from: object)
        XCTAssertEqual(profile.name, "Old Café")
        XCTAssertEqual(try DatabaseCoding.decode(BusinessProfile.self, from: ["name": "Just a name"]).currency, "INR")
    }

    func testProduct() throws {
        try assertShape(Product(name: "Cold coffee", price: 220, cost: 60, kind: .product),
                        allowed: ["id", "name", "price", "cost", "kind", "createdAt"],
                        required: ["id", "name", "price", "createdAt"])
        XCTAssertFalse(try keys(Product(name: "Tea", price: 20)).contains("cost"), "No cost: the field is left out")
        XCTAssertEqual(Set(ProductKind.allCases.map(\.rawValue)), ["product", "service"])
    }

    func testCampaign() throws {
        let campaign = Campaign(name: "Diwali hoarding", channel: .hoarding, investment: 18_000, startDate: .now,
                                endDate: .now.addingTimeInterval(86_400), productIds: ["a", "b"])
        try assertShape(campaign,
                        allowed: ["id", "name", "channel", "investment", "startDate", "endDate", "productIds", "createdAt", "updatedAt"],
                        required: ["id", "name", "channel", "investment", "startDate", "createdAt", "updatedAt"])
        XCTAssertFalse(try keys(Campaign(name: "Open", investment: 0, startDate: .now)).contains("endDate"))
        XCTAssertEqual(Set(CampaignChannel.allCases.map(\.rawValue)),
                       ["poster", "hoarding", "flyers", "newspaper", "socialMedia", "onlineAds", "radio", "event", "other"])
    }

    func testSale() throws {
        let sale = Sale(campaignId: UUID().uuidString, productId: UUID().uuidString, productName: "Tea",
                        unitPrice: 20, quantity: 2, unitCost: 5, date: .now)
        try assertShape(sale,
                        allowed: ["id", "campaignId", "productId", "productName", "unitPrice", "quantity", "unitCost", "date", "total", "createdAt"],
                        required: ["id", "campaignId", "productName", "unitPrice", "quantity", "date", "total", "createdAt"])
        let object = try XCTUnwrap(DatabaseCoding.encode(sale) as? [String: Any])
        XCTAssertEqual((object["quantity"] as? NSNumber)?.intValue, 2, "Quantity is a whole number")
    }

    @MainActor
    func testSession() throws {
        let session = SessionInfo.current(signedInAt: .now.addingTimeInterval(-86_400))
        try assertShape(session, allowed: ["signedInAt", "lastOpenedAt", "appVersion", "osVersion", "device"],
                        required: ["signedInAt", "lastOpenedAt"])
        XCTAssertLessThanOrEqual(session.appVersion.count, 40)
        XCTAssertLessThanOrEqual(session.osVersion.count, 40)
        XCTAssertLessThanOrEqual(session.device.count, 60)
    }

    func testDatesAreStoredAsWholeMilliseconds() throws {
        let date = Date(timeIntervalSince1970: 1_773_558_000.123_456)
        let sale = Sale(campaignId: "c", productId: nil, productName: "Tea", unitPrice: 20, quantity: 1, date: date, createdAt: date)
        let object = try XCTUnwrap(DatabaseCoding.encode(sale) as? [String: Any])
        XCTAssertEqual((object["date"] as? NSNumber)?.int64Value, 1_773_558_000_123)
        let decoded = try DatabaseCoding.decode(Sale.self, from: object)
        XCTAssertEqual(decoded.date.timeIntervalSince1970, 1_773_558_000.123, accuracy: 0.000_5)
    }

    /// The Realtime Database drops empty lists, so a campaign with no products must still load.
    func testCampaignLoadsWithoutItsProductList() throws {
        var object = try XCTUnwrap(DatabaseCoding.encode(Campaign(name: "Flyers", investment: 500, startDate: .now)) as? [String: Any])
        object.removeValue(forKey: "productIds")
        XCTAssertEqual(try DatabaseCoding.decode(Campaign.self, from: object).productIds, [])
    }

    /// Campaigns and sales from the earlier poster-designer version have a different shape; they're
    /// skipped rather than shown wrongly.
    func testEarlierVersionRecordsAreNotMistakenForNewOnes() {
        let oldCampaign: [String: Any] = ["id": "x", "title": "Poster", "format": "poster", "spend": 100,
                                          "startDate": 1_700_000_000_000, "endDate": 1_700_000_000_000]
        XCTAssertThrowsError(try DatabaseCoding.decode(Campaign.self, from: oldCampaign))
        let oldSale: [String: Any] = ["id": "y", "date": 1_700_000_000_000, "total": 40, "paymentMethod": "cash",
                                      "items": [["name": "Tea", "quantity": 2, "unitPrice": 20]]]
        XCTAssertThrowsError(try DatabaseCoding.decode(Sale.self, from: oldSale))
    }
}
