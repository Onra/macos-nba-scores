// Draws the app icon into the asset catalog: `swift Support/icon.swift` from the ios folder.
// A scoreboard's clock with one second left, "0:01", in amber lamps on a dark panel: the money time,
// whatever the sport. Under it a row of lamps in the colours of the sports. iOS wants three versions:
// the usual one, one for the dark Home Screen, and a grey one that it tints itself. The Mac's sizes and the
// Apple TV's layers and top shelf are drawn from the same clock, at the end.
import AppKit

let side: CGFloat = 1024
let folder = URL(fileURLWithPath: "NBAScores/Assets.xcassets/AppIcon.appiconset")

func rgb(_ hex: Int, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(deviceRed: CGFloat((hex >> 16) & 0xff) / 255, green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255, alpha: alpha)
}

/// The seven bars of a digit, from the top one clockwise, the middle one last: which are lit for each.
let lit: [Character: [Bool]] = [
    "0": [true, true, true, true, true, true, false],
    "1": [false, true, true, false, false, false, false],
]

/// One bar of a digit, pointed at both ends, from a to b.
func bar(_ a: CGPoint, _ b: CGPoint, thickness t: CGFloat) -> NSBezierPath {
    let gap: CGFloat = 7
    let path = NSBezierPath()
    if a.y == b.y {
        path.move(to: CGPoint(x: a.x + gap, y: a.y))
        path.line(to: CGPoint(x: a.x + gap + t / 2, y: a.y + t / 2))
        path.line(to: CGPoint(x: b.x - gap - t / 2, y: a.y + t / 2))
        path.line(to: CGPoint(x: b.x - gap, y: a.y))
        path.line(to: CGPoint(x: b.x - gap - t / 2, y: a.y - t / 2))
        path.line(to: CGPoint(x: a.x + gap + t / 2, y: a.y - t / 2))
    } else {
        path.move(to: CGPoint(x: a.x, y: a.y + gap))
        path.line(to: CGPoint(x: a.x + t / 2, y: a.y + gap + t / 2))
        path.line(to: CGPoint(x: a.x + t / 2, y: b.y - gap - t / 2))
        path.line(to: CGPoint(x: a.x, y: b.y - gap))
        path.line(to: CGPoint(x: a.x - t / 2, y: b.y - gap - t / 2))
        path.line(to: CGPoint(x: a.x - t / 2, y: a.y + gap + t / 2))
    }
    path.close()
    return path
}

/// The seven bars of a digit whose lower left corner is at (x, y).
func bars(x: CGFloat, y: CGFloat, width w: CGFloat, height h: CGFloat, thickness t: CGFloat) -> [NSBezierPath] {
    let left = x + t / 2, right = x + w - t / 2
    let bottom = y + t / 2, middle = y + h / 2, top = y + h - t / 2
    return [
        bar(CGPoint(x: left, y: top), CGPoint(x: right, y: top), thickness: t),
        bar(CGPoint(x: right, y: middle), CGPoint(x: right, y: top), thickness: t),
        bar(CGPoint(x: right, y: bottom), CGPoint(x: right, y: middle), thickness: t),
        bar(CGPoint(x: left, y: bottom), CGPoint(x: right, y: bottom), thickness: t),
        bar(CGPoint(x: left, y: bottom), CGPoint(x: left, y: middle), thickness: t),
        bar(CGPoint(x: left, y: middle), CGPoint(x: left, y: top), thickness: t),
        bar(CGPoint(x: left, y: middle), CGPoint(x: right, y: middle), thickness: t),
    ]
}

/// `lamps`: the colours of the row of lamps under the clock. `canvas`: the picture's size when it is not
/// the square icon: the clock is then as tall as the picture allows, in its middle. An Apple TV's icon
/// is two such pictures one over the other, the `background` and the `foreground`, which it moves apart.
func icon(top: NSColor, bottom: NSColor, panel: NSColor, edge: NSColor, digits: NSColor, glow: NSColor, lamps: [NSColor],
          canvas: NSSize = NSSize(width: side, height: side), background: Bool = true, foreground: Bool = true) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(canvas.width), pixelsHigh: Int(canvas.height), bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                  bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = graphics
    let context = graphics.cgContext
    if background {
        NSGradient(starting: bottom, ending: top)!.draw(in: NSRect(origin: .zero, size: canvas), angle: 90)
    }
    guard foreground else { return bitmap.representation(using: .png, properties: [:])! }
    if canvas.width != canvas.height {
        // The clock and its lamps stand between 130 and 840 of the square's 1024, around 485.
        let scale = canvas.height / 800
        context.translateBy(x: canvas.width / 2, y: canvas.height / 2)
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -side / 2, y: -485)
    }

    // The panel of the clock, which casts a shadow on what is behind.
    let frame = NSRect(x: 92, y: 350, width: 840, height: 470)
    context.saveGState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.45)
    shadow.shadowBlurRadius = 50
    shadow.shadowOffset = NSSize(width: 0, height: -22)
    shadow.set()
    panel.setFill()
    let board = NSBezierPath(roundedRect: frame, xRadius: 96, yRadius: 96)
    board.fill()
    context.restoreGState()
    edge.setStroke()
    let rim = NSBezierPath(roundedRect: frame.insetBy(dx: 5, dy: 5), xRadius: 91, yRadius: 91)
    rim.lineWidth = 10
    rim.stroke()

    // "0:01", leaning to the right as a clock's digits do. Every bar shows faintly; the lit ones glow.
    let width: CGFloat = 176, height: CGFloat = 310, thickness: CGFloat = 46
    let places: [(Character, CGFloat)] = [("0", 152), (":", 368), ("0", 462), ("1", 690)]
    let base: CGFloat = 430
    context.saveGState()
    context.translateBy(x: side / 2, y: base + height / 2)
    context.concatenate(CGAffineTransform(a: 1, b: 0, c: 0.12, d: 1, tx: 0, ty: 0))
    context.translateBy(x: -side / 2, y: -(base + height / 2))
    var on: [NSBezierPath] = []
    var off: [NSBezierPath] = []
    for (character, x) in places {
        if character == ":" {
            for y in [base + height * 0.3, base + height * 0.7] {
                on.append(NSBezierPath(ovalIn: NSRect(x: x, y: y - 26, width: 52, height: 52)))
            }
            continue
        }
        for (index, path) in bars(x: x, y: base, width: width, height: height, thickness: thickness).enumerated() {
            if lit[character]?[index] == true { on.append(path) } else { off.append(path) }
        }
    }
    digits.withAlphaComponent(0.09).setFill()
    off.forEach { $0.fill() }
    let halo = NSShadow()
    halo.shadowColor = glow
    halo.shadowBlurRadius = 42
    halo.shadowOffset = .zero
    halo.set()
    digits.setFill()
    on.forEach { $0.fill() }
    context.restoreGState()

    // The lamps under the clock, one colour a sport.
    let radius: CGFloat = 40
    let step: CGFloat = 150
    let first = side / 2 - step * CGFloat(lamps.count - 1) / 2
    for (index, color) in lamps.enumerated() {
        context.saveGState()
        let light = NSShadow()
        light.shadowColor = color.withAlphaComponent(0.8)
        light.shadowBlurRadius = 30
        light.shadowOffset = .zero
        light.set()
        color.setFill()
        NSBezierPath(ovalIn: NSRect(x: first + CGFloat(index) * step - radius, y: 190 - radius, width: 2 * radius, height: 2 * radius)).fill()
        context.restoreGState()
    }
    return bitmap.representation(using: .png, properties: [:])!
}

// Basketball's orange, football's blue, baseball's green, hockey's violet, the WNBA's gold.
let colors = [rgb(0xff7a1a), rgb(0x3d8bff), rgb(0x35c46f), rgb(0x9a86ff), rgb(0xffcc40)]
let greys = [rgb(0xf0f0f0), rgb(0xb4b4b4), rgb(0xdcdcdc), rgb(0xa0a0a0), rgb(0xc8c8c8)]
let icons: [(String, Data)] = [
    ("icon.png", icon(top: rgb(0x5a3df0), bottom: rgb(0x23107a), panel: rgb(0x0d0b1a), edge: rgb(0xffffff, 0.14),
                      digits: rgb(0xffb21f), glow: rgb(0xff8a00, 0.9), lamps: colors)),
    ("icon-dark.png", icon(top: rgb(0x1b1530), bottom: rgb(0x05040a), panel: rgb(0x000000), edge: rgb(0xffffff, 0.16),
                           digits: rgb(0xffb21f), glow: rgb(0xff8a00, 0.9), lamps: colors)),
    ("icon-tinted.png", icon(top: rgb(0x1c1c1e), bottom: .black, panel: rgb(0x000000), edge: rgb(0xffffff, 0.3),
                             digits: .white, glow: rgb(0xffffff, 0.6), lamps: greys)),
]
for (name, data) in icons {
    try data.write(to: folder.appendingPathComponent(name))
    print("Wrote \(name)")
}

// The Mac draws an icon as it is given: the rounded square, smaller than its canvas, with its shadow,
// in every size it shows.
func macIcon(_ picture: Data, pixels: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                  bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let graphics = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = graphics
    graphics.imageInterpolation = .high
    let unit = CGFloat(pixels) / 1024
    let body = NSRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit)
    let shape = NSBezierPath(roundedRect: body, xRadius: 185 * unit, yRadius: 185 * unit)
    graphics.cgContext.saveGState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = 20 * unit
    shadow.shadowOffset = NSSize(width: 0, height: -10 * unit)
    shadow.set()
    NSColor.black.setFill()
    shape.fill()
    graphics.cgContext.restoreGState()
    shape.addClip()
    NSImage(data: picture)!.draw(in: body)
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

for pixels in [16, 32, 64, 128, 256, 512, 1024] {
    try macIcon(icons[0].1, pixels: pixels).write(to: folder.appendingPathComponent("mac-\(pixels).png"))
}
print("Wrote the Mac's sizes")

// An Apple TV's icon is wider than tall and in two layers, which slide over one another when the remote
// is on it: the violet behind, the clock in front. With it go the pictures of the top shelf, which the
// Home Screen shows over its width while the app is in its first row.
func tv(_ size: NSSize, background: Bool = true, foreground: Bool = true) -> Data {
    icon(top: rgb(0x5a3df0), bottom: rgb(0x23107a), panel: rgb(0x0d0b1a), edge: rgb(0xffffff, 0.14),
         digits: rgb(0xffb21f), glow: rgb(0xff8a00, 0.9), lamps: colors, canvas: size, background: background, foreground: foreground)
}

let brand = URL(fileURLWithPath: "TV/Assets.xcassets/App Icon & Top Shelf Image.brandassets")
let info = "\"info\" : { \"author\" : \"xcode\", \"version\" : 1 }"

func put(_ text: String, _ path: String) throws {
    let url = brand.appendingPathComponent(path)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try text.write(to: url, atomically: true, encoding: .utf8)
}

func put(_ data: Data, _ path: String) throws {
    let url = brand.appendingPathComponent(path)
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
    try data.write(to: url)
}

/// A stack of two layers, each in the scales given.
func stack(_ name: String, width: CGFloat, height: CGFloat, scales: [Int]) throws {
    try put("{ \"layers\" : [ { \"filename\" : \"Front.imagestacklayer\" }, { \"filename\" : \"Back.imagestacklayer\" } ], \(info) }", "\(name).imagestack/Contents.json")
    for (layer, front) in [("Front", true), ("Back", false)] {
        try put("{ \(info) }", "\(name).imagestack/\(layer).imagestacklayer/Contents.json")
        var images: [String] = []
        for scale in scales {
            let file = scales.count == 1 ? "\(layer.lowercased()).png" : "\(layer.lowercased())@\(scale)x.png"
            try put(tv(NSSize(width: width * CGFloat(scale), height: height * CGFloat(scale)), background: !front, foreground: front),
                    "\(name).imagestack/\(layer).imagestacklayer/Content.imageset/\(file)")
            images.append("{ \"filename\" : \"\(file)\", \"idiom\" : \"tv\"\(scales.count == 1 ? "" : ", \"scale\" : \"\(scale)x\"") }")
        }
        try put("{ \"images\" : [ \(images.joined(separator: ", ")) ], \(info) }", "\(name).imagestack/\(layer).imagestacklayer/Content.imageset/Contents.json")
    }
}

func shelf(_ name: String, width: CGFloat) throws {
    var images: [String] = []
    for scale in [1, 2] {
        try put(tv(NSSize(width: width * CGFloat(scale), height: 720 * CGFloat(scale))), "\(name).imageset/shelf@\(scale)x.png")
        images.append("{ \"filename\" : \"shelf@\(scale)x.png\", \"idiom\" : \"tv\", \"scale\" : \"\(scale)x\" }")
    }
    try put("{ \"images\" : [ \(images.joined(separator: ", ")) ], \(info) }", "\(name).imageset/Contents.json")
}

try put("{ \(info) }", "../Contents.json")
try put("""
{
  "assets" : [
    { "filename" : "App Icon.imagestack", "idiom" : "tv", "role" : "primary-app-icon", "size" : "400x240" },
    { "filename" : "App Icon - App Store.imagestack", "idiom" : "tv", "role" : "primary-app-icon", "size" : "1280x768" },
    { "filename" : "Top Shelf Image.imageset", "idiom" : "tv", "role" : "top-shelf-image", "size" : "1920x720" },
    { "filename" : "Top Shelf Image Wide.imageset", "idiom" : "tv", "role" : "top-shelf-image-wide", "size" : "2320x720" }
  ],
  \(info)
}
""", "Contents.json")
try stack("App Icon", width: 400, height: 240, scales: [1, 2])
try stack("App Icon - App Store", width: 1280, height: 768, scales: [1])
try shelf("Top Shelf Image", width: 1920)
try shelf("Top Shelf Image Wide", width: 2320)
print("Wrote the Apple TV's icon and top shelf")
