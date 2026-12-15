import NaturalLanguage
import Translation

struct Request: Identifiable {
    let id = UUID()
    let text: String
    let source: Locale.Language?
    static let english = Locale.Language(identifier: "en")

    init(_ raw: String?, language: Locale.Language? = nil) {
        text = raw?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        source = language
    }

    var isEnglish: Bool {
        if let source { return source.languageCode?.identifier == "en" }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(text.prefix(3000)))
        return (recognizer.languageHypotheses(withMaximum: 3)[.english] ?? 0) > 0.8
    }

    var configuration: TranslationSession.Configuration {
        if #available(macOS 26.4, *) {
            return .init(source: source, target: Self.english, preferredStrategy: .highFidelity)
        }
        return .init(source: source, target: Self.english)
    }

    static func name(_ language: Locale.Language) -> String {
        let code = language.minimalIdentifier
        return Locale(identifier: "en").localizedString(forIdentifier: code) ?? code
    }

    static func languages() async -> [Locale.Language] {
        let availability: LanguageAvailability
        if #available(macOS 26.4, *) {
            availability = LanguageAvailability(preferredStrategy: .highFidelity)
        } else {
            availability = LanguageAvailability()
        }
        return await availability.supportedLanguages.sorted { name($0) < name($1) }
    }
}
