import AppKit

let folder = URL(fileURLWithPath: ".build/AppIcon.iconset")
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let factor = CGFloat(pixels) / 1024
        NSGraphicsContext.current!.cgContext.scaleBy(x: factor, y: factor)
        let background = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186)
        NSGradient(starting: NSColor(srgbRed: 0.42, green: 0.48, blue: 1, alpha: 1),
                   ending: NSColor(srgbRed: 0.24, green: 0.13, blue: 0.73, alpha: 1))!.draw(in: background, angle: -55)
        func tile(_ x: CGFloat, _ y: CGFloat, _ glyph: String, _ color: NSColor, _ ink: NSColor) {
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: x, y: y, width: 354, height: 354), xRadius: 81, yRadius: 81).fill()
            let label = NSAttributedString(string: glyph, attributes: [.font: NSFont.systemFont(ofSize: 230, weight: .semibold), .foregroundColor: ink])
            label.draw(at: NSPoint(x: x + 177 - label.size().width / 2, y: y + 177 - label.size().height / 2))
        }
        tile(206, 464, "文", NSColor.white.withAlphaComponent(0.24), .white)
        tile(464, 206, "A", .white, .systemIndigo)
        NSGraphicsContext.current = nil
        let suffix = scale == 2 ? "@2x" : ""
        try bitmap.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
