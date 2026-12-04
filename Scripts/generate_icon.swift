#!/usr/bin/env swift
import Cocoa
import CoreGraphics

// Generates Resources/AppIcon.icns using native CoreGraphics + iconutil
let args = CommandLine.arguments
let outPath = args.count > 1 ? args[1] : "Resources/AppIcon.icns"
let tmpDir = URL(fileURLWithPath: NSTemporaryDirectory())
    .appendingPathComponent("AssistantIcon-\(UUID().uuidString).iconset", isDirectory: true)

try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)

func renderIcon(size: Int, to url: URL) throws {
    let s = CGFloat(size)
    let colorSpace = CGColorSpaceCreateDeviceRGB()
    guard let ctx = CGContext(
        data: nil,
        width: size,
        height: size,
        bitsPerComponent: 8,
        bytesPerRow: size * 4,
        space: colorSpace,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return }

    ctx.setAllowsAntialiasing(true)
    ctx.setShouldAntialias(true)

    // macOS-style inset squircle canvas
    let inset = s * 0.08
    let rect = CGRect(x: inset, y: inset, width: s - inset * 2, height: s - inset * 2)
    let radius = rect.width * 0.225
    let path = CGPath(roundedRect: rect, cornerWidth: radius, cornerHeight: radius, transform: nil)

    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()

    // Royal Blue -> Deep Google Blue vertical gradient
    let gradColors = [
        CGColor(red: 0.14, green: 0.29, blue: 0.72, alpha: 1.0),
        CGColor(red: 0.04, green: 0.34, blue: 0.82, alpha: 1.0),
        CGColor(red: 0.08, green: 0.45, blue: 0.91, alpha: 1.0)
    ] as CFArray
    let locations: [CGFloat] = [0.0, 0.55, 1.0]
    if let gradient = CGGradient(colorsSpace: colorSpace, colors: gradColors, locations: locations) {
        ctx.drawLinearGradient(
            gradient,
            start: CGPoint(x: rect.minX, y: rect.minY),
            end: CGPoint(x: rect.maxX, y: rect.maxY),
            options: []
        )
    }

    // Subtle upper highlight gloss
    let glowColors = [
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22),
        CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.0)
    ] as CFArray
    if let glow = CGGradient(colorsSpace: colorSpace, colors: glowColors, locations: [0.0, 1.0]) {
        ctx.drawRadialGradient(
            glow,
            startCenter: CGPoint(x: s * 0.5, y: s * 0.88),
            startRadius: 0,
            endCenter: CGPoint(x: s * 0.5, y: s * 0.82),
            endRadius: rect.width * 0.65,
            options: []
        )
    }
    ctx.restoreGState()

    // Crisp inner hairline ring
    ctx.saveGState()
    ctx.addPath(path)
    ctx.setStrokeColor(CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.22))
    ctx.setLineWidth(max(1.0, s * 0.012))
    ctx.strokePath()
    ctx.restoreGState()

    // Helper to draw a crisp 4-point sparkle
    func drawSparkle(cx: CGFloat, cy: CGFloat, r: CGFloat, fill: CGColor) {
        let k = r * 0.24
        let sp = CGMutablePath()
        sp.move(to: CGPoint(x: cx, y: cy + r))
        sp.addQuadCurve(to: CGPoint(x: cx + r, y: cy), control: CGPoint(x: cx + k, y: cy + k))
        sp.addQuadCurve(to: CGPoint(x: cx, y: cy - r), control: CGPoint(x: cx + k, y: cy - k))
        sp.addQuadCurve(to: CGPoint(x: cx - r, y: cy), control: CGPoint(x: cx - k, y: cy - k))
        sp.addQuadCurve(to: CGPoint(x: cx, y: cy + r), control: CGPoint(x: cx - k, y: cy + k))
        sp.closeSubpath()
        ctx.addPath(sp)
        ctx.setFillColor(fill)
        ctx.fillPath()
    }

    // Main white sparkle + restrained warm-gold accent sparkle
    drawSparkle(cx: s * 0.46, cy: s * 0.47, r: s * 0.255, fill: CGColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.98))
    drawSparkle(cx: s * 0.70, cy: s * 0.69, r: s * 0.095, fill: CGColor(red: 0.94, green: 0.78, blue: 0.36, alpha: 1.0))

    guard let cgImg = ctx.makeImage() else { return }
    let rep = NSBitmapImageRep(cgImage: cgImg)
    guard let png = rep.representation(using: .png, properties: [:]) else { return }
    try png.write(to: url)
}

let specs: [(String, Int)] = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]

for (name, px) in specs {
    try renderIcon(size: px, to: tmpDir.appendingPathComponent(name))
}

let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", tmpDir.path, "-o", outPath]
try iconutil.run()
iconutil.waitUntilExit()
try? FileManager.default.removeItem(at: tmpDir)
if iconutil.terminationStatus != 0 {
    exit(iconutil.terminationStatus)
}
print("Generated \(outPath)")
