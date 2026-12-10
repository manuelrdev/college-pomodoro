// Procedural focus backgrounds (shared/scenes.json) drawn with Core Graphics —
// the same recipe as windows/src/scenes.rs.
import CoreGraphics
import Foundation

public struct ScenePreset: Decodable, Identifiable, Hashable { public let id: String; public let name: String; public let seed: String }

public struct FocusScene: Decodable, Identifiable, Hashable {
    public struct Sun: Decodable, Hashable { let x, y, r: Double; let color: String; let glow: Double }
    public struct Ridge: Decodable, Hashable { let color: String; let base, amp, freq, phase, pine: Double }
    public struct Water: Decodable, Hashable { let y: Double; let top, bottom: String }
    public struct Mist: Decodable, Hashable { let y, h, alpha: Double; let color: String }
    public let id: String
    public let name: String
    public let seed: String
    let sky: [String]
    let stars: Bool
    let sun: Sun?
    let ridges: [Ridge]
    let water: Water?
    let mist: [Mist]
}

public enum SceneLibrary {
    struct File: Decodable { let presets: [ScenePreset]; let scenes: [FocusScene] }
    static let file: File = try! JSONDecoder().decode(File.self, from: Data(SharedData.scenes.utf8))
    public static var presets: [ScenePreset] { file.presets }
    public static var scenes: [FocusScene] { file.scenes }
    public static func scene(_ id: String) -> FocusScene? { scenes.first { $0.id == id } }

    static func ridgeY(_ r: FocusScene.Ridge, _ x: Double) -> Double {
        let w = 2 * Double.pi * r.freq * x
        return r.base - r.amp * (0.55 * sin(w + r.phase) + 0.30 * sin(w * 2.7 + 1.7 * r.phase) + 0.15 * sin(w * 6.3 + 2.3 * r.phase))
    }

    static func hash(_ i: Double, _ p: Double) -> Double {
        let v = abs(sin(i * 12.9898 + p * 78.233) * 43758.5453)
        return v - floor(v)
    }

    static func color(_ hex: String, _ a: Double = 1) -> CGColor {
        let c = RGB(hex: hex) ?? RGB(128, 128, 128)
        return CGColor(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: CGFloat(max(0, min(1, a))))
    }

    static func vgrad(_ ctx: CGContext, _ y0: CGFloat, _ y1: CGFloat, _ stops: [(CGFloat, CGColor)], clip: CGRect) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
        ctx.saveGState(); ctx.clip(to: clip)
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    /// Render to a CGImage with a top-left origin (y grows downwards like the Rust renderer).
    public static func render(_ s: FocusScene, width: Int, height: Int) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let W = CGFloat(width), H = CGFloat(height)
        ctx.translateBy(x: 0, y: H); ctx.scaleBy(x: 1, y: -1)
        ctx.setShouldAntialias(true)
        let full = CGRect(x: 0, y: 0, width: W, height: H)
        vgrad(ctx, 0, H, [(0, color(s.sky[0])), (1, color(s.sky[1]))], clip: full)

        if s.stars {
            for i in 0..<140 {
                let d = Double(i)
                let x = CGFloat(hash(d, 1)) * W, y = CGFloat(hash(d, 2)) * H * 0.55
                let r = max(0.5, CGFloat(0.6 + hash(d, 3) * 1.2) * (W / 1600))
                ctx.setFillColor(color("#FFFFFF", 0.35 + hash(d, 4) * 0.5))
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
        }
        if let sun = s.sun {
            let c = CGPoint(x: sun.x * W, y: sun.y * H), r = CGFloat(sun.r) * W
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(sun.color, sun.glow), color(sun.color, 0)] as CFArray, locations: [0, 1])!
            ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r * 6, options: [])
            ctx.setFillColor(color(sun.color))
            ctx.fillEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
        }
        let waterY = s.water?.y ?? 2
        var waterDrawn = false
        let firstBase = s.ridges.first?.base ?? 1
        for m in s.mist where m.y < firstBase { drawMist(ctx, m, W, H) }
        for (i, ridge) in s.ridges.enumerated() {
            if !waterDrawn && ridge.base > waterY { drawWater(ctx, s, W, H); waterDrawn = true }
            drawRidge(ctx, ridge, W, H)
            let next = i + 1 < s.ridges.count ? s.ridges[i + 1].base : 9
            for m in s.mist where m.y >= ridge.base && m.y < next { drawMist(ctx, m, W, H) }
        }
        if !waterDrawn && s.water != nil { drawWater(ctx, s, W, H) }
        return ctx.makeImage()
    }

    static func drawWater(_ ctx: CGContext, _ s: FocusScene, _ W: CGFloat, _ H: CGFloat) {
        guard let w = s.water else { return }
        let y = CGFloat(w.y) * H
        vgrad(ctx, y, H, [(0, color(w.top)), (1, color(w.bottom))], clip: CGRect(x: 0, y: y, width: W, height: H - y))
        ctx.setFillColor(color("#FFFFFF", 0.18))
        for i in 0..<18 {
            let d = Double(i)
            let yy = y + (H - y) * CGFloat(hash(d, 9)), xx = W * CGFloat(hash(d, 10))
            let len = W * CGFloat(0.05 + 0.12 * hash(d, 11))
            ctx.fill(CGRect(x: xx, y: yy, width: len, height: max(1, H / 600)))
        }
    }

    static func drawRidge(_ ctx: CGContext, _ r: FocusScene.Ridge, _ W: CGFloat, _ H: CGFloat) {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 0, y: H))
        for i in 0...240 {
            let x = Double(i) / 240
            p.addLine(to: CGPoint(x: CGFloat(x) * W, y: CGFloat(ridgeY(r, x)) * H))
        }
        p.addLine(to: CGPoint(x: W, y: H)); p.closeSubpath()
        if r.pine > 0 {
            let n = Int(1 / 0.012) + 1
            for i in 0...n {
                let x = Double(i) * 0.012
                let th = r.pine * (0.6 + 0.4 * hash(Double(i), r.phase))
                let base = ridgeY(r, x) + 0.01
                let half = th * 0.28 * Double(H / W)
                p.move(to: CGPoint(x: (x - half) * Double(W), y: base * Double(H)))
                p.addLine(to: CGPoint(x: x * Double(W), y: (base - th) * Double(H)))
                p.addLine(to: CGPoint(x: (x + half) * Double(W), y: base * Double(H)))
                p.closeSubpath()
            }
        }
        ctx.addPath(p); ctx.setFillColor(color(r.color)); ctx.fillPath(using: .winding)
    }

    static func drawMist(_ ctx: CGContext, _ m: FocusScene.Mist, _ W: CGFloat, _ H: CGFloat) {
        let y0 = CGFloat(m.y - m.h / 2) * H, y1 = CGFloat(m.y + m.h / 2) * H
        vgrad(ctx, y0, y1, [(0, color(m.color, 0)), (0.5, color(m.color, m.alpha)), (1, color(m.color, 0))],
              clip: CGRect(x: 0, y: y0, width: W, height: y1 - y0))
    }

    /// Dominant seed colour of any image (used for custom backgrounds).
    public static func seed(of image: CGImage, fallback: RGB) -> RGB {
        let w = 96, h = 54
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return fallback }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return M3.extractSeed(rgba: px, fallback: fallback)
    }
}
