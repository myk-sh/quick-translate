import SwiftUI
import Translation

// Keep overflow discoverable even when macOS hides scroll bars until scrolling.
struct ReadingViewport: ViewModifier {
    let height: CGFloat
    @State private var position = CGPoint.zero

    func body(content: Content) -> some View {
        content
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: CGPoint.self) { geometry in
                let total = geometry.contentSize.height
                let extra = total - geometry.containerSize.height
                guard extra > 1 else { return .zero }
                let progress = min(max(geometry.contentOffset.y / extra, 0), 1)
                return CGPoint(x: progress, y: geometry.containerSize.height / total)
            } action: { _, value in
                position = value
            }
            .frame(height: height)
            .clipped()
            .overlay(alignment: .topTrailing) {
                if position.y > 0 {
                    let thumb = min(height, max(20, height * position.y))
                    Capsule().fill(.secondary.opacity(0.35))
                        .frame(width: 3, height: thumb)
                        .offset(y: (height - thumb) * position.x)
                        .allowsHitTesting(false)
                }
            }
    }
}

private struct Passage: View {
    let text: String
    let limit: CGFloat
    let fontSize: CGFloat
    @State private var measured: CGFloat = 0

    var body: some View {
        let dense = text.count > 320 || text.lazy.filter { $0.isNewline }.prefix(9).count >= 9
        ScrollView(.vertical) {
            Text(verbatim: text)
                .font(.system(size: dense ? max(14, fontSize - 1) : fontSize))
                .lineSpacing(dense ? 2 : 3)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.trailing, 8)
                .onGeometryChange(for: CGFloat.self) { ceil($0.size.height) } action: {
                    measured = $0
                }
        }
        .modifier(ReadingViewport(height: min(limit, measured > 0 ? measured : 24)))
    }
}

struct Panel: View {
    @State private var input: ClipboardInput
    @State private var generation = UUID()

    let availableHeight: CGFloat

    init(_ input: ClipboardInput, availableHeight: CGFloat = 800) {
        self.availableHeight = availableHeight
        _input = State(initialValue: input)
    }
    @State private var languages: [Locale.Language] = []

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 9) {
                Image(systemName: "translate").font(.title2).foregroundStyle(.indigo)
                Text("Quick Translate").font(.headline)
                Spacer()
                Button(action: paste) { Image(systemName: "clipboard") }
                    .help("Paste and translate (⌘V)").keyboardShortcut("v")
                Divider().frame(height: 16)
                Button("Quit") { NSApp.terminate(nil) }
                    .font(.callout.weight(.medium))
                    .keyboardShortcut("q")
                    .help("Quit Quick Translate (⌘Q)")
            }
            .buttonStyle(.plain).font(.system(size: 16))

            TranslationContent(input: input, languages: languages, availableHeight: availableHeight)
                .id(generation)
        }
        .padding(18).frame(width: 394)
        .fixedSize(horizontal: false, vertical: true)
        .task { languages = await Request.languages() }
    }

    private func paste() {
        input = .read()
        generation = UUID()
    }
}

private struct TranslationContent: View {
    let input: ClipboardInput
    let languages: [Locale.Language]
    let availableHeight: CGFloat
    @State private var request: Request?
    @State private var failure: String?

    var body: some View {
        if let request {
            ResultView(request: request, languages: languages, availableHeight: availableHeight) { language in
                self.request = Request(request.text, language: language)
            }.id(request.id)
        } else if let failure {
            Label(failure, systemImage: "photo.badge.exclamationmark")
                .foregroundStyle(.secondary).padding(.vertical)
        } else {
            ProgressView("Reading clipboard…")
                .controlSize(.small).padding(.vertical)
                .task { await load() }
        }
    }

    private func load() async {
        switch input {
        case .text(let text):
            request = Request(text)
        case .image(let data):
            do {
                let text = try await ScreenshotOCR.recognize(data)
                guard !Task.isCancelled else { return }
                if text.isEmpty {
                    failure = "No text found. Try a closer crop of the screenshot."
                } else {
                    request = Request(text)
                }
            } catch {
                guard !Task.isCancelled else { return }
                failure = "Couldn’t read the image. Copy a new screenshot and press ⌘V."
            }
        }
    }
}

private struct ResultView: View {
    let request: Request
    let languages: [Locale.Language]
    let availableHeight: CGFloat
    let select: (Locale.Language?) -> Void
    @State private var detected: Locale.Language?
    @State private var output = ""
    @State private var error: String?
    @State private var copied = false
    @AppStorage("learnThai") private var learnThai = false
    @AppStorage("hideEnglish") private var hideEnglish = false
    // Reserve space for the popover margins, headers, footer and study controls.
    private var readingSpace: CGFloat { max(110, availableHeight - (studying ? 350 : 290)) }
    private var sourceLimit: CGFloat { min(studying ? 164 : 144, floor(readingSpace * 0.43)) }
    private var outputLimit: CGFloat { min(220, readingSpace - sourceLimit) }
    private var studying: Bool { learnThai && ThaiWord.containsThai(request.text) }

    var body: some View {
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 10) {
                Menu {
                    Button("Detect automatically") { select(nil) }
                    Divider()
                    ForEach(languages, id: \.minimalIdentifier) { language in
                        Button(Request.name(language)) { select(language) }
                    }
                } label: {
                    Text((request.source ?? detected).map(Request.name) ?? "Detect language")
                        .fontWeight(.semibold)
                }
                .menuStyle(.borderlessButton).fixedSize()
                if request.text.isEmpty {
                    Text("Copy text or take a screenshot with ⌃⇧⌘4, then click the menu bar icon or press ⌘V.")
                        .foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
                } else if studying {
                    ThaiReader(text: request.text, ready: !output.isEmpty, limit: sourceLimit)
                } else {
                    Passage(text: request.text, limit: sourceLimit, fontSize: 15)
                }
            }.padding(.horizontal, 4).zIndex(1)

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("English", systemImage: "arrow.down.right")
                        .font(.headline).foregroundStyle(.indigo)
                    Spacer()
                    if studying {
                        Button(hideEnglish ? "Reveal" : "Hide") { hideEnglish.toggle() }
                            .controlSize(.small)
                    }
                }
                if request.text.isEmpty {
                    Text("Your translation will appear here.").foregroundStyle(.secondary)
                } else if let error {
                    Passage(text: error, limit: max(36, outputLimit - 36), fontSize: 14).foregroundStyle(.secondary)
                    Button("Try again") { select(request.source) }
                } else if output.isEmpty {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("Translating…").foregroundStyle(.secondary)
                    }
                    .translationTask(request.configuration) { session in
                        await translate(session)
                    }
                } else if studying && hideEnglish {
                    Text("Read the Thai first, then reveal the translation.")
                        .foregroundStyle(.secondary)
                } else {
                    Passage(text: output, limit: outputLimit, fontSize: 17)
                }
            }
            // The loading card can be short, but its translated viewport must never compress.
            .fixedSize(horizontal: false, vertical: true)
            .padding(15).frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
            .background(.indigo.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))
            .clipped()

            HStack {
                Label("On this Mac", systemImage: "lock.fill").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button {
                    NSPasteboard.general.clearContents()
                    copied = NSPasteboard.general.setString(output, forType: .string)
                } label: {
                    Label(copied ? "Copied" : "Copy English", systemImage: copied ? "checkmark" : "doc.on.doc")
                }
                .keyboardShortcut("c", modifiers: [.command, .shift])
                .buttonStyle(.borderedProminent).tint(.indigo).disabled(output.isEmpty)
            }
        }
    }

    private func translate(_ session: TranslationSession) async {
        if request.isEnglish {
            detected = Request.english
            output = request.text
            return
        }
        do {
            let result = try await session.translate(request.text)
            detected = result.sourceLanguage
            output = result.targetText
        } catch TranslationError.unsupportedSourceLanguage, TranslationError.unsupportedLanguagePairing {
            error = "This language can’t be translated to English on this Mac. Check the source language above."
        } catch TranslationError.unableToIdentifyLanguage, TranslationError.nothingToTranslate {
            error = "Choose a language above or copy a longer passage."
        } catch {
            self.error = error.localizedDescription
        }
    }
}
