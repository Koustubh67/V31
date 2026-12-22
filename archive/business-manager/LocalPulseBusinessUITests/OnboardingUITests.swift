import XCTest

/// The first-run experience, end to end in the real app: type a name, tap Start, and the app
/// signs in anonymously and opens the business. Relaunching opens it again with nothing to type
/// (the session is remembered). Finally the business is deleted from Settings.
///
/// Needs the Auth and Database emulators with the rules loaded (run the integration tests
/// first, or see README → Tests), and `TEST_RUNNER_LP_DATABASE_EMULATOR=127.0.0.1:9000`
/// plus `TEST_RUNNER_LP_AUTH_EMULATOR=127.0.0.1:9099`. Skipped otherwise.
final class OnboardingUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testStartWithJustANameAndStaySignedIn() throws {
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

        // 2. The business opens straight away.
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 20), "Home shows the new business")

        // 3. Relaunch: still signed in, no setup screen.
        app.terminate()
        app.launch()
        XCTAssertTrue(app.staticTexts[name].waitForExistence(timeout: 20), "The session is remembered")
        XCTAssertFalse(nameField.exists)

        // 4. Settings shows the account, then delete the business.
        app.buttons["Settings"].tap()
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
