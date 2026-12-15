import SwiftUI
import Translation
import AVFoundation

private struct WordWrap: Layout {
    let split: Bool
    let words: [ThaiWord]

    private func arrange(width: CGFloat, views: Subviews) -> ([CGPoint], CGFloat) {
        var points = [CGPoint]()
        var x: CGFloat = 0
        var y: CGFloat = 0
        var row: CGFloat = 30
        for (i, view) in views.enumerated() {
            let size = view.sizeThatFits(ProposedViewSize(width: width, height: nil))
            if i > 0, split, words[i].isThai, words[i-1].isThai { x += 8 }
            if x > 0 && x + size.width > width {
                x = 0
                y += row + 3
                row = 30
            }
            points.append(CGPoint(x: x, y: y))
            if words[i].text.first?.isNewline == true {
                x = 0
                y += row + 3
                row = 30
            } else {
                row = max(row, size.height)
                x += size.width
            }
        }
        return (points, y + row)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 350
        return CGSize(width: width, height: arrange(width: width, views: subviews).1)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let points = arrange(width: bounds.width, views: subviews).0
        for (i, view) in subviews.enumerated() {
            let p = points[i]
            view.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y),
                       proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}

private struct WordAnchor: PreferenceKey {
    static var defaultValue: Anchor<CGRect>? { nil }
    static func reduce(value: inout Anchor<CGRect>?, nextValue: () -> Anchor<CGRect>?) {
        value = nextValue() ?? value
    }
}

struct ThaiReader: View {
    let text: String
    let words: [ThaiWord]
    let ready: Bool
    let limit: CGFloat
    @AppStorage("splitThai") private var split = false
    @AppStorage("slowThai") private var slow = false
    @ObservedObject private var deck = Deck.shared
    @AppStorage("autoThaiCards") private var automatic = true
    @State private var hover: ThaiWord?
    @State private var cache = ThaiWord.meanings
    @State private var speaker = AVSpeechSynthesizer()
    @State private var voiceMissing = false
    @State private var passageHeight: CGFloat = 100

    init(text: String, ready: Bool, limit: CGFloat) {
        self.limit = limit
        self.text = text
        self.ready = ready
        words = ThaiWord.tokenize(text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Toggle("Split words", isOn: $split)
                Spacer()
                Toggle("Slow", isOn: $slow)
                Button { speak(text) } label: { Label("Listen", systemImage: "speaker.wave.2") }
                    .help("Read the whole passage aloud")
            }.controlSize(.small).toggleStyle(.checkbox)
            ScrollView {
                WordWrap(split: split, words: words) {
                    ForEach(words) { word in
                        if word.isThai {
                            Button {
                                if automatic { deck.record(word.text, meaning: cache[word.text]) }
                                speak(word.text)
                            } label: {
                                Text(verbatim: word.text).fixedSize(horizontal: false, vertical: true)
                                    .foregroundStyle(hover?.id == word.id ? Color.indigo : Color.primary)
                                    .background(hover?.id == word.id ? Color.indigo.opacity(0.14) : .clear,
                                                in: RoundedRectangle(cornerRadius: 5))
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if deck.cards[word.text] == nil {
                                    Button("Save for review") { deck.save(word.text, meaning: cache[word.text]) }
                                } else {
                                    Button("Remove from review") { deck.remove(word.text) }
                                }
                            }
                            .onHover { inside in
                                if inside { hover = word }
                                else if hover?.id == word.id { hover = nil }
                            }
                            .anchorPreference(key: WordAnchor.self, value: .bounds) {
                                hover?.id == word.id ? $0 : nil
                            }
                        } else if word.text.first?.isNewline == true {
                            Color.clear.frame(width: 0, height: 0)
                        } else {
                            Text(verbatim: word.text).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .font(.system(size: words.count > 40 ? 19 : 21))
                .padding(.trailing, 8)
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentSize.height } action: { _, height in
                passageHeight = max(36, ceil(height))
            }
            .modifier(ReadingViewport(height: min(passageHeight, limit)))
            .overlayPreferenceValue(WordAnchor.self) { anchor in
                if let anchor, let word = hover {
                    GeometryReader { proxy in
                        let rect = proxy[anchor]
                        let short = (cache[word.text]?.count ?? 0) < 16
                        let width: CGFloat = short ? 184 : 234
                        let height: CGFloat = short ? 59 : 78
                        VStack(spacing: 3) {
                            HStack(spacing: 4) {
                                if deck.cards[word.text] != nil { Image(systemName: "bookmark.fill").font(.caption) }
                                Text(Pronunciation.reading(word.text) ?? "Pronunciation unavailable")
                                    .lineLimit(1).minimumScaleFactor(0.7)
                            }.font(.system(size: 16, weight: .semibold)).foregroundStyle(.indigo)
                            hint(word.text)
                        }
                        .padding(.horizontal, 5)
                            .id(word.text)
                            .frame(width: width, height: height)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                            .shadow(color: .black.opacity(0.15), radius: 5, y: 2)
                            .position(x: min(max(rect.midX, width / 2), proxy.size.width - width / 2),
                                      y: rect.minY > height ? rect.minY - height / 2 - 3 : rect.maxY + height / 2 + 3)
                    }.allowsHitTesting(false)
                }
            }
            .zIndex(1)
            Text(voiceMissing ? "Add a Thai voice in macOS Speech settings." : "Hover for tones · Click to hear · Right-click to save")
                .font(.caption).foregroundStyle(.secondary)
        }.onDisappear { speaker.stopSpeaking(at: .immediate) }
    }

    @ViewBuilder
    private func hint(_ word: String) -> some View {
        if let meaning = cache[word] {
            Text(verbatim: meaning).font(.callout.weight(.medium))
                .multilineTextAlignment(.center).lineLimit(3).minimumScaleFactor(0.85).padding(.horizontal, 6)
        } else if ready {
            ProgressView().controlSize(.small)
                .translationTask(Request(word, language: .init(identifier: "th")).configuration) { session in
                    do {
                        try await Task.sleep(for: .milliseconds(140))
                        let result = try await session.translate(word)
                        cache[word] = result.targetText
                        deck.setMeaning(result.targetText, for: word)
                    } catch {
                        if !Task.isCancelled { cache[word] = "Translation unavailable" }
                    }
                }
        } else {
            Text("Waiting for Thai translation").font(.caption)
        }
    }

    private func speak(_ phrase: String) {
        speaker.stopSpeaking(at: .immediate)
        guard let voice = AVSpeechSynthesisVoice(language: "th-TH") else {
            voiceMissing = true
            return
        }
        let utterance = AVSpeechUtterance(string: phrase)
        utterance.voice = voice
        utterance.rate = slow ? 0.35 : AVSpeechUtteranceDefaultSpeechRate
        speaker.speak(utterance)
    }
}
