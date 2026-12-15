import SwiftUI
import Translation

struct Panel: View {
    @State private var input: ClipboardInput
    @State private var generation = UUID()

    init(_ input: ClipboardInput) {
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

            TranslationContent(input: input, languages: languages)
                .id(generation)
        }
        .padding(18).frame(width: 394)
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
    @State private var request: Request?
    @State private var failure: String?

    var body: some View {
        if let request {
            ResultView(request: request, languages: languages) { language in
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
    let select: (Locale.Language?) -> Void
    @State private var detected: Locale.Language?
    @State private var output = ""
    @State private var error: String?
    @State private var copied = false
    @AppStorage("learnThai") private var learnThai = false
    @AppStorage("hideEnglish") private var hideEnglish = false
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
                    ThaiReader(text: request.text, ready: !output.isEmpty)
                } else {
                    passage(request.text, height: 92, size: 14)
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
                    Text(error).foregroundStyle(.secondary)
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
                    passage(output, height: 180, size: 17)
                }
            }
            .padding(15).frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
            .background(.indigo.opacity(0.09), in: RoundedRectangle(cornerRadius: 16))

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

    private func passage(_ text: String, height: CGFloat, size: CGFloat) -> some View {
        let content = Text(verbatim: text).font(.system(size: size)).lineSpacing(3)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
        return ViewThatFits(in: .vertical) {
            content.fixedSize(horizontal: false, vertical: true)
            ScrollView { content }.frame(height: height)
        }.frame(maxHeight: height).fixedSize(horizontal: false, vertical: true)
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
