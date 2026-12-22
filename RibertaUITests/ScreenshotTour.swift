import XCTest

/// Walks through every screen with the sample sweet shop (kept in memory, no network) and saves
/// a screenshot of each, for a visual check. Skipped unless `TEST_RUNNER_RB_SHOTS_DIR` is set.
final class ScreenshotTour: XCTestCase {
    private var directory: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        guard let path = ProcessInfo.processInfo.environment["RB_SHOTS_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_RB_SHOTS_DIR to take the screenshot tour.")
        }
        directory = URL(fileURLWithPath: path).appending(path: "tour", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        continueAfterFailure = false
    }

    private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.8)   // let animations settle
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: directory.appending(path: "\(name).png"))
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func waitUntilGone(_ element: XCUIElement, timeout: TimeInterval = 10) {
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: element)
        wait(for: [gone], timeout: timeout)
    }

    private func launch(_ arguments: [String]) {
        app = XCUIApplication()
        // No company page unless a step asks for one, whatever the live switch says.
        app.launchArguments = arguments.contains("-RBPortalURL") ? arguments : arguments + ["-RBPortalURL", "none"]
        app.launch()
    }

    func testTour() throws {
        // The splash, held on screen.
        launch(["-RBHoldSplash", "YES"])
        XCTAssertTrue(app.descendants(matching: .any)["splash"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1.5)
        shot("00-splash")
        app.terminate()

        // The company page after the splash.
        launch(["-RBDemoSeed", "YES", "-RBIntroSeen", "YES", "-RBPortalURL", "https://rib-erta-web-dev.site/privacy-gdpr/"])
        XCTAssertTrue(app.buttons["portal-continue"].waitForExistence(timeout: 15))
        _ = app.webViews.staticTexts.firstMatch.waitForExistence(timeout: 15)
        shot("00-company-page")
        app.terminate()

        // The three intro screens, the setup screen and the place picker.
        launch(["-RBShowWelcome", "YES", "-RBShowIntro", "YES"])
        XCTAssertTrue(app.buttons["intro-next"].waitForExistence(timeout: 10))
        let titles = ["Ready-made designs for your shop", "Festivals from around the world", "Edit anything. Share anywhere."]
        for (page, title) in titles.enumerated() {
            XCTAssertTrue(app.staticTexts[title].waitForExistence(timeout: 5), "Intro page \(page + 1)")
            shot("01-intro-\(page + 1)")
            app.buttons["intro-next"].tap()
        }
        XCTAssertTrue(app.textFields["e.g. Sharma Sweets"].waitForExistence(timeout: 10))
        shot("01-setup")
        app.buttons["place-row"].tap()
        XCTAssertTrue(app.buttons["place-save"].waitForExistence(timeout: 5))
        shot("02-place-picker")
        app.buttons["place-save"].tap()
        XCTAssertTrue(app.textFields["e.g. Sharma Sweets"].waitForExistence(timeout: 5))
        app.terminate()

        // The sample shop in Pune, templates in Marathi.
        launch(["-RBDemoSeed", "YES", "-RBLanguage", "mr", "-RBIntroSeen", "YES"])
        XCTAssertTrue(app.buttons["format-square"].waitForExistence(timeout: 10))
        shot("03-home")
        app.swipeUp()
        shot("04-home-scrolled")
        app.swipeDown()

        app.buttons["format-portrait"].tap()
        XCTAssertTrue(app.buttons["template-blank"].waitForExistence(timeout: 10))
        shot("05-gallery-portrait")
        app.buttons["size-story"].swipeLeft()   // the size chips scroll sideways
        app.buttons["size-banner"].tap()
        shot("06-gallery-banner")
        app.buttons["size-poster"].tap()
        shot("06b-gallery-poster")
        app.buttons["size-story"].tap()

        // Editor: open a template, select text, try the panels.
        app.buttons["template-sale.mega"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["canvas"].waitForExistence(timeout: 10))
        shot("07-editor")
        let text = app.descendants(matching: .any).matching(identifier: "layer-text").element(boundBy: 1)
        text.tap()
        shot("08-editor-text-selected")
        for tool in ["font", "color", "style"] where app.buttons["tool-\(tool)"].exists {
            app.buttons["tool-\(tool)"].tap()
            shot("09-editor-\(tool)")
        }
        app.buttons["edit-text"].tap()
        shot("10-editor-typing")
        app.buttons["text-done"].tap()
        app.buttons["deselect"].tap()
        for tool in ["elements", "background", "brand", "layers"] where app.buttons["tool-\(tool)"].exists {
            app.buttons["tool-\(tool)"].tap()
            shot("11-editor-\(tool)")
            app.buttons["tool-\(tool)"].tap()
        }
        // Ask AI (the sample shop has ready-made ideas, so this works offline).
        app.buttons["ask-ai"].tap()
        XCTAssertTrue(app.buttons["ideas-ask"].waitForExistence(timeout: 5))
        shot("11m-ask-ai")
        app.buttons["ideas-ask"].tap()
        XCTAssertTrue(app.buttons["idea-apply-0"].waitForExistence(timeout: 10))
        shot("11n-ask-ai-ideas")
        app.buttons["idea-apply-0"].tap()
        shot("11o-ask-ai-added")
        app.buttons["deselect"].tap()

        app.buttons["editor-share"].tap()
        XCTAssertTrue(app.buttons["export-share"].waitForExistence(timeout: 10))
        shot("12-export")
        app.buttons["caption-ideas"].tap()
        XCTAssertTrue(app.buttons["ideas-ask"].waitForExistence(timeout: 5))
        app.buttons["ideas-ask"].tap()
        XCTAssertTrue(app.buttons["idea-copy-0"].waitForExistence(timeout: 10))
        shot("12b-caption-ideas")
        app.buttons["ideas-close"].tap()
        waitUntilGone(app.buttons["ideas-ask"])
        app.navigationBars["Share"].buttons["Done"].tap()
        waitUntilGone(app.buttons["export-share"])
        app.buttons["editor-close"].tap()

        // My designs and the brand kit.
        app.tabBars.buttons["My designs"].tap()
        shot("13-my-designs")
        app.tabBars.buttons["Brand"].tap()
        shot("14-brand")
        app.swipeUp()
        app.swipeUp()
        shot("14b-brand-bottom")
        app.swipeDown()
        app.swipeDown()
        app.buttons["edit-brand-kit"].tap()
        XCTAssertTrue(app.textFields["brand-name"].waitForExistence(timeout: 5))
        shot("15-brand-kit")
    }
}
