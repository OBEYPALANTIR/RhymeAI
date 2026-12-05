import XCTest

/// Cold launch and editor frame metrics, the iOS counterpart of Android's RhymeAIMacrobenchmark.
final class PerformanceUITests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testColdLaunch() throws {
        let options = XCTMeasureOptions()
        options.iterationCount = 10
        measure(metrics: [XCTApplicationLaunchMetric(waitUntilResponsive: true)], options: options) {
            XCUIApplication().launch()
        }
    }

    @MainActor
    func testEditorTypingAndScroll() throws {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-test-in-memory-store"]
        app.launch()
        let newSong = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "New Song")).firstMatch
        XCTAssertTrue(newSong.waitForExistence(timeout: 10))
        newSong.tap()
        let editor = app.textViews["lyricsEditor"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        let stanza = "[Verse]\nMidnight writes a signal through the rain\nPaper holds the echo of the train\n\n"
        editor.typeText(String(repeating: stanza, count: 6))

        let options = XCTMeasureOptions()
        options.iterationCount = 5
        measure(metrics: [XCTOSSignpostMetric.scrollingAndDecelerationMetric, XCTClockMetric()], options: options) {
            editor.typeText("A measured line keeps time inside the light\n")
            editor.swipeDown()
            editor.swipeUp()
        }
    }
}
