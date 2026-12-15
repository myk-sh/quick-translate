import SwiftUI
import Translation
import AVFoundation

struct Review: View {
    @ObservedObject var deck: Deck
    @State private var queue: [String] = []
    @State private var browsing = false
    @State private var listening = false
    @State private var clearing = false
    @State private var started = false
    @State private var speaker = AVSpeechSynthesizer()
    @AppStorage("autoThaiCards") private var automatic = true

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Label("Thai review", systemImage: "rectangle.stack").font(.headline)
                Spacer()
                Button(browsing ? "Review" : "All words (\(deck.cards.count))") {
                    browsing.toggle()
                    if !browsing { start(deck.due()) }
                }.controlSize(.small)
            }
            if browsing {
                library
            } else if let word = queue.first, let card = deck.cards[word] {
                Picker("Prompt", selection: $listening) {
                    Text("Read").tag(false)
                    Text("Listen").tag(true)
                }.pickerStyle(.segmented).labelsHidden()
                Flashcard(deck: deck, card: card, listening: listening, speaker: speaker) { rating in
                    deck.rate(word, rating)
                    queue.removeFirst()
                }.id(word + (listening ? "-audio" : "-read"))
                Text("\(queue.count) remaining").font(.caption).foregroundStyle(.secondary)
            } else if deck.cards.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "bookmark").font(.title).foregroundStyle(.indigo)
                    Text("Your first word").font(.headline)
                    Text("Turn on Learn Thai, then right-click a Thai word to save it. You can also save words automatically after two pronunciation clicks.")
                        .multilineTextAlignment(.center).foregroundStyle(.secondary)
                }.padding()
            } else {
                TimelineView(.periodic(from: .now, by: 15)) { time in
                    let due = deck.due(time.date)
                    VStack(spacing: 10) {
                        Image(systemName: "checkmark.circle").font(.largeTitle).foregroundStyle(.indigo)
                        Text(due.isEmpty ? "Caught up" : "\(due.count) due").font(.headline)
                        if due.isEmpty, let next = deck.ordered.first {
                            Text("Next review \(next.due.formatted(date: .abbreviated, time: .shortened))")
                                .foregroundStyle(.secondary)
                        }
                        Button(due.isEmpty ? "Practice early" : "Review now") {
                            start(due.isEmpty ? deck.ordered : due)
                        }
                    }.padding()
                }
            }
            Divider()
            Toggle("Save words after two clicks", isOn: $automatic)
                .toggleStyle(.checkbox).font(.callout)
                .help("Clicks must be at least two seconds apart and within 30 days.")
        }
        .padding(18).frame(width: 394)
        .onAppear { if !started { start(deck.due()) } }
        .onDisappear { speaker.stopSpeaking(at: .immediate) }
    }

    private func start(_ cards: [Card]) {
        started = true
        queue = cards.map(\.word)
    }

    private var library: some View {
        VStack {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(deck.ordered) { card in
                        HStack {
                            Button {
                                start([card])
                                browsing = false
                            } label: {
                                VStack(alignment: .leading) {
                                    Text(card.word).font(.title3)
                                    Text(card.meaning ?? Pronunciation.reading(card.word) ?? "Review")
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                                }
                            }.buttonStyle(.plain)
                            Spacer()
                            Text(card.due <= Date() ? "Due" : card.due.formatted(date: .numeric, time: .omitted))
                                .font(.caption).foregroundStyle(.secondary)
                            Button { deck.remove(card.word) } label: { Image(systemName: "trash") }
                                .buttonStyle(.plain).help("Remove this word")
                        }
                    }
                }
            }.frame(height: 220)
            Button("Clear words and click history…", role: .destructive) { clearing = true }
                .controlSize(.small)
                .confirmationDialog("Delete all Thai cards and click history?", isPresented: $clearing) {
                    Button("Delete all", role: .destructive) { deck.clear(); start([]); browsing = false }
                }
        }
    }
}

private struct Flashcard: View {
    let deck: Deck
    let card: Card
    let listening: Bool
    let speaker: AVSpeechSynthesizer
    let rate: (Card.Rating) -> Void
    @State private var revealed = false
    @State private var failed = false
    @State private var noVoice = false
    @AppStorage("slowThai") private var slow = false

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 9) {
                if !listening || revealed {
                    Text(card.word).font(.system(size: 33)).textSelection(.enabled)
                }
                Button(action: play) {
                    Label(listening && !revealed ? "Play word" : "Hear it", systemImage: "speaker.wave.2")
                }.controlSize(.small)
                if noVoice { Text("Thai voice unavailable").font(.caption) }
                if revealed {
                    if let latin = Pronunciation.reading(card.word) {
                        Text(latin).font(.title3.weight(.medium)).foregroundStyle(.indigo)
                    }
                    if let meaning = card.meaning ?? ThaiWord.meanings[card.word] {
                        Text(meaning).font(.title3).multilineTextAlignment(.center)
                    } else if failed {
                        Button("Retry translation") { failed = false }
                    } else {
                        ProgressView().controlSize(.small)
                            .translationTask(Request(card.word, language: .init(identifier: "th")).configuration) { session in
                                do {
                                    let answer = try await session.translate(card.word)
                                    deck.setMeaning(answer.targetText, for: card.word)
                                } catch { failed = true }
                            }
                    }
                } else {
                    Text(listening ? "Which word did you hear?" : "What does this mean?")
                        .foregroundStyle(.secondary)
                }
            }
            .padding().frame(maxWidth: .infinity, minHeight: 184)
            .background(.indigo.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
            if revealed {
                HStack {
                    ForEach(Card.Rating.allCases, id: \.self) { rating in
                        let days = card.interval(rating)
                        Button { rate(rating) } label: {
                            VStack {
                                Text(rating.rawValue).fontWeight(.medium)
                                Text(days == 0 ? "10 min" : "\(days)d").font(.caption)
                            }.frame(maxWidth: .infinity).padding(.vertical, 4)
                        }
                    }
                }
            } else {
                Button("Show answer") { revealed = true }
                    .buttonStyle(.borderedProminent).tint(.indigo).keyboardShortcut(.space, modifiers: [])
            }
        }
        .task {
            guard listening else { return }
            try? await Task.sleep(for: .milliseconds(120))
            if !Task.isCancelled { play() }
        }
        .onDisappear { speaker.stopSpeaking(at: .immediate) }
    }

    private func play() {
        speaker.stopSpeaking(at: .immediate)
        guard let voice = AVSpeechSynthesisVoice(language: "th-TH") else { noVoice = true; return }
        let utterance = AVSpeechUtterance(string: card.word)
        utterance.voice = voice
        utterance.rate = slow ? 0.35 : AVSpeechUtteranceDefaultSpeechRate
        speaker.speak(utterance)
    }
}
