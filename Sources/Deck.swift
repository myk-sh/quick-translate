import Foundation
import Combine
import CryptoKit

struct Card: Codable, Identifiable {
    let word: String
    var id: String { word }
    var meaning: String?
    var due: Date
    var days = 0
    var lapses = 0

    enum Rating: String, CaseIterable {
        case again = "Again", hard = "Hard", good = "Good", easy = "Easy"
    }

    func interval(_ rating: Rating) -> Int {
        switch rating {
        case .again: return 0
        case .hard: return min(365, max(1, Int(Double(days) * 1.2)))
        case .good: return days == 0 ? 2 : min(365, days * 2)
        case .easy: return days == 0 ? 4 : min(365, days * 3 + 1)
        }
    }

    mutating func rate(_ rating: Rating, now: Date) {
        days = interval(rating)
        if days == 0 { lapses += 1 }
        due = days == 0 ? now.addingTimeInterval(600) : Calendar.current.date(byAdding: .day, value: days, to: now)!
    }
}

@MainActor
final class Deck: ObservableObject {
    static let shared = Deck()
    @Published private(set) var cards: [String: Card]
    private var clicks: [String: Date]
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        cards = defaults.data(forKey: "thaiCards").flatMap {
            try? JSONDecoder().decode([String: Card].self, from: $0)
        } ?? [:]
        clicks = defaults.dictionary(forKey: "thaiClicks") as? [String: Date] ?? [:]
        prune(Date())
    }

    var ordered: [Card] {
        cards.values.sorted { $0.due == $1.due ? $0.word < $1.word : $0.due < $1.due }
    }

    func due(_ now: Date = Date()) -> [Card] { ordered.filter { $0.due <= now } }

    private func persist() {
        defaults.set(try? JSONEncoder().encode(cards), forKey: "thaiCards")
    }

    private func key(_ word: String) -> String {
        Data(SHA256.hash(data: Data(word.utf8))).base64EncodedString()
    }

    private func prune(_ now: Date) {
        clicks = clicks.filter { now.timeIntervalSince($0.value) < 30 * 86400 }
        defaults.set(clicks, forKey: "thaiClicks")
    }

    func record(_ word: String, meaning: String?, now: Date = Date()) {
        let hash = key(word)
        prune(now)
        if let last = clicks[hash] {
            guard now.timeIntervalSince(last) >= 2 else { return }
            save(word, meaning: meaning, now: now)
        } else {
            clicks[hash] = now
            defaults.set(clicks, forKey: "thaiClicks")
        }
    }

    func save(_ word: String, meaning: String?, now: Date = Date()) {
        clicks[key(word)] = nil
        defaults.set(clicks, forKey: "thaiClicks")
        var card = cards[word] ?? Card(word: word, due: now)
        if card.due > now { card.days = 0; card.due = now }
        if let meaning, meaning != "Translation unavailable" { card.meaning = meaning }
        cards[word] = card
        persist()
    }

    func setMeaning(_ meaning: String, for word: String) {
        guard cards[word] != nil else { return }
        cards[word]?.meaning = meaning
        persist()
    }

    func rate(_ word: String, _ rating: Card.Rating, now: Date = Date()) {
        cards[word]?.rate(rating, now: now)
        persist()
    }

    func remove(_ word: String) {
        cards[word] = nil
        clicks[key(word)] = nil
        defaults.set(clicks, forKey: "thaiClicks")
        persist()
    }

    func clear() {
        cards = [:]
        clicks = [:]
        defaults.removeObject(forKey: "thaiCards")
        defaults.removeObject(forKey: "thaiClicks")
    }
}
