// Generates Resources/AppIcon.icns: a coral progress ring on a dark squircle.
// Usage: swift scripts/make_icon.swift Resources/AppIcon.icns
import AppKit

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let s = CGFloat(px)
    let cg = ctx.cgContext

    // macOS icon grid: artwork fills ~80% of the canvas.
    let inset = s * 0.098
    let body = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let squircle = NSBezierPath(roundedRect: body, xRadius: body.width * 0.225, yRadius: body.width * 0.225)

    cg.saveGState()
    squircle.addClip()
    let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [
        CGColor(red: 0.16, green: 0.10, blue: 0.13, alpha: 1),
        CGColor(red: 0.06, green: 0.06, blue: 0.09, alpha: 1)] as CFArray, locations: [0, 1])!
    cg.drawLinearGradient(bg, start: CGPoint(x: 0, y: s), end: CGPoint(x: s, y: 0), options: [])
    cg.restoreGState()

    let center = CGPoint(x: s / 2, y: s / 2)
    let radius = body.width * 0.30
    let line = body.width * 0.085

    // Track.
    cg.setStrokeColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.12))
    cg.setLineWidth(line)
    cg.addArc(center: center, radius: radius, startAngle: 0, endAngle: .pi * 2, clockwise: false)
    cg.strokePath()

    // Progress arc, 12 o'clock clockwise, ~72%.
    let start = CGFloat.pi / 2
    let end = start - CGFloat.pi * 2 * 0.72
    cg.saveGState()
    cg.setShadow(offset: .zero, blur: s * 0.035, color: CGColor(red: 0.98, green: 0.42, blue: 0.41, alpha: 0.55))
    cg.setStrokeColor(CGColor(red: 0.98, green: 0.42, blue: 0.41, alpha: 1))
    cg.setLineWidth(line)
    cg.setLineCap(.round)
    cg.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: true)
    cg.strokePath()
    cg.restoreGState()

    // Small inner dot at the arc's head.
    let headAngle = end
    let head = CGPoint(x: center.x + radius * cos(headAngle), y: center.y + radius * sin(headAngle))
    cg.setFillColor(CGColor(red: 1, green: 0.78, blue: 0.5, alpha: 1))
    cg.fillEllipse(in: CGRect(x: head.x - line * 0.22, y: head.y - line * 0.22, width: line * 0.44, height: line * 0.44))

    NSGraphicsContext.current = nil
    return rep.representation(using: .png, properties: [:])!
}

guard CommandLine.arguments.count == 2 else { print("usage: make_icon.swift <out.icns>"); exit(2) }
let out = URL(fileURLWithPath: CommandLine.arguments[1])
let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
let files: [(String, Int)] = [
    ("icon_16x16", 16), ("icon_16x16@2x", 32), ("icon_32x32", 32), ("icon_32x32@2x", 64),
    ("icon_128x128", 128), ("icon_128x128@2x", 256), ("icon_256x256", 256), ("icon_256x256@2x", 512),
    ("icon_512x512", 512), ("icon_512x512@2x", 1024)]
for (name, px) in files { try render(px).write(to: set.appendingPathComponent(name + ".png")) }
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
p.arguments = ["-c", "icns", set.path, "-o", out.path]
try p.run(); p.waitUntilExit()
try? FileManager.default.removeItem(at: set)
exit(p.terminationStatus)
