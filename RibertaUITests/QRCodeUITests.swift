import XCTest

/// Adds a QR code to a design in the sample shop (in memory, no network), then changes it.
final class QRCodeUITests: XCTestCase {
    func testAddAndChangeAQRCode() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-RBDemoSeed", "YES", "-RBShowcase", "YES", "-RBOffline", "YES", "-RBIntroSeen", "YES",
            "-RBPortalURL", "none", "-RBAppearance", "dark", "-RBScreen", "editor",
        ]
        app.launch()
        XCTAssertTrue(app.descendants(matching: .any)["canvas"].waitForExistence(timeout: 20), "Editor")
        Thread.sleep(forTimeInterval: 1)
        attach(app, "1-toolbar")

        app.buttons["add-qr"].tap()
        let input = app.textFields["qr-input"]
        XCTAssertTrue(input.waitForExistence(timeout: 5))
        let apply = app.buttons["qr-apply"]
        XCTAssertFalse(apply.isEnabled, "Nothing to add yet")
        input.tap()
        input.typeText("goldencrust.example.com/menu")
        XCTAssertTrue(app.images["qr-preview"].waitForExistence(timeout: 5))
        attach(app, "2-sheet")
        apply.tap()

        let code = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'QR code' AND identifier == 'layer-image'")).firstMatch
        XCTAssertTrue(code.waitForExistence(timeout: 5), "It's on the design")
        let change = app.buttons["change-qr"]
        XCTAssertTrue(change.waitForExistence(timeout: 5), "And selected, with its own tools")
        Thread.sleep(forTimeInterval: 1)
        attach(app, "3-on-design")

        change.tap()
        XCTAssertTrue(app.segmentedControls["qr-kind"].waitForExistence(timeout: 5))
        app.segmentedControls["qr-kind"].buttons["Phone"].tap()
        XCTAssertTrue(app.images["qr-preview"].waitForExistence(timeout: 5), "The shop's phone number is filled in")
        attach(app, "4-phone")
        apply.tap()
        XCTAssertTrue(change.waitForExistence(timeout: 5))
        app.buttons["Undo"].tap()
        app.buttons["Undo"].tap()
        XCTAssertFalse(code.exists, "Undo takes back the change, then the code")
    }

    private func attach(_ app: XCUIApplication, _ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
