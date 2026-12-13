// Procedural focus backgrounds (shared/scenes.json) drawn with Core Graphics —
// the same recipe as windows/src/scenes.rs.
import CoreGraphics
import Foundation
import IOSurface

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

    /// One shared sRGB colour space (creating one per draw call showed up in frame profiles).
    static let srgb = CGColorSpace(name: CGColorSpace.sRGB)!

    /// Every colour the scene file uses, parsed once. Read-only after start-up, so the parallel strip
    /// renderers can look colours up without a lock (no string parsing inside the 60 fps loop).
    private static let rgbTable: [String: (CGFloat, CGFloat, CGFloat)] = {
        var t: [String: (CGFloat, CGFloat, CGFloat)] = [:]
        let src = SharedData.scenes
        var i = src.startIndex
        while let r = src[i...].firstIndex(of: "#") {
            let end = src.index(r, offsetBy: 7, limitedBy: src.endIndex) ?? src.endIndex
            let hex = String(src[r..<end])
            if t[hex] == nil, let c = RGB(hex: hex) { t[hex] = (CGFloat(c.r) / 255, CGFloat(c.g) / 255, CGFloat(c.b) / 255) }
            i = src.index(after: r)
        }
        // Colours written in the drawing code itself.
        for hex in ["#000000", "#10202A", "#141A1F", "#74D0F5", "#BDF0FF", "#C8F06A", "#D2EAF4", "#D7F3FF", "#D8FFB0", "#F4FFB8", "#FFB040", "#FFFFFF"]
        where t[hex] == nil {
            if let c = RGB(hex: hex) { t[hex] = (CGFloat(c.r) / 255, CGFloat(c.g) / 255, CGFloat(c.b) / 255) }
        }
        return t
    }()

    static func color(_ hex: String, _ a: Double = 1) -> CGColor {
        let alpha = CGFloat(max(0, min(1, a)))
        if let c = rgbTable[hex] { return CGColor(srgbRed: c.0, green: c.1, blue: c.2, alpha: alpha) }
        let c = RGB(hex: hex) ?? RGB(128, 128, 128)
        return CGColor(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: alpha)
    }

    static func vgrad(_ ctx: CGContext, _ y0: CGFloat, _ y1: CGFloat, _ stops: [(CGFloat, CGColor)], clip: CGRect) {
        let g = CGGradient(colorsSpace: srgb, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
        ctx.saveGState(); ctx.clip(to: clip)
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    // MARK: - Rendering

    /// Animation state shared by both apps.
    /// - `t`: seconds, always advancing while animating: the phase of every sway, bob, twinkle and flicker.
    /// - `tp`: travel time, advancing at the eased intensity: rain, snow, fish, the train and meteors slow
    ///   to a stop instead of jumping.
    /// - `k`: eased intensity 0…1. Every sway/bob/flicker amplitude is multiplied by it, so on pause
    ///   everything glides back to its calm rest pose (the picture at `k = 0`).
    public struct Anim: Equatable {
        public var t, tp, k: Double
        public init(t: Double = 0, tp: Double = 0, k: Double = 0) { self.t = t; self.tp = tp; self.k = k }
        public static let rest = Anim()
        /// Advance one frame of `dt` seconds; `k` eases toward 1 while the timer runs, 0 otherwise.
        public mutating func step(dt: Double, running: Bool) {
            let dt = min(max(dt, 0), 0.1)
            k += ((running ? 1 : 0) - k) * (1 - exp(-2.4 * dt))
            if !running && k < 0.001 { k = 0 }
            if running && k > 0.999 { k = 1 }
            t += dt; tp += dt * k
        }
    }

    /// The size a scene is drawn at for a `width`×`height` view: pixel-art scenes are drawn with one pixel
    /// per block (block = max(2, round(pixel × width / 1600))) and must be shown scaled up without smoothing.
    public static func drawSize(_ s: FocusScene?, width: Int, height: Int) -> (Int, Int) {
        guard let px = s?.pixel, px > 1 else { return (width, height) }
        let block = max(2, Int((Double(px) * Double(width) / 1600).rounded()))
        return (max(1, width / block), max(1, height / block))
    }

    /// Whole scene at rest, scaled to `width`×`height` (thumbnails and previews; pixel art upscaled without smoothing).
    public static func render(_ s: FocusScene, width: Int, height: Int) -> CGImage? {
        let (w, h) = drawSize(s, width: width, height: height)
        guard let img = paint(width: w, height: h, { ctx, W, H in drawBack(ctx, s, W, H); drawFront(ctx, s, .rest, W, H) }) else { return nil }
        if w == width && h == height { return img }
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.interpolationQuality = .none
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: width, height: height))
        return ctx.makeImage()
    }

    /// The part that never moves (sky, nebulae, stars, sun, the retro floor): drawn once per window size.
    /// Comes back at `drawSize` (small for pixel art).
    public static func renderBack(_ s: FocusScene, width: Int, height: Int) -> CGImage? {
        let (w, h) = drawSize(s, width: width, height: height)
        return paint(width: w, height: h) { ctx, W, H in drawBack(ctx, s, W, H) }
    }

    /// Everything in front of the back layer at animation state `a`, transparent where the back shows:
    /// redrawn every frame while animating. Comes back at `drawSize` (small for pixel art).
    public static func renderFront(_ s: FocusScene, _ a: Anim, width: Int, height: Int) -> CGImage? {
        let (w, h) = drawSize(s, width: width, height: height)
        return paint(width: w, height: h) { ctx, W, H in drawFront(ctx, s, a, W, H) }
    }

    /// Floating light motes for photo backgrounds (no scene data), fading in with `a.k`.
    public static func renderMotes(_ a: Anim, width: Int, height: Int) -> CGImage? {
        paint(width: width, height: height) { ctx, W, H in drawMotes(ctx, a, W, H) }
    }

    /// A BGRA surface the compositor can show directly (no copy per frame), tagged sRGB.
    public static func makeSurface(width: Int, height: Int) -> IOSurfaceRef? {
        let props: [CFString: Any] = [kIOSurfaceWidth: width, kIOSurfaceHeight: height, kIOSurfaceBytesPerElement: 4,
                                      kIOSurfacePixelFormat: 0x4247_5241 /* 'BGRA' */]
        guard let surf = IOSurfaceCreate(props as CFDictionary) else { return nil }
        if let pl = srgb.copyPropertyList() {
            IOSurfaceSetValue(surf, kIOSurfaceColorSpace, pl)
        }
        return surf
    }

    /// The front layer at `a` drawn straight into `surf` (sized with `drawSize`); motes when `s` is nil.
    /// `strips`: how many strips to split the frame into (0 = twice the core count). Every strip walks
    /// the whole scene clipped to itself, so more strips finish sooner but cost more CPU in total.
    public static func renderFront(_ s: FocusScene?, _ a: Anim, into surf: IOSurfaceRef, strips stripCount: Int = 0) {
        IOSurfaceLock(surf, [], nil)
        defer { IOSurfaceUnlock(surf, [], nil) }
        let w = IOSurfaceGetWidth(surf), h = IOSurfaceGetHeight(surf), bpr = IOSurfaceGetBytesPerRow(surf)
        let base = IOSurfaceGetBaseAddress(surf)
        strips(base, width: w, height: h, bytesPerRow: bpr, count: stripCount,
               info: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue) { ctx, W, H in
            if let s { drawFront(ctx, s, a, W, H) } else { drawMotes(ctx, a, W, H) }
        }
    }

    /// Clears `base` and draws `body` into it in horizontal strips, in parallel on all cores (each strip
    /// clips to itself, so the work divides). Top-left origin.
    /// Strip counts the frame loop chooses between: (fewest, most).
    public static var stripRange: (Int, Int) {
        let n = ProcessInfo.processInfo.activeProcessorCount
        return (max(2, n / 2), n * 2)
    }

    static func strips(_ base: UnsafeMutableRawPointer, width: Int, height: Int, bytesPerRow bpr: Int, count: Int = 0, info: UInt32,
                       _ body: (CGContext, CGFloat, CGFloat) -> Void) {
        let space = srgb
        let want = count > 0 ? count : ProcessInfo.processInfo.activeProcessorCount * 2
        let bands = height < 128 ? 1 : min(max(1, height / 48), want)
        let bandH = (height + bands - 1) / bands
        DispatchQueue.concurrentPerform(iterations: bands) { b in
            let y0 = b * bandH, h = min(bandH, height - y0)
            guard h > 0 else { return }
            (base + y0 * bpr).initializeMemory(as: UInt8.self, repeating: 0, count: h * bpr)
            guard let ctx = CGContext(data: base + y0 * bpr, width: width, height: h, bitsPerComponent: 8, bytesPerRow: bpr,
                                      space: space, bitmapInfo: info) else { return }
            ctx.translateBy(x: 0, y: CGFloat(h)); ctx.scaleBy(x: 1, y: -1)
            ctx.translateBy(x: 0, y: -CGFloat(y0))
            ctx.clip(to: CGRect(x: 0, y: CGFloat(y0), width: CGFloat(width), height: CGFloat(h)))
            ctx.setShouldAntialias(true)
            body(ctx, CGFloat(width), CGFloat(height))
        }
    }

    /// Draws into a premultiplied RGBA image with a top-left origin, split into horizontal strips that are
    /// drawn in parallel on all cores (each strip clips to itself, so the work divides).
    static func paint(width: Int, height: Int, _ body: (CGContext, CGFloat, CGFloat) -> Void) -> CGImage? {
        guard width > 0, height > 0 else { return nil }
        let bpr = width * 4, size = bpr * height
        let data = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 64)
        let space = srgb
        let info = CGImageAlphaInfo.premultipliedLast.rawValue
        strips(data, width: width, height: height, bytesPerRow: bpr, info: info, body)
        guard let provider = CGDataProvider(dataInfo: nil, data: data, size: size, releaseData: { _, p, _ in p.deallocate() }) else {
            data.deallocate(); return nil
        }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: bpr, space: space,
                       bitmapInfo: CGBitmapInfo(rawValue: info), provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    /// Back layer: sky, nebulae, stars, sun, retro floor.
    static func drawBack(_ ctx: CGContext, _ s: FocusScene, _ W: CGFloat, _ H: CGFloat) {
        let full = CGRect(x: 0, y: 0, width: W, height: H)
        let n = max(1, s.sky.count - 1)
        vgrad(ctx, 0, H, s.sky.enumerated().map { (CGFloat($0.offset) / CGFloat(n), color($0.element)) }, clip: full)
        for nb in s.nebulae ?? [] {
            radial(ctx, CGPoint(x: nb.x * W, y: nb.y * H), CGFloat(nb.r) * W, [(0, color(nb.color, nb.alpha)), (1, color(nb.color, 0))])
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
            radial(ctx, c, r * 6, [(0, color(sun.color, sun.glow)), (1, color(sun.color, 0))])
            drawSunDisc(ctx, s, sun, scroll: 0, W, H)
        }
        if let g = s.grid { drawGrid(ctx, g, W, H, horizontals: false) }
        if let g = s.flat_grid {
            ctx.setStrokeColor(color(g.color, g.alpha)); ctx.setLineWidth(max(1, W / 1200))
            let step = CGFloat(g.step) * W
            var x: CGFloat = 0; while x <= W { ctx.move(to: CGPoint(x: x, y: 0)); ctx.addLine(to: CGPoint(x: x, y: H)); x += step }
            var y: CGFloat = 0; while y <= H { ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: W, y: y)); y += step }
            ctx.strokePath()
        }
    }

    /// Sun / moon disc; retro suns get stripes that scroll down by `scroll` (0…1 of a stripe step).
    static func drawSunDisc(_ ctx: CGContext, _ s: FocusScene, _ sun: FocusScene.Sun, scroll: Double, _ W: CGFloat, _ H: CGFloat) {
        let c = CGPoint(x: sun.x * W, y: sun.y * H), r = CGFloat(sun.r) * W
        let disc = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
        ctx.setFillColor(color(sun.color)); ctx.fillEllipse(in: disc)
        if let n = sun.stripes, n > 0, let sc = sun.stripe_color {
            ctx.saveGState(); ctx.addEllipse(in: disc); ctx.clip()
            ctx.setFillColor(color(sc))
            for k in 0...n {
                let t = (CGFloat(k) + CGFloat(scroll)) / CGFloat(n)
                guard t <= 1 else { continue }
                let yy = c.y + r * (0.1 + 0.85 * t), hh = r * 0.04 * (1 + 2 * t)
                ctx.fill(CGRect(x: c.x - r, y: yy, width: 2 * r, height: hh))
            }
            ctx.restoreGState()
        }
    }

    static func frac(_ v: Double) -> Double { v - floor(v) }

    /// Front layer at animation state `a` (same maths as windows/src/scenes.rs).
    static func drawFront(_ ctx: CGContext, _ s: FocusScene, _ a: Anim, _ W: CGFloat, _ H: CGFloat) {
        let t = a.t, tp = a.tp, k = a.k
        // Aurora curtains undulate, kept to the sky above the mountains.
        if let rs = s.ribbons, !rs.isEmpty {
            ctx.saveGState()
            if !s.ridges.isEmpty {
                let clip = CGMutablePath(); clip.move(to: .zero)
                for i in 0...120 { let x = Double(i) / 120; clip.addLine(to: CGPoint(x: CGFloat(x) * W, y: CGFloat(s.ridges.map { ridgeY($0, x) }.min()!) * H)) }
                clip.addLine(to: CGPoint(x: W, y: 0)); clip.closeSubpath()
                ctx.addPath(clip); ctx.clip()
            }
            for (i, r) in rs.enumerated() {
                let d = Double(i)
                drawRibbon(ctx, FocusScene.Ribbon(y: r.y + 0.01 * k * sin(t * 0.3 + d), h: r.h, amp: r.amp, freq: r.freq,
                                                  phase: r.phase + tp * (0.45 + d * 0.2),
                                                  alpha: r.alpha * (1 + 0.15 * k * sin(t * 0.8 + r.phase)), colors: r.colors), W, H)
            }
            ctx.restoreGState()
        }
        if k > 0.001 {
            // Nebulae drift and breathe.
            for (i, nb) in (s.nebulae ?? []).enumerated() {
                let d = Double(i)
                let c = CGPoint(x: CGFloat(nb.x + 0.025 * k * sin(t * 0.25 + d * 2.1)) * W, y: CGFloat(nb.y + 0.015 * k * cos(t * 0.21 + d * 1.3)) * H)
                let r = CGFloat(nb.r * (1 + 0.07 * sin(t * 0.4 + d))) * W
                radial(ctx, c, r, [(0, color(nb.color, nb.alpha * 0.3 * k * (0.5 + 0.5 * sin(t * 0.5 + d * 1.7)))), (1, color(nb.color, 0))])
            }
            // Twinkling stars and an occasional shooting star.
            if s.stars {
                let band = CGFloat(s.star_band ?? 0.55)
                for i in 0..<min(80, s.star_count ?? 140) {
                    let d = Double(i)
                    let tw = 0.45 + 0.55 * sin(t * (1.2 + hash(d, 2.7) * 2.6) + d)
                    guard tw > 0.6 else { continue }
                    let x = CGFloat(hash(d, 1)) * W, y = CGFloat(hash(d, 2)) * H * band
                    let r = max(0.6, CGFloat(1.0 + hash(d, 3) * 1.2) * (W / 1600))
                    radial(ctx, CGPoint(x: x, y: y), r * 4, [(0, color("#FFFFFF", (tw - 0.6) * 1.8 * k)), (1, color("#FFFFFF", 0))])
                }
                let n = floor(tp / 7), local = tp - n * 7
                if tp > 0, local < 1.1, (s.meteors ?? []).isEmpty {
                    let p = local / 1.1
                    let hx = 0.15 + 0.7 * hash(n, 41), hy = 0.08 + 0.3 * hash(n, 42)
                    let head = CGPoint(x: CGFloat(hx + 0.18 * p) * W, y: CGFloat(hy + 0.10 * p) * H)
                    let tail = CGPoint(x: head.x - 0.09 * W, y: head.y - 0.05 * H)
                    let g = CGGradient(colorsSpace: srgb, colors: [color("#FFFFFF", 0), color("#FFFFFF", 0.8 * sin(p * .pi) * k)] as CFArray, locations: [0, 1])!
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
                let b = sin(t * 1.1)
                radial(ctx, c, r * 4 * CGFloat(1 + 0.08 * k * b), [(0, color(sun.color, sun.glow * 0.25 * k * (0.5 + 0.5 * b))), (1, color(sun.color, 0))])
            }
        }
        // Retro sun: stripes scroll down.
        if let sun = s.sun, (sun.stripes ?? 0) > 0, tp > 0 {
            ctx.saveGState()
            if let g = s.grid { ctx.clip(to: CGRect(x: 0, y: 0, width: W, height: CGFloat(g.horizon) * H)) }
            drawSunDisc(ctx, s, sun, scroll: frac(tp * 0.45), W, H)
            ctx.restoreGState()
        }
        // Planets; moons drift on their orbits and rings tilt a little.
        for (i, p) in (s.planets ?? []).enumerated() {
            let d = Double(i)
            let q = i == 0 ? p : FocusScene.Planet(x: p.x + 0.012 * k * sin(t * 0.3 + d), y: p.y + 0.008 * k * cos(t * 0.3 + d),
                                                   r: p.r, colors: p.colors, ring: p.ring, shade: p.shade, craters: p.craters)
            drawPlanet(ctx, q, tilt: 0.03 * k * sin(t * 0.5 + d), W, H)
        }
        // Shooting stars stream along their paths.
        for (i, m) in (s.meteors ?? []).enumerated() {
            let ang = m.angle * .pi / 180, d = Double(i)
            let p = frac(hash(d, 61) + tp * 0.22 * (0.7 + 0.6 * hash(d, 62)))
            let fade = sin(p * .pi)
            let travel = (p - 0.5) * 0.5
            drawMeteor(ctx, FocusScene.Meteor(x: m.x + cos(ang) * travel, y: m.y + sin(ang) * travel * Double(W / H), len: m.len * (0.4 + 0.6 * fade),
                                              angle: m.angle, width: m.width, color: m.color), W, H, alpha: fade)
        }
        // Light rays sway and pulse.
        for (i, ray) in (s.rays ?? []).enumerated() {
            let d = Double(i)
            let sx = ray.x + 0.028 * k * sin(t * 0.55 + d * 1.9)
            let x0 = CGFloat(sx - ray.w / 2) * W, x1 = CGFloat(sx + ray.w / 2) * W
            let p = CGMutablePath()
            p.move(to: CGPoint(x: x0, y: 0)); p.addLine(to: CGPoint(x: x1, y: 0))
            p.addLine(to: CGPoint(x: x1 + CGFloat(ray.w) * W, y: H)); p.addLine(to: CGPoint(x: x0 - CGFloat(ray.w) * W * 0.4, y: H)); p.closeSubpath()
            ctx.saveGState(); ctx.addPath(p); ctx.clip()
            vgrad(ctx, 0, H, [(0, color("#FFFFFF", ray.alpha * (1 + 0.3 * k * sin(t * 0.7 + d)))), (1, color("#FFFFFF", 0))], clip: CGRect(x: 0, y: 0, width: W, height: H))
            ctx.restoreGState()
        }
        // Retro floor lines scroll towards you.
        if let g = s.grid {
            let hy = CGFloat(g.horizon) * H, scroll = CGFloat(frac(tp * 0.65))
            ctx.setStrokeColor(color(g.color, g.alpha)); ctx.setLineWidth(max(1, W / 900))
            for j in 0..<14 {
                let y = hy + pow((CGFloat(j) + scroll) / 14, 2.2) * (H - hy)
                ctx.move(to: CGPoint(x: 0, y: y)); ctx.addLine(to: CGPoint(x: W, y: y))
            }
            ctx.strokePath()
        }
        drawLayer(ctx, s, back: true, a, W, H)
        // Mist, ridges (pines sway), water.
        let waterY = s.water?.y ?? 2
        var waterDrawn = false
        let firstBase = s.ridges.first?.base ?? 1
        for (mi, m) in s.mist.enumerated() where m.y < firstBase { drawMist(ctx, m, mi, a, W, H) }
        for (i, ridge) in s.ridges.enumerated() {
            if !waterDrawn && ridge.base > waterY { drawWater(ctx, s, a, W, H); waterDrawn = true }
            drawRidge(ctx, ridge, a, W, H)
            let next = i + 1 < s.ridges.count ? s.ridges[i + 1].base : 9
            for (mi, m) in s.mist.enumerated() where m.y >= ridge.base && m.y < next { drawMist(ctx, m, mi, a, W, H) }
        }
        if !waterDrawn && s.water != nil { drawWater(ctx, s, a, W, H) }
        for b in s.blocks ?? [] {
            let r = CGRect(x: b.x * W, y: b.y * H, width: b.w * W, height: b.h * H)
            ctx.setFillColor(color(b.color)); ctx.fill(r)
            ctx.setFillColor(color("#000000", 0.18)); ctx.fill(CGRect(x: r.minX, y: r.maxY - r.height * 0.18, width: r.width, height: r.height * 0.18))
        }
        drawLayer(ctx, s, back: false, a, W, H)
        // Pulsing glows (campfire, lighthouse lamp, eclipse corona, beacons…).
        if k > 0.001 {
            for (i, c) in (s.circles ?? []).enumerated() where (c.glow ?? 0) > 0 && !c.moves {
                let p = CGPoint(x: c.x * W, y: c.y * H), r = CGFloat(c.r) * W * CGFloat(c.glow ?? 1)
                let al = (c.alpha ?? 1) * 0.3 * k * (0.5 + 0.5 * sin(t * 2.2 + Double(i) * 1.3))
                radial(ctx, p, r, [(0, color(c.color, al)), (1, color(c.color, 0))])
            }
        }
        // Spinning, bobbing coins.
        for (i, c) in (s.coins ?? []).enumerated() {
            let d = Double(i)
            let r = CGFloat(c.r) * W, p = CGPoint(x: c.x * W, y: CGFloat(c.y + 0.012 * k * sin(t * 3.2 + d * 1.5)) * H)
            let sq = CGFloat(1 - k * (1 - abs(cos(t * 2.5 + d))))
            ctx.setFillColor(color(c.color)); ctx.fillEllipse(in: CGRect(x: p.x - r * 0.7 * sq, y: p.y - r, width: r * 1.4 * sq, height: 2 * r))
            ctx.setFillColor(color("#FFFFFF", 0.45)); ctx.fillEllipse(in: CGRect(x: p.x - r * 0.25 * sq, y: p.y - r * 0.6, width: r * 0.3 * sq, height: r * 1.0))
        }
        // Fish swim (tails wag); bubbles rise.
        for (i, f) in (s.fish ?? []).enumerated() {
            let x = frac((f.x + 0.1) / 1.2 + tp * 0.012 * (f.dir >= 0 ? 1 : -1)) * 1.2 - 0.1
            let y = f.y + 0.008 * k * sin(t * 0.9 + f.x * 10)
            drawFish(ctx, FocusScene.Fish(x: x, y: y, s: f.s, color: f.color, dir: f.dir), wag: k * sin(t * 7 + Double(i)), W, H)
        }
        if let n = s.bubbles {
            for i in 0..<n {
                let d = Double(i)
                let r = CGFloat(0.003 + 0.007 * hash(d, 21)) * W
                let yy = frac(hash(d, 23) - tp * 0.03 * (0.6 + 0.8 * hash(d, 24)))
                let xx = hash(d, 22) + 0.006 * k * sin(t * 1.5 + d)
                let p = CGPoint(x: CGFloat(xx) * W, y: CGFloat(yy) * H)
                ctx.setFillColor(color("#FFFFFF", 0.16)); ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                ctx.setStrokeColor(color("#FFFFFF", 0.45)); ctx.setLineWidth(max(1, r * 0.18))
                ctx.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
                ctx.setFillColor(color("#FFFFFF", 0.7)); ctx.fillEllipse(in: CGRect(x: p.x - r * 0.5, y: p.y - r * 0.55, width: r * 0.4, height: r * 0.4))
            }
        }
        // Hovering UFO (pulsing beam, blinking rim lights) and hopping aliens.
        for (i, u) in (s.ufos ?? []).enumerated() {
            let d = Double(i)
            drawUfo(ctx, FocusScene.Ufo(x: u.x + 0.01 * k * sin(t * 0.5 + d), y: u.y + 0.012 * k * sin(t * 1.4 + d), w: u.w, color: u.color, beam: u.beam), W, H,
                    beamAlpha: 1 - 0.25 * k + 0.25 * k * sin(t * 2.4), blink: k > 0.01 ? Int(floor(t * 4)) % 5 : -1, k: k)
        }
        for (i, al) in (s.aliens ?? []).enumerated() {
            drawAlien(ctx, FocusScene.Alien(x: al.x, y: al.y - abs(sin(t * 2.4 + Double(i) * 2.1)) * 0.012 * k, s: al.s, color: al.color), W, H)
        }
        // Oscilloscope scan beam.
        if let sc = s.scan, k > 0.001 {
            let x = CGFloat(frac(tp * 0.12)) * W
            let g = CGGradient(colorsSpace: srgb, colors: [color(sc, 0), color(sc, 0.22 * k)] as CFArray, locations: [0, 1])!
            ctx.saveGState(); ctx.clip(to: CGRect(x: x - 0.08 * W, y: 0, width: 0.08 * W, height: H))
            ctx.drawLinearGradient(g, start: CGPoint(x: x - 0.08 * W, y: 0), end: CGPoint(x: x, y: 0), options: [])
            ctx.restoreGState()
            ctx.setFillColor(color(sc, 0.55 * k)); ctx.fill(CGRect(x: x, y: 0, width: max(1, W / 800), height: H))
        }
        for (i, w) in (s.waves ?? []).enumerated() {
            drawWave(ctx, FocusScene.Wave(y: w.y, amp: w.amp, freq: w.freq, phase: w.phase - tp * (2.4 + Double(i) * 1.1), width: w.width,
                                          color: w.color, alpha: w.alpha, glow: w.glow), W, H)
        }
        for d in s.dots ?? [] { drawDots(ctx, d, a, W, H) }
        for st in s.streaks ?? [] { drawStreaks(ctx, st, a, W, H) }
        drawMotes(ctx, a, W, H)
    }

    /// Soft light motes rising while focusing (fade in/out with `a.k`).
    static func drawMotes(_ ctx: CGContext, _ a: Anim, _ W: CGFloat, _ H: CGFloat) {
        guard a.k > 0.01 else { return }
        for i in 0..<34 {
            let d = Double(i)
            let y = frac(hash(d, 51) - a.tp * 0.012 * (0.5 + hash(d, 52))) * 0.85
            let x = hash(d, 53) + 0.02 * sin(a.t * 0.7 + d * 1.9)
            let r = CGFloat(0.0008 + 0.0016 * hash(d, 54)) * W
            let al = 0.45 * a.k * (0.45 + 0.55 * sin(a.t * 1.8 + d))
            guard al > 0 else { continue }
            radial(ctx, CGPoint(x: CGFloat(x) * W, y: CGFloat(y) * H), r * 3.2, [(0, color("#D7F3FF", al)), (1, color("#74D0F5", 0))])
        }
    }

    /// City, shapes, lines and circles behind the ridges (`back`) or in front, with their motions:
    /// train (slide), lighthouse beam (sweep), flames (flicker), jellyfish (bob), bamboo and coral (sway),
    /// light pulses running along circuit traces (flow), flickering city windows.
    static func drawLayer(_ ctx: CGContext, _ s: FocusScene, back: Bool, _ a: Anim, _ W: CGFloat, _ H: CGFloat) {
        let t = a.t, tp = a.tp, k = a.k
        func slideDx(_ v: Double) -> Double { frac(0.5 + tp * v) * 1.6 - 0.8 }
        for c in s.city ?? [] where (c.back ?? false) == back { drawCity(ctx, c, a, W, H) }
        for (i, sh) in (s.shapes ?? []).enumerated() where (sh.back ?? false) == back && sh.points.count > 2 {
            let d = Double(i)
            var pts = sh.points.map { CGPoint(x: $0[0], y: $0[1]) }
            if let v = sh.slide { let dx = slideDx(v); pts = pts.map { CGPoint(x: $0.x + dx, y: $0.y) } }
            if let b = sh.bob {
                let ph = sh.bob_phase ?? sh.points[0][0] * 10
                let dy = b * k * sin(t * 0.8 + ph)
                // the bell pulses: a little narrower and wider around its centre
                let cx = pts.map(\.x).reduce(0, +) / Double(pts.count), sx = 1 + 0.06 * k * sin(t * 2 + ph)
                pts = pts.map { CGPoint(x: cx + ($0.x - cx) * sx, y: $0.y + dy) }
            }
            if let sw = sh.sweep {
                let o = pts[0], ang = sw * k * sin(t * 0.55)
                pts = pts.map { p in
                    let dx = (p.x - o.x) * Double(W), dy = (p.y - o.y) * Double(H)
                    return CGPoint(x: o.x + (dx * cos(ang) - dy * sin(ang)) / Double(W), y: o.y + (dx * sin(ang) + dy * cos(ang)) / Double(H))
                }
            }
            if sh.flicker ?? false {
                let base = pts.map(\.y).max()!
                let st = 1 + k * (0.12 * sin(t * 6.5 + d) + 0.06 * cos(t * 5.2 + d * 2))
                let sway = 0.03 * k * sin(t * 6.5 + d * 1.7)
                pts = pts.map { CGPoint(x: $0.x + sway * (base - $0.y), y: base - (base - $0.y) * st) }
            }
            let p = CGMutablePath()
            p.move(to: CGPoint(x: pts[0].x * W, y: pts[0].y * H))
            for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.x * W, y: q.y * H)) }
            p.closeSubpath()
            ctx.addPath(p); ctx.setFillColor(color(sh.color, sh.alpha ?? 1)); ctx.fillPath()
        }
        for (i, l) in (s.lines ?? []).enumerated() where (l.back ?? false) == back && l.points.count > 1 {
            let d = Double(i)
            var pts = l.points.map { CGPoint(x: $0[0], y: $0[1]) }
            if let sw = l.sway {
                let off = sw * k * sin(t * (0.8 + Double(i % 3) * 0.25) + d * 1.4)
                let bottom = pts.map(\.y).max()!, top = pts.map(\.y).min()!, span = max(0.001, bottom - top)
                pts = pts.map { CGPoint(x: $0.x + off * (bottom - $0.y) / span, y: $0.y) }
            }
            if let b = l.bob {
                let dy = b * k * sin(t * 0.8 + (l.bob_phase ?? l.points[0][0] * 10))
                pts = pts.enumerated().map { (j, p) in CGPoint(x: p.x + (j > 0 ? 0.004 * k * sin(t * 2.2 + Double(j) * 1.3 + d) : 0), y: p.y + dy) }
            }
            ctx.setStrokeColor(color(l.color, l.alpha ?? 1)); ctx.setLineWidth(max(1, CGFloat(l.width) * W)); ctx.setLineCap(.round); ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: pts[0].x * W, y: pts[0].y * H))
            for q in pts.dropFirst() { ctx.addLine(to: CGPoint(x: q.x * W, y: q.y * H)) }
            ctx.strokePath()
            if l.flow ?? false, k > 0.01 {
                // a glowing pulse travels the trace (by length)
                let segs = zip(l.points, l.points.dropFirst()).map { (p, q) in hypot((q[0] - p[0]) * Double(W), (q[1] - p[1]) * Double(H)) }
                let total = segs.reduce(0, +)
                guard total > 0 else { continue }
                var dist = frac(tp * 0.25 + hash(d, 71)) * total
                for (j, len) in segs.enumerated() {
                    if dist <= len {
                        let p0 = l.points[j], p1 = l.points[j + 1], f = len > 0 ? dist / len : 0
                        let p = CGPoint(x: (p0[0] + (p1[0] - p0[0]) * f) * W, y: (p0[1] + (p1[1] - p0[1]) * f) * H)
                        radial(ctx, p, 0.012 * W, [(0, color("#F4FFB8", 0.9 * k)), (0.4, color("#C8F06A", 0.45 * k)), (1, color("#FFB040", 0))])
                        break
                    }
                    dist -= len
                }
            }
        }
        for c in s.circles ?? [] where (c.back ?? false) == back {
            var x = c.x, y = c.y
            if let v = c.slide { x += slideDx(v) }
            if let b = c.bob { y += b * k * sin(t * 0.8 + (c.bob_phase ?? c.x * 10)) }
            let p = CGPoint(x: x * W, y: y * H), r = CGFloat(c.r) * W, al = c.alpha ?? 1
            if let g = c.glow, g > 0 { radial(ctx, p, r * CGFloat(g), [(0, color(c.color, al * 0.5)), (1, color(c.color, 0))]) }
            let rect = CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r)
            if c.fill ?? true { ctx.setFillColor(color(c.color, al)); ctx.fillEllipse(in: rect) }
            if let st = c.stroke, st > 0 { ctx.setStrokeColor(color(c.color, al)); ctx.setLineWidth(max(1, CGFloat(st) * W)); ctx.strokeEllipse(in: rect) }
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
        let al = w.alpha ?? 1
        ctx.setLineCap(.round); ctx.setLineJoin(.round)
        if w.glow ?? false {
            ctx.addPath(p); ctx.setStrokeColor(color(w.color, al * 0.15)); ctx.setLineWidth(CGFloat(w.width) * W * 6); ctx.strokePath()
            ctx.addPath(p); ctx.setStrokeColor(color(w.color, al * 0.3)); ctx.setLineWidth(CGFloat(w.width) * W * 2.5); ctx.strokePath()
        }
        ctx.addPath(p); ctx.setStrokeColor(color(w.color, al)); ctx.setLineWidth(max(1, CGFloat(w.width) * W)); ctx.strokePath()
    }

    /// Buildings left to right with random widths/heights; a share (`lit`) of their windows glow, and a few flicker.
    static func drawCity(_ ctx: CGContext, _ c: FocusScene.City, _ a: Anim, _ W: CGFloat, _ H: CGFloat) {
        var x = 0.0, n = 0
        let lit = color(c.light)
        while x < 1 && n < 300 {
            let d = Double(n)
            let w = c.wmin + (c.wmax - c.wmin) * hash(d, c.seed + 1), h = c.hmin + (c.hmax - c.hmin) * hash(d, c.seed + 2)
            let top = c.base - h
            ctx.setFillColor(color(c.color)); ctx.fill(CGRect(x: x * W, y: top * H, width: w * W + 1, height: H - top * H))
            var j = 0, row = top + 0.02
            while row < min(1, c.base) - 0.015 {
                var col = x + 0.006
                while col < x + w - 0.008 {
                    let id = d * 97 + Double(j)
                    if hash(id, c.seed + 5) < c.lit {
                        var al = 1.0
                        if a.k > 0.001, hash(id, c.seed + 8) < 0.12 {
                            al = 1 - a.k * 0.75 * max(0, sin(a.t * (0.4 + hash(id, c.seed + 9) * 1.2) + hash(id, c.seed + 10) * 20))
                        }
                        ctx.setFillColor(al >= 1 ? lit : color(c.light, al))
                        ctx.fill(CGRect(x: col * W, y: row * H, width: 0.005 * W, height: 0.009 * H))
                    }
                    j += 1; col += 0.012
                }
                row += 0.022
            }
            x += w; n += 1
        }
    }

    static func drawDots(_ ctx: CGContext, _ d: FocusScene.Dots, _ a: Anim, _ W: CGFloat, _ H: CGFloat) {
        let t = a.t, tp = a.tp, k = a.k
        let motion = d.motion ?? ((d.glow ?? 0) > 0 ? "float" : "still")
        let sx = max(0.05, d.x1 - d.x0), sy = max(0.05, d.y1 - d.y0)
        for i in 0..<d.count {
            let n = Double(i)
            var fx = hash(n, d.seed + 1), fy = hash(n, d.seed + 2)
            var pulse = 1.0, spin = 0.0
            switch motion {
            case "fall":
                fy = frac(fy + tp * 0.035 * (0.6 + 0.8 * hash(n, d.seed + 6)))
                fx += 0.012 * k * sin(t * 0.8 + n) / sx
                spin = n + tp * (1 + 2 * hash(n, d.seed + 7))
            case "rise":
                fy = frac(fy - tp * 0.05 * (0.6 + 0.8 * hash(n, d.seed + 6)))
                fx += 0.02 * k * sin(t * 1.3 + n) / sx
                pulse = 0.35 + 0.65 * fy
            case "wander":
                fx += 0.03 * k * sin(t * (0.3 + 0.3 * hash(n, d.seed + 7)) + n * 1.7) / sx
                fy += 0.025 * k * cos(t * (0.25 + 0.3 * hash(n, d.seed + 8)) + n) / sy
                let s = sin(t * (0.9 + hash(n, d.seed + 9)) + n * 2.1)
                pulse = 1 - k + k * (0.1 + 0.9 * s * s)
            case "float":
                fx += 0.012 * k * sin(t * 0.3 + n * 1.7) / sx
                fy += 0.010 * k * cos(t * 0.25 + n) / sy
                pulse = 1 - k * 0.45 * (0.5 - 0.5 * sin(t * 1.5 + n * 2.1))
            default: break
            }
            let p = CGPoint(x: CGFloat(d.x0 + (d.x1 - d.x0) * fx) * W, y: CGFloat(d.y0 + (d.y1 - d.y0) * fy) * H)
            let r = CGFloat(d.rmin + (d.rmax - d.rmin) * hash(n, d.seed + 3)) * W
            let al = d.alpha * (0.5 + 0.5 * hash(n, d.seed + 4)) * pulse
            if let g = d.glow, g > 0 { radial(ctx, p, r * CGFloat(g), [(0, color(d.color, al * 0.55)), (1, color(d.color, 0))]) }
            ctx.setFillColor(color(d.color, al))
            switch d.shape ?? "circle" {
            case "petal":
                // tumbling petal: turns and flips as it falls
                ctx.saveGState()
                ctx.translateBy(x: p.x, y: p.y); ctx.rotate(by: CGFloat(spin))
                let flip = CGFloat(0.35 + 0.65 * abs(cos(spin * 0.7)))
                ctx.fillEllipse(in: CGRect(x: -r, y: -r * 0.6 * flip, width: 2 * r, height: 1.2 * r * flip))
                ctx.restoreGState()
            case "square": ctx.fill(CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
            default: ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: 2 * r, height: 2 * r))
            }
        }
    }

    static func drawStreaks(_ ctx: CGContext, _ s: FocusScene.Streaks, _ a: Anim, _ W: CGFloat, _ H: CGFloat) {
        let ang = s.angle * .pi / 180
        ctx.setLineCap(.round); ctx.setLineWidth(max(1, CGFloat(s.width) * W))
        for i in 0..<s.count {
            let n = Double(i)
            // Falls along its own direction; wraps to the top of its band.
            let fy0 = hash(n, s.seed + 2), fy = frac(fy0 + a.tp * 0.9 * (0.7 + 0.3 * hash(n, s.seed + 5)))
            let dy = (fy - fy0) * (s.y1 - s.y0) * Double(H)
            let y = (s.y0 + (s.y1 - s.y0) * fy) * Double(H)
            let x = (s.x0 + (s.x1 - s.x0) * hash(n, s.seed + 1)) * Double(W) + dy * cos(ang) / max(0.2, sin(ang))
            let l = s.len * Double(W) * (0.6 + 0.4 * hash(n, s.seed + 3))
            ctx.setStrokeColor(color(s.color, s.alpha * (0.5 + 0.5 * hash(n, s.seed + 4))))
            ctx.move(to: CGPoint(x: x, y: y)); ctx.addLine(to: CGPoint(x: x + cos(ang) * l, y: y + sin(ang) * l)); ctx.strokePath()
        }
    }

    static func radial(_ ctx: CGContext, _ c: CGPoint, _ r: CGFloat, _ stops: [(CGFloat, CGColor)]) {
        let g = CGGradient(colorsSpace: srgb, colors: stops.map(\.1) as CFArray, locations: stops.map(\.0))!
        ctx.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: r, options: [])
    }

    /// Bands (colors top to bottom, repeated twice), optional craters, a soft shadow on the lower right, optional ring.
    static func drawPlanet(_ ctx: CGContext, _ p: FocusScene.Planet, tilt: Double = 0, _ W: CGFloat, _ H: CGFloat) {
        let c = CGPoint(x: p.x * W, y: p.y * H), r = CGFloat(p.r) * W
        let disc = CGRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r)
        let ringRect = CGRect(x: -r * 2.1, y: -r * 0.42, width: r * 4.2, height: r * 0.84)
        func ring(_ col: String) {
            ctx.saveGState(); ctx.translateBy(x: c.x, y: c.y); ctx.rotate(by: CGFloat(tilt))
            ctx.setStrokeColor(color(col, 0.85)); ctx.setLineWidth(r * 0.16); ctx.strokeEllipse(in: ringRect)
            ctx.restoreGState()
        }
        if let rc = p.ring { ring(rc) }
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
        if let rc = p.ring { // front half of the ring over the planet
            ctx.saveGState(); ctx.clip(to: CGRect(x: c.x - r * 3.2, y: c.y, width: r * 6.4, height: r * 2))
            ring(rc)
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
        let g = CGGradient(colorsSpace: srgb, colors: [color(m.color, 0), color(m.color, 0.9 * alpha)] as CFArray, locations: [0, 1])!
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

    static func drawFish(_ ctx: CGContext, _ f: FocusScene.Fish, wag: Double = 0, _ W: CGFloat, _ H: CGFloat) {
        let c = CGPoint(x: f.x * W, y: f.y * H), s = CGFloat(f.s) * W, d = CGFloat(f.dir >= 0 ? 1 : -1)
        ctx.setFillColor(color(f.color))
        ctx.fillEllipse(in: CGRect(x: c.x - s, y: c.y - s * 0.45, width: 2 * s, height: s * 0.9))
        let t = CGMutablePath(), wy = s * 0.3 * CGFloat(wag)
        t.move(to: CGPoint(x: c.x - d * s * 0.8, y: c.y)); t.addLine(to: CGPoint(x: c.x - d * s * 1.6, y: c.y - s * 0.5 + wy))
        t.addLine(to: CGPoint(x: c.x - d * s * 1.6, y: c.y + s * 0.5 + wy)); t.closeSubpath()
        ctx.addPath(t); ctx.fillPath()
        ctx.setFillColor(color("#FFFFFF", 0.9)); ctx.fillEllipse(in: CGRect(x: c.x + d * s * 0.5 - s * 0.14, y: c.y - s * 0.22, width: s * 0.28, height: s * 0.28))
        ctx.setFillColor(color("#10202A")); ctx.fillEllipse(in: CGRect(x: c.x + d * s * 0.5 - s * 0.07, y: c.y - s * 0.15, width: s * 0.14, height: s * 0.14))
    }

    static func drawUfo(_ ctx: CGContext, _ u: FocusScene.Ufo, _ W: CGFloat, _ H: CGFloat, beamAlpha: Double = 1, blink: Int = -1, k: Double = 0) {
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
        for j in 0..<5 {
            let x = c.x - w * 0.32 + CGFloat(j) * w * 0.16
            // rim lights chase round while animating
            let al = blink < 0 || j == blink ? 1 : 1 - 0.6 * k
            ctx.setFillColor(color(j % 2 == 0 ? "#FFE36E" : "#8CFF9E", al)); ctx.fillEllipse(in: CGRect(x: x - w * 0.025, y: c.y - w * 0.005, width: w * 0.05, height: w * 0.05))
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

    static func drawWater(_ ctx: CGContext, _ s: FocusScene, _ a: Anim, _ W: CGFloat, _ H: CGFloat) {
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
        // Shimmer ripples drifting across the water (still at rest).
        for i in 0..<20 {
            let d = Double(i)
            let dir = i % 2 == 0 ? 1.0 : -1.0
            let x = frac(hash(d, 7.7) + a.tp * 0.012 * (0.5 + hash(d, 34)) * dir) * 1.3 - 0.15
            let yy = w.y + (1 - w.y) * (0.05 + 0.9 * hash(d, 31))
            let len = 0.05 + 0.12 * hash(d, 33)
            let al = (0.10 + 0.12 * hash(d, 35)) * (1 + 0.35 * a.k * sin(a.t * 1.6 + d))
            let rect = CGRect(x: CGFloat(x) * W, y: CGFloat(yy) * H, width: CGFloat(len) * W, height: max(1.5, H / 500))
            let g = CGGradient(colorsSpace: srgb,
                               colors: [color("#D2EAF4", 0), color("#D2EAF4", al), color("#D2EAF4", 0)] as CFArray, locations: [0, 0.5, 1])!
            ctx.saveGState(); ctx.clip(to: rect)
            ctx.drawLinearGradient(g, start: CGPoint(x: rect.minX, y: 0), end: CGPoint(x: rect.maxX, y: 0), options: [])
            ctx.restoreGState()
        }
    }

    static func drawRidge(_ ctx: CGContext, _ r: FocusScene.Ridge, _ a: Anim, _ W: CGFloat, _ H: CGFloat) {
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
                // the base stays on the ridge; only the tip sways
                let sway = sin(a.t * 1.1 + Double(i) * 0.5) * 0.0018 * a.k
                p.addLine(to: CGPoint(x: (x + sway) * Double(W), y: (base - th) * Double(H)))
                p.addLine(to: CGPoint(x: (x + half) * Double(W), y: base * Double(H)))
                p.closeSubpath()
            }
        }
        ctx.addPath(p); ctx.setFillColor(color(r.color)); ctx.fillPath(using: .winding)
    }

    /// A soft band of mist. While animating it thickens and thins along its length and that pattern drifts
    /// to and fro, with three soft puffs travelling through it.
    static func drawMist(_ ctx: CGContext, _ m: FocusScene.Mist, _ idx: Int, _ a: Anim, _ W: CGFloat, _ H: CGFloat) {
        let y0 = CGFloat(m.y - m.h / 2) * H, y1 = CGFloat(m.y + m.h / 2) * H
        let di = Double(idx)
        func band(_ al: Double, _ rect: CGRect) {
            vgrad(ctx, y0, y1, [(0, color(m.color, 0)), (0.5, color(m.color, al)), (1, color(m.color, 0))], clip: rect)
        }
        if a.k < 0.001 {
            band(m.alpha, CGRect(x: 0, y: y0, width: W, height: y1 - y0))
            return
        }
        let drift = sin(a.t * (0.28 + di * 0.1) + di * 2.1) * 0.08 * a.k
        let slices = 96
        for j in 0..<slices {
            let xc = (Double(j) + 0.5) / Double(slices)
            let f = 1 + 0.3 * a.k * sin(2 * .pi * 1.3 * (xc - drift) + di * 2.1)
            // whole-pixel edges so neighbouring slices neither overlap nor leave a gap
            let x0 = (CGFloat(j) * W / CGFloat(slices)).rounded(), x1 = (CGFloat(j + 1) * W / CGFloat(slices)).rounded()
            band(m.alpha * f, CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0))
        }
        guard a.k > 0.02 else { return }
        for p in 0..<3 {
            let dir = (p + idx) % 2 == 0 ? 1.0 : -1.0
            let x = frac(0.2 + 0.33 * Double(p) + di * 0.17 + a.tp * 0.006 * dir) * 1.4 - 0.2
            ctx.saveGState()
            ctx.translateBy(x: CGFloat(x) * W, y: CGFloat(m.y) * H); ctx.scaleBy(x: 1, y: CGFloat(m.h / 0.5) * H / W)
            radial(ctx, .zero, 0.25 * W, [(0, color(m.color, m.alpha * 0.35 * a.k)), (1, color(m.color, 0))])
            ctx.restoreGState()
        }
    }

    /// Dominant seed colour of any image (used for custom backgrounds).
    public static func seed(of image: CGImage, fallback: RGB) -> RGB {
        let w = 96, h = 54
        var px = [UInt8](repeating: 0, count: w * h * 4)
        guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                  space: srgb, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return fallback }
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return M3.extractSeed(rgba: px, fallback: fallback)
    }
}
