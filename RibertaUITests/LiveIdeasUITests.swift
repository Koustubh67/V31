import XCTest

/// Ask AI against the real Riberta Worker and Gemini, in the real app: set up a throwaway
/// shop (a real anonymous account), ask for ideas, put one on a design, then delete the shop,
/// which also deletes its account.
///
/// It uses the live Firebase project, so it only runs when `TEST_RUNNER_RB_LIVE_IDEAS=1` is set.
final class LiveIdeasUITests: XCTestCase {
    func testAskAIWithTheLiveServer() throws {
        guard ProcessInfo.processInfo.environment["RB_LIVE_IDEAS"] == "1" else {
            throw XCTSkip("Set TEST_RUNNER_RB_LIVE_IDEAS=1 to try Ask AI against the live server.")
        }
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-RBShowWelcome", "YES", "-RBIntroSeen", "YES", "-RBPortalURL", "none"]
        app.launch()

        let name = "Live AI Check \(Int.random(in: 100...999))"
        let nameField = app.textFields["e.g. Sharma Sweets"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 15))
        nameField.tap()
        nameField.typeText(name)
        app.buttons["Start"].tap()

        let square = app.buttons["format-square"]
        XCTAssertTrue(square.waitForExistence(timeout: 30), "Signed in and set up")
        // Runs even if a step below fails, so no test shop is left behind.
        addTeardownBlock { [unowned self] in self.deleteShop(app, name: name) }

        square.tap()
        let template = app.buttons["template-sale.mega"]
        XCTAssertTrue(template.waitForExistence(timeout: 10))
        template.tap()
        XCTAssertTrue(app.descendants(matching: .any)["canvas"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)

        app.buttons["ask-ai"].tap()
        let input = app.textViews["ideas-input"].exists ? app.textViews["ideas-input"] : app.textFields["ideas-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("Christmas sale, 25% off on all cakes")
        app.buttons["ideas-ask"].tap()
        let apply = app.buttons["idea-apply-0"]
        XCTAssertTrue(apply.waitForExistence(timeout: 45), "Ideas came back from the live server")
        let idea = app.staticTexts["idea-0"].label
        attach("live-ideas")
        apply.tap()
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "layer-text")
            .matching(NSPredicate(format: "label == %@", idea)).firstMatch.waitForExistence(timeout: 5),
                      "The idea is on the design")
        attach("live-idea-added")

        // Captions from the Share sheet.
        app.buttons["editor-share"].tap()
        let captions = app.buttons["caption-ideas"]
        XCTAssertTrue(captions.waitForExistence(timeout: 10))
        captions.tap()
        XCTAssertTrue(app.buttons["ideas-ask"].waitForExistence(timeout: 5))
        app.buttons["ideas-ask"].tap()
        XCTAssertTrue(app.buttons["idea-copy-0"].waitForExistence(timeout: 45), "Captions came back")
        attach("live-captions")
    }

    private func attach(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if let directory = ProcessInfo.processInfo.environment["RB_SHOTS_DIR"] {
            try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: directory).appending(path: "\(name).png"))
        }
    }

    /// Relaunches (still signed in), then Brand → Delete business → type the name → Delete permanently.
    private func deleteShop(_ app: XCUIApplication, name: String) {
        app.terminate()
        app.launchArguments = ["-RBPortalURL", "none"]
        app.launch()
        let brand = app.tabBars.buttons["Brand"]
        guard brand.waitForExistence(timeout: 30) else { return XCTFail("Couldn't reach Brand to delete the test shop \(name)") }
        brand.tap()
        let delete = app.buttons["Delete business"]
        for _ in 0..<4 where !delete.isHittable { app.swipeUp() }
        delete.tap()
        let confirmField = app.textFields[name]
        XCTAssertTrue(confirmField.waitForExistence(timeout: 5))
        confirmField.tap()
        confirmField.typeText(name)
        app.buttons["Delete permanently"].tap()
        XCTAssertTrue(app.textFields["e.g. Sharma Sweets"].waitForExistence(timeout: 30), "Deleted: back to setup")
    }
}
