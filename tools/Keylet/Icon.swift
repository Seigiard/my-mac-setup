import AppKit

let directory = URL(fileURLWithPath: "build/Keylet.iconset")
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let image = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let context = NSGraphicsContext(bitmapImageRep: image)!
        NSGraphicsContext.current = context
        context.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
        func tile(_ inset: CGFloat, _ y: CGFloat, _ height: CGFloat, _ radius: CGFloat, _ color: NSColor) {
            color.setFill()
            NSBezierPath(roundedRect: NSRect(x: inset, y: y, width: 1024 - 2*inset, height: height),
                         xRadius: radius, yRadius: radius).fill()
        }
        tile(92, 82, 842, 192, NSColor(srgbRed: 0.06, green: 0.14, blue: 0.25, alpha: 1))
        tile(94, 139, 795, 184, NSColor(srgbRed: 0.12, green: 0.25, blue: 0.42, alpha: 1))
        tile(172, 224, 648, 136, NSColor(srgbRed: 0.08, green: 0.19, blue: 0.32, alpha: 1))
        let ink = NSColor(srgbRed: 0.45, green: 0.94, blue: 0.82, alpha: 1)
        let glyph = NSAttributedString(string: "⌘", attributes: [.font: NSFont.systemFont(ofSize: 508, weight: .medium),
                                                                 .foregroundColor: ink])
        glyph.draw(at: NSPoint(x: 512 - glyph.size().width/2, y: 548 - glyph.size().height/2))
        NSGraphicsContext.current = nil
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try image.representation(using: .png, properties: [:])!.write(to: directory.appendingPathComponent(name))
    }
}
