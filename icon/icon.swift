// Draws the app icon: a smiley with a chef's hat above the word Live. Usage: swift icon.swift OUT.iconset
import AppKit
let out = CommandLine.arguments[1]; try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
func draw(_ px: Int) -> Data {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState(); let g = NSGraphicsContext(bitmapImageRep: r)!; NSGraphicsContext.current = g
    let c = g.cgContext; c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    let dark = NSColor(srgbRed: 0.09, green: 0.09, blue: 0.11, alpha: 1), orange = NSColor(srgbRed: 1, green: 0.55, blue: 0.2, alpha: 1)
    dark.setFill(); NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 186, yRadius: 186).fill()
    let m = CGPoint(x: 512, y: 528); c.setLineCap(.round)
    c.saveGState(); c.translateBy(x: m.x, y: m.y); c.rotate(by: -8 * .pi / 180); c.scaleBy(x: 0.7, y: 0.7)
    orange.setFill(); NSBezierPath(ovalIn: NSRect(x: -190, y: -190, width: 380, height: 380)).fill()
    dark.setFill()
    for x in [-66.0, 66.0] { NSBezierPath(ovalIn: NSRect(x: x - 25, y: -6, width: 50, height: 70)).fill() }
    c.setStrokeColor(dark.cgColor); c.setLineWidth(31)
    c.addArc(center: CGPoint(x: 0, y: -34), radius: 94, startAngle: 202 * .pi / 180, endAngle: 338 * .pi / 180, clockwise: false); c.strokePath()
    NSColor.white.setFill()  // hat
    for (x, y, r) in [(-108.0, 292.0, 84.0), (108, 292, 84), (0, 330, 106)] { NSBezierPath(ovalIn: NSRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r)).fill() }
    NSBezierPath(rect: NSRect(x: -140, y: 170, width: 280, height: 140)).fill()
    NSBezierPath(roundedRect: NSRect(x: -150, y: 118, width: 300, height: 74), xRadius: 26, yRadius: 26).fill()
    dark.withAlphaComponent(0.16).setFill(); NSBezierPath(roundedRect: NSRect(x: -140, y: 186, width: 280, height: 12), xRadius: 6, yRadius: 6).fill()
    c.restoreGState()
    let word = NSAttributedString(string: "Live", attributes: [.font: NSFont(name: "Futura-Medium", size: 208)!, .foregroundColor: NSColor.white, .kern: 2])
    let b = word.boundingRect(with: .zero, options: .usesDeviceMetrics)
    word.draw(at: NSPoint(x: 512 - b.midX, y: 184 - b.minY))
    NSGraphicsContext.restoreGraphicsState()
    return r.representation(using: .png, properties: [:])!
}
for s in [16, 32, 128, 256, 512] { for k in [1, 2] { try! draw(s * k).write(to: URL(fileURLWithPath: "\(out)/icon_\(s)x\(s)\(k == 2 ? "@2x" : "").png")) } }
