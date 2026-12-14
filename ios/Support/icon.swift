// Draws the app icon into the asset catalog: `swift Support/icon.swift` from the ios folder.
// The ball is the SF Symbol of the Mac app's menu bar item. iOS wants three versions: the usual one,
// one for the dark Home Screen, and a grey one that it tints itself.
import AppKit

let side = 1024
let folder = URL(fileURLWithPath: "NBAScores/Assets.xcassets/AppIcon.appiconset")

func icon(top: NSColor, bottom: NSColor, ball: [NSColor]) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                  bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let full = NSRect(x: 0, y: 0, width: side, height: side)
    NSGradient(starting: bottom, ending: top)!.draw(in: full, angle: 90)

    let configuration = NSImage.SymbolConfiguration(pointSize: 640, weight: .regular)
    let symbol = NSImage(systemSymbolName: "basketball.fill", accessibilityDescription: nil)!
        .withSymbolConfiguration(configuration)!
    let size = symbol.size
    let scale = 660 / max(size.width, size.height)
    let rect = NSRect(x: (CGFloat(side) - size.width * scale) / 2, y: (CGFloat(side) - size.height * scale) / 2,
                      width: size.width * scale, height: size.height * scale)
    // The symbol as a mask, filled with the ball's gradient.
    let ballImage = NSImage(size: full.size, flipped: false) { _ in
        symbol.draw(in: rect)
        NSGraphicsContext.current?.compositingOperation = .sourceIn
        NSGradient(colors: ball)!.draw(in: rect, angle: 90)
        return true
    }
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
    shadow.shadowBlurRadius = 36
    shadow.shadowOffset = NSSize(width: 0, height: -14)
    shadow.set()
    ballImage.draw(in: full)
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

func rgb(_ hex: Int) -> NSColor {
    NSColor(deviceRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}

let icons: [(String, Data)] = [
    ("icon.png", icon(top: rgb(0xff9a3d), bottom: rgb(0xe8551a), ball: [rgb(0xfff3e6), .white])),
    ("icon-dark.png", icon(top: rgb(0x2a2a2e), bottom: rgb(0x0e0e10), ball: [rgb(0xe8551a), rgb(0xff9a3d)])),
    ("icon-tinted.png", icon(top: rgb(0x1c1c1e), bottom: .black, ball: [rgb(0xb8b8b8), .white])),
]
for (name, data) in icons {
    try data.write(to: folder.appendingPathComponent(name))
    print("Wrote \(name)")
}
