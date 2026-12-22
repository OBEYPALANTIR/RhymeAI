import SwiftUI

// Per-word rhyme keys and syllable counts are pure functions of the word and the
// static pronunciation dictionary, but analyzing the editor recomputes them for every
// word on every keystroke, which drops frames on long lyrics. Caching by lowercased
// word (both lookups normalize case internally, so this is output-identical) means a
// keystroke only pays for words it hasn't seen before.
nonisolated private final class WordAnalysisCache: @unchecked Sendable {
    static let shared = WordAnalysisCache()

    private let lock = NSLock()
    private var entries: [String: (rhymeKeys: [String], syllableCount: Int)] = [:]
    private static let capacity = 4096

    func analysis(for word: String) -> (rhymeKeys: [String], syllableCount: Int) {
        let key = word.lowercased()
        lock.lock()
        if let hit = entries[key] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        let value = (RhymePhonetics.rhymeKeys(for: key), SyllableCounter.count(key))
        lock.lock()
        defer { lock.unlock() }
        if let hit = entries[key] { return hit }
        if entries.count >= Self.capacity {
            entries.removeAll(keepingCapacity: true)
        }
        entries[key] = value
        return value
    }
}

private struct HighlightToken: Sendable {
    let location: Int
    let length: Int
    let familyKey: String?
    let syllableCount: Int
}

private struct HighlightAnalysis: Sendable {
    let source: String
    let tokens: [HighlightToken]
}

private struct HighlightAnalysisRequest: Hashable, Sendable {
    let source: String
    let rhymeEnabled: Bool
}

struct LyricsColorSpan: Sendable {
    let range: NSRange
    let foreground: Color?
    let underline: Color?
}

nonisolated private final class HighlightAnalysisCache: @unchecked Sendable {
    static let shared = HighlightAnalysisCache()

    private let lock = NSLock()
    private var latestRequest: HighlightAnalysisRequest?
    private var latestAnalysis: HighlightAnalysis?

    func analysis(
        for request: HighlightAnalysisRequest,
        build: () -> HighlightAnalysis?
    ) -> HighlightAnalysis? {
        lock.lock()
        if latestRequest == request, let latestAnalysis {
            lock.unlock()
            return latestAnalysis
        }
        lock.unlock()

        guard let computed = build(), !Task.isCancelled else { return nil }
        lock.lock()
        defer { lock.unlock() }
        if latestRequest == request, let latestAnalysis {
            return latestAnalysis
        }
        latestRequest = request
        latestAnalysis = computed
        return computed
    }
}

enum LyricsHighlighting {
    static func spans(text: String, rhymeEnabled: Bool, syllablesEnabled: Bool, isDark: Bool) async -> [LyricsColorSpan] {
        let task = Task.detached(priority: .userInitiated) { () -> [LyricsColorSpan] in
            guard !Task.isCancelled else { return [] }
            let request = HighlightAnalysisRequest(source: text, rhymeEnabled: rhymeEnabled)
            let analysis = HighlightAnalysisCache.shared.analysis(
                for: request,
                build: { analyze(text: text, rhymeEnabled: rhymeEnabled) }
            )
            guard let analysis else { return [] }
            guard !Task.isCancelled else { return [] }
            var spans: [LyricsColorSpan] = []
            spans.reserveCapacity(analysis.tokens.count)
            for token in analysis.tokens {
                guard !Task.isCancelled else { return [] }
                let familyKey = rhymeEnabled ? token.familyKey : nil
                let foreground: Color?
                if let familyKey {
                    foreground = colorFor(key: familyKey, isDark: isDark)
                } else if !rhymeEnabled && syllablesEnabled {
                    foreground = syllableColor(for: token.syllableCount, isDark: isDark)
                } else {
                    foreground = nil
                }
                spans.append(LyricsColorSpan(
                    range: NSRange(location: token.location, length: token.length),
                    foreground: foreground,
                    underline: rhymeEnabled && syllablesEnabled
                        ? syllableColor(for: token.syllableCount, isDark: isDark) : nil
                ))
            }
            return spans
        }
        return await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    nonisolated private static func analyze(
        text: String,
        rhymeEnabled: Bool
    ) -> HighlightAnalysis? {
        let nsText = text as NSString
        let headerRanges = SectionMap.headerRanges(text)
        guard !Task.isCancelled else { return nil }
        let matches = LyricRegex.word.matches(
            in: text,
            range: NSRange(location: 0, length: nsText.length)
        ).filter { match in
            !SectionMap.intersectsHeader(match.range, headerRanges: headerRanges)
        }
        var analyses: [(rhymeKeys: [String], syllableCount: Int)] = []
        analyses.reserveCapacity(matches.count)
        for match in matches {
            guard !Task.isCancelled else { return nil }
            analyses.append(WordAnalysisCache.shared.analysis(for: nsText.substring(with: match.range)))
        }
        let keysPerToken: [[String]] = analyses.map { $0.rhymeKeys }

        var keyOccurrences: [String: Int] = [:]
        if rhymeEnabled {
            for keys in keysPerToken {
                guard !Task.isCancelled else { return nil }
                for key in keys { keyOccurrences[key, default: 0] += 1 }
            }
        }
        let familyKeyPerToken: [String?] = keysPerToken.map { keys in
            rhymeEnabled ? keys.last { (keyOccurrences[$0] ?? 0) >= 2 } : nil
        }

        var tokens: [HighlightToken] = []
        tokens.reserveCapacity(matches.count)
        for (index, match) in matches.enumerated() {
            guard !Task.isCancelled else { return nil }
            tokens.append(HighlightToken(
                location: match.range.location,
                length: match.range.length,
                familyKey: familyKeyPerToken[index],
                syllableCount: analyses[index].syllableCount
            ))
        }
        return HighlightAnalysis(source: text, tokens: tokens)
    }

    nonisolated private static func colorFor(key: String, isDark: Bool) -> Color {
        Color(hex: AppAppearanceStyle.analysisRhymeHexValue(forFamilyKey: key, dark: isDark))
    }

    nonisolated private static func syllableColor(for count: Int, isDark: Bool) -> Color {
        Color(hex: AppAppearanceStyle.analysisSyllableHexValue(for: count, dark: isDark))
    }
}
