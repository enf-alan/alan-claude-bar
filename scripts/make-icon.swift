// Draws the app icon and writes an .iconset folder for iconutil.
// Usage: swift scripts/make-icon.swift /tmp/AppIcon.iconset && iconutil -c icns /tmp/AppIcon.iconset -o Resources/AppIcon.icns
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset")
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

let orange = NSColor(srgbRed: 1.00, green: 0.58, blue: 0.16, alpha: 1)
let green = NSColor(srgbRed: 0.20, green: 0.84, blue: 0.35, alpha: 1)

func draw(_ px: Int) -> NSBitmapImageRep {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px) / 1024 // design on a 1024 grid

    // macOS icon shape: 824pt rounded square centred in 1024.
    let tile = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let shape = NSBezierPath(roundedRect: tile, xRadius: 185 * s, yRadius: 185 * s)
    NSGradient(starting: NSColor(srgbRed: 0.17, green: 0.17, blue: 0.20, alpha: 1),
               ending: NSColor(srgbRed: 0.07, green: 0.07, blue: 0.09, alpha: 1))!
        .draw(in: shape, angle: -90)

    let c = NSPoint(x: 512 * s, y: 470 * s)
    let r = 270 * s
    func arc(from: CGFloat, to: CGFloat, color: NSColor, width: CGFloat) {
        let p = NSBezierPath()
        p.appendArc(withCenter: c, radius: r, startAngle: from, endAngle: to, clockwise: true)
        p.lineWidth = width
        p.lineCapStyle = .round
        color.setStroke()
        p.stroke()
    }
    // Gauge from 225° (lower left) clockwise to -45° (lower right).
    arc(from: 225, to: -45, color: NSColor(white: 1, alpha: 0.13), width: 92 * s)
    arc(from: 225, to: 60, color: orange, width: 92 * s)

    // Green allowance mark further along the gauge.
    let a: CGFloat = 20 * .pi / 180
    let inner = NSPoint(x: c.x + cos(a) * (r - 80 * s), y: c.y + sin(a) * (r - 80 * s))
    let outer = NSPoint(x: c.x + cos(a) * (r + 80 * s), y: c.y + sin(a) * (r + 80 * s))
    let tick = NSBezierPath()
    tick.move(to: inner)
    tick.line(to: outer)
    tick.lineWidth = 34 * s
    tick.lineCapStyle = .round
    green.setStroke()
    tick.stroke()

    // Bullet in the middle, as in the menu bar text.
    let dot = 70 * s
    green.setFill()
    NSBezierPath(ovalIn: NSRect(x: c.x - dot / 2, y: c.y - dot / 2, width: dot, height: dot)).fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

for (pt, scales) in [(16, [1, 2]), (32, [1, 2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
    for k in scales {
        let name = k == 1 ? "icon_\(pt)x\(pt).png" : "icon_\(pt)x\(pt)@2x.png"
        let data = draw(pt * k).representation(using: .png, properties: [:])!
        try! data.write(to: out.appendingPathComponent(name))
    }
}
print("Wrote \(out.path)")
