import XCTest
@testable import Riberta

/// The company page after the splash: which link a shop gets from the database's `portal` node,
/// and which links may open inside the page.
final class PortalTests: XCTestCase {
    /// The node as the Firebase console holds it (the shape in firebase/portal.json).
    private let node: [String: Any] = [
        "enabled": true,
        "allowExternalHost": false,
        "urls": [
            "default": "https://rib-erta-web-dev.site/portal",
            "IN": "https://rib-erta-web-dev.site/in",
            "US": "https://rib-erta-web-dev.site/us",
            "GB": "https://rib-erta-web-dev.site/uk",
        ],
    ]

    private func settings(_ changes: (inout [String: Any]) -> Void = { _ in }) -> PortalSettings? {
        var value = node
        changes(&value)
        return PortalSettings(databaseValue: value)
    }

    func testEachCountryGetsItsOwnLinkAndEveryoneElseTheDefault() throws {
        let settings = try XCTUnwrap(settings())
        XCTAssertEqual(settings.route(country: "IN")?.url.absoluteString, "https://rib-erta-web-dev.site/in")
        XCTAssertEqual(settings.route(country: "US")?.url.absoluteString, "https://rib-erta-web-dev.site/us")
        XCTAssertEqual(settings.route(country: "GB")?.url.absoluteString, "https://rib-erta-web-dev.site/uk")
        XCTAssertEqual(settings.route(country: "in")?.url.absoluteString, "https://rib-erta-web-dev.site/in", "Any case")
        XCTAssertEqual(settings.route(country: " gb ")?.url.absoluteString, "https://rib-erta-web-dev.site/uk")
        XCTAssertEqual(settings.route(country: "NP")?.url.absoluteString, "https://rib-erta-web-dev.site/portal")
        XCTAssertEqual(settings.route(country: nil)?.url.absoluteString, "https://rib-erta-web-dev.site/portal")
        XCTAssertEqual(settings.route(country: "")?.url.absoluteString, "https://rib-erta-web-dev.site/portal")
    }

    func testCountryCodesInTheDatabaseCanBeAnyCase() throws {
        let settings = try XCTUnwrap(self.settings { $0["urls"] = ["Default": "https://rib-erta-web-dev.site/", "in": "https://rib-erta-web-dev.site/in"] })
        XCTAssertEqual(settings.route(country: "IN")?.url.absoluteString, "https://rib-erta-web-dev.site/in")
        XCTAssertEqual(settings.route(country: "US")?.url.absoluteString, "https://rib-erta-web-dev.site/")
    }

    func testTheDatabaseSwitchHidesThePage() {
        XCTAssertNil(settings { $0["enabled"] = false }?.route(country: "IN"))
        XCTAssertNil(settings { $0["enabled"] = "false" }?.route(country: "IN"), "Typed as text in the console")
        XCTAssertNotNil(settings { $0["enabled"] = nil }?.route(country: "IN"), "Left out: on (Remote Config decides)")
        XCTAssertNotNil(settings { $0["enabled"] = "true" }?.route(country: "IN"))
    }

    func testOnlyHttpsLinksAreUsedFallingBackToTheDefault() throws {
        let broken = try XCTUnwrap(settings {
            $0["urls"] = [
                "default": "https://rib-erta-web-dev.site/portal",
                "IN": "http://rib-erta-web-dev.site/in",          // not https
                "US": "javascript:alert(1)",
                "GB": "rib-erta-web-dev.site/uk",                 // no scheme
                "AE": "https://",                       // no host
                "NP": 42,                               // not text
                "LK": "  https://rib-erta-web-dev.site/lk  ",     // spaces are trimmed
            ]
        })
        for country in ["IN", "US", "GB", "AE", "NP"] {
            XCTAssertEqual(broken.route(country: country)?.url.absoluteString, "https://rib-erta-web-dev.site/portal", country)
        }
        XCTAssertEqual(broken.route(country: "LK")?.url.absoluteString, "https://rib-erta-web-dev.site/lk")

        XCTAssertNil(settings { $0["urls"] = ["IN": "http://rib-erta-web-dev.site/in"] }?.route(country: "IN"), "No usable link: no page")
        XCTAssertNil(settings { $0["urls"] = nil }?.route(country: "IN"))
    }

    func testNoNodeMeansNoPage() {
        XCTAssertNil(PortalSettings(databaseValue: nil))
        XCTAssertNil(PortalSettings(databaseValue: NSNull()))
        XCTAssertNil(PortalSettings(databaseValue: "https://rib-erta-web-dev.site"))
    }

    func testLinksToOtherSitesLeaveThePageUnlessAllowed() throws {
        let route = try XCTUnwrap(settings()?.route(country: "IN"))
        XCTAssertEqual(route.siteHost, "rib-erta-web-dev.site")
        for link in ["https://rib-erta-web-dev.site/about", "https://www.rib-erta-web-dev.site/", "https://shop.rib-erta-web-dev.site/cart", "https://RIB-ERTA-WEB-DEV.site/x"] {
            XCTAssertTrue(route.keepsInPage(URL(string: link)!), link)
        }
        for link in ["https://other.com/", "https://rib-erta-web-dev.site.evil.net/", "https://notrib-erta-web-dev.site/",
                     "http://rib-erta-web-dev.site/", "tel:+15551234567", "mailto:hi@rib-erta-web-dev.site"] {
            XCTAssertFalse(route.keepsInPage(URL(string: link)!), link)
        }

        // A www link in the database still covers the bare domain and its subdomains.
        let www = try XCTUnwrap(settings { $0["urls"] = ["default": "https://www.rib-erta-web-dev.site/"] }?.route(country: nil))
        XCTAssertTrue(www.keepsInPage(URL(string: "https://rib-erta-web-dev.site/")!))
        XCTAssertTrue(www.keepsInPage(URL(string: "https://help.rib-erta-web-dev.site/")!))

        let open = try XCTUnwrap(settings { $0["allowExternalHost"] = true }?.route(country: "IN"))
        XCTAssertNil(open.siteHost)
        XCTAssertTrue(open.keepsInPage(URL(string: "https://other.com/")!))
        XCTAssertFalse(open.keepsInPage(URL(string: "http://other.com/")!), "Still https only")
    }

    func testMovingToAnotherSiteKeepsLinksOnTheNewSite() throws {
        // The main site is down, so the console points everyone at a backup site.
        let route = try XCTUnwrap(settings { $0["urls"] = ["default": "https://backup-site.net/home"] }?.route(country: "IN"))
        XCTAssertEqual(route.url.absoluteString, "https://backup-site.net/home")
        XCTAssertTrue(route.keepsInPage(URL(string: "https://backup-site.net/news")!))
        XCTAssertFalse(route.keepsInPage(URL(string: "https://rib-erta-web-dev.site/")!))
    }

    func testRedirectsAndTheSitesOwnNavigationStayInThePage() throws {
        let route = try XCTUnwrap(settings()?.route(country: "IN"))
        let elsewhere = URL(string: "https://other-site.net/landing")!
        // A redirect (or a script, reload, Back, Home) to another https site: followed in the page.
        XCTAssertEqual(route.action(for: elsewhere, mainFrame: true, tapped: false), .load)
        // The page's own site, tapped or not.
        XCTAssertEqual(route.action(for: URL(string: "https://rib-erta-web-dev.site/about")!, mainFrame: true, tapped: true), .load)
        XCTAssertEqual(route.action(for: URL(string: "https://www.rib-erta-web-dev.site/")!, mainFrame: true, tapped: false), .load)
        // Frames inside the page (a video, a map) from anywhere, over https.
        XCTAssertEqual(route.action(for: URL(string: "https://www.youtube.com/embed/x")!, mainFrame: false, tapped: false), .load)
        XCTAssertEqual(route.action(for: URL(string: "about:blank")!, mainFrame: false, tapped: false), .load)
    }

    func testTappedLinksToOtherSitesFollowAllowExternalHost() throws {
        let elsewhere = URL(string: "https://policies.google.com/privacy")!
        let closed = try XCTUnwrap(settings()?.route(country: "IN"))
        XCTAssertEqual(closed.action(for: elsewhere, mainFrame: true, tapped: true), .openOutside, "Safari")
        let open = try XCTUnwrap(settings { $0["allowExternalHost"] = true }?.route(country: "IN"))
        XCTAssertEqual(open.action(for: elsewhere, mainFrame: true, tapped: true), .load, "Stays in the page")
    }

    func testEmailPhoneAndOtherAppsOpenOutside() throws {
        let route = try XCTUnwrap(settings()?.route(country: "IN"))
        // Drafts open even from the site's script (its contact form opens an email draft).
        for link in ["mailto:hello@rib-erta-web-dev.site?subject=Hi", "tel:+15551234567", "sms:+15551234567"] {
            XCTAssertEqual(route.action(for: URL(string: link)!, mainFrame: true, tapped: false), .openOutside, link)
        }
        // Plain http and other apps: only when tapped.
        for link in ["http://rib-erta-web-dev.site/", "whatsapp://send?text=hi", "itms-apps://apps.apple.com/app/id1"] {
            XCTAssertEqual(route.action(for: URL(string: link)!, mainFrame: true, tapped: true), .openOutside, link)
            XCTAssertEqual(route.action(for: URL(string: link)!, mainFrame: true, tapped: false), .ignore, link)
        }
        // Never: scripts as links, local files, or non-https frames.
        XCTAssertEqual(route.action(for: URL(string: "javascript:alert(1)")!, mainFrame: true, tapped: true), .ignore)
        XCTAssertEqual(route.action(for: URL(string: "file:///etc/hosts")!, mainFrame: true, tapped: true), .ignore)
        XCTAssertEqual(route.action(for: URL(string: "http://rib-erta-web-dev.site/frame")!, mainFrame: false, tapped: false), .ignore)
        XCTAssertEqual(route.action(for: URL(string: "mailto:a@b.c")!, mainFrame: false, tapped: false), .ignore)
    }

    func testSlowLookupsAreDroppedAfterTheTimeLimit() async {
        let started = ContinuousClock.now
        let slow: Int? = await PortalService.firstResult(within: .milliseconds(200)) {
            try? await Task.sleep(for: .seconds(5))
            return 1
        }
        XCTAssertNil(slow)
        XCTAssertLessThan(ContinuousClock.now - started, .seconds(2), "Doesn't wait for the slow lookup")

        let fast: Int? = await PortalService.firstResult(within: .seconds(5)) { 7 }
        XCTAssertEqual(fast, 7)
    }

    #if DEBUG
    func testTheDebugOverrideNeedsAnHttpsLink() {
        XCTAssertNil(PortalSettings(urls: ["DEFAULT": "none"]).route(country: "IN"), "-RBPortalURL none: no page")
        XCTAssertEqual(PortalSettings(urls: ["DEFAULT": "https://rib-erta-web-dev.site"]).route(country: "IN")?.url.absoluteString,
                       "https://rib-erta-web-dev.site")
    }
    #endif
}
