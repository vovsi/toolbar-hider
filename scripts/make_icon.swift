// Renders the 1024×1024 app icon. Usage: swift scripts/make_icon.swift <output.png>
import AppKit

let size: CGFloat = 1024
let output = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"

func color(_ hex: UInt32, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255,
        green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255,
        alpha: alpha
    )
}

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
    bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
    colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// Squircle body (Big Sur grid: 824pt body inside a 1024 canvas).
let body = NSRect(x: 100, y: 100, width: 824, height: 824)
let bodyPath = NSBezierPath(roundedRect: body, xRadius: 185, yRadius: 185)

ctx.saveGState()
let shadow = NSShadow()
shadow.shadowColor = color(0x000000, 0.35)
shadow.shadowBlurRadius = 28
shadow.shadowOffset = NSSize(width: 0, height: -12)
shadow.set()
color(0x2A1F7A).setFill()
bodyPath.fill()
ctx.restoreGState()

ctx.saveGState()
bodyPath.addClip()
NSGradient(colors: [color(0x8B5CF6), color(0x6366F1), color(0x2563EB)])!
    .draw(in: body, angle: -60)
// Soft glow in the upper-left corner.
NSGradient(colors: [color(0xFFFFFF, 0.28), color(0xFFFFFF, 0)])!
    .draw(fromCenter: NSPoint(x: 300, y: 820), radius: 0, toCenter: NSPoint(x: 300, y: 820), radius: 620, options: [])
// Depth toward the bottom.
NSGradient(colors: [color(0x000000, 0), color(0x0B0630, 0.35)])!
    .draw(in: body, angle: -90)
ctx.restoreGState()

// Frosted menu bar pill.
let bar = NSRect(x: 190, y: 560, width: 644, height: 150)
let barPath = NSBezierPath(roundedRect: bar, xRadius: 75, yRadius: 75)
ctx.saveGState()
let barShadow = NSShadow()
barShadow.shadowColor = color(0x0B0630, 0.45)
barShadow.shadowBlurRadius = 30
barShadow.shadowOffset = NSSize(width: 0, height: -14)
barShadow.set()
color(0xFFFFFF, 0.96).setFill()
barPath.fill()
ctx.restoreGState()

// Visible icons on the right side of the bar.
let iconColor = color(0x4338CA)
let dotY = bar.midY
for (i, x) in [655.0, 755.0].enumerated() {
    iconColor.setFill()
    if i == 0 {
        NSBezierPath(roundedRect: NSRect(x: x - 30, y: dotY - 30, width: 60, height: 60), xRadius: 16, yRadius: 16).fill()
    } else {
        NSBezierPath(ovalIn: NSRect(x: x - 31, y: dotY - 31, width: 62, height: 62)).fill()
    }
}

// Divider.
color(0x4338CA, 0.55).setFill()
NSBezierPath(roundedRect: NSRect(x: 562, y: dotY - 44, width: 10, height: 88), xRadius: 5, yRadius: 5).fill()

// Hidden icons fading out to the left.
for (i, x) in [480.0, 385.0, 290.0].enumerated() {
    color(0x6366F1, [0.55, 0.3, 0.13][i]).setFill()
    NSBezierPath(ovalIn: NSRect(x: x - 28, y: dotY - 28, width: 56, height: 56)).fill()
}

// Big chevron below the bar: "tap to reveal".
let chevron = NSBezierPath()
chevron.move(to: NSPoint(x: 577, y: 445))
chevron.line(to: NSPoint(x: 457, y: 355))
chevron.line(to: NSPoint(x: 577, y: 265))
chevron.lineWidth = 56
chevron.lineCapStyle = .round
chevron.lineJoinStyle = .round
ctx.saveGState()
let chevronShadow = NSShadow()
chevronShadow.shadowColor = color(0x0B0630, 0.35)
chevronShadow.shadowBlurRadius = 18
chevronShadow.shadowOffset = NSSize(width: 0, height: -8)
chevronShadow.set()
color(0xFFFFFF, 0.95).setStroke()
chevron.stroke()
ctx.restoreGState()

// Thin inner highlight on the squircle edge.
ctx.saveGState()
color(0xFFFFFF, 0.18).setStroke()
let rim = NSBezierPath(roundedRect: body.insetBy(dx: 3, dy: 3), xRadius: 182, yRadius: 182)
rim.lineWidth = 4
rim.stroke()
ctx.restoreGState()

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: output))
print("wrote \(output)")
