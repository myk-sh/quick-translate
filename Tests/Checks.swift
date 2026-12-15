import Foundation
import Translation

@main
struct Checks {
    static func main() async throws {
        StudyChecks.run()
        try await OCRChecks.run()
        let phrase = "สวัสดีครับ วันนี้สบายดีไหม?\nขอบคุณมาก 123"
        let words = ThaiWord.tokenize(phrase)
        precondition(words.map(\.text).joined() == phrase)
        precondition(words.filter(\.isThai).map(\.text) == ["สวัสดี", "ครับ", "วันนี้", "สบายดี", "ไหม", "ขอบคุณ", "มาก"])
        precondition(!ThaiWord.containsThai("Bonjour!"))
        print("Thai word boundaries and punctuation passed.")
        precondition(Request(nil).text.isEmpty)
        precondition(Request("  \n ").text.isEmpty)
        let sample = Request("  Hola, ¿cómo estás?\n")
        precondition(sample.text == "Hola, ¿cómo estás?")
        precondition(sample.configuration.source == nil)
        precondition(sample.configuration.target == Request.english)
        precondition(!sample.isEnglish)
        precondition(Request("This is an ordinary sentence in English.").isEnglish)
        precondition(!Request("สวัสดีครับ วันนี้สบายดีไหม").isEnglish)
        let spanish = Locale.Language(identifier: "es")
        let manual = Request("no", language: spanish)
        precondition(manual.configuration.source == spanish && !manual.isEnglish)
        precondition(manual.id != Request("no", language: spanish).id)
        print("Input, detection, retry and language selection passed.")
        if #available(macOS 26.4, *) {
            let availability = LanguageAvailability(preferredStrategy: .highFidelity)
            for (code, phrase) in [("es", "Gracias por tu ayuda."), ("th", "ขอบคุณมาก"), ("fr", "Bonjour tout le monde.")] {
                let language = Locale.Language(identifier: code)
                guard await availability.status(from: language, to: Request.english) == .installed else {
                    print("Skipping \(code) translation, missing language pack.")
                    continue
                }
                let session = TranslationSession(installedSource: language, target: Request.english, preferredStrategy: .highFidelity)
                let response = try await session.translate(phrase)
                precondition(!response.targetText.isEmpty && response.targetText != phrase)
                print("\(code) → \(response.targetText)")
            }
        }
    }
}
