import XCTest

@MainActor
final class SongLibraryStartUITests: XCTestCase {
    func testLaunchLibraryAppliesTemplateInEditor() {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-in-memory-store"]
        app.launch()

        let grid = app.scrollViews["songLibraryStartGrid"]
        XCTAssertTrue(grid.waitForExistence(timeout: 8))
        XCTAssertTrue(app.staticTexts["Song Library"].exists)
        XCTAssertTrue(app.textFields["Search songs"].exists)
        XCTAssertFalse(app.buttons["Close drawer"].exists)
        XCTAssertFalse(app.buttons["All"].exists)
        app.revealLibraryActions()
        let templateAction = app.buttons["Template"]
        XCTAssertTrue(templateAction.waitForExistence(timeout: 5))
        templateAction.tap()
        XCTAssertTrue(app.navigationBars["Song Templates"].waitForExistence(timeout: 5))
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Pop Song")).firstMatch.tap()

        let title = app.textFields["songTitleEditor"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, "Untitled Pop Song")
        XCTAssertTrue(grid.waitForNonExistence(timeout: 5))
    }

    func testStartLibraryOpensSettingsAndReopensSavedSong() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-in-memory-store", "--ui-test-seed-trash-song"]
        app.launch()

        XCTAssertTrue(app.buttons["Open songs drawer"].waitForExistence(timeout: 8))
        app.buttons["Open songs drawer"].tap()
        app.openLibraryOptions()
        app.buttons["Go to Song Library"].tap()

        let grid = app.scrollViews["songLibraryStartGrid"]
        XCTAssertTrue(grid.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Close drawer"].exists)
        XCTAssertFalse(app.buttons["Dismiss songs drawer"].exists)
        XCTAssertTrue(app.buttons["New"].isHittable)
        let screenshot = XCTAttachment(screenshot: app.screenshot())
        screenshot.name = "Song Library start screen"
        screenshot.lifetime = .keepAlways
        add(screenshot)

        app.buttons["Settings"].tap()
        let settings = app.navigationBars["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 5))
        settings.buttons["Done"].tap()
        XCTAssertTrue(settings.waitForNonExistence(timeout: 5))

        app.openLibraryOptions()
        app.buttons["Recordings"].tap()
        XCTAssertTrue(app.textFields["Search recordings"].waitForExistence(timeout: 5))
        app.buttons["Songs"].tap()

        let song = app.librarySong(titled: "UI Trash Song")
        XCTAssertTrue(song.waitForExistence(timeout: 5))
        song.tap()
        let title = app.textFields["songTitleEditor"]
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(title.value as? String, "UI Trash Song")
        XCTAssertTrue(grid.waitForNonExistence(timeout: 5))
    }
}

extension XCUIApplication {
    func revealLibraryActions() {
        let feather = buttons["New"]
        if feather.waitForExistence(timeout: 2), feather.isHittable { feather.tap() }
    }

    func openLibraryOptions() {
        let options = buttons.matching(NSPredicate(format: "label IN %@", ["Song Library options", "Recordings and Trash"])).firstMatch
        XCTAssertTrue(options.waitForExistence(timeout: 5))
        options.tap()
    }

    func librarySong(titled title: String) -> XCUIElement {
        buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).firstMatch
    }

    func trashLibrarySong(titled title: String) {
        let select = buttons["Select"]
        XCTAssertTrue(select.waitForExistence(timeout: 5))
        select.tap()
        librarySong(titled: title).tap()
        buttons["Delete 1"].tap()
    }
}
