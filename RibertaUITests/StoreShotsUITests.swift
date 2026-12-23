import XCTest

/// Raw App Store captures, in dark mode, of the showcase bakery (`-RBShowcase YES`: a US shop in
/// English, kept in memory, no network). Skipped unless `SCREENSHOT_DIR` is set. Run on an
/// iPhone 16 Pro or iPhone 17 simulator, which capture at 1206 × 2622 (the App Store's 6.3" size),
/// with the status bar set to 9:41 and a full battery (see docs/release-kit/README.md):
///
///     TEST_RUNNER_SCREENSHOT_DIR="$PWD/docs/app-store/raw" xcodebuild test \
///       -project Riberta.xcodeproj -scheme Riberta -configuration Debug \
///       -destination 'platform=iOS Simulator,name=iPhone 16 Pro' \
///       -only-testing:RibertaUITests/StoreShotsUITests
///
/// Each capture is named without a number (`home.png`); `make-store-screenshots.swift` adds the
/// order from `docs/app-store/captions.json`.
final class StoreShotsUITests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        guard let path = ProcessInfo.processInfo.environment["SCREENSHOT_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_SCREENSHOT_DIR to capture the App Store screenshots.")
        }
        directory = URL(fileURLWithPath: path)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    /// The showcase bakery in dark mode: no Firebase, no company page, no intro, no "sample" banner.
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-RBDemoSeed", "YES", "-RBShowcase", "YES", "-RBOffline", "YES", "-RBIntroSeen", "YES",
            "-RBPortalURL", "none", "-RBAppearance", "dark",
        ] + extra
        app.launch()
        return app
    }

    /// Waits for Home, then for the splash to finish fading (taps during the fade are lost).
    private func waitForHome(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["format-square"].waitForExistence(timeout: 20), "Home")
        Thread.sleep(forTimeInterval: 1.5)
    }

    /// Opens the newest sample design (Happy New Year · Festive sale) in the editor.
    private func openEditor(_ app: XCUIApplication) {
        XCTAssertTrue(app.descendants(matching: .any)["canvas"].waitForExistence(timeout: 20), "Editor")
        Thread.sleep(forTimeInterval: 1)
    }

    /// The canvas text layer whose words contain `words`.
    private func textLayer(_ app: XCUIApplication, containing words: String) -> XCUIElement {
        let layer = app.descendants(matching: .any).matching(identifier: "layer-text")
            .matching(NSPredicate(format: "label CONTAINS[c] %@", words)).firstMatch
        XCTAssertTrue(layer.waitForExistence(timeout: 5), "Text layer \"\(words)\"")
        return layer
    }

    private func capture(_ app: XCUIApplication, _ name: String, settle: TimeInterval = 1.5) {
        Thread.sleep(forTimeInterval: settle)   // let animations and previews finish
        let shot = app.screenshot()
        XCTAssertNoThrow(try shot.pngRepresentation.write(to: directory.appending(path: "\(name).png")))
        let attachment = XCTAttachment(screenshot: shot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    // MARK: - Shots

    /// Create: the sizes, festivals coming up, kinds of template.
    func testHome() {
        let app = launch()
        waitForHome(app)
        capture(app, "home")
    }

    /// Sale & offers templates, already filled in with the shop's name, phone and colour.
    func testTemplates() {
        let app = launch()
        waitForHome(app)
        app.buttons["category-sale"].tap()
        XCTAssertTrue(app.buttons["size-portrait"].waitForExistence(timeout: 10))
        app.buttons["size-portrait"].tap()
        capture(app, "templates", settle: 2.5)
    }

    /// A festival's four looks.
    func testFestival() {
        let app = launch()
        waitForHome(app)
        app.buttons["All festivals"].tap()
        let festival = app.staticTexts["Valentine's Day"]
        XCTAssertTrue(festival.waitForExistence(timeout: 5))
        festival.tap()
        XCTAssertTrue(app.buttons["size-portrait"].waitForExistence(timeout: 10))
        app.buttons["size-portrait"].tap()
        capture(app, "festival", settle: 2.5)
    }

    /// The editor with the headline selected and the font panel open.
    func testEditor() {
        let app = launch(["-RBScreen", "editor"])
        openEditor(app)
        textLayer(app, containing: "FESTIVE").tap()
        XCTAssertTrue(app.buttons["tool-font"].waitForExistence(timeout: 5))
        app.buttons["tool-font"].tap()
        capture(app, "editor")
    }

    /// Ask AI with a typed request and its ideas.
    func testAskAI() {
        let app = launch(["-RBScreen", "editor"])
        openEditor(app)
        app.buttons["ask-ai"].tap()
        let input = app.textViews["ideas-input"].exists ? app.textViews["ideas-input"] : app.textFields["ideas-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        input.tap()
        input.typeText("New Year sale, 20% off all cakes")
        app.buttons["ideas-ask"].tap()   // also closes the keyboard
        XCTAssertTrue(app.buttons["idea-apply-0"].waitForExistence(timeout: 10))
        capture(app, "ask-ai", settle: 2)
    }

    /// Share: image, Photos, print PDF, smaller JPG, and a caption from AI.
    func testShare() {
        let app = launch(["-RBScreen", "editor"])
        openEditor(app)
        app.buttons["editor-share"].tap()
        XCTAssertTrue(app.buttons["export-share"].waitForExistence(timeout: 10))
        capture(app, "share", settle: 2)
    }
}
