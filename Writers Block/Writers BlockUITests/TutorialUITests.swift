import XCTest

@MainActor
final class TutorialUITests: XCTestCase {
    override func setUp() async throws {
        continueAfterFailure = false
    }

    func testFirstLaunchWalksEveryPageThenStartsWriting() {
        let app = launch()
        let title = app.staticTexts["tutorialTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        let titles = [
            "Welcome to Writers Block", "Start a song", "Catch a line before it goes",
            "Stuck? UnBlock it", "Keep your songs safe",
        ]
        for (index, expected) in titles.enumerated() {
            expectLabel(expected, of: title)
            XCTAssertEqual(app.buttons["tutorialPrevious"].exists, index > 0)
            attachScreenshot(app, name: "tutorial-\(index)")
            app.buttons["tutorialPrimary"].tap()
        }
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Song Library"].waitForExistence(timeout: 5))
    }

    func testPreviousReturnsAndSkipCloses() {
        let app = launch()
        let title = app.staticTexts["tutorialTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        app.buttons["tutorialPrimary"].tap()
        expectLabel("Start a song", of: title)
        app.buttons["tutorialPrevious"].tap()
        expectLabel("Welcome to Writers Block", of: title)
        app.buttons["tutorialSkip"].tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
    }

    func testReturningWriterGoesToBackup() {
        let app = launch()
        let usedBefore = app.buttons["tutorialUsedBefore"]
        XCTAssertTrue(usedBefore.waitForExistence(timeout: 8))
        usedBefore.tap()
        XCTAssertTrue(app.navigationBars["Backup"].waitForExistence(timeout: 8))
    }

    func testSettingsReplaysItOverSettings() {
        let app = launch(showsTutorial: false)
        let settings = app.buttons["Settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 8))
        XCTAssertFalse(app.staticTexts["tutorialTitle"].exists)
        settings.tap()
        let row = app.buttons["settingsHubTutorialRow"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        for _ in 0..<4 where !row.isHittable { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.staticTexts["tutorialTitle"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["tutorialUsedBefore"].exists)
        app.buttons["tutorialSkip"].tap()
        XCTAssertTrue(app.navigationBars["Settings"].waitForExistence(timeout: 5))
    }

    func testAccessibilityTextKeepsEveryControlInReach() {
        // The app's own text-size flag is a SwiftUI environment value, which a cover does not inherit.
        let app = launch(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXL"])
        let title = app.staticTexts["tutorialTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 8))
        XCTAssertGreaterThan(title.frame.height, 60, "The large text size did not reach the tutorial")
        attachScreenshot(app, name: "tutorial-accessibility")
        for id in ["tutorialSkip", "tutorialPrimary", "tutorialUsedBefore"] {
            XCTAssertTrue(app.buttons[id].isHittable, id)
        }
    }

    private func launch(showsTutorial: Bool = true, extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-in-memory-store"] + extra
        if showsTutorial { app.launchArguments.append("--ui-test-show-tutorial") }
        app.launch()
        return app
    }

    private func expectLabel(_ label: String, of element: XCUIElement) {
        let matches = expectation(for: NSPredicate(format: "label == %@", label), evaluatedWith: element)
        wait(for: [matches], timeout: 5)
    }

    private func attachScreenshot(_ app: XCUIApplication, name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
