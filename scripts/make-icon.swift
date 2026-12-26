// Draws the OldNumber icon (an archive drawer receiving a chat note) into an .iconset folder.
import AppKit

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("usage: make-icon.swift <output.iconset>\n".utf8))
    exit(2)
}
let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func color(_ hex: UInt32) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
}

func rounded(_ rect: NSRect, _ radius: CGFloat) -> NSBezierPath {
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
}

/// Drawn on a 1024 point canvas.
func drawIcon() {
    NSGradient(starting: color(0x1F6F78), ending: color(0x123A4F))?
        .draw(in: rounded(NSRect(x: 100, y: 100, width: 824, height: 824), 186), angle: -90)

    // A square note with a folded corner, standing in the drawer.
    let note = NSBezierPath()
    note.move(to: NSPoint(x: 320, y: 420))
    note.line(to: NSPoint(x: 320, y: 770))
    note.line(to: NSPoint(x: 620, y: 770))
    note.line(to: NSPoint(x: 704, y: 686))
    note.line(to: NSPoint(x: 704, y: 420))
    note.close()
    color(0xF4F1EA).setFill()
    note.fill()
    color(0x7FCFA4).setFill()
    for (y, width) in [(676.0, 240.0), (610.0, 290.0), (544.0, 190.0)] {
        rounded(NSRect(x: 368, y: y, width: width, height: 30), 15).fill()
    }

    // The drawer front with its handle.
    color(0xE7B75F).setFill()
    rounded(NSRect(x: 236, y: 236, width: 552, height: 270), 48).fill()
    color(0x123A4F).setFill()
    rounded(NSRect(x: 412, y: 392, width: 200, height: 46), 23).fill()
}

func png(pixels: Int) -> Data? {
    guard let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
        let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let scale = CGFloat(pixels) / 1024
    context.cgContext.scaleBy(x: scale, y: scale)
    drawIcon()
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])
}

do {
    try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
    for size in [16, 32, 128, 256, 512] {
        for scale in [1, 2] {
            let name = scale == 1 ? "icon_\(size)x\(size).png" : "icon_\(size)x\(size)@2x.png"
            guard let data = png(pixels: size * scale) else { exit(1) }
            try data.write(to: output.appendingPathComponent(name))
        }
    }
} catch {
    FileHandle.standardError.write(Data("icon: \(error.localizedDescription)\n".utf8))
    exit(1)
}
