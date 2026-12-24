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
    c.setStrokeColor(NSColor.white.cgColor)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    c.setLineWidth(64)
    for _ in 0..<2 {
      c.move(to: CGPoint(x: 280, y: 620))
      c.addLine(to: CGPoint(x: 740, y: 620))
      c.move(to: CGPoint(x: 620, y: 740))
      c.addLine(to: CGPoint(x: 740, y: 620))
      c.addLine(to: CGPoint(x: 620, y: 500))
      c.strokePath()
      c.translateBy(x: 1024, y: 1024)
      c.rotate(by: .pi)
    }
    NSGraphicsContext.restoreGraphicsState()
    let filename = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
    try bmp.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent(filename))
  }
}
