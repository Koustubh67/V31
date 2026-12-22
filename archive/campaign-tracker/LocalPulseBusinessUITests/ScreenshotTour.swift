import XCTest

/// Walks through every screen with the sample café and saves a screenshot of each, for design
/// review. Skipped unless `TEST_RUNNER_LP_SHOTS_DIR` is set, e.g. `/tmp/lp-shots`.
final class ScreenshotTour: XCTestCase {
    private var directory: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        guard let path = ProcessInfo.processInfo.environment["LP_SHOTS_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_LP_SHOTS_DIR to a folder to save screenshots.")
        }
        directory = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        continueAfterFailure = true
        app = XCUIApplication()
        app.launchArguments = ["-LPDemoSeed", "YES"]
        app.launch()
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.9)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: directory.appendingPathComponent("\(name).png"))
    }

    func testTour() {
        XCTAssertTrue(app.staticTexts["Roast & Crumb Café"].waitForExistence(timeout: 10))
        shot("01-overview")
        app.swipeUp(); shot("02-overview")
        app.swipeUp(); shot("03-overview")
        app.swipeUp(); shot("04-overview")

        app.tabBars.buttons["Campaigns"].tap()
        shot("05-campaigns")
        app.swipeUp(); shot("06-campaigns")
        app.swipeDown(); app.swipeDown()

        let card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Diwali hoarding'")).firstMatch
        if card.waitForExistence(timeout: 5) {
            card.tap()
            shot("07-detail")
            app.swipeUp(); shot("08-detail")
            app.swipeUp(); shot("09-detail")
            app.swipeUp(); shot("10-detail")
            app.swipeUp(); shot("11-detail")
            app.navigationBars.buttons.firstMatch.tap()
        }

        let flyers = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'College flyers'")).firstMatch
        if flyers.waitForExistence(timeout: 5) {
            flyers.tap()
            app.buttons["Record sale"].firstMatch.tap()
            shot("12-record")
            let product = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Cappuccino'")).firstMatch
            if product.waitForExistence(timeout: 3) { product.tap() }
            let more = app.buttons["More"]
            if more.exists { more.tap(); more.tap() }
            shot("13-record-filled")
            app.buttons["Cancel"].tap()
            app.navigationBars.buttons.firstMatch.tap()
        }

        app.buttons["New campaign"].tap()
        shot("14-new-campaign")
        app.swipeUp(); shot("15-new-campaign")
        app.buttons["Cancel"].tap()

        app.tabBars.buttons["Settings"].tap()
        shot("16-settings")

        app.terminate()
        app.launchArguments = ["-LPShowWelcome", "YES"]
        app.launch()
        shot("00-welcome")
    }
}
