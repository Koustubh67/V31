import UIKit
import XCTest
@testable import Riberta

/// Brand → Appearance is put on the whole window, and stays there: a screen's own look wins only
/// while it shows, and if anything else changes the window, the chosen look comes back.
@MainActor
final class WindowAppearanceTests: XCTestCase {
    private func window() throws -> UIWindow {
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 100, height: 100)
        window.isHidden = false
        addTeardownBlock { window.isHidden = true }
        return window
    }

    func testTheChosenLookIsPutBackWhenSomethingElseChangesTheWindow() throws {
        let window = try window()
        let probe = WindowAppearance.Probe()
        probe.style = .light
        window.addSubview(probe)
        XCTAssertEqual(window.overrideUserInterfaceStyle, .light, "Set when the probe joins the window")

        // What `.preferredColorScheme(.dark)` used to do behind the app's back.
        window.overrideUserInterfaceStyle = .dark
        probe.updateTraitsIfNeeded()
        XCTAssertEqual(window.overrideUserInterfaceStyle, .light, "Light again")
    }

    func testFollowingTheIPhoneIsLeftAlone() throws {
        let window = try window()
        let probe = WindowAppearance.Probe()
        probe.style = AppearanceMode.system.interfaceStyle
        window.addSubview(probe)
        XCTAssertEqual(window.overrideUserInterfaceStyle, .unspecified)

        window.overrideUserInterfaceStyle = .dark
        probe.updateTraitsIfNeeded()
        XCTAssertEqual(window.overrideUserInterfaceStyle, .unspecified, "System follows the iPhone")
    }
}
