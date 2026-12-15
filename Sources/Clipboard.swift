import AppKit
import Vision
import CoreImage

enum ClipboardInput {
    case text(String)
    case image(Data)

    @MainActor
    static func read(_ board: NSPasteboard = .general) -> Self {
        if let data = board.data(forType: .png) ?? board.data(forType: .tiff) {
            return .image(data)
        }
        return .text(board.string(forType: .string) ?? "")
    }
}

enum ScreenshotOCR {
    static func recognize(_ data: Data) async throws -> String {
        try Task.checkCancellation()
        // Vision performs blocking work. Keep it off Swift's cooperative executor.
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                continuation.resume(with: Result { try readImage(data) })
            }
        }
    }

    private static func readImage(_ data: Data) throws -> String {
        let request = VNRecognizeTextRequest()
        request.recognitionLevel = .accurate
        request.automaticallyDetectsLanguage = true
        request.usesLanguageCorrection = true
        guard let image = CIImage(data: data, options: [.applyOrientationProperty: true]) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        // Small crops can lose a line when Thai vowel marks sit near the next line.
        let longestSide = max(image.extent.width, image.extent.height)
        let scale = min(2, max(1, 1600 / longestSide))
        let scaled = OCRFilter.removingIcons(from: image).transformed(by: .init(scaleX: scale, y: scale))
        try VNImageRequestHandler(ciImage: scaled).perform([request])
        return (request.results ?? []).compactMap {
            $0.topCandidates(1).first?.string
        }.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
