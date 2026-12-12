// Draws the QuotaRing app icon (three rings in the provider colours) and builds Resources/AppIcon.icns.
// Run: swift scripts/make-icon.swift
import AppKit

func drawIcon(size: CGFloat) -> NSImage {
    let img = NSImage(size: NSSize(width: size, height: size))
    img.lockFocus()
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let radius = size * 0.225
    NSBezierPath(roundedRect: rect.insetBy(dx: size * 0.02, dy: size * 0.02), xRadius: radius, yRadius: radius).addClip()

    let bg = NSGradient(colors: [NSColor(red: 0.12, green: 0.13, blue: 0.22, alpha: 1),
                                 NSColor(red: 0.03, green: 0.03, blue: 0.06, alpha: 1)])!
    bg.draw(in: rect, angle: -90)

    let center = NSPoint(x: size / 2, y: size / 2)
    // (radius fraction, progress 0..1, colour)
    let rings: [(CGFloat, CGFloat, NSColor)] = [
        (0.36, 0.78, NSColor(red: 0.85, green: 0.47, blue: 0.34, alpha: 1)),   // Claude
        (0.27, 0.62, NSColor(red: 0.06, green: 0.70, blue: 0.56, alpha: 1)),   // Codex
        (0.18, 0.40, NSColor(red: 0.26, green: 0.52, blue: 0.96, alpha: 1)),   // Antigravity
    ]
    for (frac, progress, color) in rings {
        let r = size * frac
        let width = size * 0.07
        let track = NSBezierPath()
        track.appendArc(withCenter: center, radius: r, startAngle: 0, endAngle: 360)
        track.lineWidth = width
        NSColor.white.withAlphaComponent(0.08).setStroke()
        track.stroke()

        let arc = NSBezierPath()
        arc.appendArc(withCenter: center, radius: r, startAngle: 90, endAngle: 90 - 360 * progress, clockwise: true)
        arc.lineWidth = width
        arc.lineCapStyle = .round
        NSGraphicsContext.current?.saveGraphicsState()
        let glow = NSShadow()
        glow.shadowColor = color.withAlphaComponent(0.7)
        glow.shadowBlurRadius = size * 0.03
        glow.set()
        color.setStroke()
        arc.stroke()
        NSGraphicsContext.current?.restoreGraphicsState()
    }
    img.unlockFocus()
    return img
}

func pngData(_ image: NSImage) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(image.size.width),
                               pixelsHigh: Int(image.size.height), bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(origin: .zero, size: image.size))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconset = root.appendingPathComponent("build/AppIcon.iconset")
try? FileManager.default.removeItem(at: iconset)
try! FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let sizes: [(String, CGFloat)] = [
    ("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64),
    ("128x128", 128), ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512),
    ("512x512", 512), ("512x512@2x", 1024),
]
for (name, px) in sizes {
    try! pngData(drawIcon(size: px)).write(to: iconset.appendingPathComponent("icon_\(name).png"))
}

let out = root.appendingPathComponent("Resources")
try! FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", iconset.path, "-o", out.appendingPathComponent("AppIcon.icns").path]
try! p.run()
p.waitUntilExit()
print(p.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
