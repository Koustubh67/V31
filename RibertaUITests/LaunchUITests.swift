import XCTest

/// What opening the app looks like for a shop that already exists (the sample shop, offline):
/// the three intro screens once per install, then the shop.
final class LaunchUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testAnExistingShopSeesTheSplashThenTheIntroOnce() {
        let app = XCUIApplication()
        // -RBShowIntro forgets that the intro was seen, like a fresh install.
        app.launchArguments = ["-RBDemoSeed", "YES", "-RBShowIntro", "YES"]
        app.launch()

        // (The splash itself is checked with timed screenshots: `launch()` waits for the app to
        // settle, which takes longer than the splash, so it can't be asserted reliably here.)
        let next = app.buttons["intro-next"]
        XCTAssertTrue(next.waitForExistence(timeout: 10), "An existing shop sees the intro on a new install")
        XCTAssertFalse(app.textFields["e.g. Sharma Sweets"].exists, "No setup: the shop already exists")
        XCTAssertTrue(app.staticTexts["Ready-made designs for your shop"].exists)
        app.buttons["intro-skip"].tap()
        XCTAssertTrue(app.buttons["format-square"].waitForExistence(timeout: 10), "Skip goes to the shop")

        // Next launch: splash, then straight into the shop.
        app.terminate()
        app.launchArguments = ["-RBDemoSeed", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["format-square"].waitForExistence(timeout: 10))
        XCTAssertFalse(next.exists, "The intro shows only once")
    }
}
