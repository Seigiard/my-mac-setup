import AppKit

let optimizer = ProcessInfo.processInfo.environment["OXIPNG"] ?? ""
let directory = URL(fileURLWithPath: "build/Legacy.iconset")
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
var icons = Data()
for (size, standard, retina) in [(16, "", "ic11"), (32, "", "ic12"), (128, "ic07", "ic13")] {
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
        guard var png = image.representation(using: .png, properties: [:]) else { exit(1) }
        // macOS expects legacy ARGB for the two smallest non-Retina sizes.
        if scale == 1 && standard.isEmpty {
            try png.write(to: directory.appendingPathComponent("icon_\(size)x\(size).png"))
            continue
        }
        if !optimizer.isEmpty {
            let file = URL(fileURLWithPath: "build/Keylet.png")
            try png.write(to: file)
            let process = Process()
            process.executableURL = URL(fileURLWithPath: optimizer)
            process.arguments = ["-q", "-o", "4", "--strip", "safe", file.path]
            try process.run()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else { exit(1) }
            png = try Data(contentsOf: file)
        }
        icons.append(chunk(scale == 1 ? standard : retina, png))
    }
}
// iconutil re-encodes the PNGs and discards their lossless compression.
let legacy = Process()
legacy.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
legacy.arguments = ["-c", "icns", directory.path]
try legacy.run()
legacy.waitUntilExit()
guard legacy.terminationStatus == 0 else { exit(1) }
let small = try Data(contentsOf: URL(fileURLWithPath: "build/Legacy.icns"))
icons.append(small.dropFirst(8))
try chunk("icns", icons).write(to: URL(fileURLWithPath: "build/Keylet.icns"), options: .atomic)

func chunk(_ type: String, _ contents: Data) -> Data {
    let length = UInt32(contents.count + 8).bigEndian
    return Data(type.utf8) + withUnsafeBytes(of: length) { Data($0) } + contents
}
