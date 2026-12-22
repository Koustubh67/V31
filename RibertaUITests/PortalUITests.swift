import XCTest

/// The company page after the splash screen. `-RBPortalURL` stands in for the Remote Config
/// switch and the database links, so this doesn't depend on the live project's settings.
/// It loads the company's own site, so it needs a network connection.
final class PortalUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheCompanyPageShowsAfterTheSplashAndContinueOpensTheApp() {
        let app = XCUIApplication()
        app.launchArguments = ["-RBDemoSeed", "YES", "-RBIntroSeen", "YES", "-RBPortalURL", "https://rib-erta-web-dev.site/privacy-gdpr/"]
        app.launch()

        let continueButton = app.buttons["portal-continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 20), "The page shows, with Continue")
        // The page loads behind the splash, so it's ready the moment the splash goes.
        XCTAssertTrue(app.webViews.staticTexts.firstMatch.exists, "Already loaded when the splash goes")
        XCTAssertFalse(app.descendants(matching: .any)["splash"].exists)
        XCTAssertFalse(app.buttons["format-square"].exists, "The app waits behind the page")
        XCTAssertFalse(app.buttons["portal-back"].isEnabled, "Nothing to go back to yet")

        continueButton.tap()
        XCTAssertTrue(app.buttons["format-square"].waitForExistence(timeout: 10), "Continue opens the app")
        XCTAssertFalse(continueButton.exists)
    }

    func testAnErrorPageStaysOpenWithBackHomeAndRefresh() {
        let app = XCUIApplication()
        // A page the site doesn't have: it answers 404 with its own error page.
        app.launchArguments = ["-RBDemoSeed", "YES", "-RBIntroSeen", "YES", "-RBPortalURL", "https://rib-erta-web-dev.site/no-such-page/"]
        app.launch()

        let continueButton = app.buttons["portal-continue"]
        XCTAssertTrue(continueButton.waitForExistence(timeout: 15))
        XCTAssertTrue(app.webViews.staticTexts.firstMatch.waitForExistence(timeout: 15), "The 404 page is shown")
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(continueButton.exists, "Still open after a 404")
        XCTAssertFalse(app.buttons["format-square"].exists)
        XCTAssertTrue(app.buttons["portal-back"].exists)
        XCTAssertTrue(app.buttons["portal-home"].isEnabled)

        app.buttons["portal-reload"].tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(continueButton.exists, "Refresh keeps it open")
        app.buttons["portal-home"].tap()
        Thread.sleep(forTimeInterval: 2)
        XCTAssertTrue(continueButton.exists, "Home keeps it open")

        continueButton.tap()
        XCTAssertTrue(app.buttons["format-square"].waitForExistence(timeout: 10))
    }

    func testARedirectIsFollowedInThePage() {
        let app = XCUIApplication()
        // Without the trailing slash, the site answers 301 → /privacy-gdpr/.
        app.launchArguments = ["-RBDemoSeed", "YES", "-RBIntroSeen", "YES",
                               "-RBPortalURL", "https://rib-erta-web-dev.site/privacy-gdpr"]
        app.launch()

        XCTAssertTrue(app.buttons["portal-continue"].waitForExistence(timeout: 15))
        let destination = app.webViews.staticTexts.containing(NSPredicate(format: "label CONTAINS[c] 'GDPR'")).firstMatch
        XCTAssertTrue(destination.waitForExistence(timeout: 20), "The page it redirects to is shown")
        XCTAssertTrue(app.buttons["portal-continue"].exists)
        XCTAssertFalse(app.buttons["format-square"].exists)
    }

    func testAPageThatCantLoadGoesStraightToTheApp() {
        let app = XCUIApplication()
        // .invalid never resolves, like a site that's down.
        app.launchArguments = ["-RBDemoSeed", "YES", "-RBIntroSeen", "YES", "-RBPortalURL", "https://portal.invalid/"]
        app.launch()
        XCTAssertTrue(app.buttons["format-square"].waitForExistence(timeout: 30), "No dead end: on to the app")
        XCTAssertFalse(app.buttons["portal-continue"].exists)
    }

    func testNoPageWhenItIsOff() {
        let app = XCUIApplication()
        app.launchArguments = ["-RBDemoSeed", "YES", "-RBIntroSeen", "YES", "-RBPortalURL", "none"]
        app.launch()
        XCTAssertTrue(app.buttons["format-square"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["portal-continue"].exists)
    }
}
