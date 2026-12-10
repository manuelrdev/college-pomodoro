// Material Design 3 tonal schemes from a seed colour. Same maths and constants as
// windows/src/theme.rs (tone = CIE L*, hue/chroma in CIE LCh(ab)).
import Foundation

public struct RGB: Equatable, Hashable {
    public var r: UInt8, g: UInt8, b: UInt8
    public init(_ r: UInt8, _ g: UInt8, _ b: UInt8) { self.r = r; self.g = g; self.b = b }
    public init?(hex: String) {
        let s = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(UInt8(v >> 16 & 0xFF), UInt8(v >> 8 & 0xFF), UInt8(v & 0xFF))
    }
    public var hex: String { String(format: "#%02X%02X%02X", r, g, b) }
}

public enum M3 {
    static func toLin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
    static func fromLin(_ c: Double) -> Double { c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055 }
    static let wx = 0.95047, wy = 1.0, wz = 1.08883
    static func f(_ t: Double) -> Double { t > 216.0 / 24389.0 ? cbrt(t) : (24389.0 / 27.0 * t + 16) / 116 }
    static func finv(_ t: Double) -> Double { let t3 = t * t * t; return t3 > 216.0 / 24389.0 ? t3 : (116 * t - 16) / (24389.0 / 27.0) }

    public static func lch(_ c: RGB) -> (l: Double, c: Double, h: Double) {
        let r = toLin(Double(c.r) / 255), g = toLin(Double(c.g) / 255), b = toLin(Double(c.b) / 255)
        let x = 0.4124564 * r + 0.3575761 * g + 0.1804375 * b
        let y = 0.2126729 * r + 0.7151522 * g + 0.0721750 * b
        let z = 0.0193339 * r + 0.1191920 * g + 0.9503041 * b
        let fx = f(x / wx), fy = f(y / wy), fz = f(z / wz)
        let a = 500 * (fx - fy), bb = 200 * (fy - fz)
        var h = atan2(bb, a) * 180 / .pi
        if h < 0 { h += 360 }
        return (116 * fy - 16, (a * a + bb * bb).squareRoot(), h)
    }

    static func lchToLin(_ l: Double, _ c: Double, _ h: Double) -> (Double, Double, Double) {
        let a = c * cos(h * .pi / 180), b = c * sin(h * .pi / 180)
        let fy = (l + 16) / 116
        let x = wx * finv(fy + a / 500), y = wy * finv(fy), z = wz * finv(fy - b / 200)
        return (3.2404542 * x - 1.5371385 * y - 0.4985314 * z,
                -0.9692660 * x + 1.8760108 * y + 0.0415560 * z,
                0.0556434 * x - 0.2040259 * y + 1.0572252 * z)
    }

    static func inGamut(_ v: (Double, Double, Double)) -> Bool {
        let e = 1e-4
        return [v.0, v.1, v.2].allSatisfy { $0 >= -e && $0 <= 1 + e }
    }

    public static func tone(hue: Double, chroma: Double, tone: Double) -> RGB {
        if tone <= 0 { return RGB(0, 0, 0) }
        if tone >= 100 { return RGB(255, 255, 255) }
        var lo = 0.0, hi = chroma
        if !inGamut(lchToLin(tone, hi, hue)) {
            for _ in 0..<24 {
                let mid = (lo + hi) / 2
                if inGamut(lchToLin(tone, mid, hue)) { lo = mid } else { hi = mid }
            }
            hi = lo
        }
        let (r, g, b) = lchToLin(tone, hi, hue)
        let q = { (c: Double) -> UInt8 in UInt8(max(0, min(255, (fromLin(min(max(c, 0), 1)) * 255).rounded()))) }
        return RGB(q(r), q(g), q(b))
    }

    public struct Palette {
        public let hue: Double, chroma: Double
        public func tone(_ t: Double) -> RGB { M3.tone(hue: hue, chroma: chroma, tone: t) }
    }

    public struct Scheme: Equatable {
        public var dark: Bool
        public var primary, onPrimary, primaryContainer, onPrimaryContainer: RGB
        public var secondaryContainer, onSecondaryContainer, tertiary: RGB
        public var background, onSurface, onSurfaceVariant, outline, outlineVariant: RGB
        public var surfaceContainerLowest, surfaceContainerLow, surfaceContainer, surfaceContainerHigh, surfaceContainerHighest: RGB
        public var error: RGB
    }

    public static func scheme(seed: RGB, dark: Bool) -> Scheme {
        let (_, c, h) = lch(seed)
        let p = Palette(hue: h, chroma: max(32, min(c, 48)))
        let s = Palette(hue: h, chroma: 16)
        let t = Palette(hue: (h + 60).truncatingRemainder(dividingBy: 360), chroma: 24)
        let n = Palette(hue: h, chroma: 5)
        let nv = Palette(hue: h, chroma: 9)
        let e = Palette(hue: 25, chroma: 60)
        if dark {
            return Scheme(dark: true, primary: p.tone(80), onPrimary: p.tone(20), primaryContainer: p.tone(30), onPrimaryContainer: p.tone(90),
                          secondaryContainer: s.tone(30), onSecondaryContainer: s.tone(90), tertiary: t.tone(80),
                          background: n.tone(6), onSurface: n.tone(90), onSurfaceVariant: nv.tone(80), outline: nv.tone(60), outlineVariant: nv.tone(30),
                          surfaceContainerLowest: n.tone(4), surfaceContainerLow: n.tone(10), surfaceContainer: n.tone(12),
                          surfaceContainerHigh: n.tone(17), surfaceContainerHighest: n.tone(22), error: e.tone(80))
        }
        return Scheme(dark: false, primary: p.tone(40), onPrimary: p.tone(100), primaryContainer: p.tone(90), onPrimaryContainer: p.tone(10),
                      secondaryContainer: s.tone(90), onSecondaryContainer: s.tone(10), tertiary: t.tone(40),
                      background: n.tone(98), onSurface: n.tone(10), onSurfaceVariant: nv.tone(30), outline: nv.tone(50), outlineVariant: nv.tone(80),
                      surfaceContainerLowest: n.tone(100), surfaceContainerLow: n.tone(96), surfaceContainer: n.tone(94),
                      surfaceContainerHigh: n.tone(92), surfaceContainerHighest: n.tone(90), error: e.tone(40))
    }

    /// Seed from RGBA pixels: chroma-weighted 10° hue buckets (same rule as the Rust app).
    public static func extractSeed(rgba: [UInt8], fallback: RGB) -> RGB {
        var score = [Double](repeating: 0, count: 36)
        var acc = [[Double]](repeating: [0, 0, 0], count: 36)
        var i = 0
        while i + 3 < rgba.count {
            defer { i += 4 * 7 }
            if rgba[i + 3] < 128 { continue }
            let c = RGB(rgba[i], rgba[i + 1], rgba[i + 2])
            let (l, ch, h) = lch(c)
            if ch < 8 || l < 15 || l > 92 { continue }
            let bin = min(Int(h / 10), 35)
            score[bin] += ch
            acc[bin][0] += Double(c.r) * ch; acc[bin][1] += Double(c.g) * ch; acc[bin][2] += Double(c.b) * ch
        }
        guard let best = score.indices.max(by: { score[$0] < score[$1] }), score[best] > 0 else { return fallback }
        let w = score[best]
        return RGB(UInt8(acc[best][0] / w), UInt8(acc[best][1] / w), UInt8(acc[best][2] / w))
    }
}
