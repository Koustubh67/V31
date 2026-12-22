import XCTest
@testable import LocalPulse

final class DeepLinkTests: XCTestCase {
    func testCustomSchemeStorefrontLink() {
        XCTAssertEqual(DeepLink.businessId(from: URL(string: "localpulse://s/roast-and-crumb")!), "roast-and-crumb")
    }

    func testUniversalLinkStorefrontPath() {
        XCTAssertEqual(DeepLink.businessId(from: URL(string: "https://example.com/s/biz_101")!), "biz_101")
    }

    func testOptionalTabQueryOpensASection() {
        XCTAssertEqual(DeepLink.section(from: URL(string: "localpulse://s/cafe?tab=menu")!), .menu)
        XCTAssertEqual(DeepLink.section(from: URL(string: "localpulse://s/salon?tab=Book")!), .book)
        XCTAssertNil(DeepLink.section(from: URL(string: "localpulse://s/cafe?tab=admin")!))
        XCTAssertEqual(DeepLink.businessId(from: URL(string: "localpulse://s/cafe?tab=menu")!), "cafe")
    }

    func testRejectsUnexpectedShapesAndCharacters() {
        XCTAssertNil(DeepLink.businessId(from: URL(string: "localpulse://s/")!))
        XCTAssertNil(DeepLink.businessId(from: URL(string: "localpulse://x/biz")!))
        XCTAssertNil(DeepLink.businessId(from: URL(string: "localpulse://s/biz/extra")!))
        XCTAssertNil(DeepLink.businessId(from: URL(string: "http://example.com/s/biz")!))
        XCTAssertNil(DeepLink.businessId(from: URL(string: "localpulse://s/..%2Forders")!))
        XCTAssertFalse(DeepLink.isValidIdentifier(String(repeating: "a", count: 65)))
    }
}

final class InputRulesTests: XCTestCase {
    func testNamesAreTrimmedAndLengthLimited() {
        XCTAssertEqual(InputRules.cleanedName("  Asha "), "Asha")
        XCTAssertNil(InputRules.cleanedName("   "))
        XCTAssertNil(InputRules.cleanedName(String(repeating: "x", count: 41)))
    }

    func testPhoneNumbers() {
        XCTAssertEqual(InputRules.cleanedPhone("+91 98765 43210"), "+91 98765 43210")
        XCTAssertEqual(InputRules.cleanedPhone("(022) 4000-5678"), "(022) 4000-5678")
        XCTAssertNil(InputRules.cleanedPhone("12345"))
        XCTAssertNil(InputRules.cleanedPhone("call me maybe"))
        XCTAssertNil(InputRules.cleanedPhone("+-() +-() +-()"))
    }

    func testVoucherCodesUseUnambiguousCharacters() {
        for _ in 0..<200 {
            let code = VoucherCode.make()
            XCTAssertEqual(code.count, 6)
            XCTAssertTrue(code.allSatisfy { !"01OIL".contains($0) })
        }
    }

    func testOrderIdsAreUppercaseV4UUIDsAsRulesExpect() {
        let id = UUID().uuidString
        XCTAssertNotNil(id.range(of: "^[0-9A-F]{8}-[0-9A-F]{4}-4[0-9A-F]{3}-[89AB][0-9A-F]{3}-[0-9A-F]{12}$",
                                 options: .regularExpression))
    }
}
