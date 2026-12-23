import XCTest

/// The whole workflow, end to end in the real app: go through the intro, type a name and tap
/// Start (anonymous sign-in), look at a template without changing it (it isn't kept), change a
/// template's headline, close the editor, find the design in My designs, relaunch (it's still
/// there, loaded from the database), then delete it.
///
/// Needs the Auth and Database emulators and `TEST_RUNNER_RB_DATABASE_EMULATOR=127.0.0.1:9000`
/// plus `TEST_RUNNER_RB_AUTH_EMULATOR=127.0.0.1:9099` (see README → Tests). Skipped otherwise,
/// so it never creates accounts in the real Firebase project.
final class DesignFlowUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func element(_ app: XCUIApplication, labelContains text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    func testMakeEditAndKeepADesign() throws {
        let env = ProcessInfo.processInfo.environment
        guard let database = env["RB_DATABASE_EMULATOR"], let auth = env["RB_AUTH_EMULATOR"] else {
            throw XCTSkip("Start the emulators and set TEST_RUNNER_RB_DATABASE_EMULATOR and TEST_RUNNER_RB_AUTH_EMULATOR.")
        }
        try loadRules(database: database)
        let app = XCUIApplication()
        app.launchEnvironment = ["RB_DATABASE_EMULATOR": database, "RB_AUTH_EMULATOR": auth]
        app.launchArguments = ["-RBShowWelcome", "YES", "-RBShowIntro", "YES"]   // always start from the intro
        app.launch()

        // 1. First launch: three intro screens, then one setup screen where only the name is needed.
        let next = app.buttons["intro-next"]
        XCTAssertTrue(next.waitForExistence(timeout: 15), "The intro shows on first launch")
        for title in ["Ready-made designs for your shop", "Festivals from around the world", "Edit anything. Share anywhere."] {
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), "Intro page: \(title)")
            next.tap()
        }
        let name = "UI Test Sweets \(Int.random(in: 100...999))"
        let nameField = app.textFields["e.g. Sharma Sweets"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 10), "The setup screen follows the intro")
        XCTAssertTrue(element(app, labelContains: "United States").exists, "New shops start in the United States")
        XCTAssertFalse(app.buttons["Start"].isEnabled, "Start waits for a name")
        app.buttons["place-row"].tap()
        let placeSave = app.buttons["place-save"]
        XCTAssertTrue(placeSave.waitForExistence(timeout: 5), "The place sheet has its own Continue button")
        placeSave.tap()
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText(name)
        app.buttons["Start"].tap()

        // 2. Home: pick a size and look at a template, then close it without changes.
        let square = app.buttons["format-square"]
        XCTAssertTrue(square.waitForExistence(timeout: 20), "Home opens after setup")
        XCTAssertTrue(element(app, labelContains: name).exists, "Home shows the business")
        square.tap()
        let template = app.buttons["template-sale.mega"]
        XCTAssertTrue(template.waitForExistence(timeout: 10))
        template.tap()
        XCTAssertTrue(app.descendants(matching: .any)["canvas"].waitForExistence(timeout: 10), "The editor opens")
        Thread.sleep(forTimeInterval: 1)
        app.buttons["editor-close"].tap()
        app.tabBars.buttons["My designs"].tap()
        XCTAssertTrue(app.staticTexts["No designs yet"].waitForExistence(timeout: 10),
                      "Only looking at a template doesn't add it to My designs")
        app.tabBars.buttons["Create"].tap()

        // Open it again, this time to change it.
        if !template.waitForExistence(timeout: 3) {
            XCTAssertTrue(square.waitForExistence(timeout: 5))
            square.tap()
        }
        XCTAssertTrue(template.waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)   // let the gallery settle after switching tabs
        template.tap()

        // 3. The editor: select the headline, retype it.
        let canvas = app.descendants(matching: .any)["canvas"]
        if !canvas.waitForExistence(timeout: 5) { template.tap() }   // a tap during layout can be lost
        XCTAssertTrue(canvas.waitForExistence(timeout: 10), "The editor opens")
        let headline = app.descendants(matching: .any).matching(identifier: "layer-text")
            .matching(NSPredicate(format: "label CONTAINS[c] 'sale'")).firstMatch
        XCTAssertTrue(headline.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)   // let the editor finish sliding in
        headline.tap()
        let editText = app.buttons["edit-text"]
        if !editText.waitForExistence(timeout: 3) { headline.tap() }
        XCTAssertTrue(editText.waitForExistence(timeout: 5), "Selecting text shows its tools")
        editText.tap()
        let input = app.descendants(matching: .any)["text-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 10), "Typing opens")
        // The keyboard opens with the cursor after the existing text.
        input.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 30))
        input.typeText("DIWALI DHAMAKA")
        app.buttons["text-done"].tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "layer-text")
            .matching(NSPredicate(format: "label == 'DIWALI DHAMAKA'")).firstMatch.waitForExistence(timeout: 5),
                      "The canvas shows the new text")
        app.buttons["editor-close"].tap()

        // 4. My designs has it.
        app.tabBars.buttons["My designs"].tap()
        let saved = element(app, labelContains: "Mega sale")
        XCTAssertTrue(saved.waitForExistence(timeout: 10), "The design is listed")

        // 5. Relaunch: still signed in, and the design is loaded from the database.
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.buttons["format-square"].waitForExistence(timeout: 20), "The session is remembered")
        XCTAssertFalse(nameField.exists)
        app.tabBars.buttons["My designs"].tap()
        XCTAssertTrue(element(app, labelContains: "Mega sale").waitForExistence(timeout: 15), "Loaded from the database")

        // 6. Open it again: the edit was saved.
        element(app, labelContains: "Mega sale").tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "layer-text")
            .matching(NSPredicate(format: "label == 'DIWALI DHAMAKA'")).firstMatch.waitForExistence(timeout: 10),
                      "The changed headline was saved")
        app.buttons["editor-close"].tap()

        // 7. Delete it.
        let tile = element(app, labelContains: "Mega sale")
        XCTAssertTrue(tile.waitForExistence(timeout: 5))
        tile.press(forDuration: 1.2)
        let delete = app.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 5))
        delete.tap()
        // Wait for the confirmation itself; the menu's own Delete button lingers while it closes.
        XCTAssertTrue(app.staticTexts["Delete this design?"].waitForExistence(timeout: 5))
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete'")).element(boundBy: 0)
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: element(app, labelContains: "Mega sale"))
        waitForExpectations(timeout: 10)
    }
}

extension XCTestCase {
    /// Loads `firebase/database.rules.json` into the emulator for the app's database.
    func loadRules(database: String) throws {
        let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        // Config/Debug/ in the repo; Config/ in the release kit's Debug folder.
        let plist = try XCTUnwrap(["Config/Debug", "Config"].lazy
            .compactMap { NSDictionary(contentsOf: root.appending(path: "\($0)/GoogleService-Info.plist")) }.first)
        let url = try XCTUnwrap(URL(string: try XCTUnwrap(plist["DATABASE_URL"] as? String)))
        let namespace = try XCTUnwrap(url.host?.components(separatedBy: ".").first)
        var request = URLRequest(url: URL(string: "http://\(database)/.settings/rules.json?ns=\(namespace)")!)
        request.httpMethod = "PUT"
        request.setValue("Bearer owner", forHTTPHeaderField: "Authorization")
        request.httpBody = try Data(contentsOf: root.appending(path: "firebase/database.rules.json"))
        let done = expectation(description: "rules loaded")
        var status = 0
        URLSession.shared.dataTask(with: request) { _, response, _ in
            status = (response as? HTTPURLResponse)?.statusCode ?? 0
            done.fulfill()
        }.resume()
        wait(for: [done], timeout: 10)
        XCTAssertEqual(status, 200, "Couldn't load the rules into the emulator")
    }
}
