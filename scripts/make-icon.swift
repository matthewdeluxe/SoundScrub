// Draws the SoundScrub app icon (navy tile, uneven blue bars settling into even mint bars)
// and writes an .iconset folder. Usage: swift scripts/make-icon.swift OUT.iconset
import AppKit

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: a)
}

func render(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(pixels) / 1024
    // macOS icon grid: 824 pt tile centered on a 1024 canvas, corner radius about 22.5 %.
    let tile = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    color(0x042C53).setFill()
    NSBezierPath(roundedRect: tile, xRadius: 185 * s, yRadius: 185 * s).fill()
    // Bars laid out on a 130-unit grid scaled to the tile (factor 824 / 130).
    let k = 824.0 / 130.0 * s
    func bar(_ x: CGFloat, _ y: CGFloat, _ h: CGFloat, _ c: NSColor) {
        let r = NSRect(x: 100 * s + x * k, y: 100 * s + (130 - y - h) * k, width: 10 * k, height: h * k)
        c.setFill()
        NSBezierPath(roundedRect: r, xRadius: 5 * k, yRadius: 5 * k).fill()
    }
    let rough = color(0x378ADD, 0.7), clean = color(0x5DCAA5)
    bar(18, 42, 46, rough); bar(34, 28, 74, rough); bar(50, 48, 34, rough); bar(66, 22, 86, rough)
    bar(82, 34, 62, clean); bar(98, 34, 62, clean)
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try render(pixels: base).write(to: out.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(pixels: base * 2).write(to: out.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
