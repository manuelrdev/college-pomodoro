// Procedural focus backgrounds (shared/scenes.json) drawn with Core Graphics —
// the same recipe as windows/src/scenes.rs.
import CoreGraphics
import Foundation

public struct ScenePreset: Decodable, Identifiable, Hashable { public let id: String; public let name: String; public let seed: String }

public struct FocusScene: Decodable, Identifiable, Hashable {
    public struct Sun: Decodable, Hashable {
        let x, y, r: Double; let color: String; let glow: Double
        /// Retro sun: `stripes` horizontal gaps across its lower half, painted in `stripe_color`.
        let stripes: Int?; let stripe_color: String?
    }
    public struct Nebula: Decodable, Hashable { let x, y, r, alpha: Double; let color: String }
    public struct Crater: Decodable, Hashable { let dx, dy, r: Double }
    public struct Planet: Decodable, Hashable {
        let x, y, r: Double; let colors: [String]; let ring: String?; let shade: Double?; let craters: [Crater]?
    }
    public struct Meteor: Decodable, Hashable { let x, y, len, angle, width: Double; let color: String }
    public struct Ray: Decodable, Hashable { let x, w, alpha: Double }
    public struct Fish: Decodable, Hashable { let x, y, s: Double; let color: String; let dir: Double }
    public struct Grid: Decodable, Hashable { let horizon: Double; let floor: [String]; let color: String; let alpha: Double }
    public struct Block: Decodable, Hashable { let x, y, w, h: Double; let color: String }
    public struct Coin: Decodable, Hashable { let x, y, r: Double; let color: String }
    public struct Ufo: Decodable, Hashable { let x, y, w: Double; let color: String; let beam: Bool }
    public struct Alien: Decodable, Hashable { let x, y, s: Double; let color: String }
    public struct Ribbon: Decodable, Hashable { let y, h, amp, freq, phase, alpha: Double; let colors: [String] }
    /// Motion keys (animated layer only): `slide` (x speed, wraps), `sweep` (swing in radians around the first
    /// point), `flicker` (flame), `bob` (vertical float amplitude), `sway` (top moves, bottom stays), `flow` (a
    /// light pulse runs along the line).
    public struct Shape: Decodable, Hashable {
        let points: [[Double]]; let color: String; let alpha: Double?; let back: Bool?
        let slide: Double?; let sweep: Double?; let flicker: Bool?; let bob: Double?; let bob_phase: Double?
        var moves: Bool { slide != nil || sweep != nil || flicker != nil || bob != nil }
    }
    public struct Disc: Decodable, Hashable {
        let x, y, r: Double; let color: String; let alpha: Double?; let stroke: Double?; let glow: Double?; let fill: Bool?; let back: Bool?
        let slide: Double?; let bob: Double?; let bob_phase: Double?
        var moves: Bool { slide != nil || bob != nil }
    }
    public struct Line: Decodable, Hashable {
        let points: [[Double]]; let color: String; let alpha: Double?; let width: Double; let back: Bool?
        let sway: Double?; let bob: Double?; let bob_phase: Double?; let flow: Bool?
        var moves: Bool { sway != nil || bob != nil }
    }
    public struct Wave: Decodable, Hashable { let y, amp, freq, phase, width: Double; let color: String; let alpha: Double?; let glow: Bool? }
    public struct FlatGrid: Decodable, Hashable { let step, alpha: Double; let color: String }
    public struct City: Decodable, Hashable {
        let base, hmin, hmax, wmin, wmax, lit, seed: Double; let color, light: String; let back: Bool?
    }
    public struct Dots: Decodable, Hashable {
        let count: Int; let x0, x1, y0, y1, rmin, rmax, alpha, seed: Double; let color: String; let glow: Double?; let shape: String?
        /// Animation: "fall" (snow, petals), "rise" (embers), "float" (fireflies, lanterns, bokeh) or "still".
        let motion: String?
    }
    public struct Streaks: Decodable, Hashable {
        let count: Int; let x0, x1, y0, y1, len, angle, width, alpha, seed: Double; let color: String
    }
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
    // Optional layers (see the comment at the top of shared/scenes.json).
    let star_count: Int?; let star_band: Double?
    let nebulae: [Nebula]?; let planets: [Planet]?; let meteors: [Meteor]?
    let rays: [Ray]?; let bubbles: Int?; let fish: [Fish]?
    let grid: Grid?; let blocks: [Block]?; let coins: [Coin]?
    let ufos: [Ufo]?; let aliens: [Alien]?
    /// Pixel-art: drawn at 1/pixel of the width (pixel = block size at 1600 px wide) and scaled up without smoothing.
    public let pixel: Int?
    /// Group shown in the background picker.
    public let category: String?
    let ribbons: [Ribbon]?; let shapes: [Shape]?; let circles: [Disc]?; let lines: [Line]?
    let waves: [Wave]?; let flat_grid: FlatGrid?; let city: [City]?; let dots: [Dots]?; let streaks: [Streaks]?
    /// Oscilloscope sweep: a bright vertical scan line in this colour.
    let scan: String?
}

public enum SceneLibrary {
    struct File: Decodable { let presets: [ScenePreset]; let scenes: [FocusScene]; let categories: [String]? }
    static let file: File = try! JSONDecoder().decode(File.self, from: Data(SharedData.scenes.utf8))
    public static var presets: [ScenePreset] { file.presets }
    public static var scenes: [FocusScene] { file.scenes }
    /// Picker groups, in display order.
    public static var categories: [String] { file.categories ?? ["Backgrounds"] }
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
    /// The whole scene (still picture + moving parts at rest): thumbnails and anywhere without animation.
    public static func render(_ s: FocusScene, width: Int, height: Int) -> CGImage? {
        render(s, width: width, height: height, moving: true)
    }

    /// Only the still picture; the moving parts come from `renderMoving` on top of it.
    public static func renderStill(_ s: FocusScene, width: Int, height: Int) -> CGImage? {
        render(s, width: width, height: height, moving: false)
    }

    /// The moving parts at animation time `t` (seconds), transparent elsewhere. `intensity` (0…1) fades in
    /// the extras that only appear while focusing (floating light motes). Pixel-art scenes come back small:
    /// show them scaled up without smoothing.
    public static func renderMoving(_ s: FocusScene, t: Double, intensity: Double, width: Int, height: Int) -> CGImage? {
        var w = width, h = height
        if let px = s.pixel, px > 1 {
            let block = max(1, Int((Double(px) * Double(width) / 1600).rounded()))
            w = max(1, width / block); h = max(1, height / block)
        }
        guard let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(h)); ctx.scaleBy(x: 1, y: -1)
        drawMoving(ctx, s, t: t, intensity: intensity, CGFloat(w), CGFloat(h))
        return ctx.makeImage()
    }

    /// Floating light motes for photo backgrounds (no scene data), fading in with `intensity`.
    public static func renderMotes(t: Double, intensity: Double, width: Int, height: Int) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(height)); ctx.scaleBy(x: 1, y: -1)
        drawMotes(ctx, t: t, intensity: intensity, CGFloat(width), CGFloat(height))
        return ctx.makeImage()
    }

    static func render(_ s: FocusScene, width: Int, height: Int, moving: Bool) -> CGImage? {
        if let px = s.pixel, px > 1 {
            let block = max(1, Int((Double(px) * Double(width) / 1600).rounded()))
            let sw = max(1, width / block), sh = max(1, height / block)
            guard let small = renderFull(s, width: sw, height: sh, moving: moving),
                  let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.interpolationQuality = .none
            ctx.draw(small, in: CGRect(x: 0, y: 0, width: width, height: height))
            return ctx.makeImage()
        }
        return renderFull(s, width: width, height: height, moving: moving)
    }

    static func renderFull(_ s: FocusScene, width: Int, height: Int, moving: Bool) -> CGImage? {
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let W = CGFloat(width), H = CGFloat(height)
        ctx.translateBy(x: 0, y: H); ctx.scaleBy(x: 1, y: -1)
        ctx.setShouldAntialias(true)
        let full = CGRect(x: 0, y: 0, width: W, height: H)
        let n = max(1, s.sky.count - 1)
        vgrad(ctx, 0, H, s.sky.enumerated().map { (CGFloat($0.offset) / CGFloat(n), color($0.element)) }, clip: full)
        for nb in s.nebulae ?? [] {
            let c = CGPoint(x: nb.x * W, y: nb.y * H), r = CGFloat(nb.r) * W
            radial(ctx, c, r, [(0, color(nb.color, nb.alpha)), (1, color(nb.color, 0))])
        }

        if s.stars {
            let band = CGFloat(s.star_band ?? 0.55)
            for i in 0..<(s.star_count ?? 140) {
                let d = Double(i)
                let x = CGFloat(hash(d, 1)) * W, y = CGFloat(hash(d, 2)) * H * band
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
            if let n = sun.stripes, n > 0, let sc = sun.stripe_color {
                ctx.setFillColor(color(sc))
                for k in 0..<n {
                    let t = CGFloat(k) / CGFloat(n)
                    let yy = c.y + r * (0.1 + 0.85 * t), hh = r * 0.04 * (1 + 2 * t)
                    ctx.fill(CGRect(x: c.x - r, y: yy, width: 2 * r, height: hh).intersection(CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)))
                }
            }
        }
        for p in s.planets ?? [] { drawPlanet(ctx, p, W, H) }
        for ray in [FocusScene.Ray]() {
            let x0 = CGFloat(ray.x - ray.w / 2) * W, x1 = CGFloat(ray.x + ray.w / 2) * W
            let p = CGMutablePath()
            p.move(to: CGPoint(x: x0, y: 0)); p.addLine(to: CGPoint(x: x1, y: 0))
            p.addLine(to: CGPoint(x: x1 + CGFloat(ray.w) * W, y: H)); p.addLine(to: CGPoint(x: x0 - CGFloat(ray.w) * W * 0.4, y: H)); p.closeSubpath()
            ctx.saveGState(); ctx.addPath(p); ctx.clip()
            vgrad(ctx, 0, H, [(0, color("#FFFFFF", ray.alpha)), (1, color("#FFFFFF", 0))], clip: full)
            ctx.restoreGState()
        }
        if let g = s.grid { drawGrid(ctx, g, W, H, horizontals: false) }
        if let g = s.flat_grid {
            ctx.setStrokeColor(color(g.color, g.alpha)); ctx.setLineWidth(max(1, W / 1200))
            let step = CGFloat(g.step) * W
            var x: CGFloat = 0; while x <= W { ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: H)); x += step }
            var y: CGFloat = 0; while y <= H { ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: W, y: y)); y += step }
            ctx.strokePath()
        }
        drawLayer(ctx, s, back: true, W, H)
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
        for b in s.blocks ?? [] {
            let r = CGRect(x: b.x * W, y: b.y * H, width: b.w * W, height: b.h * H)
            ctx.setFillColor(color(b.color)); ctx.fill(r)
            ctx.setFillColor(color("#000000", 0.18)); ctx.fill(CGRect(x: r.minX, y: r.maxY - r.height * 0.18, width: r.width, height: r.height * 0.18))
        }
        drawLayer(ctx, s, back: false, W, H)
        if moving { drawMoving(ctx, s, t: 0, intensity: 0, W, H) }
        return ctx.makeImage()
    }

    // MARK: - Moving parts (same maths as windows/src/scenes.rs)

    static func frac(_ v: Double) -> Double { v - floor(v) }

    /// Everything that moves while focusing, drawn at time `t`.
    static func drawMoving(_ ctx: CGContext, _ s: FocusScene, t: Double, intensity: Double, _ W: CGFloat, _ H: CGFloat) {
        // Aurora curtains undulate, kept to the sky above the mountains.
        if let rs = s.ribbons, !rs.isEmpty {
            ctx.saveGState()
            if !s.ridges.isEmpty {
                let clip = CGMutablePath(); clip.move(to: .zero)
                for i in 0...120 { let x = Double(i) / 120; clip.addLine(to: CGPoint(x: CGFloat(x) * W, y: CGFloat(s.ridges.map { ridgeY($0, x) }.min()!) * H)) }
                clip.addLine(to: CGPoint(x: W, y: 0)); clip.closeSubpath()
                ctx.addPath(clip); ctx.clip()
            }
            for r in rs {
                drawRibbon(ctx, FocusScene.Ribbon(y: r.y + 0.01 * sin(t * 0.3), h: r.h, amp: r.amp, freq: r.freq, phase: r.phase + t * 0.25,
                                                  alpha: r.alpha * (0.85 + 0.15 * sin(t * 0.8 + r.phase)), colors: r.colors), W, H)
            }
            ctx.restoreGState()
        }
        // Nebulae and neon glows breathe and drift a little.
        for (i, nb) in (s.nebulae ?? []).enumerated() {
            let d = Double(i)
            let c = CGPoint(x: CGFloat(nb.x + 0.015 * sin(t * 0.12 + d)) * W, y: CGFloat(nb.y + 0.01 * cos(t * 0.1 + d)) * H)
            radial(ctx, c, CGFloat(nb.r) * W, [(0, color(nb.color, nb.alpha * 0.3 * (0.5 + 0.5 * sin(t * 0.5 + d * 1.7)))), (1, color(nb.color, 0))])
        }
        // Shooting stars stream along their paths.
        for (i, m) in (s.meteors ?? []).enumerated() {
            let a = m.angle * .pi / 180, d = Double(i)
            let p = frac(hash(d, 61) + t * 0.22 * (0.7 + 0.6 * hash(d, 62)))
            let fade = sin(p * .pi)
            let travel = (p - 0.5) * 0.5
            drawMeteor(ctx, FocusScene.Meteor(x: m.x + cos(a) * travel, y: m.y + sin(a) * travel * Double(W / H), len: m.len * (0.4 + 0.6 * fade),
                                              angle: m.angle, width: m.width, color: m.color), W, H, alpha: fade)
        }
        // Light rays sway.
        for (i, ray) in (s.rays ?? []).enumerated() {
            let sx = ray.x + 0.02 * sin(t * 0.4 + Double(i) * 1.3)
            let x0 = CGFloat(sx - ray.w / 2) * W, x1 = CGFloat(sx + ray.w / 2) * W
            let p = CGMutablePath()
            p.move(to: CGPoint(x: x0, y: 0)); p.addLine(to: CGPoint(x: x1, y: 0))
            p.addLine(to: CGPoint(x: x1 + CGFloat(ray.w) * W, y: H)); p.addLine(to: CGPoint(x: x0 - CGFloat(ray.w) * W * 0.4, y: H)); p.closeSubpath()
            ctx.saveGState(); ctx.addPath(p); ctx.clip()
            vgrad(ctx, 0, H, [(0, color("#FFFFFF", ray.alpha * (0.75 + 0.25 * sin(t * 0.7 + Double(i))))), (1, color("#FFFFFF", 0))], clip: CGRect(x: 0, y: 0, width: W, height: H))
            ctx.restoreGState()
        }
        // Retro floor lines scroll towards you.
        if let g = s.grid {
            let hy = CGFloat(g.horizon) * H
            ctx.setStrokeColor(color(g.color, g.alpha)); ctx.setLineWidth(max(1, W / 900))
            for k in 0..<14 {
                let tt = pow((CGFloat(k) + CGFloat(frac(t * 0.6))) / 14, 2.2)
                ctx.move(to: CGPoint(x: 0, y: hy + (H - hy) * tt)); ctx.addLine(to: CGPoint(x: W, y: hy + (H - hy) * tt))
            }
            ctx.strokePath()
        }
        // Twinkling stars (a share of the still ones) and an occasional shooting star.
        if s.stars {
            let band = CGFloat(s.star_band ?? 0.55)
            for i in 0..<min(60, s.star_count ?? 140) {
                let d = Double(i)
                let tw = 0.5 + 0.5 * sin(t * (1.1 + hash(d, 6)) + d * 2.3)
                guard tw > 0.6 else { continue }
                let x = CGFloat(hash(d, 1)) * W, y = CGFloat(hash(d, 2)) * H * band
                let r = max(0.6, CGFloat(1.0 + hash(d, 3) * 1.2) * (W / 1600))
                radial(ctx, CGPoint(x: x, y: y), r * 4, [(0, color("#FFFFFF", (tw - 0.6) * 1.6)), (1, color("#FFFFFF", 0))])
            }
            let k = floor(t / 7), local = t - k * 7
            if t > 0, local < 1.1, (s.meteors ?? []).isEmpty {
                let p = local / 1.1
                let hx = 0.15 + 0.7 * hash(k, 41), hy = 0.08 + 0.3 * hash(k, 42)
                let head = CGPoint(x: CGFloat(hx + 0.18 * p) * W, y: CGFloat(hy + 0.10 * p) * H)
                let tail = CGPoint(x: head.x - 0.09 * W, y: head.y - 0.05 * H)
                let a = sin(p * .pi)
                let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color("#FFFFFF", 0), color("#FFFFFF", 0.8 * a)] as CFArray, locations: [0, 1])!
                ctx.saveGState()
                ctx.setLineWidth(max(1, W / 700)); ctx.setLineCap(.round)
                ctx.move(to: tail); ctx.addLine(to: head); ctx.replacePathWithStrokedPath(); ctx.clip()
                ctx.drawLinearGradient(g, start: tail, end: head, options: [])
                ctx.restoreGState()
            }
        }
        // Breathing sun / moon glow.
        if let sun = s.sun {
            let c = CGPoint(x: sun.x * W, y: sun.y * H), r = CGFloat(sun.r) * W
            let b = 0.5 + 0.5 * sin(t * 0.7)
            radial(ctx, c, r * 4, [(0, color(sun.color, sun.glow * 0.22 * b)), (1, color(sun.color, 0))])
        }
        // Drifting mist puffs.
        for (mi, m) in (s.mist).enumerated() {
            for k in 0..<3 {
                let dir = (k + mi) % 2 == 0 ? 1.0 : -1.0
                let x = frac(0.2 + 0.33 * Double(k) + Double(mi) * 0.17 + t * 0.006 * dir) * 1.4 - 0.2
                let cx = CGFloat(x) * W, cy = CGFloat(m.y) * H
                ctx.saveGState()
                ctx.translateBy(x: cx, y: cy); ctx.scaleBy(x: 1, y: CGFloat(m.h / 0.5) * H / W * 1.0)
                radial(ctx, .zero, 0.25 * W, [(0, color(m.color, m.alpha * 0.35)), (1, color(m.color, 0))])
                ctx.restoreGState()
            }
        }
        // Shimmering water ripples.
        if let w = s.water {
            for i in 0..<22 {
                let d = Double(i)
                let dir = i % 2 == 0 ? 1.0 : -1.0
                let x = frac(hash(d, 32) + t * 0.01 * (0.5 + hash(d, 34)) * dir) * 1.3 - 0.15
                let y = w.y + (1 - w.y) * (0.05 + 0.9 * hash(d, 31))
                let len = 0.05 + 0.12 * hash(d, 33)
                let a = (0.10 + 0.12 * hash(d, 35)) * (0.65 + 0.35 * sin(t * 1.6 + d))
                let rect = CGRect(x: CGFloat(x) * W, y: CGFloat(y) * H, width: CGFloat(len) * W, height: max(1.5, H / 500))
                let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                   colors: [color("#D2EAF4", 0), color("#D2EAF4", a), color("#D2EAF4", 0)] as CFArray, locations: [0, 0.5, 1])!
                ctx.saveGState(); ctx.clip(to: rect)
                ctx.drawLinearGradient(g, start: CGPoint(x: rect.minX, y: 0), end: CGPoint(x: rect.maxX, y: 0), options: [])
                ctx.restoreGState()
            }
        }
        drawMovingShapes(ctx, s, t: t, W, H)
        // Pulsing glows (campfire, lighthouse lamp, eclipse corona, lit windows…).
        for (i, c) in (s.circles ?? []).enumerated() where (c.glow ?? 0) > 0 && !c.moves {
            let p = CGPoint(x: c.x * W, y: c.y * H), r = CGFloat(c.r) * W * CGFloat(c.glow ?? 1)
            let a = (c.alpha ?? 1) * 0.3 * (0.5 + 0.5 * sin(t * 2.2 + Double(i) * 1.3))
            radial(ctx, p, r, [(0, color(c.color, a)), (1, color(c.color, 0))])
        }
        for (i, c) in (s.coins ?? []).enumerated() {
            let r = CGFloat(c.r) * W, p = CGPoint(x: c.x * W, y: CGFloat(c.y + 0.012 * sin(t * 3 + Double(i))) * H)
            let squash = CGFloat(abs(cos(t * 2.5 + Double(i))))
            ctx.setFillColor(color(c.color)); ctx.fillEllipse(in: CGRect(x: p.x - r * 0.7 * squash, y: p.y - r, width: r * 1.4 * squash, height: 2 * r))
            ctx.setFillColor(color("#FFFFFF", 0.45)); ctx.fillEllipse(in: CGRect(x: p.x - r * 0.25 * squash, y: p.y - r * 0.6, width: r * 0.3 * squash, height: r * 1.0))
        }
        for f in s.fish ?? [] {
            let x = frac((f.x + 0.1) / 1.2 + t * 0.012 * (f.dir >= 0 ? 1 : -1)) * 1.2 - 0.1
            let y = f.y + 0.008 * sin(t * 0.9 + f.x * 10)
            drawFish(ctx, FocusScene.Fish(x: x, y: y, s: f.s, color: f.color, dir: f.dir), W, H)
        }
        if let n = s.bubbles {
            for i in 0..<n {
                let d = Double(i)
                let r = CGFloat(0.003 + 0.007 * hash(d, 21)) * W
                let yy = frac(hash(d, 23) - t * 0.03 * (0.6 + 0.8 * hash(d, 24)))
                let xx = hash(d, 22) + 0.006 * sin(t * 1.5 + d)
                let p = CGPoint(x: CGFloat(xx) * W, y: CGFloat(yy) * H)
                ctx.setFillColor(color("#FFFFFF", 0.16)); ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                ctx.setStrokeColor(color("#FFFFFF", 0.45)); ctx.setLineWidth(max(1, r * 0.18))
                ctx.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                ctx.setFillColor(color("#FFFFFF", 0.7)); ctx.fillEllipse(in: CGRect(x: p.x - r * 0.5, y: p.y - r * 0.55, width: r * 0.4, height: r * 0.4))
            }
        }
        for (i, u) in (s.ufos ?? []).enumerated() {
            drawUfo(ctx, FocusScene.Ufo(x: u.x + 0.01 * sin(t * 0.5 + Double(i)), y: u.y + 0.012 * sin(t * 1.4 + Double(i)), w: u.w, color: u.color, beam: u.beam), W, H,
                    beamAlpha: 0.75 + 0.25 * sin(t * 2.4))
        }
        for (i, a) in (s.aliens ?? []).enumerated() {
            drawAlien(ctx, FocusScene.Alien(x: a.x, y: a.y - abs(sin(t * 2 + Double(i) * 1.7)) * 0.01, s: a.s, color: a.color), W, H)
        }
        if let sc = s.scan {
            let x = CGFloat(frac(t * 0.12)) * W
            let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(sc, 0), color(sc, 0.22)] as CFArray, locations: [0, 1])!
            ctx.saveGState(); ctx.clip(to: CGRect(x: x - 0.08 * W, y: 0, width: 0.08 * W, height: H))
            ctx.drawLinearGradient(g, start: CGPoint(x: x - 0.08 * W, y: 0), end: CGPoint(x: x, y: 0), options: [])
            ctx.restoreGState()
            ctx.setFillColor(color(sc, 0.55)); ctx.fill(CGRect(x: x, y: 0, width: max(1, W / 800), height: H))
        }
        for w in s.waves ?? [] {
            drawWave(ctx, FocusScene.Wave(y: w.y, amp: w.amp, freq: w.freq, phase: w.phase - t * 1.2, width: w.width, color: w.color, alpha: w.alpha, glow: w.glow), W, H)
        }
        for d in s.dots ?? [] { drawDots(ctx, d, t: t, W, H) }
        for st in s.streaks ?? [] { drawStreaks(ctx, st, t: t, W, H) }
        drawMotes(ctx, t: t, intensity: intensity, W, H)
    }

    /// Shapes, lines and circles that move: train (slide), lighthouse beam (sweep), flames (flicker),
    /// jellyfish (bob), bamboo (sway), and light pulses running along circuit traces (flow).
    static func drawMovingShapes(_ ctx: CGContext, _ s: FocusScene, t: Double, _ W: CGFloat, _ H: CGFloat) {
        func slideDx(_ v: Double) -> Double { frac(0.5 + t * v) * 1.6 - 0.8 }
        for (i, sh) in (s.shapes ?? []).enumerated() where sh.moves && sh.points.count > 2 {
            let d = Double(i)
            var pts = sh.points.map { CGPoint(x: $0[0], y: $0[1]) }
            if let v = sh.slide { let dx = slideDx(v); pts = pts.map { CGPoint(x: $0.x + dx, y: $0.y) } }
            if let b = sh.bob { let dy = b * sin(t * 0.8 + (sh.bob_phase ?? sh.points[0][0] * 10)); pts = pts.map { CGPoint(x: $0.x, y: $0.y + dy) } }
            if let sw = sh.sweep {
                let o = pts[0], ang = sw * sin(t * 0.5)
                pts = pts.map { p in
                    let dx = (p.x - o.x) * Double(W), dy = (p.y - o.y) * Double(H)
                    return CGPoint(x: o.x + (dx * cos(ang) - dy * sin(ang)) / Double(W), y: o.y + (dx * sin(ang) + dy * cos(ang)) / Double(H))
                }
            }
            if sh.flicker ?? false {
                let base = pts.map(\.y).max()!, k = 1 + 0.14 * sin(t * 9 + d) + 0.06 * sin(t * 17 + d * 2)
                pts = pts.map { CGPoint(x: $0.x + 0.003 * sin(t * 7 + d) * (base - $0.y) * 10, y: base - (base - $0.y) * k) }
            }
            let p = CGMutablePath()
            p.move(to: CGPoint(x: pts[0].x * W, y: pts[0].y * H))
            for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.x * W, y: q.y * H)) }
            p.closeSubpath()
            ctx.addPath(p); ctx.setFillColor(color(sh.color, sh.alpha ?? 1)); ctx.fillPath()
        }
        for l in s.lines ?? [] where l.points.count > 1 {
            if l.moves {
                var pts = l.points.map { CGPoint(x: $0[0], y: $0[1]) }
                if let sw = l.sway { let ph = t * 0.6 + l.points[0][0] * 7; pts = pts.map { CGPoint(x: $0.x + sw * sin(ph) * (1 - $0.y), y: $0.y) } }
                if let b = l.bob { let dy = b * sin(t * 0.8 + (l.bob_phase ?? l.points[0][0] * 10)); pts = pts.enumerated().map { (j, p) in CGPoint(x: p.x + (j > 0 ? 0.003 * sin(t * 2 + Double(j)) : 0), y: p.y + dy) } }
                ctx.setStrokeColor(color(l.color, l.alpha ?? 1)); ctx.setLineWidth(max(1, CGFloat(l.width) * W)); ctx.setLineCap(.round); ctx.setLineJoin(.round)
                ctx.move(to: CGPoint(x: pts[0].x * W, y: pts[0].y * H))
                for q in pts.dropFirst() { ctx.addLine(to: CGPoint(x: q.x * W, y: q.y * H)) }
                ctx.strokePath()
            }
            if l.flow ?? false {
                // a pulse travels the polyline (by length) every ~4 s
                let segs = zip(l.points, l.points.dropFirst()).map { (a, b) in hypot((b[0] - a[0]) * Double(W), (b[1] - a[1]) * Double(H)) }
                let total = segs.reduce(0, +)
                guard total > 0 else { continue }
                var dist = frac(t * 0.25 + l.points[0][0] * 3) * total
                for (j, len) in segs.enumerated() {
                    if dist <= len {
                        let a = l.points[j], b = l.points[j + 1], f = dist / len
                        let p = CGPoint(x: (a[0] + (b[0] - a[0]) * f) * W, y: (a[1] + (b[1] - a[1]) * f) * H)
                        radial(ctx, p, 0.012 * W, [(0, color("#FFF0B0", 0.9)), (1, color("#FFB040", 0))])
                        break
                    }
                    dist -= len
                }
            }
        }
        for c in s.circles ?? [] where c.moves {
            var x = c.x, y = c.y
            if let v = c.slide { x += slideDx(v) }
            if let b = c.bob { y += b * sin(t * 0.8 + (c.bob_phase ?? c.x * 10)) }
            let p = CGPoint(x: x * W, y: y * H), r = CGFloat(c.r) * W, a = c.alpha ?? 1
            if let g = c.glow, g > 0 { radial(ctx, p, r * CGFloat(g), [(0, color(c.color, a * 0.5)), (1, color(c.color, 0))]) }
            if c.fill ?? true { ctx.setFillColor(color(c.color, a)); ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)) }
        }
    }

    /// Soft light motes rising while focusing (fade in/out with `intensity`).
    static func drawMotes(_ ctx: CGContext, t: Double, intensity: Double, _ W: CGFloat, _ H: CGFloat) {
        guard intensity > 0.01 else { return }
        for i in 0..<34 {
            let d = Double(i)
            let y = frac(hash(d, 51) - t * 0.012 * (0.5 + hash(d, 52))) * 0.85
            let x = hash(d, 53) + 0.02 * sin(t * 0.7 + d * 1.9)
            let r = CGFloat(0.0008 + 0.0016 * hash(d, 54)) * W
            let a = 0.45 * intensity * (0.45 + 0.55 * sin(t * 1.8 + d))
            guard a > 0 else { continue }
            radial(ctx, CGPoint(x: CGFloat(x) * W, y: CGFloat(y) * H), r * 3.2, [(0, color("#D7F3FF", a)), (1, color("#74D0F5", 0))])
        }
    }

    /// City, shapes, lines and circles, either the ones behind the ridges (`back`) or in front.
    static func drawLayer(_ ctx: CGContext, _ s: FocusScene, back: Bool, _ W: CGFloat, _ H: CGFloat) {
        for c in s.city ?? [] where (c.back ?? false) == back { drawCity(ctx, c, W, H) }
        for sh in s.shapes ?? [] where (sh.back ?? false) == back && !sh.moves {
            guard sh.points.count > 2 else { continue }
            let p = CGMutablePath()
            p.move(to: CGPoint(x: sh.points[0][0] * W, y: sh.points[0][1] * H))
            for q in sh.points.dropFirst() { p.addLine(to: CGPoint(x: q[0] * W, y: q[1] * H)) }
            p.closeSubpath()
            ctx.addPath(p); ctx.setFillColor(color(sh.color, sh.alpha ?? 1)); ctx.fillPath()
        }
        for l in s.lines ?? [] where (l.back ?? false) == back && !l.moves {
            guard l.points.count > 1 else { continue }
            ctx.setStrokeColor(color(l.color, l.alpha ?? 1)); ctx.setLineWidth(max(1, CGFloat(l.width) * W)); ctx.setLineCap(.round); ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: l.points[0][0] * W, y: l.points[0][1] * H))
            for q in l.points.dropFirst() { ctx.addLine(to: CGPoint(x: q[0] * W, y: q[1] * H)) }
            ctx.strokePath()
        }
        for c in s.circles ?? [] where (c.back ?? false) == back && !c.moves {
            let p = CGPoint(x: c.x * W, y: c.y * H), r = CGFloat(c.r) * W, a = c.alpha ?? 1
            if let g = c.glow, g > 0 { radial(ctx, p, r * CGFloat(g), [(0, color(c.color, a * 0.5)), (1, color(c.color, 0))]) }
            let rect = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
            if c.fill ?? true { ctx.setFillColor(color(c.color, a)); ctx.fillEllipse(in: rect) }
            if let st = c.stroke, st > 0 { ctx.setStrokeColor(color(c.color, a)); ctx.setLineWidth(max(1, CGFloat(st) * W)); ctx.strokeEllipse(in: rect) }
        }
    }

    static func wave(_ r: FocusScene.Ribbon, _ x: Double) -> Double {
        (sin(2 * .pi * r.freq * x + r.phase) + 0.4 * sin(2 * .pi * r.freq * 2.3 * x + 1.7 * r.phase)) / 1.4 * r.amp
    }

    /// Aurora curtain: a wavy band, brightest along its lower edge, fading upwards.
    static func drawRibbon(_ ctx: CGContext, _ r: FocusScene.Ribbon, _ W: CGFloat, _ H: CGFloat) {
        let p = CGMutablePath()
        for i in 0...200 { let x = Double(i) / 200; let pt = CGPoint(x: CGFloat(x) * W, y: CGFloat(r.y + wave(r, x)) * H); i == 0 ? p.move(to: pt) : p.addLine(to: pt) }
        for i in stride(from: 200, through: 0, by: -1) { let x = Double(i) / 200; p.addLine(to: CGPoint(x: CGFloat(x) * W, y: CGFloat(r.y - r.h + wave(r, x) * 1.3) * H)) }
        p.closeSubpath()
        let c0 = r.colors.first ?? "#FFFFFF", c1 = r.colors.last ?? c0
        ctx.saveGState(); ctx.addPath(p); ctx.clip()
        vgrad(ctx, CGFloat(r.y - r.h - r.amp) * H, CGFloat(r.y + r.amp) * H,
              [(0, color(c1, 0)), (0.55, color(c1, r.alpha * 0.6)), (1, color(c0, r.alpha))], clip: CGRect(x: 0, y: 0, width: W, height: H))
        ctx.restoreGState()
    }

    static func drawWave(_ ctx: CGContext, _ w: FocusScene.Wave, _ W: CGFloat, _ H: CGFloat) {
        let p = CGMutablePath()
        for i in 0...320 {
            let x = Double(i) / 320
            let pt = CGPoint(x: CGFloat(x) * W, y: CGFloat(w.y + w.amp * sin(2 * .pi * w.freq * x + w.phase)) * H)
            i == 0 ? p.move(to: pt) : p.addLine(to: pt)
        }
        let a = w.alpha ?? 1
        ctx.setLineCap(.round); ctx.setLineJoin(.round)
        if w.glow ?? false {
            ctx.addPath(p); ctx.setStrokeColor(color(w.color, a * 0.15)); ctx.setLineWidth(CGFloat(w.width) * W * 6); ctx.strokePath()
            ctx.addPath(p); ctx.setStrokeColor(color(w.color, a * 0.3)); ctx.setLineWidth(CGFloat(w.width) * W * 2.5); ctx.strokePath()
        }
        ctx.addPath(p); ctx.setStrokeColor(color(w.color, a)); ctx.setLineWidth(max(1, CGFloat(w.width) * W)); ctx.strokePath()
    }

    /// Buildings left to right with random widths/heights; a share (`lit`) of their windows glow.
    static func drawCity(_ ctx: CGContext, _ c: FocusScene.City, _ W: CGFloat, _ H: CGFloat) {
        var x = 0.0, k = 0
        while x < 1 && k < 300 {
            let d = Double(k)
            let w = c.wmin + (c.wmax - c.wmin) * hash(d, c.seed + 1), h = c.hmin + (c.hmax - c.hmin) * hash(d, c.seed + 2)
            let top = c.base - h
            ctx.setFillColor(color(c.color)); ctx.fill(CGRect(x: x * W, y: top * H, width: w * W + 1, height: H - top * H))
            ctx.setFillColor(color(c.light))
            var j = 0, row = top + 0.02
            while row < min(1, c.base) - 0.015 {
                var col = x + 0.006
                while col < x + w - 0.008 {
                    if hash(d * 97 + Double(j), c.seed + 5) < c.lit {
                        ctx.fill(CGRect(x: col * W, y: row * H, width: 0.005 * W, height: 0.009 * H))
                    }
                    j += 1; col += 0.012
                }
                row += 0.022
            }
            x += w; k += 1
        }
    }

    static func drawDots(_ ctx: CGContext, _ d: FocusScene.Dots, t: Double, _ W: CGFloat, _ H: CGFloat) {
        let motion = d.motion ?? ((d.glow ?? 0) > 0 ? "float" : "still")
        for i in 0..<d.count {
            let n = Double(i)
            var fx = hash(n, d.seed + 1), fy = hash(n, d.seed + 2)
            var pulse = 1.0
            switch motion {
            case "fall":
                fy = frac(fy + t * 0.035 * (0.6 + 0.8 * hash(n, d.seed + 6)))
                fx += 0.012 * sin(t * 0.8 + n) / max(0.05, d.x1 - d.x0)
            case "rise":
                fy = frac(fy - t * 0.06 * (0.6 + 0.8 * hash(n, d.seed + 6)))
                fx += 0.03 * sin(t * 1.3 + n) / max(0.05, d.x1 - d.x0)
                pulse = 0.4 + 0.6 * fy
            case "float":
                fx += 0.012 * sin(t * 0.3 + n * 1.7) / max(0.05, d.x1 - d.x0)
                fy += 0.010 * cos(t * 0.25 + n) / max(0.05, d.y1 - d.y0)
                pulse = 0.55 + 0.45 * sin(t * 1.5 + n * 2.1)
            default: break
            }
            let p = CGPoint(x: CGFloat(d.x0 + (d.x1 - d.x0) * fx) * W, y: CGFloat(d.y0 + (d.y1 - d.y0) * fy) * H)
            let r = CGFloat(d.rmin + (d.rmax - d.rmin) * hash(n, d.seed + 3)) * W
            let a = d.alpha * (0.5 + 0.5 * hash(n, d.seed + 4)) * pulse
            if let g = d.glow, g > 0 { radial(ctx, p, r * CGFloat(g), [(0, color(d.color, a * 0.55)), (1, color(d.color, 0))]) }
            ctx.setFillColor(color(d.color, a))
            switch d.shape ?? "circle" {
            case "petal": ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r * 0.6, width: 2 * r, height: 1.2 * r))
            case "square": ctx.fill(CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
            default: ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
            }
        }
    }

    static func drawStreaks(_ ctx: CGContext, _ s: FocusScene.Streaks, t: Double, _ W: CGFloat, _ H: CGFloat) {
        let a = s.angle * .pi / 180
        ctx.setLineCap(.round); ctx.setLineWidth(max(1, CGFloat(s.width) * W))
        for i in 0..<s.count {
            let n = Double(i)
            // Falls along its own direction; wraps to the top of its band.
            let fy0 = hash(n, s.seed + 2), fy = frac(fy0 + t * 0.9 * (0.7 + 0.3 * hash(n, s.seed + 5)))
            let dy = (fy - fy0) * (s.y1 - s.y0) * Double(H)
            let y = (s.y0 + (s.y1 - s.y0) * fy) * Double(H)
            let x = (s.x0 + (s.x1 - s.x0) * hash(n, s.seed + 1)) * Double(W) + dy * cos(a) / max(0.2, sin(a))
            let l = s.len * Double(W) * (0.6 + 0.4 * hash(n, s.seed + 3))
            ctx.setStrokeColor(color(s.color, s.alpha * (0.5 + 0.5 * hash(n, s.seed + 4))))
            ctx.move(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x + cos(a) * l, y: y + sin(a) * l)); ctx.strokePath()
        }
    }

    static func radial(_ ctx: CGContext, _ c: CGPoint, _ r: CGFloat, _ stops: [(CGFloat, CGColor)]) {
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
    }

    /// Bands (colors top to bottom, repeated twice), optional craters, a soft shadow on the lower right, optional ring.
    static func drawPlanet(_ ctx: CGContext, _ p: FocusScene.Planet, _ W: CGFloat, _ H: CGFloat) {
        let c = CGPoint(x: p.x * W, y: p.y * H), r = CGFloat(p.r) * W
        let disc = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
        let ringRect = CGRect(x: c.x - r * 2.1, y: c.y - r * 0.42, width: r * 4.2, height: r * 0.84)
        if let ring = p.ring {
            ctx.setStrokeColor(color(ring, 0.85)); ctx.setLineWidth(r * 0.16); ctx.strokeEllipse(in: ringRect)
        }
        ctx.saveGState(); ctx.addEllipse(in: disc); ctx.clip()
        let bands = p.colors.count * 2
        for k in 0..<bands {
            ctx.setFillColor(color(p.colors[k % p.colors.count]))
            ctx.fill(CGRect(x: disc.minX, y: disc.minY + CGFloat(k) * disc.height / CGFloat(bands), width: disc.width, height: disc.height / CGFloat(bands) + 1))
        }
        for cr in p.craters ?? [] {
            let cc = CGPoint(x: c.x + CGFloat(cr.dx) * r, y: c.y + CGFloat(cr.dy) * r), rr = CGFloat(cr.r) * r
            ctx.setFillColor(color("#000000", 0.16)); ctx.fillEllipse(in: CGRect(x: cc.x - rr, y: cc.y - rr, width: 2 * rr, height: 2 * rr))
            ctx.setFillColor(color("#FFFFFF", 0.10)); ctx.fillEllipse(in: CGRect(x: cc.x - rr * 0.8, y: cc.y - rr * 0.95, width: rr * 1.4, height: rr * 1.2))
        }
        let shade = p.shade ?? 0.55
        radial(ctx, CGPoint(x: c.x - r * 0.45, y: c.y - r * 0.45), r * 2.0, [(0, color("#000000", 0)), (0.45, color("#000000", 0)), (1, color("#000000", shade))])
        ctx.restoreGState()
        if let ring = p.ring { // front half of the ring over the planet
            ctx.saveGState(); ctx.clip(to: CGRect(x: ringRect.minX - r, y: c.y, width: ringRect.width + 2 * r, height: r * 2))
            ctx.setStrokeColor(color(ring, 0.85)); ctx.setLineWidth(r * 0.16); ctx.strokeEllipse(in: ringRect)
            ctx.restoreGState()
        }
    }

    static func drawMeteor(_ ctx: CGContext, _ m: FocusScene.Meteor, _ W: CGFloat, _ H: CGFloat, alpha: Double = 1) {
        let head = CGPoint(x: m.x * W, y: m.y * H)
        let a = m.angle * Double.pi / 180, len = CGFloat(m.len) * W
        let tail = CGPoint(x: head.x - CGFloat(cos(a)) * len, y: head.y - CGFloat(sin(a)) * len)
        let w = CGFloat(m.width) * W
        let nx = -CGFloat(sin(a)) * w / 2, ny = CGFloat(cos(a)) * w / 2
        let p = CGMutablePath()
        p.move(to: tail); p.addLine(to: CGPoint(x: head.x + nx, y: head.y + ny)); p.addLine(to: CGPoint(x: head.x - nx, y: head.y - ny)); p.closeSubpath()
        ctx.saveGState(); ctx.addPath(p); ctx.clip()
        let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [color(m.color, 0), color(m.color, 0.9 * alpha)] as CFArray, locations: [0, 1])!
        ctx.drawLinearGradient(g, start: tail, end: head, options: [])
        ctx.restoreGState()
        radial(ctx, head, w * 3, [(0, color("#FFFFFF", 0.9 * alpha)), (1, color(m.color, 0))])
    }

    static func drawGrid(_ ctx: CGContext, _ g: FocusScene.Grid, _ W: CGFloat, _ H: CGFloat, horizontals: Bool) {
        let hy = CGFloat(g.horizon) * H
        let n = max(1, g.floor.count - 1)
        vgrad(ctx, hy, H, g.floor.enumerated().map { (CGFloat($0.offset) / CGFloat(n), color($0.element)) }, clip: CGRect(x: 0, y: hy, width: W, height: H - hy))
        ctx.setStrokeColor(color(g.color, g.alpha)); ctx.setLineWidth(max(1, W / 900))
        for i in -12...12 { // lines converging to the middle of the horizon
            ctx.move(to: CGPoint(x: W / 2 + CGFloat(i) * W * 0.02, y: hy)); ctx.addLine(to: CGPoint(x: W / 2 + CGFloat(i) * W * 0.16, y: H))
        }
        ctx.strokePath()
        vgrad(ctx, hy - H * 0.02, hy + H * 0.03, [(0, color(g.color, 0)), (0.5, color(g.color, 0.55)), (1, color(g.color, 0))],
              clip: CGRect(x: 0, y: hy - H * 0.02, width: W, height: H * 0.05))
    }

    static func drawFish(_ ctx: CGContext, _ f: FocusScene.Fish, _ W: CGFloat, _ H: CGFloat) {
        let c = CGPoint(x: f.x * W, y: f.y * H), s = CGFloat(f.s) * W, d = CGFloat(f.dir >= 0 ? 1 : -1)
        ctx.setFillColor(color(f.color))
        ctx.fillEllipse(in: CGRect(x: c.x - s, y: c.y - s * 0.45, width: 2 * s, height: s * 0.9))
        let t = CGMutablePath()
        t.move(to: CGPoint(x: c.x - d * s * 0.8, y: c.y)); t.addLine(to: CGPoint(x: c.x - d * s * 1.6, y: c.y - s * 0.5))
        t.addLine(to: CGPoint(x: c.x - d * s * 1.6, y: c.y + s * 0.5)); t.closeSubpath()
        ctx.addPath(t); ctx.fillPath()
        ctx.setFillColor(color("#FFFFFF", 0.9)); ctx.fillEllipse(in: CGRect(x: c.x + d * s * 0.5 - s * 0.14, y: c.y - s * 0.22, width: s * 0.28, height: s * 0.28))
        ctx.setFillColor(color("#10202A")); ctx.fillEllipse(in: CGRect(x: c.x + d * s * 0.5 - s * 0.07, y: c.y - s * 0.15, width: s * 0.14, height: s * 0.14))
    }

    static func drawUfo(_ ctx: CGContext, _ u: FocusScene.Ufo, _ W: CGFloat, _ H: CGFloat, beamAlpha: Double = 1) {
        let c = CGPoint(x: u.x * W, y: u.y * H), w = CGFloat(u.w) * W
        if u.beam {
            let p = CGMutablePath()
            p.move(to: CGPoint(x: c.x - w * 0.22, y: c.y)); p.addLine(to: CGPoint(x: c.x + w * 0.22, y: c.y))
            p.addLine(to: CGPoint(x: c.x + w * 0.75, y: H)); p.addLine(to: CGPoint(x: c.x - w * 0.75, y: H)); p.closeSubpath()
            ctx.saveGState(); ctx.addPath(p); ctx.clip()
            vgrad(ctx, c.y, H, [(0, color("#D8FFB0", 0.45 * beamAlpha)), (1, color("#D8FFB0", 0.04))], clip: CGRect(x: 0, y: c.y, width: W, height: H - c.y))
            ctx.restoreGState()
        }
        ctx.setFillColor(color("#BDF0FF", 0.75)); ctx.fillEllipse(in: CGRect(x: c.x - w * 0.22, y: c.y - w * 0.26, width: w * 0.44, height: w * 0.4))
        ctx.setFillColor(color(u.color)); ctx.fillEllipse(in: CGRect(x: c.x - w / 2, y: c.y - w * 0.1, width: w, height: w * 0.24))
        for k in 0..<5 {
            let x = c.x - w * 0.32 + CGFloat(k) * w * 0.16
            ctx.setFillColor(color(k % 2 == 0 ? "#FFE36E" : "#8CFF9E")); ctx.fillEllipse(in: CGRect(x: x - w * 0.025, y: c.y - w * 0.005, width: w * 0.05, height: w * 0.05))
        }
    }

    static func drawAlien(_ ctx: CGContext, _ a: FocusScene.Alien, _ W: CGFloat, _ H: CGFloat) {
        let c = CGPoint(x: a.x * W, y: a.y * H), s = CGFloat(a.s) * W
        ctx.setFillColor(color(a.color))
        ctx.fillEllipse(in: CGRect(x: c.x - s * 0.35, y: c.y, width: s * 0.7, height: s * 0.9))          // body
        ctx.fillEllipse(in: CGRect(x: c.x - s * 0.5, y: c.y - s * 0.75, width: s, height: s * 0.85))      // head
        ctx.setStrokeColor(color(a.color)); ctx.setLineWidth(max(1, s * 0.06))
        ctx.move(to: CGPoint(x: c.x - s * 0.2, y: c.y - s * 0.7)); ctx.addLine(to: CGPoint(x: c.x - s * 0.32, y: c.y - s * 1.05))
        ctx.move(to: CGPoint(x: c.x + s * 0.2, y: c.y - s * 0.7)); ctx.addLine(to: CGPoint(x: c.x + s * 0.32, y: c.y - s * 1.05))
        ctx.strokePath()
        ctx.fillEllipse(in: CGRect(x: c.x - s * 0.4, y: c.y - s * 1.14, width: s * 0.16, height: s * 0.16))
        ctx.fillEllipse(in: CGRect(x: c.x + s * 0.24, y: c.y - s * 1.14, width: s * 0.16, height: s * 0.16))
        ctx.setFillColor(color("#141A1F"))
        ctx.fillEllipse(in: CGRect(x: c.x - s * 0.32, y: c.y - s * 0.48, width: s * 0.24, height: s * 0.3))
        ctx.fillEllipse(in: CGRect(x: c.x + s * 0.08, y: c.y - s * 0.48, width: s * 0.24, height: s * 0.3))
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
