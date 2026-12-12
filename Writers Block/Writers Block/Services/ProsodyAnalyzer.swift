import Foundation

struct WordProsody: Equatable, Sendable {
    let word: String
    let normalized: String
    let syllableCount: Int
    let stressPattern: [Int]
    let ipa: String
    let isFallback: Bool
}

struct LineProsody: Equatable, Sendable {
    let words: [WordProsody]
    let syllableCount: Int
    let stressPattern: [Int]
    let feet: String
    let ipa: String
}

nonisolated struct RhymeMatches: Equatable, Sendable {
    let perfect: [String]
    let near: [String]
    let slant: [String]
    let multi: [String]

    var isEmpty: Bool { perfect.isEmpty && near.isEmpty && slant.isEmpty && multi.isEmpty }

    static let empty = RhymeMatches(perfect: [], near: [], slant: [], multi: [])
}

nonisolated struct RhymeTail: Equatable, Hashable, Sendable {
    let vowel: String
    let coda: [String]
}

private struct RhymeTailEntry {
    let word: String
    let tail: RhymeTail
    /// Every pronunciation of `word`, shared by all its entries.
    let profiles: [ProsodyAnalyzer.RhymeProfile]
}

nonisolated final class RhymeIndex: @unchecked Sendable {
    static let shared = RhymeIndex()

    nonisolated private let lock = NSLock()
    nonisolated(unsafe) private var builtForWordCount: Int = -1
    nonisolated(unsafe) private var perfectByKey: [String: [String]] = [:]
    nonisolated(unsafe) private var multiByKey: [String: [String]] = [:]
    nonisolated(unsafe) private var nearByVowel: [String: [RhymeTailEntry]] = [:]
    nonisolated(unsafe) private var slantByCoda: [String: [RhymeTailEntry]] = [:]
    nonisolated(unsafe) private var weakTailByKey: [String: [RhymeTailEntry]] = [:]

    nonisolated func find(
        word: String,
        perfectLimit: Int = 60,
        nearLimit: Int = 30,
        multiLimit: Int = 30,
        dictionary: PronunciationDictionary = .shared,
        wordFrequency: WordFrequency = .shared
    ) -> RhymeMatches {
        let normalized = ProsodyAnalyzer.normalizeWord(word)
        guard normalized.count >= 2 else { return .empty }
        guard dictionary.wordCount > 0 else { return .empty }

        let keys = ProsodyAnalyzer.rhymeKeys(for: word, maxDepth: 2, dictionary: dictionary)
        guard let k0 = keys.first else { return .empty }
        let k1 = keys.count > 1 ? keys[1] : nil
        // Every pronunciation of the target, so "abuse" (/s/ and /z/) is
        // classified the same way `rhymeRelation` verifies a returned line.
        let targetProfiles = dictionary.pronunciations(for: normalized).compactMap(ProsodyAnalyzer.RhymeProfile.init)
        guard !targetProfiles.isEmpty, ProsodyAnalyzer.rhymeTail(for: word, dictionary: dictionary) != nil else {
            return .empty
        }

        let (perfectMap, multiMap, nearMap, slantMap, weakMap) = builtMaps(dictionary: dictionary)

        let perfectAll = (perfectMap[k0] ?? []).filter { $0 != normalized }
        let multiAll: [String]
        if let k1 {
            let perfectSet = Set(perfectAll)
            multiAll = (multiMap[k1] ?? []).filter { $0 != normalized && !perfectSet.contains($0) }
        } else {
            multiAll = []
        }
        let exclude = Set(perfectAll).union(multiAll)

        // Every word that can stand in a near or slant relation to any target
        // pronunciation: the same stressed vowel, the same coda, or a
        // stress-shifted tail.
        var pool: [String: [ProsodyAnalyzer.RhymeProfile]] = [:]
        for tail in Set(targetProfiles.map(\.tail)) {
            var entries = nearMap[tail.vowel] ?? []
            if !tail.coda.isEmpty {
                entries += slantMap[Self.codaKey(tail.coda)] ?? []
            }
            entries += weakMap[Self.codaKey([tail.vowel] + tail.coda)] ?? []
            for vowel in Set(tail.coda.filter(ProsodyAnalyzer.isVowelPhone)) where vowel != tail.vowel {
                entries += nearMap[vowel] ?? []
            }
            for entry in entries { pool[entry.word] = entry.profiles }
        }

        // Each word takes its closest relation over every pronunciation pair;
        // a word that is perfect under any pairing is in neither list.
        var best: [String: ProsodyAnalyzer.TailRelation] = [:]
        for (candidate, profiles) in pool {
            guard candidate != normalized,
                  !exclude.contains(candidate),
                  !ProsodyAnalyzer.isInflection(candidate, of: normalized),
                  ProsodyAnalyzer.isSpelledAsWord(candidate),
                  let relation = ProsodyAnalyzer.bestRelation(
                      target: targetProfiles,
                      candidate: profiles
                  ),
                  relation.type != .perfect else {
                continue
            }
            best[candidate] = relation
        }
        let nearAll = Self.songwriterOrder(
            best.filter { $0.value.type == .near }, wordFrequency: wordFrequency
        )
        let slantAll = Self.songwriterOrder(
            best.filter { $0.value.type == .slant }, wordFrequency: wordFrequency
        )

        // Rank each pool before the limit cut, so both candidateEndWords and
        // the rhyme inspector surface familiar words rather than
        // dictionary-hash-order obscurities.
        return RhymeMatches(
            perfect: Array(wordFrequency.sortByFrequency(perfectAll).prefix(perfectLimit)),
            near: Array(nearAll.prefix(nearLimit)),
            slant: Array(slantAll.prefix(nearLimit)),
            multi: Array(wordFrequency.sortByFrequency(multiAll).prefix(multiLimit))
        )
    }

    /// Near and slant order for a songwriter: content words before function
    /// words, closer relations first, then common before rare, then spelling
    /// so ties are identical on every platform.
    private static func songwriterOrder(
        _ relations: [String: ProsodyAnalyzer.TailRelation],
        wordFrequency: WordFrequency
    ) -> [String] {
        relations
            .map { word, relation in
                (word: word,
                 function: ProsodyAnalyzer.isFunctionWord(word) ? 1 : 0,
                 tier: relation.tier,
                 rank: wordFrequency.rank(of: word))
            }
            .sorted { a, b in
                if a.function != b.function { return a.function < b.function }
                if a.tier != b.tier { return a.tier < b.tier }
                if a.rank != b.rank { return a.rank < b.rank }
                return a.word < b.word
            }
            .map(\.word)
    }

    /// Builds the index ahead of the first lookup, which otherwise pays for
    /// the dictionary load and the index build (seconds on a cold start).
    /// Stops early, leaving the index unbuilt, when the calling task is
    /// cancelled; the next lookup then builds it as before.
    nonisolated func warmUp(dictionary: PronunciationDictionary = .shared) {
        guard !Task.isCancelled, dictionary.wordCount > 0 else { return }
        _ = builtMaps(dictionary: dictionary, stopsWhenCancelled: true)
    }

    /// Runs `warmUp` off the main thread at low priority and forwards
    /// cancellation to it.
    nonisolated static func warmUpInBackground() async {
        let task = Task.detached(priority: .utility) { RhymeIndex.shared.warmUp() }
        await withTaskCancellationHandler {
            await task.value
        } onCancel: {
            task.cancel()
        }
    }

    nonisolated private func builtMaps(
        dictionary: PronunciationDictionary,
        stopsWhenCancelled: Bool = false
    ) -> (
        perfect: [String: [String]],
        multi: [String: [String]],
        near: [String: [RhymeTailEntry]],
        slant: [String: [RhymeTailEntry]],
        weak: [String: [RhymeTailEntry]]
    ) {
        // Hold the lock for the whole build: releasing it here let two concurrent
        // first-callers each scan the full dictionary. Callers are off-main and a
        // second caller would have to wait for the index anyway.
        // The maps are returned under the same lock acquisition: a caller using a
        // different dictionary can rebuild the index as soon as the lock is free,
        // so reading them afterwards could return another dictionary's index.
        lock.lock()
        defer { lock.unlock() }
        if builtForWordCount == dictionary.wordCount {
            return (perfectByKey, multiByKey, nearByVowel, slantByCoda, weakTailByKey)
        }

        var perfectBuild: [String: [String]] = [:]
        var multiBuild: [String: [String]] = [:]
        var nearBuild: [String: [RhymeTailEntry]] = [:]
        var slantBuild: [String: [RhymeTailEntry]] = [:]
        var weakBuild: [String: [RhymeTailEntry]] = [:]
        perfectBuild.reserveCapacity(32_768)
        multiBuild.reserveCapacity(32_768)
        nearBuild.reserveCapacity(64)

        var stopped = false
        dictionary.forEachEntry { word, variants in
            if stopsWhenCancelled, stopped || Task.isCancelled {
                stopped = true
                return
            }
            guard word.count >= 2 else { return }
            // Arrays, not sets: a word has one to three pronunciations, and a set
            // per word was a large share of the build's allocations.
            var seenK0: [String] = []
            var seenK1: [String] = []
            var profiles: [ProsodyAnalyzer.RhymeProfile] = []
            for phones in variants {
                let ks = ProsodyAnalyzer.rhymeKeysForPhonesPublic(phones, maxDepth: 2)
                guard let k0 = ks.first else { continue }
                if !seenK0.contains(k0) {
                    seenK0.append(k0)
                    perfectBuild[k0, default: []].append(word)
                }
                if let tail = ProsodyAnalyzer.rhymeTailForPhonesPublic(phones) {
                    profiles.append(ProsodyAnalyzer.RhymeProfile(key: k0, multiKey: ks.count > 1 ? ks[1] : nil, tail: tail))
                }
                if ks.count > 1 {
                    let k1 = ks[1]
                    if !seenK1.contains(k1) {
                        seenK1.append(k1)
                        multiBuild[k1, default: []].append(word)
                    }
                }
            }
            var seenTails: [RhymeTail] = []
            for tail in profiles.map(\.tail) where !seenTails.contains(tail) {
                seenTails.append(tail)
                let entry = RhymeTailEntry(word: word, tail: tail, profiles: profiles)
                nearBuild[tail.vowel, default: []].append(entry)
                if !tail.coda.isEmpty {
                    slantBuild[Self.codaKey(tail.coda), default: []].append(entry)
                }
                // Unstressed syllables after the stress ("happy" ends in an
                // unstressed IY), for stress-shifted near rhymes.
                for index in tail.coda.indices where ProsodyAnalyzer.isVowelPhone(tail.coda[index]) {
                    weakBuild[Self.codaKey(Array(tail.coda[index...])), default: []].append(entry)
                }
            }
        }
        // A cancelled warm-up must not publish a partial index.
        if stopped { return ([:], [:], [:], [:], [:]) }

        perfectByKey = perfectBuild
        multiByKey = multiBuild
        nearByVowel = nearBuild
        slantByCoda = slantBuild
        weakTailByKey = weakBuild
        builtForWordCount = dictionary.wordCount
        return (perfectBuild, multiBuild, nearBuild, slantBuild, weakBuild)
    }

    private static func codaKey(_ coda: [String]) -> String {
        coda.joined(separator: " ")
    }

}

private final class PronunciationBundleMarker: NSObject {}

nonisolated struct PronunciationDictionary: Sendable {
    private let entries: [String: [[String]]]

    static let shared = PronunciationDictionary.loadBundled()

    init(entries: [String: [[String]]]) {
        self.entries = entries
    }

    func pronunciations(for normalizedWord: String) -> [[String]] {
        entries[normalizedWord] ?? []
    }

    var wordCount: Int { entries.count }

    func forEachEntry(_ action: (String, [[String]]) -> Void) {
        for (word, variants) in entries { action(word, variants) }
    }

    static func fromLines<S: Sequence>(_ lines: S) -> PronunciationDictionary where S.Element == String {
        var parsed: [String: [[String]]] = [:]
        for row in lines {
            guard !row.isEmpty, !row.hasPrefix("#"),
                  let tabIndex = row.firstIndex(of: "\t") else {
                continue
            }

            let word = String(row[..<tabIndex])
            let variants = row[row.index(after: tabIndex)...]
                .split(separator: "|")
                .map { variant in
                    variant.split(whereSeparator: \.isWhitespace).map(String.init)
                }
                .filter { !$0.isEmpty }

            if !variants.isEmpty {
                parsed[word] = variants
            }
        }
        return PronunciationDictionary(entries: parsed)
    }

    private static func loadBundled() -> PronunciationDictionary {
        let bundles = [Bundle.main, Bundle(for: PronunciationBundleMarker.self)]
        for bundle in bundles {
            guard let url = bundle.url(forResource: "cmudict-rhymeai", withExtension: "tsv"),
                  let text = try? String(contentsOf: url, encoding: .utf8) else {
                continue
            }
            return fromLines(text.components(separatedBy: .newlines))
        }
        return PronunciationDictionary(entries: [:])
    }
}

nonisolated enum LexicalWordValidator {
    static func isKnownSpelling(_ word: String) -> Bool {
        let spelling = canonicalSpelling(word)
        let dictionaryKey = ProsodyAnalyzer.normalizeWord(spelling)
        return spelling == dictionaryKey
            && !PronunciationDictionary.shared.pronunciations(for: dictionaryKey).isEmpty
    }

    private static func canonicalSpelling(_ word: String) -> String {
        word.precomposedStringWithCompatibilityMapping.unicodeScalars.reduce(into: "") { result, scalar in
            switch scalar.value {
            case 0x2018, 0x2019, 0x02BC, 0xFF07:
                result.append("'")
            case 0x2010, 0x2011, 0x2012, 0x2013, 0x2014, 0x2015, 0x2212:
                result.append("-")
            default:
                result.unicodeScalars.append(scalar)
            }
        }.lowercased(with: Locale(identifier: "en_US_POSIX"))
    }
}

nonisolated enum ProsodyAnalyzer {
    private static let vowels: Set<String> = [
        "AA", "AE", "AH", "AO", "AW", "AY", "EH", "ER", "EY", "IH", "IY",
        "OW", "OY", "UH", "UW"
    ]
    private static let stopwords: Set<String> = [
        "the", "a", "an", "and", "or", "but", "is", "are", "was", "were",
        "be", "to", "of", "in", "on", "at", "by", "for", "with", "as",
        "it", "its", "this", "that", "these", "those", "i", "you", "he",
        "she", "we", "they", "them", "his", "her", "our", "their", "my",
        "do", "does", "did", "have", "has", "had", "not", "if", "so", "no"
    ]
    /// Grammatical words; identical list on Android.
    private static let functionWords: Set<String> = stopwords.union([
        "me", "mine", "myself", "your", "yours", "yourself", "yourselves", "him", "himself",
        "hers", "herself", "itself", "us", "ours", "ourselves", "theirs", "themselves",
        "who", "whom", "whose", "which", "what", "whatever", "whoever", "whichever",
        "when", "whenever", "where", "wherever", "why", "how", "however", "whether",
        "while", "whereas", "though", "although", "because", "unless", "then", "than",
        "yet", "nor", "there", "here", "some", "any", "each", "every", "either", "neither",
        "both", "all", "such", "more", "most", "much", "many", "few", "less", "least",
        "into", "onto", "from", "upon", "unto", "via", "per", "among", "amongst", "toward",
        "towards", "during", "until", "till", "since", "despite", "except", "against",
        "between", "through", "within", "without", "across", "am", "been", "being",
        "having", "will", "would", "shall", "should", "can", "could", "may", "might",
        "must", "ought", "just", "very", "too", "also", "really", "quite", "rather", "else",
        "i'm", "you're", "he's", "she's", "it's", "we're", "they're", "i've", "you've",
        "we've", "they've", "i'd", "you'd", "he'd", "she'd", "we'd", "they'd", "i'll",
        "you'll", "he'll", "she'll", "we'll", "they'll", "isn't", "aren't", "wasn't",
        "weren't", "don't", "doesn't", "didn't", "won't", "wouldn't", "can't", "couldn't",
        "shouldn't", "that's", "there's", "what's", "who's", "let's", "ain't"
    ])
    private static let substitutions: [(String, String)] = [
        ("tion", "shn"),
        ("sion", "shn"),
        ("cion", "shn"),
        ("cian", "shn"),
        ("tial", "shl"),
        ("cial", "shl"),
        ("ough", "of"),
        ("augh", "af"),
        ("eigh", "ay"),
        ("ight", "ite"),
        ("ph", "f"),
        ("ck", "k"),
        ("qu", "kw"),
        ("wh", "w"),
        ("x", "ks")
    ]
    private static let ipaByPhone: [String: String] = [
        "AA": "ɑ",
        "AE": "æ",
        "AH": "ʌ",
        "AO": "ɔ",
        "AW": "aʊ",
        "AY": "aɪ",
        "EH": "ɛ",
        "ER": "ɝ",
        "EY": "eɪ",
        "IH": "ɪ",
        "IY": "i",
        "OW": "oʊ",
        "OY": "ɔɪ",
        "UH": "ʊ",
        "UW": "u",
        "B": "b",
        "CH": "tʃ",
        "D": "d",
        "DH": "ð",
        "F": "f",
        "G": "ɡ",
        "HH": "h",
        "JH": "dʒ",
        "K": "k",
        "L": "l",
        "M": "m",
        "N": "n",
        "NG": "ŋ",
        "P": "p",
        "R": "r",
        "S": "s",
        "SH": "ʃ",
        "T": "t",
        "TH": "θ",
        "V": "v",
        "W": "w",
        "Y": "j",
        "Z": "z",
        "ZH": "ʒ"
    ]

    static func analyzeWord(
        _ word: String,
        dictionary: PronunciationDictionary = .shared
    ) -> WordProsody {
        let normalized = normalizeWord(word)
        guard !normalized.isEmpty else {
            return WordProsody(word: word, normalized: normalized, syllableCount: 0, stressPattern: [], ipa: "", isFallback: true)
        }

        let variants = dictionary.pronunciations(for: normalized)
        guard let phones = variants.first else {
            let stressPattern = fallbackStressPattern(for: normalized)
            return WordProsody(
                word: word,
                normalized: normalized,
                syllableCount: stressPattern.count,
                stressPattern: stressPattern,
                ipa: "",
                isFallback: true
            )
        }

        let stressPattern = stressPatternForPhones(phones)
        return WordProsody(
            word: word,
            normalized: normalized,
            syllableCount: stressPattern.count,
            stressPattern: stressPattern,
            ipa: ipaForPhones(phones),
            isFallback: false
        )
    }

    static func analyzeLine(
        _ text: String,
        dictionary: PronunciationDictionary = .shared
    ) -> LineProsody {
        let nsText = text as NSString
        let words = LyricRegex.word.matches(in: text, range: NSRange(location: 0, length: nsText.length)).map { match in
            analyzeWord(nsText.substring(with: match.range), dictionary: dictionary)
        }
        let stressPattern = words.flatMap(\.stressPattern)
        return LineProsody(
            words: words,
            syllableCount: words.reduce(0) { $0 + $1.syllableCount },
            stressPattern: stressPattern,
            feet: metricFeet(stressPattern),
            ipa: words.compactMap { word in
                let display = word.ipa.isEmpty ? word.normalized : word.ipa
                return display.isEmpty ? nil : display
            }.joined(separator: " ")
        )
    }

    /// `analyzeWord(word).syllableCount` without the stress array, IPA string or
    /// `WordProsody`: the dictionary's stress-bearing phones, else the spelling fallback.
    static func syllableCount(
        for word: String,
        dictionary: PronunciationDictionary = .shared
    ) -> Int {
        let normalized = normalizeWord(word)
        guard !normalized.isEmpty else { return 0 }
        guard let phones = dictionary.pronunciations(for: normalized).first else {
            return fallbackSyllableCount(normalized)
        }
        var count = 0
        for phone in phones where stressForPhone(phone) != nil { count += 1 }
        return count
    }

    static func countWord(_ word: String) -> Int {
        syllableCount(for: word)
    }

    /// `analyzeLine(text).syllableCount` without building any `WordProsody`.
    static func countText(
        _ text: String,
        dictionary: PronunciationDictionary = .shared
    ) -> Int {
        let nsText = text as NSString
        var total = 0
        LyricRegex.word.enumerateMatches(in: text, range: NSRange(location: 0, length: nsText.length)) { match, _, _ in
            guard let match else { return }
            total += syllableCount(for: nsText.substring(with: match.range), dictionary: dictionary)
        }
        return total
    }

    static func findRhymes(
        for word: String,
        perfectLimit: Int = 60,
        nearLimit: Int = 30,
        multiLimit: Int = 30,
        dictionary: PronunciationDictionary = .shared
    ) -> RhymeMatches {
        RhymeIndex.shared.find(
            word: word,
            perfectLimit: perfectLimit,
            nearLimit: nearLimit,
            multiLimit: multiLimit,
            dictionary: dictionary
        )
    }

    static func rhymeKeysForPhonesPublic(_ phones: [String], maxDepth: Int) -> [String] {
        rhymeKeysForPhones(phones, maxDepth: maxDepth)
    }

    static func rhymeTailForPhonesPublic(_ phones: [String]) -> RhymeTail? {
        rhymeTailForPhones(phones)
    }

    static func rhymeTail(
        for word: String,
        dictionary: PronunciationDictionary = .shared
    ) -> RhymeTail? {
        let normalized = normalizeWord(word)
        guard normalized.count >= 2, !stopwords.contains(normalized) else { return nil }
        return dictionary.pronunciations(for: normalized).first.flatMap(rhymeTailForPhones)
    }

    static func rhymeRelation(
        candidateWord: String,
        targetWord: String,
        dictionary: PronunciationDictionary = .shared
    ) -> RhymeType? {
        let normalizedCandidate = normalizeWord(candidateWord)
        let normalizedTarget = normalizeWord(targetWord)
        guard normalizedCandidate != normalizedTarget else { return nil }
        return bestRelation(
            target: dictionary.pronunciations(for: normalizedTarget).compactMap(RhymeProfile.init),
            candidate: dictionary.pronunciations(for: normalizedCandidate).compactMap(RhymeProfile.init)
        )?.type
    }

    /// One pronunciation's rhyme keys and tail.
    struct RhymeProfile: Sendable {
        let key: String
        let multiKey: String?
        let tail: RhymeTail

        init(key: String, multiKey: String?, tail: RhymeTail) {
            self.key = key
            self.multiKey = multiKey
            self.tail = tail
        }

        init?(_ phones: [String]) {
            let keys = ProsodyAnalyzer.rhymeKeysForPhones(phones, maxDepth: 2)
            guard let key = keys.first, let tail = ProsodyAnalyzer.rhymeTailForPhones(phones) else { return nil }
            self.key = key
            self.multiKey = keys.dropFirst().first
            self.tail = tail
        }
    }

    /// The closest relation over every target x candidate pronunciation, with
    /// Perfect > Near > Slant. The rhyme lists and `rhymeRelation` both use it,
    /// so a listed word always verifies as its list's relation.
    static func bestRelation(target: [RhymeProfile], candidate: [RhymeProfile]) -> TailRelation? {
        var best: TailRelation?
        for targetProfile in target {
            for candidateProfile in candidate {
                if candidateProfile.key == targetProfile.key ||
                    (targetProfile.multiKey != nil && candidateProfile.multiKey == targetProfile.multiKey) {
                    return TailRelation(type: .perfect, tier: 0)
                }
                guard let relation = tailRelation(target: targetProfile.tail, candidate: candidateProfile.tail) else {
                    continue
                }
                if best.map({ relation.rank < $0.rank }) ?? true { best = relation }
            }
        }
        return best
    }

    /// How a candidate's rhyme tail relates to the target's when the two are
    /// not a perfect rhyme. `tier` orders near rhymes from closest (1) to
    /// loosest (2); slant rhymes are all tier 1.
    struct TailRelation: Equatable, Sendable {
        let type: RhymeType
        let tier: Int

        /// Lower is better: perfect, then near, then slant, then by tier.
        var rank: Int {
            switch type {
            case .perfect: return tier
            case .near: return 10 + tier
            case .slant: return 20 + tier
            }
        }
    }

    /// Near and slant rhymes as songwriters classify them (family, additive and
    /// subtractive rhymes; assonance; consonance). Identical on Android
    /// (`ProsodyAnalyzer.kt`).
    ///
    /// Near, tier 1: same stressed vowel, and the codas differ by one consonant
    /// from the same family (plosives, fricatives, nasals) or by one added or
    /// dropped consonant ("night"/"ride", "home"/"phone", "chair"/"stairs").
    /// Near, tier 2: one coda adds an unstressed syllable to the other
    /// ("chair"/"caring"), or the stress falls differently on the same tail
    /// ("free"/"happy").
    /// Slant: consonance, a different stressed vowel before an identical coda
    /// ("chair"/"door"), or assonance, the same stressed vowel and syllable
    /// shape before unrelated consonants ("night"/"time").
    ///
    /// A vowel followed by R is treated as its own vowel ("chair" is not
    /// assonant with "then"), as it is in American English.
    static func tailRelation(target: RhymeTail, candidate: RhymeTail) -> TailRelation? {
        guard target != candidate else { return nil }
        if target.vowel == candidate.vowel {
            let targetRColored = target.coda.first == "R"
            let candidateRColored = candidate.coda.first == "R"
            if targetRColored == candidateRColored {
                let targetRest = targetRColored ? Array(target.coda.dropFirst()) : target.coda
                let candidateRest = candidateRColored ? Array(candidate.coda.dropFirst()) : candidate.coda
                if isCloseCodaEdit(targetRest, candidateRest) {
                    return TailRelation(type: .near, tier: 1)
                }
                if addsUnstressedSyllable(targetRest, candidateRest) {
                    return TailRelation(type: .near, tier: 2)
                }
                if isStressShift(target, candidate) {
                    return TailRelation(type: .near, tier: 2)
                }
                if targetRest.filter(isVowelPhone) == candidateRest.filter(isVowelPhone) {
                    return TailRelation(type: .slant, tier: 1)
                }
            }
            return isStressShift(target, candidate) ? TailRelation(type: .near, tier: 2) : nil
        }
        if isStressShift(target, candidate) {
            return TailRelation(type: .near, tier: 2)
        }
        if !target.coda.isEmpty, target.coda == candidate.coda {
            return TailRelation(type: .slant, tier: 1)
        }
        return nil
    }

    static func isVowelPhone(_ phone: String) -> Bool {
        vowels.contains(phone)
    }

    /// Grammatical words rank after content words in near and slant lists.
    static func isFunctionWord(_ normalizedWord: String) -> Bool {
        functionWords.contains(normalizedWord)
    }

    /// True when `word` is just `base` with an inflection ("chairs", "homing"),
    /// which is no help to a songwriter looking for a new ending.
    static func isInflection(_ word: String, of base: String) -> Bool {
        guard !base.isEmpty, word.count > base.count else { return false }
        let stems = base.hasSuffix("e") ? [base, String(base.dropLast())] : [base]
        return stems.contains { stem in
            word.hasPrefix(stem) && inflectionSuffixes.contains(String(word.dropFirst(stem.count)))
        }
    }

    /// Rejects abbreviations spelled without a vowel letter ("mr", "st").
    static func isSpelledAsWord(_ word: String) -> Bool {
        word.contains { "aeiouy".contains($0) }
    }

    private static let inflectionSuffixes: Set<String> = ["s", "es", "'s", "ed", "ing"]

    /// Same family: plosives, fricatives (with affricates), nasals.
    private static let consonantFamilies: [Set<String>] = [
        ["P", "B", "T", "D", "K", "G"],
        ["F", "V", "TH", "DH", "S", "Z", "SH", "ZH", "CH", "JH"],
        ["M", "N", "NG"]
    ]

    private static func isCloseConsonant(_ lhs: String, _ rhs: String) -> Bool {
        consonantFamilies.contains { $0.contains(lhs) && $0.contains(rhs) }
    }

    /// One family substitution, or one consonant added or dropped.
    private static func isCloseCodaEdit(_ lhs: [String], _ rhs: [String]) -> Bool {
        if lhs.count == rhs.count {
            let differences = zip(lhs, rhs).filter { $0.0 != $0.1 }
            guard differences.count == 1, let (a, b) = differences.first else { return false }
            return !isVowelPhone(a) && !isVowelPhone(b) && isCloseConsonant(a, b)
        }
        guard abs(lhs.count - rhs.count) == 1 else { return false }
        let shorter = lhs.count < rhs.count ? lhs : rhs
        let longer = lhs.count < rhs.count ? rhs : lhs
        return longer.indices.contains { index in
            !isVowelPhone(longer[index])
                && Array(longer[..<index]) + Array(longer[(index + 1)...]) == shorter
        }
    }

    /// The longer coda is the shorter plus exactly one more (unstressed) syllable.
    private static func addsUnstressedSyllable(_ lhs: [String], _ rhs: [String]) -> Bool {
        guard lhs.count != rhs.count else { return false }
        let shorter = lhs.count < rhs.count ? lhs : rhs
        let longer = lhs.count < rhs.count ? rhs : lhs
        guard Array(longer.prefix(shorter.count)) == shorter else { return false }
        return longer.dropFirst(shorter.count).filter(isVowelPhone).count == 1
    }

    /// One word's stressed tail is the other's unstressed ending ("free"/"happy").
    private static func isStressShift(_ lhs: RhymeTail, _ rhs: RhymeTail) -> Bool {
        let lhsFull = [lhs.vowel] + lhs.coda
        let rhsFull = [rhs.vowel] + rhs.coda
        return (rhs.coda.count >= lhsFull.count && Array(rhs.coda.suffix(lhsFull.count)) == lhsFull)
            || (lhs.coda.count >= rhsFull.count && Array(lhs.coda.suffix(rhsFull.count)) == rhsFull)
    }

    static func rhymeKeys(
        for word: String,
        maxDepth: Int = 2,
        dictionary: PronunciationDictionary = .shared
    ) -> [String] {
        let normalized = normalizeWord(word)
        guard normalized.count >= 2, !stopwords.contains(normalized) else {
            return []
        }

        let variants = dictionary.pronunciations(for: normalized)
        guard !variants.isEmpty else {
            return fallbackRhymeKeys(for: normalized, maxDepth: maxDepth)
        }

        var keys: [String] = []
        for phones in variants {
            for key in rhymeKeysForPhones(phones, maxDepth: maxDepth) where !keys.contains(key) {
                keys.append(key)
            }
        }
        return keys
    }

    static func metricFeet(_ stressPattern: [Int]) -> String {
        stride(from: 0, to: stressPattern.count, by: 2).map { start in
            stressPattern[start..<min(start + 2, stressPattern.count)]
                .map { stress in
                    switch stress {
                    case 1: return "ˈDA"
                    case 2: return "ˌDA"
                    default: return "da"
                    }
                }
                .joined(separator: " ")
        }.joined(separator: " | ")
    }

    static func normalizeWord(_ word: String) -> String {
        let scalars = word.lowercased().unicodeScalars.lazy.map { scalar in
            // Curly and modifier apostrophes are the dictionary's straight one.
            scalar.value == 0x2019 || scalar.value == 0x02BC ? Unicode.Scalar(39) : scalar
        }.filter { scalar in
            (97...122).contains(Int(scalar.value)) || scalar.value == 39
        }
        return String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: CharacterSet(charactersIn: "'"))
    }

    /// The phone without its trailing stress digit. Not a regex: the index build
    /// calls this for every phone of every dictionary word.
    private static func basePhone(_ phone: String) -> String {
        guard let last = phone.last, last == "0" || last == "1" || last == "2" else { return phone }
        return String(phone.dropLast())
    }

    private static func stressForPhone(_ phone: String) -> Int? {
        guard let last = phone.last, let value = last.wholeNumberValue, (0...2).contains(value) else {
            return nil
        }
        return value
    }

    private static func stressPatternForPhones(_ phones: [String]) -> [Int] {
        phones.compactMap(stressForPhone)
    }

    private static func ipaForPhones(_ phones: [String]) -> String {
        let vowelIndexes = phones.indices.filter { vowels.contains(basePhone(phones[$0])) }
        var markers: [Int: String] = [:]

        for (vowelOffset, phoneIndex) in vowelIndexes.enumerated() {
            guard let stress = stressForPhone(phones[phoneIndex]), stress > 0 else {
                continue
            }
            let previousVowel = vowelOffset > 0 ? vowelIndexes[vowelOffset - 1] : nil
            let onsetIndex = previousVowel.map { $0 + 1 } ?? 0
            markers[onsetIndex] = stress == 1 ? "ˈ" : "ˌ"
        }

        return phones.indices.map { index in
            (markers[index] ?? "") + ipaForPhone(phones[index])
        }.joined()
    }

    private static func ipaForPhone(_ phone: String) -> String {
        let base = basePhone(phone)
        let stress = stressForPhone(phone)
        if base == "AH", stress == 0 { return "ə" }
        if base == "ER", stress == 0 { return "ɚ" }
        return ipaByPhone[base] ?? base.lowercased()
    }

    private static func fallbackStressPattern(for word: String) -> [Int] {
        let count = fallbackSyllableCount(word)
        guard count > 0 else { return [] }
        return (0..<count).map { $0 == 0 ? 1 : 0 }
    }

    private static func fallbackSyllableCount(_ word: String) -> Int {
        let w = normalizeWord(word)
        guard !w.isEmpty else { return 0 }
        if w.count <= 2 { return 1 }

        var count = 0
        var previousWasVowel = false
        let vowels = Set("aeiouy")

        for ch in w {
            let isVowel = vowels.contains(ch)
            if isVowel, !previousWasVowel { count += 1 }
            previousWasVowel = isVowel
        }

        let syllabicLe: Bool = {
            if w.hasSuffix("le"), w.count >= 3 {
                return !vowels.contains(w[w.index(w.endIndex, offsetBy: -3)])
            }
            if w.hasSuffix("les"), w.count >= 4 {
                return !vowels.contains(w[w.index(w.endIndex, offsetBy: -4)])
            }
            return false
        }()

        if !syllabicLe {
            if w.hasSuffix("e"), count > 1 {
                count -= 1
            } else if w.hasSuffix("es"), !w.hasSuffix("ses"), !w.hasSuffix("zes"), count > 1 {
                count -= 1
            }
        }
        if w.hasSuffix("ed"), !w.hasSuffix("ted"), !w.hasSuffix("ded"), count > 1 { count -= 1 }

        return max(count, 1)
    }

    private static func fallbackRhymeKeys(for word: String, maxDepth: Int) -> [String] {
        var phonetic = normalizeWord(word)
        guard phonetic.count >= 2, !stopwords.contains(phonetic) else {
            return []
        }

        for (from, to) in substitutions {
            phonetic = phonetic.replacingOccurrences(of: from, with: to)
        }
        if phonetic.count > 2, phonetic.hasSuffix("e"), !phonetic.hasSuffix("le") {
            phonetic.removeLast()
        }

        var starts: [String.Index] = []
        var inGroup = false
        for index in phonetic.indices {
            let ch = phonetic[index]
            let offset = phonetic.distance(from: phonetic.startIndex, to: index)
            let isVowel = "aeiou".contains(ch) || (ch == "y" && offset > 0)
            if isVowel, !inGroup { starts.append(index) }
            inGroup = isVowel
        }

        return starts.suffix(maxDepth).reversed().map { String(phonetic[$0...]) }
    }

    private static func rhymeKeysForPhones(_ phones: [String], maxDepth: Int) -> [String] {
        let bases = phones.map(basePhone)
        let vowelIndexes = bases.indices.filter { vowels.contains(bases[$0]) }
        guard !vowelIndexes.isEmpty else { return [] }

        let stressed = vowelIndexes.filter { (stressForPhone(phones[$0]) ?? 0) > 0 }
        let anchors = stressed.isEmpty ? vowelIndexes : stressed
        return anchors.suffix(maxDepth).reversed().map { index in
            bases[index...].joined(separator: " ")
        }
    }

    private static func rhymeTailForPhones(_ phones: [String]) -> RhymeTail? {
        let bases = phones.map(basePhone)
        let vowelIndexes = bases.indices.filter { vowels.contains(bases[$0]) }
        guard !vowelIndexes.isEmpty else { return nil }
        let stressed = vowelIndexes.filter { (stressForPhone(phones[$0]) ?? 0) > 0 }
        guard let vowelIndex = (stressed.isEmpty ? vowelIndexes : stressed).last else { return nil }
        return RhymeTail(
            vowel: bases[vowelIndex],
            coda: Array(bases[(vowelIndex + 1)...])
        )
    }
}
