// Draws the app icon (1024×1024 PNG): soft teal M3 tile with a tick-mark timer dial.
import AppKit
let size = 1024.0
let img = NSImage(size: NSSize(width: size, height: size))
img.lockFocus()
let ctx = NSGraphicsContext.current!.cgContext
let tile = CGRect(x: 100, y: 100, width: 824, height: 824)
ctx.addPath(CGPath(roundedRect: tile, cornerWidth: 186, cornerHeight: 186, transform: nil)); ctx.clip()
let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [
  CGColor(srgbRed: 0.42, green: 0.70, blue: 0.71, alpha: 1), CGColor(srgbRed: 0.13, green: 0.33, blue: 0.36, alpha: 1)] as CFArray, locations: [0, 1])!
ctx.drawLinearGradient(g, start: CGPoint(x: 512, y: 924), end: CGPoint(x: 512, y: 100), options: [])
// distant ridge
ctx.setFillColor(CGColor(srgbRed: 0.09, green: 0.24, blue: 0.27, alpha: 0.55))
ctx.move(to: CGPoint(x: 100, y: 100)); ctx.addLine(to: CGPoint(x: 100, y: 300))
for i in 0...40 { let x = 100 + Double(i) * 824 / 40; ctx.addLine(to: CGPoint(x: x, y: 300 + 50 * sin(Double(i) / 6))) }
ctx.addLine(to: CGPoint(x: 924, y: 100)); ctx.fillPath()
ctx.resetClip()
let c = CGPoint(x: 512, y: 540)
for i in 0..<60 {
  let a = Double(i) / 60 * 2 * .pi
  let r0 = i % 5 == 0 ? 250.0 : 268.0, r1 = 292.0
  ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: i < 42 ? 0.95 : 0.35))
  ctx.setLineWidth(i % 5 == 0 ? 14 : 8); ctx.setLineCap(.round)
  ctx.move(to: CGPoint(x: c.x + r0 * sin(a), y: c.y + r0 * cos(a)))
  ctx.addLine(to: CGPoint(x: c.x + r1 * sin(a), y: c.y + r1 * cos(a))); ctx.strokePath()
}
ctx.setStrokeColor(CGColor(srgbRed: 1, green: 0.85, blue: 0.75, alpha: 1)); ctx.setLineWidth(30); ctx.setLineCap(.round)
ctx.addArc(center: c, radius: 200, startAngle: .pi / 2, endAngle: .pi / 2 - 1.4 * .pi, clockwise: true); ctx.strokePath()
ctx.setFillColor(.white); ctx.fillEllipse(in: CGRect(x: c.x - 34, y: c.y - 34, width: 68, height: 68))
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
