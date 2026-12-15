import NaturalLanguage

struct ThaiWord: Identifiable {
    let id: Int
    let text: String
    let isThai: Bool

    static func containsThai(_ text: String) -> Bool {
        text.unicodeScalars.contains { (0x0E01...0x0E2E).contains($0.value) }
    }

    static func tokenize(_ text: String) -> [Self] {
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.setLanguage(.thai)
        var result = [Self]()
        func append(_ value: String) {
            result.append(Self(id: result.count, text: value, isThai: containsThai(value)))
        }

        // Tokenize uninterrupted Thai runs separately. A newline can otherwise
        // cause NLTokenizer to skip the following line in mixed-script text.
        func isThaiLetter(_ c: Character) -> Bool {
            guard let code = c.unicodeScalars.first?.value else { return false }
            return (0x0E01...0x0E4E).contains(code)
        }
        var start = text.startIndex
        while start < text.endIndex {
            let thai = isThaiLetter(text[start])
            var end = text.index(after: start)
            if !text[start].isWhitespace {
                while end < text.endIndex, !text[end].isWhitespace, isThaiLetter(text[end]) == thai {
                    end = text.index(after: end)
                }
            }
            let run = String(text[start..<end])
            if thai {
                tokenizer.string = run
                var cursor = run.startIndex
                for range in tokenizer.tokens(for: run.startIndex..<run.endIndex) {
                    if cursor < range.lowerBound { append(String(run[cursor..<range.lowerBound])) }
                    append(String(run[range]))
                    cursor = range.upperBound
                }
                if cursor < run.endIndex { append(String(run[cursor...])) }
            } else {
                append(run)
            }
            start = end
        }
        return result
    }

    // Common particles are often lost when translating a single word in isolation.
    static let meanings = [
        "ครับ": "Polite ending (male speaker)",
        "ค่ะ": "Polite ending (female speaker)",
        "คะ": "Polite question ending (female speaker)",
        "ไหม": "Turns a statement into a yes/no question",
        "นะ": "Softens a request or seeks agreement",
        "ก็": "Also, then, or so",
        "จะ": "Will, going to",
        "ไม่": "No, not",
        "สวัสดี": "Hello, goodbye",
        "ขอบคุณ": "Thank you",
        "มาก": "Very, a lot"
    ]
}
