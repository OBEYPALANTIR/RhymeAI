import XCTest
@testable import Writers_Block

final class RhymeSchemeRowsTests: XCTestCase {
    private func rows(_ lines: [String], current: Int, scheme: String, currentLetter: String = "C") -> [RhymeSchemeRow] {
        let context = RhymeContext(
            targetLine: nil,
            currentLetter: currentLetter,
            stanzaLines: lines,
            currentLineIndex: current,
            currentSection: .verse,
            sectionOrdinal: 1,
            firstChorusLines: nil
        )
        return rhymeSchemeRows(context: context, scheme: scheme)
    }

    func testAndroidHeaderAndCurrentBlankFixture() {
        let result = rows(["[Verse 1]", "first", "", "second"], current: 2, scheme: "AB")
        // AB is two rows long: the header stays because the window starts at the first lyric.
        XCTAssertEqual(result.map(\.letter), [nil, "A", "C"])
        XCTAssertEqual(result.map(\.isCurrent), [false, false, true])
        XCTAssertEqual(result.map(\.line), ["[Verse 1]", "first", ""])
    }

    func testHeadersRestartTheSchemeAndNonCurrentBlanksDoNotConsumeLetters() {
        let result = rows(["first", "second", "  [Chorus]  ", " ", "third", "fourth", "Bridge", "fifth"], current: 7, scheme: "ABC")
        // Only the active section (under "Bridge") is shown, and its scheme restarts at A.
        XCTAssertEqual(result.map(\.line), ["Bridge", "fifth"])
        XCTAssertEqual(result.map(\.letter), [nil, "A"])
        XCTAssertTrue(result[1].isCurrent)
    }

    func testWhitespaceOnlyCurrentLineUsesCurrentLetterWithoutConsumingNextLyric() {
        let result = rows(["first", "\t \n", "second"], current: 1, scheme: "AB", currentLetter: "Z")
        XCTAssertEqual(result.map(\.letter), ["A", "Z"])
        XCTAssertEqual(result.map(\.isCurrent), [false, true])
    }

    func testEmptySchemeOrEmptyStanzaReturnsNoRows() {
        XCTAssertTrue(rows(["first"], current: 0, scheme: "").isEmpty)
        XCTAssertTrue(rows([], current: 0, scheme: "AB").isEmpty)
        XCTAssertTrue(rows(["first", "second"], current: 5, scheme: "AB").isEmpty)
    }

    func testLyricsWrapWithoutCountingBlankRowsAndRestartAfterHeader() {
        let result = rows(["one", "[Verse]", "two", "", "three", "four", "five"], current: 6, scheme: "AB")
        // The non-current blank row neither takes a letter nor appears; "three" is kept as the B anchor.
        XCTAssertEqual(result.map(\.line), ["three", "four", "five"])
        XCTAssertEqual(result.map(\.letter), ["B", "A", "B"])
    }

    // MARK: - Scheme-focused window

    /// 16 lyric lines with the new (empty) line inserted at `slot`: 17 rows, no blank separators.
    private func longStanza(insertingAt slot: Int) -> [String] {
        var lines = (1...16).map { "line \($0)" }
        lines.insert("", at: slot)
        return lines
    }

    func testLongStanzaMidCursorShowsOneSchemeCycle() {
        let result = rows(longStanza(insertingAt: 8), current: 8, scheme: "ABAB", currentLetter: "A")
        XCTAssertEqual(result.map(\.line), ["line 6", "line 7", "line 8", ""])
        XCTAssertEqual(result.map(\.letter), ["B", "A", "B", "A"])
        XCTAssertEqual(result.map(\.isCurrent), [false, false, false, true])
    }

    func testLongStanzaCursorNearStartFillsTheCycleWithFollowingLines() {
        let result = rows(longStanza(insertingAt: 1), current: 1, scheme: "ABAB", currentLetter: "B")
        XCTAssertEqual(result.map(\.line), ["line 1", "", "line 2", "line 3"])
        XCTAssertEqual(result.map(\.letter), ["A", "B", "B", "A"])
    }

    func testAABBLineFiveKeepsItsAnchorInFourRows() {
        let result = rows(["one", "two", "three", "four", ""], current: 4, scheme: "AABB", currentLetter: "A")
        XCTAssertEqual(result.map(\.line), ["two", "three", "four", ""])
        XCTAssertEqual(result.map(\.letter), ["A", "B", "B", "A"])
    }

    func testABCBLineFiveWidensByOneRowToKeepTheSingleAAnchor() {
        let result = rows(["one", "two", "three", "four", ""], current: 4, scheme: "ABCB", currentLetter: "A")
        XCTAssertEqual(result.map(\.line), ["one", "two", "three", "four", ""])
        XCTAssertEqual(result.map(\.letter), ["A", "B", "C", "B", "A"])
    }

    func testCustomSchemeLengthsSetTheWindow() {
        let ab = rows(["one", "", "two", "three", "four", "five"], current: 1, scheme: "AB", currentLetter: "B")
        XCTAssertEqual(ab.map(\.line), ["one", ""])

        let aabccb = rows(["one", "two", "three", "four", "five", "", "six", "seven", "eight"], current: 5, scheme: "AABCCB", currentLetter: "B")
        XCTAssertEqual(aabccb.map(\.line), ["one", "two", "three", "four", "five", ""])
        XCTAssertEqual(aabccb.map(\.letter), ["A", "A", "B", "C", "C", "B"])

        let aFirst = rows(["", "one", "two"], current: 0, scheme: "A", currentLetter: "A")
        XCTAssertEqual(aFirst.map(\.line), [""])

        // With history, "A" also shows the line it rhymes with.
        let aLater = rows(["one", "two", "", "three"], current: 2, scheme: "A", currentLetter: "A")
        XCTAssertEqual(aLater.map(\.line), ["two", ""])
    }

    func testOnlyTheActiveSectionIsShownAndItsHeaderOnlyFromTheFirstLyric() {
        let early = rows(
            ["[Verse 1]", "v1", "v2", "v3", "v4", "[Chorus]", "c1", "", "c2", "c3", "[Bridge]", "b1"],
            current: 7, scheme: "ABAB", currentLetter: "B"
        )
        XCTAssertEqual(early.map(\.line), ["[Chorus]", "c1", "", "c2", "c3"])
        XCTAssertEqual(early.map(\.letter), [nil, "A", "B", "B", "A"])

        let scrolled = rows(
            ["[Verse 1]", "v1", "v2", "v3", "v4", "[Chorus]", "c1", "c2", "c3", "c4", "c5", "", "[Bridge]", "b1"],
            current: 11, scheme: "ABAB", currentLetter: "B"
        )
        XCTAssertEqual(scrolled.map(\.line), ["c3", "c4", "c5", ""])
        XCTAssertEqual(scrolled.map(\.letter), ["A", "B", "A", "B"])
    }

    func testCursorOnHeaderShowsOnlyThatRow() {
        let result = rows(["one", "[Chorus]", "two"], current: 1, scheme: "ABAB")
        XCTAssertEqual(result.map(\.line), ["[Chorus]"])
    }
}
