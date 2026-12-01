// Draws ClockGuard's icon (clock face + check badge) and writes AppIcon.iconset/*.png
// Usage: swift make_icon.swift <output.iconset>
import Cocoa

let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.iconset"
try? FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)

func draw(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let u = s / 1024  // design on a 1024 grid

    // Rounded-square background (macOS icon grid: 824pt tile, centred)
    let tile = NSRect(x: 100*u, y: 100*u, width: 824*u, height: 824*u)
    let bg = NSBezierPath(roundedRect: tile, xRadius: 185*u, yRadius: 185*u)
    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow(); shadow.shadowColor = .black.withAlphaComponent(0.3)
    shadow.shadowBlurRadius = 20*u; shadow.shadowOffset = NSSize(width: 0, height: -8*u); shadow.set()
    NSGradient(starting: NSColor(red: 0.20, green: 0.45, blue: 0.95, alpha: 1),
               ending: NSColor(red: 0.36, green: 0.22, blue: 0.80, alpha: 1))!.draw(in: bg, angle: -90)
    NSGraphicsContext.current?.restoreGraphicsState()

    // Clock face
    let c = NSPoint(x: 490*u, y: 530*u), r = 270*u
    let face = NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2*r, height: 2*r))
    NSColor.white.setFill(); face.fill()
    NSColor(white: 0.85, alpha: 1).setStroke(); face.lineWidth = 14*u; face.stroke()

    // Hour ticks
    NSColor(red: 0.25, green: 0.28, blue: 0.40, alpha: 1).setStroke()
    for i in 0..<12 {
        let a = CGFloat(i) * .pi / 6, long = i % 3 == 0
        let p = NSBezierPath(); p.lineWidth = (long ? 18 : 10) * u; p.lineCapStyle = .round
        p.move(to: NSPoint(x: c.x + cos(a) * (r - 30*u), y: c.y + sin(a) * (r - 30*u)))
        p.line(to: NSPoint(x: c.x + cos(a) * (r - (long ? 75 : 55)*u), y: c.y + sin(a) * (r - (long ? 75 : 55)*u)))
        p.stroke()
    }
    // Hands (≈ 9:00 → start of day)
    func hand(_ angle: CGFloat, _ len: CGFloat, _ w: CGFloat, _ col: NSColor) {
        let p = NSBezierPath(); p.lineWidth = w*u; p.lineCapStyle = .round
        p.move(to: c); p.line(to: NSPoint(x: c.x + cos(angle)*len*u, y: c.y + sin(angle)*len*u))
        col.setStroke(); p.stroke()
    }
    let ink = NSColor(red: 0.18, green: 0.20, blue: 0.32, alpha: 1)
    hand(.pi, 140, 30, ink)        // hour → 9
    hand(.pi / 2, 200, 22, ink)    // minute → 12
    NSColor(red: 0.36, green: 0.22, blue: 0.80, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: c.x - 22*u, y: c.y - 22*u, width: 44*u, height: 44*u)).fill()

    // Green check badge, bottom-right
    let b = NSPoint(x: 720*u, y: 290*u), br = 150*u
    let badge = NSBezierPath(ovalIn: NSRect(x: b.x - br, y: b.y - br, width: 2*br, height: 2*br))
    NSColor(red: 0.16, green: 0.75, blue: 0.40, alpha: 1).setFill(); badge.fill()
    NSColor.white.setStroke(); badge.lineWidth = 22*u; badge.stroke()
    let tick = NSBezierPath(); tick.lineWidth = 34*u; tick.lineCapStyle = .round; tick.lineJoinStyle = .round
    tick.move(to: NSPoint(x: b.x - 70*u, y: b.y + 5*u))
    tick.line(to: NSPoint(x: b.x - 18*u, y: b.y - 50*u))
    tick.line(to: NSPoint(x: b.x + 75*u, y: b.y + 60*u))
    tick.stroke()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try! draw(base).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base).png"))
    try! draw(base * 2).write(to: URL(fileURLWithPath: "\(out)/icon_\(base)x\(base)@2x.png"))
}
