import CoreImage

// Vision can attach an emoji to an adjacent number as an extra digit.
// Only mask small, multicolored icons on flat, neutral backgrounds.
// Never rewrite OCR strings or infer how many digits a price should have.
enum OCRFilter {
    private static let context = CIContext()
    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!

    static func removingIcons(from image: CIImage) -> CIImage {
        let bounds = image.extent.integral
        let w = Int(bounds.width), h = Int(bounds.height)
        guard w >= 12, h >= 12, w <= 8192, h <= 8192, w * h <= 16_000_000 else { return image }
        var pixels = [UInt32](repeating: 0, count: w * h)
        pixels.withUnsafeMutableBytes { buffer in
            context.render(image, toBitmap: buffer.baseAddress!, rowBytes: w * 4,
                           bounds: bounds, format: .RGBA8, colorSpace: space)
        }

        var count = 0
        var colored = [Bool](repeating: false, count: pixels.count)
        for i in pixels.indices {
            let p = pixels[i]
            let r = p & 255, g = p >> 8 & 255, b = p >> 16 & 255
            if max(r, g, b) - min(r, g, b) >= 40 {
                colored[i] = true
                count += 1
            }
        }

        // Avoid scanning photographic scenes and large tinted backgrounds.
        guard count >= 30, count <= min(1_000_000, pixels.count / 3) else { return image }

        var changed = false
        var queue = [Int]()
        for seed in colored.indices where colored[seed] {
            queue.removeAll(keepingCapacity: true)
            queue.append(seed)
            colored[seed] = false
            var left = seed % w, right = left, top = seed / w, bottom = top
            var cursor = 0
            while cursor < queue.count {
                let index = queue[cursor]
                cursor += 1
                let x = index % w, y = index / w
                left = min(left, x)
                right = max(right, x)
                top = min(top, y)
                bottom = max(bottom, y)
                for row in max(0, y-1)...min(h-1, y+1) {
                    for col in max(0, x-1)...min(w-1, x+1) {
                        let n = row * w + col
                        if colored[n] {
                            queue.append(n)
                            colored[n] = false
                        }
                    }
                }
            }
            let width = right - left + 1, height = bottom - top + 1
            guard (10...96).contains(height), width * 5 >= height * 3,
                  width * 4 <= height * 5, queue.count * 100 >= width * height * 38,
                  top > 0, bottom + 1 < h, left > 0, right + 1 < w else { continue }

            // Distinct hues (not just different antialiasing intensities) help
            // distinguish pictographs from colored type and punctuation.
            var channels = Array(repeating: Array(repeating: 0, count: 11), count: 3)
            for i in queue {
                let p = pixels[i]
                let r = Int(p & 255), g = Int(p >> 8 & 255), b = Int(p >> 16 & 255)
                let high = max(r, g, b), low = min(r, g, b)
                for (k, value) in [r, g, b].enumerated() {
                    channels[k][(value - low) * 10 / (high - low)] += 1
                }
            }
            let threshold = max(4, queue.count / 40)
            let varied = channels.contains { bins in
                guard let first = bins.firstIndex(where: { $0 >= threshold }),
                      let last = bins.lastIndex(where: { $0 >= threshold }) else { return false }
                return last - first >= 3
            }
            guard varied else { continue }
            let background = pixels[(top-1) * w + left-1]
            let reference = Int(background & 255)
            func matches(_ pixel: UInt32) -> Bool {
                pixel >> 24 == 255 && [0,8,16].allSatisfy {
                    abs(Int((pixel >> $0) & 255) - reference) <= 18
                }
            }
            guard matches(background) else { continue }
            var clean = 0
            for x in left...right {
                if matches(pixels[(top-1)*w+x]) { clean += 1 }
                if matches(pixels[(bottom+1)*w+x]) { clean += 1 }
            }
            guard clean * 10 >= width * 17 else { continue }
            // Protect neutral text inside a colored badge or outline.
            let containsInk = (top...bottom).contains { y in
                (left...right).contains { x in
                    let p = pixels[y*w+x]
                    let r = Int(p & 255), g = Int(p >> 8 & 255), b = Int(p >> 16 & 255)
                    return max(r,g,b) - min(r,g,b) < 20 && abs(r-reference) > 90
                }
            }
            guard !containsInk else { continue }
            for y in top...bottom {
                for x in left...right { pixels[y*w+x] = background }
            }
            changed = true
        }
        guard changed else { return image }
        let data = pixels.withUnsafeBytes { Data($0) }
        return CIImage(bitmapData: data, bytesPerRow: w * 4, size: bounds.size,
                       format: .RGBA8, colorSpace: space)
    }
}
