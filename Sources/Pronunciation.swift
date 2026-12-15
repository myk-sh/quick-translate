import Foundation

enum Pronunciation {
    private static let dictionary: [String: String] = {
        guard let url = Bundle.main.url(forResource: "ipa", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let entries = try? JSONDecoder().decode([String: String].self, from: data)
        else { return [:] }
        return entries
    }()

    static func reading(_ word: String) -> String? {
        if let ipa = dictionary[word] { return romanize(ipa) }
        // A tokenizer can join two known words. Avoid guessing from single letters.
        guard word.count > 3, word.count <= 48 else { return nil }
        for boundary in word.indices.dropFirst(2).dropLast().reversed() {
            if let a = dictionary[String(word[..<boundary])],
               let b = dictionary[String(word[boundary...])] {
                return romanize(a) + "-" + romanize(b)
            }
        }
        return nil
    }

    static func romanize(_ ipa: String) -> String {
        ipa.trimmingCharacters(in: CharacterSet(charactersIn: "/")).split(separator: ".").map { part in
            var syllable = String(part)
            let tones = ["˧": "", "˨˩": "\u{300}", "˥˩": "\u{302}", "˦˥": "\u{301}", "˩˩˦": "\u{30c}"]
            guard let tone = tones.first(where: { syllable.hasSuffix($0.key) }) else { return syllable }
            syllable.removeLast(tone.key.count)
            // Strip non-syllabic and unreleased marks before iterating graphemes.
            syllable = syllable.unicodeScalars.filter { !["\u{31a}", "\u{32f}", "\u{361}"].contains($0) }
                .map(String.init).joined()
            for (source, target) in [("tɕʰ","ch"), ("tɕ","j"), ("ʰ","h"), ("ʔ",""), ("ŋ","ng"),
                                     ("ɯ","ʉ"), ("ɤ","ə")] {
                syllable = syllable.replacingOccurrences(of: source, with: target)
            }
            if syllable.hasPrefix("j"), part.hasPrefix("j") { syllable.replaceSubrange(...syllable.startIndex, with: "y") }
            if syllable.hasSuffix("j") { syllable.removeLast(); syllable.append("i") }
            if syllable.hasSuffix("w") { syllable.removeLast(); syllable.append("o") }
            var result = ""
            var vowel: Character?
            for char in syllable {
                if char == "ː", let vowel { result.append(vowel); continue }
                result.append(char)
                if vowel == nil && "aeiouɛɔʉə".contains(char) {
                    vowel = char
                    result += tone.value
                }
            }
            return result.precomposedStringWithCanonicalMapping
        }.joined(separator: "-")
    }
}
