import AppKit

let artwork = NSImage(contentsOfFile: CommandLine.arguments[1])!
let iconset = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)

func renderIcon(pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0
    )!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context

    // Use the macOS icon grid, leaving the area outside the tile transparent.
    let scale = CGFloat(pixels) / 1024
    context.cgContext.scaleBy(x: scale, y: scale)
    let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
    NSColor(srgbRed: 0.06, green: 0.06, blue: 0.07, alpha: 1).setFill()
    NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185).fill()
    context.imageInterpolation = pixels == 1024 ? .none : .high
    artwork.draw(in: NSRect(x: 160, y: 160, width: 704, height: 704))
    return bitmap.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let suffix = scale == 2 ? "@2x" : ""
        let file = iconset.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        try renderIcon(pixels: size * scale).write(to: file)
    }
}
