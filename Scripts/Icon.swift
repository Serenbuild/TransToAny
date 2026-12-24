import AppKit

let dir = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
for size in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let side = size * scale
    let edge = CGFloat(side)
    let bmp = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let graphics = NSGraphicsContext(bitmapImageRep: bmp)!
    NSGraphicsContext.current = graphics
    let c = graphics.cgContext
    c.scaleBy(x: edge / 1024, y: edge / 1024)
    let box = NSBezierPath(
      roundedRect: NSRect(x: 95, y: 95, width: 834, height: 834), xRadius: 190, yRadius: 190)
    let gradient = NSGradient(
      starting: NSColor(srgbRed: 0.94, green: 0.47, blue: 0.62, alpha: 1),
      ending: NSColor(srgbRed: 0.76, green: 0.07, blue: 0.25, alpha: 1))!
    gradient.draw(in: box, angle: -60)
    // Small sizes get heavier strokes so the thin arrows do not blur.
    let line: CGFloat = side <= 32 ? 70 : side <= 64 ? 58 : 46
    let dot: CGFloat = side <= 32 ? 52 : 40
    c.setStrokeColor(NSColor.white.cgColor)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    c.setLineWidth(line)
    for _ in 0..<2 {
      c.move(to: CGPoint(x: 316, y: 608))
      c.addLine(to: CGPoint(x: 708, y: 608))
      c.move(to: CGPoint(x: 612, y: 704))
      c.addLine(to: CGPoint(x: 708, y: 608))
      c.addLine(to: CGPoint(x: 612, y: 512))
      c.strokePath()
      c.translateBy(x: 1024, y: 1024)
      c.rotate(by: .pi)
    }
    // Accent dot, halfway between the arrows and the rounded corner.
    c.setFillColor(NSColor(srgbRed: 1, green: 0.86, blue: 0.90, alpha: 1).cgColor)
    c.fillEllipse(in: CGRect(x: 256 - dot, y: 768 - dot, width: 2 * dot, height: 2 * dot))
    NSGraphicsContext.restoreGraphicsState()
    let filename = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    try bmp.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent(filename))
  }
}
