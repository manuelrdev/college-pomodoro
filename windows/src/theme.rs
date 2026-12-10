//! Material Design 3 tonal schemes from a seed colour.
//! Tone = CIE L* (as in M3); hue/chroma use CIE LCh(ab). The Swift app implements
//! the same constants so both apps produce the same palette from the same seed.

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Rgb(pub u8, pub u8, pub u8);

impl Rgb {
    pub fn from_hex(s: &str) -> Option<Rgb> {
        let s = s.trim_start_matches('#');
        if s.len() != 6 {
            return None;
        }
        let v = u32::from_str_radix(s, 16).ok()?;
        Some(Rgb((v >> 16) as u8, (v >> 8) as u8, v as u8))
    }
    pub fn hex(self) -> String {
        format!("#{:02X}{:02X}{:02X}", self.0, self.1, self.2)
    }
}

fn to_lin(c: f64) -> f64 {
    if c <= 0.04045 { c / 12.92 } else { ((c + 0.055) / 1.055).powf(2.4) }
}
fn from_lin(c: f64) -> f64 {
    if c <= 0.0031308 { 12.92 * c } else { 1.055 * c.powf(1.0 / 2.4) - 0.055 }
}
const WX: f64 = 0.95047;
const WY: f64 = 1.0;
const WZ: f64 = 1.08883;
fn f(t: f64) -> f64 {
    if t > 216.0 / 24389.0 { t.cbrt() } else { (24389.0 / 27.0 * t + 16.0) / 116.0 }
}
fn finv(t: f64) -> f64 {
    let t3 = t * t * t;
    if t3 > 216.0 / 24389.0 { t3 } else { (116.0 * t - 16.0) / (24389.0 / 27.0) }
}

/// (L, C, h°)
pub fn rgb_to_lch(c: Rgb) -> (f64, f64, f64) {
    let (r, g, b) = (to_lin(c.0 as f64 / 255.0), to_lin(c.1 as f64 / 255.0), to_lin(c.2 as f64 / 255.0));
    let x = 0.4124564 * r + 0.3575761 * g + 0.1804375 * b;
    let y = 0.2126729 * r + 0.7151522 * g + 0.0721750 * b;
    let z = 0.0193339 * r + 0.1191920 * g + 0.9503041 * b;
    let (fx, fy, fz) = (f(x / WX), f(y / WY), f(z / WZ));
    let l = 116.0 * fy - 16.0;
    let a = 500.0 * (fx - fy);
    let bb = 200.0 * (fy - fz);
    let mut h = bb.atan2(a).to_degrees();
    if h < 0.0 {
        h += 360.0;
    }
    (l, (a * a + bb * bb).sqrt(), h)
}

/// Returns linear-light RGB (may be out of gamut).
fn lch_to_lin(l: f64, c: f64, h: f64) -> (f64, f64, f64) {
    let a = c * h.to_radians().cos();
    let b = c * h.to_radians().sin();
    let fy = (l + 16.0) / 116.0;
    let (x, y, z) = (WX * finv(fy + a / 500.0), WY * finv(fy), WZ * finv(fy - b / 200.0));
    (
        3.2404542 * x - 1.5371385 * y - 0.4985314 * z,
        -0.9692660 * x + 1.8760108 * y + 0.0415560 * z,
        0.0556434 * x - 0.2040259 * y + 1.0572252 * z,
    )
}

fn in_gamut(v: (f64, f64, f64)) -> bool {
    let e = 1e-4;
    [v.0, v.1, v.2].iter().all(|c| *c >= -e && *c <= 1.0 + e)
}

/// Colour with the given tone (L*), hue and the highest chroma ≤ `chroma` that fits sRGB.
pub fn tone_color(hue: f64, chroma: f64, tone: f64) -> Rgb {
    if tone <= 0.0 {
        return Rgb(0, 0, 0);
    }
    if tone >= 100.0 {
        return Rgb(255, 255, 255);
    }
    let (mut lo, mut hi) = (0.0, chroma);
    if !in_gamut(lch_to_lin(tone, hi, hue)) {
        for _ in 0..24 {
            let mid = (lo + hi) / 2.0;
            if in_gamut(lch_to_lin(tone, mid, hue)) { lo = mid } else { hi = mid }
        }
        hi = lo;
    }
    let (r, g, b) = lch_to_lin(tone, hi, hue);
    let q = |c: f64| (from_lin(c.clamp(0.0, 1.0)) * 255.0).round().clamp(0.0, 255.0) as u8;
    Rgb(q(r), q(g), q(b))
}

#[derive(Clone, Copy, Debug)]
pub struct Palette {
    pub hue: f64,
    pub chroma: f64,
}
impl Palette {
    pub fn tone(&self, t: f64) -> Rgb {
        tone_color(self.hue, self.chroma, t)
    }
}

#[derive(Clone, Debug, PartialEq)]
pub struct Scheme {
    pub dark: bool,
    pub primary: Rgb,
    pub on_primary: Rgb,
    pub primary_container: Rgb,
    pub on_primary_container: Rgb,
    pub secondary_container: Rgb,
    pub on_secondary_container: Rgb,
    pub tertiary: Rgb,
    pub background: Rgb,
    pub on_surface: Rgb,
    pub on_surface_variant: Rgb,
    pub outline: Rgb,
    pub outline_variant: Rgb,
    pub surface_container_lowest: Rgb,
    pub surface_container_low: Rgb,
    pub surface_container: Rgb,
    pub surface_container_high: Rgb,
    pub surface_container_highest: Rgb,
    pub error: Rgb,
}

pub const PRIMARY_CHROMA: f64 = 32.0;
pub const SECONDARY_CHROMA: f64 = 16.0;
pub const TERTIARY_CHROMA: f64 = 24.0;
pub const NEUTRAL_CHROMA: f64 = 5.0;
pub const NEUTRAL_VARIANT_CHROMA: f64 = 9.0;

pub fn scheme(seed: Rgb, dark: bool) -> Scheme {
    let (_, c, h) = rgb_to_lch(seed);
    let p = Palette { hue: h, chroma: PRIMARY_CHROMA.max(c.min(48.0)) };
    let s = Palette { hue: h, chroma: SECONDARY_CHROMA };
    let t = Palette { hue: (h + 60.0) % 360.0, chroma: TERTIARY_CHROMA };
    let n = Palette { hue: h, chroma: NEUTRAL_CHROMA };
    let nv = Palette { hue: h, chroma: NEUTRAL_VARIANT_CHROMA };
    let e = Palette { hue: 25.0, chroma: 60.0 };
    if dark {
        Scheme {
            dark,
            primary: p.tone(80.0),
            on_primary: p.tone(20.0),
            primary_container: p.tone(30.0),
            on_primary_container: p.tone(90.0),
            secondary_container: s.tone(30.0),
            on_secondary_container: s.tone(90.0),
            tertiary: t.tone(80.0),
            background: n.tone(6.0),
            on_surface: n.tone(90.0),
            on_surface_variant: nv.tone(80.0),
            outline: nv.tone(60.0),
            outline_variant: nv.tone(30.0),
            surface_container_lowest: n.tone(4.0),
            surface_container_low: n.tone(10.0),
            surface_container: n.tone(12.0),
            surface_container_high: n.tone(17.0),
            surface_container_highest: n.tone(22.0),
            error: e.tone(80.0),
        }
    } else {
        Scheme {
            dark,
            primary: p.tone(40.0),
            on_primary: p.tone(100.0),
            primary_container: p.tone(90.0),
            on_primary_container: p.tone(10.0),
            secondary_container: s.tone(90.0),
            on_secondary_container: s.tone(10.0),
            tertiary: t.tone(40.0),
            background: n.tone(98.0),
            on_surface: n.tone(10.0),
            on_surface_variant: nv.tone(30.0),
            outline: nv.tone(50.0),
            outline_variant: nv.tone(80.0),
            surface_container_lowest: n.tone(100.0),
            surface_container_low: n.tone(96.0),
            surface_container: n.tone(94.0),
            surface_container_high: n.tone(92.0),
            surface_container_highest: n.tone(90.0),
            error: e.tone(40.0),
        }
    }
}

/// Pick a seed from RGBA pixels: the hue bucket (36 × 10°) with the most
/// chroma-weighted mass wins; the seed is that bucket's chroma-weighted mean colour.
pub fn extract_seed(rgba: &[u8], fallback: Rgb) -> Rgb {
    let mut score = [0f64; 36];
    let mut acc = [[0f64; 3]; 36];
    for px in rgba.chunks_exact(4).step_by(7) {
        if px[3] < 128 {
            continue;
        }
        let c = Rgb(px[0], px[1], px[2]);
        let (l, ch, h) = rgb_to_lch(c);
        if ch < 8.0 || !(15.0..=92.0).contains(&l) {
            continue;
        }
        let bin = ((h / 10.0) as usize).min(35);
        score[bin] += ch;
        acc[bin][0] += c.0 as f64 * ch;
        acc[bin][1] += c.1 as f64 * ch;
        acc[bin][2] += c.2 as f64 * ch;
    }
    let (best, &w) = score.iter().enumerate().max_by(|a, b| a.1.total_cmp(b.1)).unwrap();
    if w <= 0.0 {
        return fallback;
    }
    Rgb((acc[best][0] / w) as u8, (acc[best][1] / w) as u8, (acc[best][2] / w) as u8)
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn roundtrip_and_schemes() {
        let c = Rgb(0x5B, 0x9E, 0xA0);
        let (l, ch, h) = rgb_to_lch(c);
        let back = tone_color(h, ch, l);
        assert!((back.0 as i32 - c.0 as i32).abs() <= 1 && (back.2 as i32 - c.2 as i32).abs() <= 1, "{back:?}");
        let d = scheme(c, true);
        assert!(rgb_to_lch(d.background).0 < 10.0);
        assert!(rgb_to_lch(d.primary).0 > 75.0);
        // Print reference values so the Swift implementation can be compared.
        println!("dark primary {} bg {}", d.primary.hex(), d.background.hex());
        let lt = scheme(c, false);
        println!("light primary {} bg {}", lt.primary.hex(), lt.background.hex());
    }
}
