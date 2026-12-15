import AppKit

@MainActor
enum OCRChecks {
    static func picture(_ text: String, size: CGFloat, dark: Bool, ink: NSColor? = nil) -> Data {
        let font = NSFont(name: dark ? "SukhumvitSet-Medium" : "Thonburi", size: size) ?? NSFont.systemFont(ofSize: size)
        let label = NSAttributedString(string: text, attributes: [
            .font: font, .foregroundColor: ink ?? (dark ? NSColor.white : NSColor.black)
        ])
        let width = Int(label.size().width) + 60
        let height = Int(label.size().height) + 50
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        (dark ? NSColor.darkGray : NSColor.white).setFill()
        NSRect(x: 0, y: 0, width: width, height: height).fill()
        label.draw(at: NSPoint(x: 30, y: 25))
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: dark ? .tiff : .png, properties: [:])!
    }

    static func run() async throws {
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        board.setString("Hola", forType: .string)
        guard case .text("Hola") = ClipboardInput.read(board) else { fatalError("Missing plain text") }
        let blank = try await ScreenshotOCR.recognize(picture("", size: 40, dark: false))
        precondition(blank.isEmpty)
        for dark in [false, true] {
            let image = picture("เริ่ม 12,345💖 วันนี้", size: 36, dark: dark)
            let filtered = OCRFilter.removingIcons(from: CIImage(data: image)!)
            let result = try await ScreenshotOCR.recognize(image)
            print("Emoji price", result)
            precondition(result.contains("12,345") && !result.contains("12,3459"))
            precondition(filtered.extent.width > 0)
        }
        let colored = picture("12,349.99", size: 42, dark: false, ink: .systemBlue)
        let original = CIImage(data: colored)!
        precondition(OCRFilter.removingIcons(from: original) === original)
        let price = try await ScreenshotOCR.recognize(colored)
        print("Colored price", price)
        precondition(price == "12,349.99")
        let samples: [(String, CGFloat, Bool)] = [
            ("สวัสดีครับ วันนี้สบายดีไหม", 38, false),
            ("ขอบคุณมาก", 28, true),
            ("กรุณารอสักครู่\nรถไฟจะมาถึงในอีกสิบนาที", 32, false),
            ("ร้านเปิดทุกวัน เวลา 09:00 น.", 22, true),
            ("The train arrives at noon.", 32, false)
        ]
        for (expected, size, dark) in samples {
            let image = picture(expected, size: size, dark: dark)
            board.clearContents()
            board.setData(image, forType: dark ? .tiff : .png)
            guard case .image(let data) = ClipboardInput.read(board) else { fatalError("Missing image") }
            let start = Date()
            let actual = try await ScreenshotOCR.recognize(data)
            print("OCR duration", Date().timeIntervalSince(start))
            let request = Request(actual)
            precondition(!request.text.isEmpty)
            precondition(request.isEnglish == (expected == "The train arrives at noon."))
            print(actual == expected ? "exact" : "diff", expected, "→", actual)
            precondition(actual == expected, "OCR result differs from rendered text")
        }
    }
}
