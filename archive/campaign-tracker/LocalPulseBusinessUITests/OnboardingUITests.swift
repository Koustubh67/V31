import XCTest

/// The whole workflow, end to end in the real app: type a name and tap Start (anonymous
/// sign-in), create a campaign with its investment, add a product while recording a real sale,
/// and see revenue and payback update. Relaunching opens the business again with nothing to type.
/// Finally the business is deleted from Settings.
///
/// Needs the Auth and Database emulators with the rules loaded (run the integration tests
/// first, or see README → Tests), and `TEST_RUNNER_LP_DATABASE_EMULATOR=127.0.0.1:9000`
/// plus `TEST_RUNNER_LP_AUTH_EMULATOR=127.0.0.1:9099`. Skipped otherwise.
final class OnboardingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func element(_ app: XCUIApplication, labelContains text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func testStartCreateACampaignAndRecordASale() throws {
        let env = ProcessInfo.processInfo.environment
        guard let database = env["LP_DATABASE_EMULATOR"], let auth = env["LP_AUTH_EMULATOR"] else {
            throw XCTSkip("Start the emulators and set TEST_RUNNER_LP_DATABASE_EMULATOR and TEST_RUNNER_LP_AUTH_EMULATOR.")
        }
        let app = XCUIApplication()
        app.launchEnvironment = ["LP_DATABASE_EMULATOR": database, "LP_AUTH_EMULATOR": auth]
        app.launch()

        // 1. First launch: one screen, only the name is needed.
        let name = "UI Test Tea Stall \(Int.random(in: 100...999))"
        let nameField = app.textFields["e.g. Sharma Tea Stall"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 15), "The setup screen shows on first launch")
        XCTAssertFalse(app.buttons["Start"].isEnabled, "Start waits for a name")
        nameField.tap()
        nameField.typeText(name)
        app.buttons["Start"].tap()

        // 2. The business opens on the welcome card. Create a campaign: name, type, investment.
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 20), "Overview shows the new business")
        app.buttons["Create your first campaign"].tap()
        let campaignName = app.textFields["e.g. Diwali hoarding on MG Road"]
        XCTAssertTrue(campaignName.waitForExistence(timeout: 5))
        campaignName.tap()
        campaignName.typeText("Station hoarding")
        app.buttons["Hoarding"].tap()
        let investment = app.textFields["investment-field"]
        investment.tap()
        investment.typeText("1000")
        app.buttons["Create campaign"].tap()

        // 3. Record a sale, adding the product on the way: 4 × 250 = 1,000.
        let record = app.buttons["Record sale"]
        XCTAssertTrue(record.waitForExistence(timeout: 10))
        record.tap()
        app.buttons["Add what you sold"].tap()
        let productName = app.textFields["e.g. Cold coffee"]
        XCTAssertTrue(productName.waitForExistence(timeout: 5))
        productName.tap()
        productName.typeText("Masala chai")
        let price = app.textFields["price-field"]
        price.tap()
        price.typeText("250")
        app.buttons["Add product"].tap()
        let more = app.buttons["More"]
        XCTAssertTrue(more.waitForExistence(timeout: 5))
        more.tap(); more.tap(); more.tap()
        let save = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Save sale' AND label CONTAINS '1,000'")).firstMatch
        XCTAssertTrue(save.waitForExistence(timeout: 5), "The button shows the total, 4 × 250")
        save.tap()

        // 4. The numbers update at once: revenue equals the investment, so it's paid back.
        XCTAssertTrue(element(app, labelContains: "Investment paid back").waitForExistence(timeout: 10))
        XCTAssertTrue(element(app, labelContains: "Masala chai").exists, "The sale shows under recent sales")

        // 5. Relaunch: still signed in, and the sale is still there.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 20), "The session is remembered")
        XCTAssertFalse(nameField.exists)
        XCTAssertTrue(element(app, labelContains: "Investment paid back").waitForExistence(timeout: 10), "Data loads from the database")

        // 6. Settings shows the account, then delete the business.
        app.tabBars.buttons["Settings"].tap()
        XCTAssertTrue(app.staticTexts["Signed in"].waitForExistence(timeout: 5))
        app.buttons["Delete business"].tap()
        let confirm = app.textFields[name]
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        confirm.typeText(name)
        app.buttons["Delete permanently"].tap()
        XCTAssertTrue(app.textFields["e.g. Sharma Tea Stall"].waitForExistence(timeout: 20), "Back to setup after deleting")
    }
}
