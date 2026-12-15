import Foundation

@MainActor
enum StudyChecks {
    static func run() {
        let readings = ["วันนี้": "wan-níi", "ขอบคุณ": "khɔ̀ɔp-khun", "มาก": "mâak",
                        "ไหม": "mǎi", "ใหม่": "mài", "มา": "maa", "ฉัน": "chǎn",
                        "สวัสดี": "sà-wàt-dii", "รถไฟ": "rót-fai", "ข้าว": "khâao"]
        for (word, expected) in readings {
            let actual = Pronunciation.reading(word)
            precondition(actual == expected, "\(word) expected \(expected), got \(actual ?? "nil")")
        }
        precondition(Pronunciation.reading("xyz") == nil)
        let suite = "QuickTranslate.Tests.\(UUID())"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let now = Date()
        let deck = Deck(defaults: defaults)
        deck.record("วันนี้", meaning: nil, now: now)
        deck.record("วันนี้", meaning: nil, now: now.addingTimeInterval(1))
        precondition(deck.cards.isEmpty)
        let restored = Deck(defaults: defaults)
        restored.record("วันนี้", meaning: "Today", now: now.addingTimeInterval(3))
        precondition(restored.due(now.addingTimeInterval(4)).first?.meaning == "Today")
        restored.rate("วันนี้", .again, now: now)
        precondition(restored.due(now.addingTimeInterval(599)).isEmpty)
        precondition(restored.due(now.addingTimeInterval(600)).count == 1)
        restored.rate("วันนี้", .good, now: now)
        precondition(Deck(defaults: defaults).cards["วันนี้"]?.days == 2)
        restored.rate("วันนี้", .easy, now: now)
        precondition(restored.cards["วันนี้"]?.days == 7)
        restored.record("วันนี้", meaning: nil, now: now)
        restored.record("วันนี้", meaning: nil, now: now.addingTimeInterval(4))
        precondition(restored.due(now.addingTimeInterval(5)).count == 1)
        restored.remove("วันนี้")
        precondition(Deck(defaults: defaults).cards.isEmpty)
        restored.record("มาก", meaning: nil, now: now)
        restored.record("มาก", meaning: nil, now: now.addingTimeInterval(31 * 86400))
        precondition(restored.cards.isEmpty)
        restored.save("มาก", meaning: "Very")
        restored.clear()
        precondition(Deck(defaults: defaults).cards.isEmpty)
        print("Tone marks, click filtering, persistence, scheduling and removal passed.")
    }
}
