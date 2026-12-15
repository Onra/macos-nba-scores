// Draws the app icon into the asset catalog: `swift Support/icon.swift` from the ios folder.
// A star on navy above red and white stripes that rise to the right: the American leagues, whatever the
// sport. iOS wants three versions: the usual one, one for the dark Home Screen, and a grey one that it
// tints itself.
import AppKit

let side: CGFloat = 1024
let folder = URL(fileURLWithPath: "NBAScores/Assets.xcassets/AppIcon.appiconset")

func rgb(_ hex: Int) -> NSColor {
    NSColor(deviceRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: 1)
}

/// A five-pointed star, one point up.
func star(center: CGPoint, radius: CGFloat, inner: CGFloat = 0.42) -> NSBezierPath {
    let path = NSBezierPath()
    for i in 0..<10 {
        let r = i % 2 == 0 ? radius : radius * inner
        let angle = CGFloat.pi / 2 + CGFloat(i) * .pi / 5
        let point = CGPoint(x: center.x + cos(angle) * r, y: center.y + sin(angle) * r)
        if i == 0 { path.move(to: point) } else { path.line(to: point) }
    }
    path.close()
    path.lineJoinStyle = .round
    return path
}

/// `stripes`: the colours of the stripes from the top one down.
func icon(top: NSColor, bottom: NSColor, star fill: NSColor, stripes: [NSColor]) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(side), pixelsHigh: Int(side), bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                  bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = graphics
    let full = NSRect(x: 0, y: 0, width: side, height: side)
    NSGradient(starting: bottom, ending: top)!.draw(in: full, angle: 90)

    // The stripes, turned 20 degrees about the middle of the icon, run off its lower right corner.
    let context = graphics.cgContext
    context.saveGState()
    context.translateBy(x: side / 2, y: side / 2)
    context.rotate(by: .pi / 9)
    context.translateBy(x: -side / 2, y: -side / 2)
    let height: CGFloat = 100
    for (index, color) in stripes.enumerated() {
        color.setFill()
        NSRect(x: -400, y: 262 - CGFloat(index) * height, width: side + 800, height: height + 1).fill()
    }
    context.restoreGState()

    // The star, its points softened, casts a shadow on the stripes it stands over.
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = 34
    shadow.shadowOffset = NSSize(width: 0, height: -14)
    shadow.set()
    let shape = star(center: CGPoint(x: side / 2, y: 636), radius: 292)
    let outline = NSImage(size: full.size, flipped: false) { _ in
        fill.setFill()
        fill.setStroke()
        shape.lineWidth = 26
        shape.fill()
        shape.stroke()
        return true
    }
    outline.draw(in: full)
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

let red = rgb(0xe5323b)
let icons: [(String, Data)] = [
    ("icon.png", icon(top: rgb(0x2450b8), bottom: rgb(0x0b1f5c), star: .white, stripes: [red, .white, red, .white])),
    ("icon-dark.png", icon(top: rgb(0x16224a), bottom: rgb(0x05070f), star: rgb(0xf2f4fa),
                           stripes: [rgb(0xc9272f), rgb(0xd9dce6), rgb(0xc9272f), rgb(0xd9dce6)])),
    ("icon-tinted.png", icon(top: rgb(0x1c1c1e), bottom: .black, star: .white,
                             stripes: [rgb(0x7a7a7a), rgb(0xc8c8c8), rgb(0x7a7a7a), rgb(0xc8c8c8)])),
]
for (name, data) in icons {
    try data.write(to: folder.appendingPathComponent(name))
    print("Wrote \(name)")
}
