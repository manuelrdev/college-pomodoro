//! Procedural focus backgrounds (shared/scenes.json) rendered with tiny-skia.
use crate::theme::Rgb;
use serde::Deserialize;
use std::f64::consts::PI;
use tiny_skia::*;

pub const SCENES_JSON: &str = include_str!("../../shared/scenes.json");

#[derive(Deserialize, Clone, Debug)]
pub struct Preset {
    pub id: String,
    pub name: String,
    pub seed: String,
}
#[derive(Deserialize, Clone, Debug)]
pub struct Sun {
    pub x: f64,
    pub y: f64,
    pub r: f64,
    pub color: String,
    pub glow: f64,
    pub stripes: Option<u32>,
    pub stripe_color: Option<String>,
}
#[derive(Deserialize, Clone, Debug)]
pub struct Nebula { pub x: f64, pub y: f64, pub r: f64, pub alpha: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct Crater { pub dx: f64, pub dy: f64, pub r: f64 }
#[derive(Deserialize, Clone, Debug)]
pub struct Planet { pub x: f64, pub y: f64, pub r: f64, pub colors: Vec<String>, pub ring: Option<String>, pub shade: Option<f64>, pub craters: Option<Vec<Crater>> }
#[derive(Deserialize, Clone, Debug)]
pub struct Meteor { pub x: f64, pub y: f64, pub len: f64, pub angle: f64, pub width: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct Ray { pub x: f64, pub w: f64, pub alpha: f64 }
#[derive(Deserialize, Clone, Debug)]
pub struct Fish { pub x: f64, pub y: f64, pub s: f64, pub color: String, pub dir: f64 }
#[derive(Deserialize, Clone, Debug)]
pub struct Grid { pub horizon: f64, pub floor: Vec<String>, pub color: String, pub alpha: f64 }
#[derive(Deserialize, Clone, Debug)]
pub struct Block { pub x: f64, pub y: f64, pub w: f64, pub h: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct Coin { pub x: f64, pub y: f64, pub r: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct Ufo { pub x: f64, pub y: f64, pub w: f64, pub color: String, pub beam: bool }
#[derive(Deserialize, Clone, Debug)]
pub struct Alien { pub x: f64, pub y: f64, pub s: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct Ridge {
    pub color: String,
    pub base: f64,
    pub amp: f64,
    pub freq: f64,
    pub phase: f64,
    pub pine: f64,
}
#[derive(Deserialize, Clone, Debug)]
pub struct Water {
    pub y: f64,
    pub top: String,
    pub bottom: String,
}
#[derive(Deserialize, Clone, Debug)]
pub struct Mist {
    pub y: f64,
    pub h: f64,
    pub alpha: f64,
    pub color: String,
}
#[derive(Deserialize, Clone, Debug)]
pub struct Scene {
    pub id: String,
    pub name: String,
    pub seed: String,
    pub sky: Vec<String>,
    pub stars: bool,
    pub sun: Option<Sun>,
    pub ridges: Vec<Ridge>,
    pub water: Option<Water>,
    pub mist: Vec<Mist>,
    // Optional layers (see the comment at the top of shared/scenes.json).
    #[serde(default)] pub star_count: Option<u32>,
    #[serde(default)] pub star_band: Option<f64>,
    #[serde(default)] pub nebulae: Vec<Nebula>,
    #[serde(default)] pub planets: Vec<Planet>,
    #[serde(default)] pub meteors: Vec<Meteor>,
    #[serde(default)] pub rays: Vec<Ray>,
    #[serde(default)] pub bubbles: Option<u32>,
    #[serde(default)] pub fish: Vec<Fish>,
    #[serde(default)] pub grid: Option<Grid>,
    #[serde(default)] pub blocks: Vec<Block>,
    #[serde(default)] pub coins: Vec<Coin>,
    #[serde(default)] pub ufos: Vec<Ufo>,
    #[serde(default)] pub aliens: Vec<Alien>,
    /// Pixel-art: drawn at 1/pixel of the width (pixel = block size at 1600 px wide), scaled up without smoothing.
    #[serde(default)] pub pixel: Option<u32>,
}
#[derive(Deserialize)]
struct File {
    presets: Vec<Preset>,
    scenes: Vec<Scene>,
}

pub fn presets() -> Vec<Preset> {
    serde_json::from_str::<File>(SCENES_JSON).unwrap().presets
}
pub fn scenes() -> Vec<Scene> {
    serde_json::from_str::<File>(SCENES_JSON).unwrap().scenes
}

pub fn ridge_y(r: &Ridge, x: f64) -> f64 {
    let w = 2.0 * PI * r.freq * x;
    r.base
        - r.amp
            * (0.55 * (w + r.phase).sin()
                + 0.30 * (w * 2.7 + 1.7 * r.phase).sin()
                + 0.15 * (w * 6.3 + 2.3 * r.phase).sin())
}

pub fn hash(i: f64, p: f64) -> f64 {
    let v = ((i * 12.9898 + p * 78.233).sin() * 43758.5453).abs();
    v - v.floor()
}

fn col(hex: &str, a: f64) -> Color {
    let c = Rgb::from_hex(hex).unwrap_or(Rgb(128, 128, 128));
    Color::from_rgba8(c.0, c.1, c.2, (a.clamp(0.0, 1.0) * 255.0) as u8)
}

fn vgrad(y0: f32, y1: f32, stops: Vec<GradientStop>) -> Shader<'static> {
    LinearGradient::new(Point::from_xy(0.0, y0), Point::from_xy(0.0, y1), stops, SpreadMode::Pad, Transform::identity())
        .unwrap_or(Shader::SolidColor(Color::BLACK))
}

fn stops(colors: &[String]) -> Vec<GradientStop> {
    let n = colors.len().max(2) - 1;
    colors.iter().enumerate().map(|(i, c)| GradientStop::new(i as f32 / n as f32, col(c, 1.0))).collect()
}

fn fill(pm: &mut Pixmap, path: Option<Path>, color: Color) {
    if let Some(p) = path {
        let paint = Paint { shader: Shader::SolidColor(color), anti_alias: true, ..Default::default() };
        pm.fill_path(&p, &paint, FillRule::Winding, Transform::identity(), None);
    }
}
fn oval(x: f32, y: f32, w: f32, h: f32) -> Option<Path> {
    Rect::from_xywh(x, y, w.max(0.1), h.max(0.1)).and_then(PathBuilder::from_oval)
}
fn poly(pts: &[(f32, f32)]) -> Option<Path> {
    let mut pb = PathBuilder::new();
    pb.move_to(pts[0].0, pts[0].1);
    for p in &pts[1..] { pb.line_to(p.0, p.1); }
    pb.close();
    pb.finish()
}
fn radial(pm: &mut Pixmap, cx: f32, cy: f32, r: f32, st: Vec<GradientStop>, clip: Option<&Path>) {
    if let Some(g) = RadialGradient::new(Point::from_xy(cx, cy), Point::from_xy(cx, cy), r.max(0.5), st, SpreadMode::Pad, Transform::identity()) {
        let paint = Paint { shader: g, anti_alias: true, ..Default::default() };
        match clip {
            Some(p) => pm.fill_path(p, &paint, FillRule::Winding, Transform::identity(), None),
            None => { if let Some(r) = Rect::from_xywh(cx - r, cy - r, 2.0 * r, 2.0 * r) { pm.fill_rect(r, &paint, Transform::identity(), None) } }
        }
    }
}
fn stroke(pm: &mut Pixmap, path: Option<Path>, color: Color, width: f32) {
    if let Some(p) = path {
        let paint = Paint { shader: Shader::SolidColor(color), anti_alias: true, ..Default::default() };
        let st = Stroke { width, ..Default::default() };
        pm.stroke_path(&p, &paint, &st, Transform::identity(), None);
    }
}

/// Render a scene to an RGBA8 (premultiplied → demultiplied) pixel buffer.
pub fn render(scene: &Scene, w: u32, h: u32) -> Pixmap {
    if let Some(px) = scene.pixel.filter(|p| *p > 1) {
        let block = ((px as f64 * w as f64 / 1600.0).round() as u32).max(1);
        let (sw, sh) = ((w / block).max(1), (h / block).max(1));
        let small = render_full(scene, sw, sh);
        let mut pm = Pixmap::new(w, h).unwrap();
        let paint = PixmapPaint { quality: FilterQuality::Nearest, ..Default::default() };
        pm.draw_pixmap(0, 0, small.as_ref(), &paint, Transform::from_scale(w as f32 / sw as f32, h as f32 / sh as f32), None);
        return pm;
    }
    render_full(scene, w, h)
}

fn render_full(scene: &Scene, w: u32, h: u32) -> Pixmap {
    let mut pm = Pixmap::new(w, h).unwrap();
    let (wf, hf) = (w as f32, h as f32);
    let full = Rect::from_xywh(0.0, 0.0, wf, hf).unwrap();
    let mut paint = Paint { anti_alias: true, ..Default::default() };

    paint.shader = vgrad(0.0, hf, stops(&scene.sky));
    pm.fill_rect(full, &paint, Transform::identity(), None);
    for nb in &scene.nebulae {
        radial(&mut pm, nb.x as f32 * wf, nb.y as f32 * hf, nb.r as f32 * wf,
            vec![GradientStop::new(0.0, col(&nb.color, nb.alpha)), GradientStop::new(1.0, col(&nb.color, 0.0))], None);
    }

    if scene.stars {
        let band = scene.star_band.unwrap_or(0.55) as f32;
        for i in 0..scene.star_count.unwrap_or(140) {
            let x = hash(i as f64, 1.0) as f32 * wf;
            let y = hash(i as f64, 2.0) as f32 * hf * band;
            let r = (0.6 + hash(i as f64, 3.0) * 1.2) as f32 * (wf / 1600.0);
            paint.shader = Shader::SolidColor(col("#FFFFFF", 0.35 + hash(i as f64, 4.0) * 0.5));
            if let Some(p) = PathBuilder::from_circle(x, y, r.max(0.5)) {
                pm.fill_path(&p, &paint, FillRule::Winding, Transform::identity(), None);
            }
        }
    }

    if let Some(sun) = &scene.sun {
        let (cx, cy, r) = (sun.x as f32 * wf, sun.y as f32 * hf, sun.r as f32 * wf);
        if let Some(g) = RadialGradient::new(
            Point::from_xy(cx, cy),
            Point::from_xy(cx, cy),
            r * 6.0,
            vec![GradientStop::new(0.0, col(&sun.color, sun.glow)), GradientStop::new(1.0, col(&sun.color, 0.0))],
            SpreadMode::Pad,
            Transform::identity(),
        ) {
            paint.shader = g;
            pm.fill_rect(full, &paint, Transform::identity(), None);
        }
        paint.shader = Shader::SolidColor(col(&sun.color, 1.0));
        if let Some(p) = PathBuilder::from_circle(cx, cy, r) {
            pm.fill_path(&p, &paint, FillRule::Winding, Transform::identity(), None);
        }
        if let (Some(n), Some(sc)) = (sun.stripes.filter(|n| *n > 0), &sun.stripe_color) {
            for k in 0..n {
                let t = k as f32 / n as f32;
                let yy = cy + r * (0.1 + 0.85 * t);
                let hh = (r * 0.04 * (1.0 + 2.0 * t)).min(cy + r - yy);
                if let Some(rc) = Rect::from_xywh(cx - r, yy, 2.0 * r, hh.max(0.1)) {
                    pm.fill_rect(rc, &Paint { shader: Shader::SolidColor(col(sc, 1.0)), ..Default::default() }, Transform::identity(), None);
                }
            }
        }
    }
    for p in &scene.planets { draw_planet(&mut pm, p, wf, hf); }
    for m in &scene.meteors { draw_meteor(&mut pm, m, wf, hf); }
    for ray in &scene.rays {
        let (x0, x1, rw) = ((ray.x - ray.w / 2.0) as f32 * wf, (ray.x + ray.w / 2.0) as f32 * wf, ray.w as f32 * wf);
        if let Some(p) = poly(&[(x0, 0.0), (x1, 0.0), (x1 + rw, hf), (x0 - rw * 0.4, hf)]) {
            let paint = Paint { shader: vgrad(0.0, hf, vec![GradientStop::new(0.0, col("#FFFFFF", ray.alpha)), GradientStop::new(1.0, col("#FFFFFF", 0.0))]), anti_alias: true, ..Default::default() };
            pm.fill_path(&p, &paint, FillRule::Winding, Transform::identity(), None);
        }
    }
    if let Some(g) = &scene.grid { draw_grid(&mut pm, g, wf, hf); }

    // Layering rule (same in the Swift app): mist with y < first ridge base goes
    // behind all ridges; after ridge i, draw mist with base_i <= y < base_{i+1};
    // water is drawn just before the first ridge whose base is below the waterline.
    let water_y = scene.water.as_ref().map(|w| w.y).unwrap_or(2.0);
    let mut water_drawn = false;
    let first_base = scene.ridges.first().map(|r| r.base).unwrap_or(1.0);
    for m in scene.mist.iter().filter(|m| m.y < first_base) {
        draw_mist(&mut pm, m, wf, hf);
    }
    for (ri, ridge) in scene.ridges.iter().enumerate() {
        if !water_drawn && ridge.base > water_y {
            draw_water(&mut pm, scene, wf, hf);
            water_drawn = true;
        }
        draw_ridge(&mut pm, ridge, wf, hf);
        let next_base = scene.ridges.get(ri + 1).map(|r| r.base).unwrap_or(9.0);
        for m in scene.mist.iter().filter(|m| m.y >= ridge.base && m.y < next_base) {
            draw_mist(&mut pm, m, wf, hf);
        }
    }
    if !water_drawn && scene.water.is_some() {
        draw_water(&mut pm, scene, wf, hf);
    }
    for b in &scene.blocks {
        let (x, y, bw, bh) = (b.x as f32 * wf, b.y as f32 * hf, b.w as f32 * wf, b.h as f32 * hf);
        if let Some(r) = Rect::from_xywh(x, y, bw, bh) { fill(&mut pm, Some(PathBuilder::from_rect(r)), col(&b.color, 1.0)); }
        if let Some(r) = Rect::from_xywh(x, y + bh * 0.82, bw, bh * 0.18) { fill(&mut pm, Some(PathBuilder::from_rect(r)), col("#000000", 0.18)); }
    }
    for c in &scene.coins {
        let (x, y, r) = (c.x as f32 * wf, c.y as f32 * hf, c.r as f32 * wf);
        fill(&mut pm, oval(x - r * 0.7, y - r, r * 1.4, 2.0 * r), col(&c.color, 1.0));
        fill(&mut pm, oval(x - r * 0.25, y - r * 0.6, r * 0.3, r), col("#FFFFFF", 0.45));
    }
    for f in &scene.fish { draw_fish(&mut pm, f, wf, hf); }
    for i in 0..scene.bubbles.unwrap_or(0) {
        let d = i as f64;
        let r = (0.003 + 0.007 * hash(d, 21.0)) as f32 * wf;
        let (x, y) = (hash(d, 22.0) as f32 * wf, hash(d, 23.0) as f32 * hf);
        fill(&mut pm, PathBuilder::from_circle(x, y, r), col("#FFFFFF", 0.16));
        stroke(&mut pm, PathBuilder::from_circle(x, y, r), col("#FFFFFF", 0.45), (r * 0.18).max(1.0));
        fill(&mut pm, oval(x - r * 0.5, y - r * 0.55, r * 0.4, r * 0.4), col("#FFFFFF", 0.7));
    }
    for u in &scene.ufos { draw_ufo(&mut pm, u, wf, hf); }
    for a in &scene.aliens { draw_alien(&mut pm, a, wf, hf); }
    pm
}

/// Bands (colors top to bottom, repeated twice), optional craters, a soft shadow on the lower right, optional ring.
fn draw_planet(pm: &mut Pixmap, p: &Planet, wf: f32, hf: f32) {
    let (cx, cy, r) = (p.x as f32 * wf, p.y as f32 * hf, p.r as f32 * wf);
    let ring_rect = (cx - r * 2.1, cy - r * 0.42, r * 4.2, r * 0.84);
    if let Some(ring) = &p.ring { stroke(pm, oval(ring_rect.0, ring_rect.1, ring_rect.2, ring_rect.3), col(ring, 0.85), r * 0.16); }
    let Some(disc) = PathBuilder::from_circle(cx, cy, r) else { return };
    let mut mask = Mask::new(pm.width(), pm.height()).unwrap();
    mask.fill_path(&disc, FillRule::Winding, true, Transform::identity());
    let bands = p.colors.len() * 2;
    for k in 0..bands {
        if let Some(rc) = Rect::from_xywh(cx - r, cy - r + k as f32 * 2.0 * r / bands as f32, 2.0 * r, 2.0 * r / bands as f32 + 1.0) {
            let paint = Paint { shader: Shader::SolidColor(col(&p.colors[k % p.colors.len()], 1.0)), anti_alias: true, ..Default::default() };
            pm.fill_rect(rc, &paint, Transform::identity(), Some(&mask));
        }
    }
    for cr in p.craters.iter().flatten() {
        let (ccx, ccy, rr) = (cx + cr.dx as f32 * r, cy + cr.dy as f32 * r, cr.r as f32 * r);
        if let Some(c) = PathBuilder::from_circle(ccx, ccy, rr) {
            let paint = Paint { shader: Shader::SolidColor(col("#000000", 0.16)), anti_alias: true, ..Default::default() };
            pm.fill_path(&c, &paint, FillRule::Winding, Transform::identity(), Some(&mask));
        }
        if let Some(c) = oval(ccx - rr * 0.8, ccy - rr * 0.95, rr * 1.4, rr * 1.2) {
            let paint = Paint { shader: Shader::SolidColor(col("#FFFFFF", 0.10)), anti_alias: true, ..Default::default() };
            pm.fill_path(&c, &paint, FillRule::Winding, Transform::identity(), Some(&mask));
        }
    }
    let shade = p.shade.unwrap_or(0.55);
    if let Some(g) = RadialGradient::new(Point::from_xy(cx - r * 0.45, cy - r * 0.45), Point::from_xy(cx - r * 0.45, cy - r * 0.45), r * 2.0,
        vec![GradientStop::new(0.0, col("#000000", 0.0)), GradientStop::new(0.45, col("#000000", 0.0)), GradientStop::new(1.0, col("#000000", shade))],
        SpreadMode::Pad, Transform::identity()) {
        pm.fill_path(&disc, &Paint { shader: g, anti_alias: true, ..Default::default() }, FillRule::Winding, Transform::identity(), None);
    }
    if let Some(ring) = &p.ring { // front half of the ring over the planet
        let mut front = Mask::new(pm.width(), pm.height()).unwrap();
        if let Some(rc) = Rect::from_xywh(ring_rect.0 - r, cy, ring_rect.2 + 2.0 * r, r * 2.0) {
            front.fill_path(&PathBuilder::from_rect(rc), FillRule::Winding, false, Transform::identity());
        }
        if let Some(o) = oval(ring_rect.0, ring_rect.1, ring_rect.2, ring_rect.3) {
            let paint = Paint { shader: Shader::SolidColor(col(ring, 0.85)), anti_alias: true, ..Default::default() };
            pm.stroke_path(&o, &paint, &Stroke { width: r * 0.16, ..Default::default() }, Transform::identity(), Some(&front));
        }
    }
}

fn draw_meteor(pm: &mut Pixmap, m: &Meteor, wf: f32, hf: f32) {
    let (hx, hy) = (m.x as f32 * wf, m.y as f32 * hf);
    let a = m.angle.to_radians() as f32;
    let len = m.len as f32 * wf;
    let (tx, ty) = (hx - a.cos() * len, hy - a.sin() * len);
    let w = m.width as f32 * wf;
    let (nx, ny) = (-a.sin() * w / 2.0, a.cos() * w / 2.0);
    if let Some(p) = poly(&[(tx, ty), (hx + nx, hy + ny), (hx - nx, hy - ny)]) {
        if let Some(g) = LinearGradient::new(Point::from_xy(tx, ty), Point::from_xy(hx, hy),
            vec![GradientStop::new(0.0, col(&m.color, 0.0)), GradientStop::new(1.0, col(&m.color, 0.9))], SpreadMode::Pad, Transform::identity()) {
            pm.fill_path(&p, &Paint { shader: g, anti_alias: true, ..Default::default() }, FillRule::Winding, Transform::identity(), None);
        }
    }
    radial(pm, hx, hy, w * 3.0, vec![GradientStop::new(0.0, col("#FFFFFF", 0.9)), GradientStop::new(1.0, col(&m.color, 0.0))], None);
}

fn draw_grid(pm: &mut Pixmap, g: &Grid, wf: f32, hf: f32) {
    let hy = g.horizon as f32 * hf;
    if let Some(r) = Rect::from_xywh(0.0, hy, wf, hf - hy) {
        let paint = Paint { shader: vgrad(hy, hf, stops(&g.floor)), ..Default::default() };
        pm.fill_rect(r, &paint, Transform::identity(), None);
    }
    let mut pb = PathBuilder::new();
    for i in -12..=12 {
        pb.move_to(wf / 2.0 + i as f32 * wf * 0.02, hy);
        pb.line_to(wf / 2.0 + i as f32 * wf * 0.16, hf);
    }
    for k in 1..=14 {
        let t = (k as f32 / 14.0).powf(2.2);
        pb.move_to(0.0, hy + (hf - hy) * t);
        pb.line_to(wf, hy + (hf - hy) * t);
    }
    stroke(pm, pb.finish(), col(&g.color, g.alpha), (wf / 900.0).max(1.0));
    if let Some(r) = Rect::from_xywh(0.0, hy - hf * 0.02, wf, hf * 0.05) {
        let paint = Paint { shader: vgrad(hy - hf * 0.02, hy + hf * 0.03, vec![GradientStop::new(0.0, col(&g.color, 0.0)), GradientStop::new(0.5, col(&g.color, 0.55)), GradientStop::new(1.0, col(&g.color, 0.0))]), ..Default::default() };
        pm.fill_rect(r, &paint, Transform::identity(), None);
    }
}

fn draw_fish(pm: &mut Pixmap, f: &Fish, wf: f32, hf: f32) {
    let (x, y, s) = (f.x as f32 * wf, f.y as f32 * hf, f.s as f32 * wf);
    let d = if f.dir >= 0.0 { 1.0 } else { -1.0 };
    fill(pm, oval(x - s, y - s * 0.45, 2.0 * s, s * 0.9), col(&f.color, 1.0));
    fill(pm, poly(&[(x - d * s * 0.8, y), (x - d * s * 1.6, y - s * 0.5), (x - d * s * 1.6, y + s * 0.5)]), col(&f.color, 1.0));
    fill(pm, oval(x + d * s * 0.5 - s * 0.14, y - s * 0.22, s * 0.28, s * 0.28), col("#FFFFFF", 0.9));
    fill(pm, oval(x + d * s * 0.5 - s * 0.07, y - s * 0.15, s * 0.14, s * 0.14), col("#10202A", 1.0));
}

fn draw_ufo(pm: &mut Pixmap, u: &Ufo, wf: f32, hf: f32) {
    let (x, y, w) = (u.x as f32 * wf, u.y as f32 * hf, u.w as f32 * wf);
    if u.beam {
        if let Some(p) = poly(&[(x - w * 0.22, y), (x + w * 0.22, y), (x + w * 0.75, hf), (x - w * 0.75, hf)]) {
            let paint = Paint { shader: vgrad(y, hf, vec![GradientStop::new(0.0, col("#D8FFB0", 0.45)), GradientStop::new(1.0, col("#D8FFB0", 0.04))]), anti_alias: true, ..Default::default() };
            pm.fill_path(&p, &paint, FillRule::Winding, Transform::identity(), None);
        }
    }
    fill(pm, oval(x - w * 0.22, y - w * 0.26, w * 0.44, w * 0.4), col("#BDF0FF", 0.75));
    fill(pm, oval(x - w / 2.0, y - w * 0.1, w, w * 0.24), col(&u.color, 1.0));
    for k in 0..5 {
        let lx = x - w * 0.32 + k as f32 * w * 0.16;
        fill(pm, oval(lx - w * 0.025, y - w * 0.005, w * 0.05, w * 0.05), col(if k % 2 == 0 { "#FFE36E" } else { "#8CFF9E" }, 1.0));
    }
}

fn draw_alien(pm: &mut Pixmap, a: &Alien, wf: f32, hf: f32) {
    let (x, y, s) = (a.x as f32 * wf, a.y as f32 * hf, a.s as f32 * wf);
    let c = col(&a.color, 1.0);
    fill(pm, oval(x - s * 0.35, y, s * 0.7, s * 0.9), c);
    fill(pm, oval(x - s * 0.5, y - s * 0.75, s, s * 0.85), c);
    let mut pb = PathBuilder::new();
    pb.move_to(x - s * 0.2, y - s * 0.7); pb.line_to(x - s * 0.32, y - s * 1.05);
    pb.move_to(x + s * 0.2, y - s * 0.7); pb.line_to(x + s * 0.32, y - s * 1.05);
    stroke(pm, pb.finish(), c, (s * 0.06).max(1.0));
    fill(pm, oval(x - s * 0.4, y - s * 1.14, s * 0.16, s * 0.16), c);
    fill(pm, oval(x + s * 0.24, y - s * 1.14, s * 0.16, s * 0.16), c);
    fill(pm, oval(x - s * 0.32, y - s * 0.48, s * 0.24, s * 0.3), col("#141A1F", 1.0));
    fill(pm, oval(x + s * 0.08, y - s * 0.48, s * 0.24, s * 0.3), col("#141A1F", 1.0));
}

fn draw_water(pm: &mut Pixmap, scene: &Scene, wf: f32, hf: f32) {
    if let Some(w) = &scene.water {
        let y = w.y as f32 * hf;
        let mut paint = Paint { anti_alias: true, ..Default::default() };
        paint.shader = vgrad(y, hf, vec![GradientStop::new(0.0, col(&w.top, 1.0)), GradientStop::new(1.0, col(&w.bottom, 1.0))]);
        if let Some(r) = Rect::from_xywh(0.0, y, wf, hf - y) {
            pm.fill_rect(r, &paint, Transform::identity(), None);
        }
        paint.shader = Shader::SolidColor(col("#FFFFFF", 0.18));
        for i in 0..18 {
            let yy = y + (hf - y) * hash(i as f64, 9.0) as f32;
            let xx = wf * hash(i as f64, 10.0) as f32;
            let len = wf * (0.05 + 0.12 * hash(i as f64, 11.0) as f32);
            if let Some(r) = Rect::from_xywh(xx, yy, len, (hf / 600.0).max(1.0)) {
                pm.fill_rect(r, &paint, Transform::identity(), None);
            }
        }
    }
}

fn draw_ridge(pm: &mut Pixmap, r: &Ridge, wf: f32, hf: f32) {
    let mut pb = PathBuilder::new();
    pb.move_to(0.0, hf);
    let steps = 240;
    for i in 0..=steps {
        let x = i as f64 / steps as f64;
        pb.line_to(x as f32 * wf, ridge_y(r, x) as f32 * hf);
    }
    pb.line_to(wf, hf);
    pb.close();
    if r.pine > 0.0 {
        let n = (1.0 / 0.012) as i32 + 1;
        for i in 0..=n {
            let x = i as f64 * 0.012;
            let th = r.pine * (0.6 + 0.4 * hash(i as f64, r.phase));
            let base = ridge_y(r, x) + 0.01;
            let half = th * 0.28 * (hf as f64 / wf as f64);
            pb.move_to(((x - half) * wf as f64) as f32, (base * hf as f64) as f32);
            pb.line_to((x * wf as f64) as f32, ((base - th) * hf as f64) as f32);
            pb.line_to(((x + half) * wf as f64) as f32, (base * hf as f64) as f32);
            pb.close();
        }
    }
    if let Some(p) = pb.finish() {
        let paint = Paint { shader: Shader::SolidColor(col(&r.color, 1.0)), anti_alias: true, ..Default::default() };
        pm.fill_path(&p, &paint, FillRule::Winding, Transform::identity(), None);
    }
}

fn draw_mist(pm: &mut Pixmap, m: &Mist, wf: f32, hf: f32) {
    let y0 = (m.y - m.h / 2.0) as f32 * hf;
    let y1 = (m.y + m.h / 2.0) as f32 * hf;
    let mut paint = Paint::default();
    paint.shader = vgrad(
        y0,
        y1,
        vec![
            GradientStop::new(0.0, col(&m.color, 0.0)),
            GradientStop::new(0.5, col(&m.color, m.alpha)),
            GradientStop::new(1.0, col(&m.color, 0.0)),
        ],
    );
    if let Some(r) = Rect::from_xywh(0.0, y0, wf, y1 - y0) {
        pm.fill_rect(r, &paint, Transform::identity(), None);
    }
}

/// Demultiplied RGBA bytes (what image consumers expect).
pub fn to_rgba(pm: &Pixmap) -> Vec<u8> {
    pm.pixels()
        .iter()
        .flat_map(|p| {
            let c = p.demultiply();
            [c.red(), c.green(), c.blue(), c.alpha()]
        })
        .collect()
}

#[cfg(test)]
mod tests {
    use super::*;
    /// Every scene renders; with CPOMO_SCENE_DIR set, also writes PNG previews there.
    #[test]
    fn all_scenes_render() {
        let dir = std::env::var("CPOMO_SCENE_DIR").ok();
        for s in scenes() {
            let pm = render(&s, 800, 450);
            assert_eq!(pm.width(), 800);
            if let Some(d) = &dir {
                image::save_buffer(format!("{d}/{}.png", s.id), &to_rgba(&pm), 800, 450, image::ExtendedColorType::Rgba8).unwrap();
            }
        }
    }
}
