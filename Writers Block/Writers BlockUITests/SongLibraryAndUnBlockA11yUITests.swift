import XCTest

final class SongLibraryAndUnBlockA11yUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testCollapsedFeatherMenuHidesArmsAndIdleUnBlockHasNoCharacterPollution() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-reset-state"]
        app.launch()

        let welcomeNewSong = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "New Song")).firstMatch
        if welcomeNewSong.waitForExistence(timeout: 5) {
            welcomeNewSong.tap()
        }

        // Symptom B regression: idle UnBlock button should not expose per-letter or 00:00 timer nodes.
        let unblock = app.buttons["unblockButton"]
        XCTAssertTrue(unblock.waitForExistence(timeout: 8))
        XCTAssertEqual(unblock.label, "Open AI suggestions")
        XCTAssertFalse(app.staticTexts["U"].exists, "Idle UnBlock should not expose split odometer letters")
        XCTAssertFalse(app.staticTexts[":"].exists, "Idle UnBlock should not expose hidden 00:00 timer digits")

        // Symptom A regression: collapsed Feather FAB must be hittable and hide all 4 radial arms.
        let openDrawer = app.buttons["Open songs drawer"]
        XCTAssertTrue(openDrawer.waitForExistence(timeout: 5))
        openDrawer.tap()

        let featherButton = app.buttons["New"]
        XCTAssertTrue(featherButton.waitForExistence(timeout: 5))
        XCTAssertTrue(featherButton.isHittable, "Collapsed Feather FAB 'New' must be hittable")
        for hiddenAction in ["New Song", "Import Song", "Template", "One Liners"] {
            XCTAssertFalse(
                app.buttons[hiddenAction].exists && app.buttons[hiddenAction].isHittable,
                "Collapsed radial action '\(hiddenAction)' must not be exposed"
            )
        }

        // Expanding exposes all 4 actions; closing removes them and restores hittable 'New'.
        featherButton.tap()
        let closeMenu = app.buttons["Close new menu"]
        XCTAssertTrue(closeMenu.waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["New Song"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Import Song"].exists)
        XCTAssertTrue(app.buttons["Template"].exists)
        XCTAssertTrue(app.buttons["One Liners"].exists)

        closeMenu.tap()
        XCTAssertTrue(featherButton.waitForExistence(timeout: 5))
        XCTAssertTrue(featherButton.isHittable, "Re-closed Feather FAB 'New' must remain hittable")
    }
}
