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

    // An equals sign: what is used (orange) level with what is allowed (green),
    // in the colours of the menu bar numbers.
    func bar(y: CGFloat, color: NSColor) {
        color.setFill()
        NSBezierPath(roundedRect: NSRect(x: 242 * s, y: y * s, width: 540 * s, height: 132 * s),
                     xRadius: 66 * s, yRadius: 66 * s).fill()
    }
    bar(y: 564, color: orange)
    bar(y: 328, color: green)

    NSGraphicsContext.restoreGraphicsState()
    return rep
}

// No 16 and 32 pt icons for 1x screens: macOS 26 and later put those on a grey plate.
// Without them it scales a larger one down.
for (pt, scales) in [(16, [2]), (32, [2]), (128, [1, 2]), (256, [1, 2]), (512, [1, 2])] {
    for k in scales {
        let name = k == 1 ? "icon_\(pt)x\(pt).png" : "icon_\(pt)x\(pt)@2x.png"
        let data = draw(pt * k).representation(using: .png, properties: [:])!
        try! data.write(to: out.appendingPathComponent(name))
    }
}
print("Wrote \(out.path)")
