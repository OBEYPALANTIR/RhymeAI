import Foundation
import SwiftUI
import Testing
@testable import Writers_Block

/// Pins the Apple hot-path shortcuts to the work they replaced: the count-only
/// syllable path, the binary-searched span and header lookup, the edit
/// reconciliation skip and `LocalReadiness` equality.
struct ApplePerformanceOptimizationTests {
    // MARK: Count-only syllables

    private static let sampleWords = [
        // Dictionary words
        "love", "fire", "hour", "rhyme", "songwriter", "the", "a", "beautiful", "everything", "Heart",
        // Contractions, straight and curly apostrophes
        "don't", "I'm", "you're", "you\u{2019}re", "rock\u{2019}n\u{2019}roll", "'tis", "o'clock", "ma\u{02BC}am",
        // Unknown spellings use the fallback counter
        "zzxqv", "blorptastic", "xylophonic", "tablet", "gentle", "walked", "wanted", "nice", "bleeds", "ye",
        // Punctuation, hyphens, digits, case
        "hello!!!", "\"quoted\"", "--", "well-known", "mother-in-law", "123", "ABC", "WORD", "...", "'", "''",
        // Empty and whitespace
        "", " ", "\n"
    ]

    @Test func countOnlyMatchesAnalyzeWordForEveryShape() {
        for word in Self.sampleWords {
            #expect(
                ProsodyAnalyzer.syllableCount(for: word) == ProsodyAnalyzer.analyzeWord(word).syllableCount,
                "\(word.debugDescription)"
            )
            #expect(ProsodyAnalyzer.countWord(word) == ProsodyAnalyzer.analyzeWord(word).syllableCount)
            #expect(SyllableCounter.count(word) == ProsodyAnalyzer.analyzeWord(word).syllableCount)
        }
    }

    @Test func countOnlyMatchesAnalyzeWordOnACustomDictionary() {
        let dictionary = PronunciationDictionary.fromLines([
            "cat\tK AE1 T",
            "banana\tB AH0 N AE1 N AH0",
            "fire\tF AY1 ER0 | F AY1 R",
            "mm\tM",
            "tsk\tT S K"
        ])
        for word in ["cat", "Banana", "fire", "mm", "tsk", "dog", "", "it's"] {
            #expect(
                ProsodyAnalyzer.syllableCount(for: word, dictionary: dictionary)
                    == ProsodyAnalyzer.analyzeWord(word, dictionary: dictionary).syllableCount,
                "\(word.debugDescription)"
            )
        }
        // A phone-only entry has no stress digits, so it carries no syllables, as before.
        #expect(ProsodyAnalyzer.syllableCount(for: "mm", dictionary: dictionary) == 0)
        // Only the first pronunciation counts.
        #expect(ProsodyAnalyzer.syllableCount(for: "fire", dictionary: dictionary) == 2)
    }

    @Test func countTextMatchesAnalyzeLineAcrossLines() {
        let lines = [
            "",
            "   ",
            "Hello, world!",
            "I don't know what you're thinking, but it\u{2019}s alright",
            "Well-known mother-in-law, 123 times",
            "zzxqv blorptastic 🎵 notes 🎶 everything",
            "Line one\nLine two\n\nLine three"
        ]
        for line in lines {
            #expect(ProsodyAnalyzer.countText(line) == ProsodyAnalyzer.analyzeLine(line).syllableCount, "\(line.debugDescription)")
            #expect(SyllableCounter.countText(line) == ProsodyAnalyzer.analyzeLine(line).syllableCount)
        }
    }

    @Test func songCountsSkipSectionHeadersAndMatchTheFullAnalysis() {
        let songs = [
            "[Verse 1]\nWalking down the street tonight\nHolding on to what is right\n\n[Chorus]\nSing it loud, sing it clear\nEverybody gather near",
            "Intro\nla la la\n[Bridge]\nzzxqv blorptastic 🎵",
            "[Verse]\n[Chorus]\n",
            "",
            "No headers at all, just words"
        ]
        for song in songs {
            let expected = ProsodyAnalyzer.analyzeLine(SectionMap.lyricContent(song)).syllableCount
            #expect(SyllableCounter.lyricSyllableCount(song) == expected)
            #expect(SyllableCounter.cancellableLyricSyllableCount(song) == expected)
        }
    }

    // MARK: Span and header search

    private typealias Coordinator = LyricsTextView.Coordinator

    /// The linear scan the render loop used to run: every range, in order, that
    /// really intersects the target.
    private func linearHits(_ ranges: [NSRange], _ target: NSRange) -> [Int] {
        ranges.indices.filter { NSIntersectionRange(ranges[$0], target).length > 0 }
    }

    private func searchedHits(_ ranges: [NSRange], _ target: NSRange) -> [Int] {
        let sorted = Coordinator.isSortedAndDisjoint(ranges)
        return Coordinator.candidateIndices(ranges, sorted: sorted, intersecting: target)
            .filter { NSIntersectionRange(ranges[$0], target).length > 0 }
    }

    private func expectSearchMatchesLinearScan(_ ranges: [NSRange], textLength: Int, sourceLocation: SourceLocation = #_sourceLocation) {
        for location in 0...(textLength + 1) {
            for length in 0...(textLength + 2 - location) {
                let target = NSRange(location: location, length: length)
                #expect(
                    searchedHits(ranges, target) == linearHits(ranges, target),
                    "target \(target) over \(ranges)",
                    sourceLocation: sourceLocation
                )
            }
        }
    }

    @Test func searchMatchesLinearScanForEmptyAndSingleRanges() {
        expectSearchMatchesLinearScan([], textLength: 8)
        expectSearchMatchesLinearScan([NSRange(location: 2, length: 3)], textLength: 8)
        expectSearchMatchesLinearScan([NSRange(location: 0, length: 0)], textLength: 4)
        #expect(Coordinator.candidateIndices([], sorted: true, intersecting: NSRange(location: 0, length: 5)).isEmpty)
    }

    @Test func searchMatchesLinearScanForTouchingGappedAndEmptyRanges() {
        let ranges = [
            NSRange(location: 0, length: 3),
            NSRange(location: 3, length: 2),   // touches the previous range
            NSRange(location: 5, length: 0),   // zero-length between neighbours
            NSRange(location: 5, length: 4),
            NSRange(location: 12, length: 1),  // after a gap
            NSRange(location: 13, length: 6)
        ]
        #expect(Coordinator.isSortedAndDisjoint(ranges))
        expectSearchMatchesLinearScan(ranges, textLength: 20)
    }

    @Test func searchMatchesLinearScanOnWrappedFragmentsAndSplitWords() {
        // A word split across two spans (an edit split it) and one span wrapping
        // across several layout fragments' ranges.
        let ranges = [
            NSRange(location: 0, length: 4),
            NSRange(location: 4, length: 3),
            NSRange(location: 10, length: 40)
        ]
        let fragments = [
            NSRange(location: 0, length: 12),
            NSRange(location: 12, length: 12),
            NSRange(location: 24, length: 12),
            NSRange(location: 36, length: 14)
        ]
        for fragment in fragments {
            #expect(searchedHits(ranges, fragment) == linearHits(ranges, fragment))
        }
        #expect(searchedHits(ranges, fragments[1]) == [2])
        #expect(searchedHits(ranges, fragments[0]) == [0, 1, 2])
    }

    @Test func searchMatchesLinearScanForHeadersAndSpansWithEmojiOffsets() {
        // Emoji take two UTF-16 units, so offsets here are UTF-16, not characters.
        let text = "🎵 intro 🎶\n[Verse 1]\nhello 🌍 world\n\n[Chorus]\nsing 🎤🎤 loud\n[Outro]"
        let headers = SectionMap.headerRanges(text)
        let nsText = text as NSString
        #expect(headers.count == 3)
        #expect(headers.map { nsText.substring(with: $0) } == ["[Verse 1]", "[Chorus]", "[Outro]"])
        #expect(Coordinator.isSortedAndDisjoint(headers))
        expectSearchMatchesLinearScan(headers, textLength: nsText.length)

        let words = LyricRegex.word.matches(in: text, range: NSRange(location: 0, length: nsText.length)).map(\.range)
        #expect(Coordinator.isSortedAndDisjoint(words))
        expectSearchMatchesLinearScan(words, textLength: nsText.length)
    }

    @Test func searchMatchesLinearScanOnEveryPrefixOfALargeSortedSet() {
        var ranges: [NSRange] = []
        var location = 0
        for index in 0..<120 {
            location += index % 3 // gap of 0, 1 or 2
            let length = 1 + index % 5
            ranges.append(NSRange(location: location, length: length))
            location += length
        }
        #expect(Coordinator.isSortedAndDisjoint(ranges))
        for count in [1, 2, 3, 7, 40, 120] {
            let prefix = Array(ranges.prefix(count))
            let end = NSMaxRange(prefix[count - 1])
            for target in stride(from: 0, to: end + 3, by: 1).flatMap({ start in
                [0, 1, 2, 5, 17, end].map { NSRange(location: start, length: min($0, end + 2 - start)) }
            }) {
                #expect(searchedHits(prefix, target) == linearHits(prefix, target), "target \(target), \(count) ranges")
            }
        }
    }

    @Test func unsortedOrOverlappingRangesFallBackToTheWholeArray() {
        let overlapping = [NSRange(location: 0, length: 6), NSRange(location: 3, length: 6)]
        let outOfOrder = [NSRange(location: 8, length: 2), NSRange(location: 0, length: 2)]
        for ranges in [overlapping, outOfOrder] {
            #expect(!Coordinator.isSortedAndDisjoint(ranges))
            let target = NSRange(location: 1, length: 2)
            #expect(Coordinator.candidateIndices(ranges, sorted: false, intersecting: target) == ranges.indices)
            #expect(searchedHits(ranges, target) == linearHits(ranges, target))
        }
        #expect(Coordinator.isSortedAndDisjoint([]))
    }

    @Test func searchNarrowsToTheIntersectingWindow() {
        let ranges = (0..<1_000).map { NSRange(location: $0 * 10, length: 5) }
        let window = Coordinator.candidateIndices(ranges, sorted: true, intersecting: NSRange(location: 5_000, length: 25))
        #expect(window == 500..<503)
    }

    // MARK: Edit reconciliation skip

    @Test func editReconciliationSkipsOnlyWhenNothingColouredCanMove() {
        let span = LyricsColorSpan(range: NSRange(location: 0, length: 3), foreground: .red, underline: nil)
        func skips(_ spans: [LyricsColorSpan], rhyme: Bool, syllables: Bool, marked: Bool) -> Bool {
            Coordinator.skipsEditReconciliation(
                appliedSpans: spans, rhymeEnabled: rhyme, syllablesEnabled: syllables, hasMarkedText: marked
            )
        }
        #expect(skips([], rhyme: false, syllables: false, marked: false))
        // Turning a highlight on, leftover spans and IME marked text all keep reconciling.
        #expect(!skips([], rhyme: true, syllables: false, marked: false))
        #expect(!skips([], rhyme: false, syllables: true, marked: false))
        #expect(!skips([span], rhyme: false, syllables: false, marked: false))
        #expect(!skips([], rhyme: false, syllables: false, marked: true))
    }

    // MARK: LocalReadiness

    @Test func localReadinessEqualityComparesEveryField() {
        let ready = LocalReadiness(title: "Ready", detail: "Gemma · on this device", canGenerate: true)
        #expect(ready == LocalReadiness(title: "Ready", detail: "Gemma · on this device", canGenerate: true))
        #expect(ready != LocalReadiness(title: "Loading model", detail: "Gemma · on this device", canGenerate: true))
        #expect(ready != LocalReadiness(title: "Ready", detail: "Apple Intelligence · on this device", canGenerate: true))
        #expect(ready != LocalReadiness(title: "Ready", detail: "Gemma · on this device", canGenerate: false))
    }

    @Test @MainActor func localReadinessPollsEqualWhileNothingChanges() {
        #expect(LocalReadiness.current() == LocalReadiness.current())
    }
}
