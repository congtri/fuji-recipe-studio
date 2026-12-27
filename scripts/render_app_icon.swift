import AppKit

// Renders the 1024 px master app icon used by generate_assets.py.
// It mirrors the sidebar app icon: the solid accent tile (#C65B3E) with the
// white SF Symbol "camera" at the same relative size as the sidebar glyph.
// Usage: swift scripts/render_app_icon.swift <output.png>

guard CommandLine.arguments.count > 1 else {
    fputs("usage: swift render_app_icon.swift <output.png>\n", stderr)
    exit(2)
}
let outPath = CommandLine.arguments[1]
let side = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: side,
    pixelsHigh: side,
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
let ctx = NSGraphicsContext(bitmapImageRep: rep)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = ctx
ctx.imageInterpolation = .high
NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: side, height: side).fill()

// macOS-style rounded square geometry matching the rest of the icon set.
let margin: CGFloat = 88
let tile = NSRect(x: margin, y: margin, width: CGFloat(side) - margin * 2, height: CGFloat(side) - margin * 2)
let radius: CGFloat = 200
let tilePath = NSBezierPath(roundedRect: tile, xRadius: radius, yRadius: radius)

// Soft drop shadow so the Dock icon matches other macOS icons.
NSGraphicsContext.saveGraphicsState()
let shadow = NSShadow()
shadow.shadowColor = NSColor(srgbRed: 20 / 255, green: 12 / 255, blue: 8 / 255, alpha: 0.41)
shadow.shadowBlurRadius = 22
shadow.shadowOffset = NSSize(width: 0, height: -18)
shadow.set()
NSColor(srgbRed: 198 / 255, green: 91 / 255, blue: 62 / 255, alpha: 1).setFill()
tilePath.fill()
NSGraphicsContext.restoreGraphicsState()

// Sidebar app icon: solid accent tile with white SF Symbol "camera".
// Sidebar: 34 pt tile with 16 pt semibold symbol -> scaled to the 848 px tile.
let pointSize = 16.0 * (tile.width / 34.0)
let sizeCfg = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .semibold)
let colorCfg = NSImage.SymbolConfiguration(paletteColors: [NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 1)])
let symbol = NSImage(systemSymbolName: "camera", accessibilityDescription: nil)!
    .withSymbolConfiguration(sizeCfg.applying(colorCfg))!
let glyphSize = symbol.size
let glyphRect = NSRect(
    x: tile.midX - glyphSize.width / 2,
    y: tile.midY - glyphSize.height / 2,
    width: glyphSize.width,
    height: glyphSize.height
)
symbol.draw(in: glyphRect, from: .zero, operation: .sourceOver, fraction: 1)

NSGraphicsContext.restoreGraphicsState()
let data = rep.representation(using: .png, properties: [:])!
try data.write(to: URL(fileURLWithPath: outPath))
print("wrote \(outPath) glyph=\(glyphSize) tile=\(tile.size)")
