import XCTest

/// Brand → Location & language, for a shop outside India.
final class BrandPlaceUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testThePickerOpensOnTheShopsOwnPlaceAndListsItsLanguages() {
        let app = XCUIApplication()
        // A sample shop in the United States, in English (the sample shop is normally in India).
        app.launchArguments = ["-RBDemoSeed", "YES", "-RBIntroSeen", "YES", "-RBPortalURL", "none",
                               "-RBCountry", "US", "-RBLanguage", "en"]
        app.launch()

        app.openTab("Brand")
        let place = app.buttons["brand-place"]
        XCTAssertTrue(place.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["United States"].exists)
        XCTAssertFalse(app.staticTexts["How your data is protected"].exists, "Removed from Brand")

        // Opens on the shop's own place, not India.
        place.tap()
        let summary = app.staticTexts["place-summary"]
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        XCTAssertEqual(summary.label, "United States · English")
        XCTAssertTrue(app.buttons["language-en"].exists)
        XCTAssertFalse(app.buttons["language-hi"].exists, "A US shop isn't shown Indian languages")
        XCTAssertFalse(app.buttons["language-gu"].exists)

        // Every language is still there under Other languages.
        app.buttons["Other languages"].tap()
        XCTAssertTrue(app.buttons["language-hi"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["language-gu"].exists)

        // Saving without changes keeps the United States (it used to switch the shop to India).
        app.buttons["place-save"].tap()
        XCTAssertTrue(place.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["United States"].exists)
        XCTAssertFalse(app.staticTexts["India"].exists)

        // Choosing India shows India's languages first.
        place.tap()
        XCTAssertTrue(summary.waitForExistence(timeout: 5))
        app.buttons["place-country"].tap()
        app.buttons["India"].firstMatch.tap()
        XCTAssertTrue(app.buttons["language-hi"].waitForExistence(timeout: 5))
        XCTAssertEqual(summary.label, "India · हिन्दी")
        app.buttons["Cancel"].tap()
        XCTAssertTrue(app.staticTexts["United States"].waitForExistence(timeout: 5), "Cancel changes nothing")
    }
}

/// Brand → Appearance: System follows the iPhone, Light and Dark override it, sheets follow, and
/// the choice is kept. Checked on screen pixels, not only on the picker.
///
/// The iPhone's own light/dark setting is changed only while the app is open, and only when it
/// differs (see `openTab`).
final class BrandAppearanceUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
        setIPhone(.light)
    }

    override func tearDown() {
        setIPhone(.light)
    }

    private func setIPhone(_ appearance: XCUIDevice.Appearance) {
        if XCUIDevice.shared.appearance != appearance { XCUIDevice.shared.appearance = appearance }
    }

    func testSystemLightAndDark() {
        let app = XCUIApplication()
        // No -RBAppearance here: a launch argument would hide what the picker saves.
        app.launchArguments = ["-RBDemoSeed", "YES", "-RBIntroSeen", "YES", "-RBPortalURL", "none"]
        app.launch()

        app.openTab("Brand")
        let picker = app.segmentedControls["appearance-picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.buttons["System"].tap()
        XCTAssertTrue(picker.buttons["System"].isSelected)
        XCTAssertTrue(screenIs(dark: false), "System follows the iPhone (light)")
        setIPhone(.dark)
        XCTAssertTrue(screenIs(dark: true), "System follows the iPhone when it turns dark")

        picker.buttons["Light"].tap()
        XCTAssertTrue(picker.buttons["Light"].isSelected)
        XCTAssertTrue(screenIs(dark: false), "Light even though the iPhone is dark")

        // Sheets follow it too.
        app.buttons["edit-brand-kit"].tap()
        XCTAssertTrue(app.textFields["brand-name"].waitForExistence(timeout: 5))
        XCTAssertTrue(screenIs(dark: false), "The brand kit sheet is light too")
        app.buttons["Cancel"].tap()

        setIPhone(.light)
        picker.buttons["Dark"].tap()
        XCTAssertTrue(picker.buttons["Dark"].isSelected)
        XCTAssertTrue(screenIs(dark: true), "Dark even though the iPhone is light")

        // Kept after a relaunch.
        app.terminate()
        app.launch()
        app.openTab("Brand")
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        XCTAssertTrue(picker.buttons["Dark"].isSelected, "The choice is kept")
        XCTAssertTrue(screenIs(dark: true), "Still dark after a relaunch")

        // Back to System: follows the iPhone again (light) without a relaunch.
        picker.buttons["System"].tap()
        XCTAssertTrue(screenIs(dark: false), "System follows the iPhone again")
    }

    /// The intro is always dark; choosing Light must still hold for the app after it.
    func testTheDarkIntroDoesNotUndoLight() {
        let app = XCUIApplication()
        app.launchArguments = ["-RBDemoSeed", "YES", "-RBShowIntro", "YES", "-RBPortalURL", "none",
                               "-RBAppearance", "light"]
        app.launch()

        let skip = app.buttons["intro-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 10))
        // With the iPhone dark, a reset to "follow the iPhone" after the intro would show as dark.
        setIPhone(.dark)
        skip.tap()

        app.openTab("Brand")
        XCTAssertTrue(app.segmentedControls["appearance-picker"].waitForExistence(timeout: 5))
        XCTAssertTrue(screenIs(dark: false), "Light again after the intro")
    }

    /// Deleting the business goes back to the (dark) intro while the delete sheet is still on
    /// screen. Light must still hold afterwards, on setup and in the new shop. Needs the emulators
    /// (see `DesignFlowUITests`); skipped otherwise.
    func testDeletingTheBusinessKeepsLight() throws {
        let env = ProcessInfo.processInfo.environment
        guard let database = env["RB_DATABASE_EMULATOR"], let auth = env["RB_AUTH_EMULATOR"] else {
            throw XCTSkip("Start the emulators and set TEST_RUNNER_RB_DATABASE_EMULATOR and TEST_RUNNER_RB_AUTH_EMULATOR.")
        }
        try loadRules(database: database)
        let app = XCUIApplication()
        app.launchEnvironment = ["RB_DATABASE_EMULATOR": database, "RB_AUTH_EMULATOR": auth]
        // No -RBIntroSeen: deleting must be able to bring the intro back.
        app.launchArguments = ["-RBShowWelcome", "YES", "-RBShowIntro", "YES", "-RBPortalURL", "none",
                               "-RBAppearance", "light"]
        app.launch()

        let skip = app.buttons["intro-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 15))
        skip.tap()
        let nameField = app.textFields["e.g. Sharma Sweets"]
        let name = "Light Test \(Int.random(in: 100...999))"
        createShop(app, nameField: nameField, name: name)

        app.openTab("Brand")
        // With the iPhone dark, a reset to "follow the iPhone" would show as dark.
        setIPhone(.dark)
        XCTAssertTrue(screenIs(dark: false), "Light while the iPhone is dark")
        let deleteRow = app.buttons["Delete business"]
        for _ in 0..<6 where !deleteRow.isHittable { app.swipeUp() }
        deleteRow.tap()
        let confirmField = app.textFields[name]
        XCTAssertTrue(confirmField.waitForExistence(timeout: 5))
        confirmField.tap()
        confirmField.typeText(name)
        app.buttons["Delete permanently"].tap()

        XCTAssertTrue(skip.waitForExistence(timeout: 20), "Deleting goes back to the intro")
        skip.tap()
        XCTAssertTrue(nameField.waitForExistence(timeout: 10))
        XCTAssertTrue(screenIs(dark: false, atY: 0.6), "Setup is light after deleting")

        createShop(app, nameField: nameField, name: name)
        app.openTab("Brand")
        XCTAssertTrue(screenIs(dark: false), "The new shop is light too")
    }

    private func createShop(_ app: XCUIApplication, nameField: XCUIElement, name: String) {
        XCTAssertTrue(nameField.waitForExistence(timeout: 10))
        nameField.tap()
        nameField.typeText(name)
        app.buttons["Start"].tap()
        XCTAssertTrue(app.buttons["format-square"].waitForExistence(timeout: 20), "Home opens after setup")
    }

    /// Waits up to 3 s for the background at the left edge (outside the inset list rows), halfway
    /// down unless told otherwise, to be dark or light.
    private func screenIs(dark: Bool, atY y: CGFloat = 0.5) -> Bool {
        let deadline = Date().addingTimeInterval(3)
        repeat {
            let level = brightness(of: XCUIScreen.main.screenshot().image, atX: 0.01, y: y)
            if dark ? level < 0.25 : level > 0.75 { return true }
            Thread.sleep(forTimeInterval: 0.2)
        } while Date() < deadline
        return false
    }

    /// 0 (black) … 1 (white), at a point given as fractions of the image's width and height.
    private func brightness(of image: UIImage, atX fx: CGFloat, y fy: CGFloat) -> CGFloat {
        guard let cg = image.cgImage else { return -1 }
        var pixel = [UInt8](repeating: 0, count: 4)
        let drawn = pixel.withUnsafeMutableBytes { bytes -> Bool in
            guard let context = CGContext(data: bytes.baseAddress, width: 1, height: 1, bitsPerComponent: 8,
                                          bytesPerRow: 4, space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            let x = Int(fx * CGFloat(cg.width)), y = Int(fy * CGFloat(cg.height))
            // Core Graphics counts rows from the bottom.
            context.draw(cg, in: CGRect(x: -x, y: y - cg.height + 1, width: cg.width, height: cg.height))
            return true
        }
        guard drawn else { return -1 }
        return (CGFloat(pixel[0]) + CGFloat(pixel[1]) + CGFloat(pixel[2])) / (3 * 255)
    }
}

extension XCUIApplication {
    /// Opens a tab and waits until it's selected. After the iPhone's light/dark setting changes, the
    /// simulator drops the first tap of the next launch, so this taps again when the tab didn't open.
    func openTab(_ name: String, file: StaticString = #filePath, line: UInt = #line) {
        let tab = tabBars.buttons[name]
        XCTAssertTrue(tab.waitForExistence(timeout: 10), file: file, line: line)
        for _ in 0..<3 {
            tab.tap()
            let deadline = Date().addingTimeInterval(2)
            repeat {
                if tab.isSelected { return }
                Thread.sleep(forTimeInterval: 0.2)
            } while Date() < deadline
        }
        XCTFail("The \(name) tab didn't open", file: file, line: line)
    }
}
