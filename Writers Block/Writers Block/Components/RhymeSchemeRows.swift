import Foundation

nonisolated struct RhymeSchemeRow {
    let line: String
    let letter: String?
    let isCurrent: Bool
}

/// Rows for the Rhyme Options preview: the active section's lyric lines around the
/// new line, about one scheme cycle long (see the Android `rhymeSchemeRows` twin).
nonisolated func rhymeSchemeRows(context: RhymeContext, scheme: String) -> [RhymeSchemeRow] {
    let letters = Array(scheme)
    guard !letters.isEmpty, !context.stanzaLines.isEmpty else { return [] }

    var lyricIndex = 0
    var headerIndices = Set<Int>()
    let allRows = context.stanzaLines.enumerated().map { rowIndex, line in
        let isCurrent = rowIndex == context.currentLineIndex
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        let letter: String?
        if SectionMap.headerTitle(trimmed) != nil {
            // A section header starts a new stanza, so the scheme restarts under it.
            letter = nil
            lyricIndex = 0
            headerIndices.insert(rowIndex)
        } else if trimmed.isEmpty {
            letter = isCurrent ? context.currentLetter : nil
        } else {
            letter = String(letters[lyricIndex % letters.count])
            lyricIndex += 1
        }
        return RhymeSchemeRow(line: line, letter: letter, isCurrent: isCurrent)
    }

    guard let currentIndex = allRows.firstIndex(where: \.isCurrent) else { return [] }

    // Only the section holding the new line.
    let sectionHeaderIndex = headerIndices.filter { $0 <= currentIndex }.max()
    if sectionHeaderIndex == currentIndex { return [allRows[currentIndex]] }
    let sectionBodyStart = sectionHeaderIndex.map { $0 + 1 } ?? 0
    let sectionEnd = headerIndices.filter { $0 > currentIndex }.min() ?? allRows.count
    let slotIndices = (sectionBodyStart..<sectionEnd).filter { allRows[$0].letter != nil }
    guard let currentSlot = slotIndices.firstIndex(of: currentIndex) else { return [] }

    // One scheme cycle ending at the new line, widened only to keep its rhyme anchor.
    let schemeLength = letters.count
    var windowStartSlot = max(0, currentSlot - (schemeLength - 1))
    if let currentLetter = allRows[currentIndex].letter,
       let anchorSlot = (0..<currentSlot).last(where: { allRows[slotIndices[$0]].letter == currentLetter }),
       anchorSlot < windowStartSlot {
        windowStartSlot = anchorSlot
    }
    let trailingBudget = max(0, schemeLength - (currentSlot - windowStartSlot + 1))
    let windowEndSlot = min(slotIndices.count - 1, currentSlot + trailingBudget)

    var result = slotIndices[windowStartSlot...windowEndSlot].map { allRows[$0] }
    if windowStartSlot == 0, let headerIndex = sectionHeaderIndex {
        result.insert(allRows[headerIndex], at: 0)
    }
    return result
}
