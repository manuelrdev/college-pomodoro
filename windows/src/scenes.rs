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
pub struct Ribbon { pub y: f64, pub h: f64, pub amp: f64, pub freq: f64, pub phase: f64, pub alpha: f64, pub colors: Vec<String> }
#[derive(Deserialize, Clone, Debug)]
pub struct Shape { pub points: Vec<[f64; 2]>, pub color: String, pub alpha: Option<f64>, pub back: Option<bool>,
    pub slide: Option<f64>, pub sweep: Option<f64>, pub flicker: Option<bool>, pub bob: Option<f64>, pub bob_phase: Option<f64> }
impl Shape { fn moves(&self) -> bool { self.slide.is_some() || self.sweep.is_some() || self.flicker.is_some() || self.bob.is_some() } }
#[derive(Deserialize, Clone, Debug)]
pub struct Disc { pub x: f64, pub y: f64, pub r: f64, pub color: String, pub alpha: Option<f64>, pub stroke: Option<f64>, pub glow: Option<f64>, pub fill: Option<bool>, pub back: Option<bool>,
    pub slide: Option<f64>, pub bob: Option<f64>, pub bob_phase: Option<f64> }
impl Disc { fn moves(&self) -> bool { self.slide.is_some() || self.bob.is_some() } }
#[derive(Deserialize, Clone, Debug)]
pub struct Line { pub points: Vec<[f64; 2]>, pub color: String, pub alpha: Option<f64>, pub width: f64, pub back: Option<bool>,
    pub sway: Option<f64>, pub bob: Option<f64>, pub bob_phase: Option<f64>, pub flow: Option<bool> }
impl Line { fn moves(&self) -> bool { self.sway.is_some() || self.bob.is_some() } }
#[derive(Deserialize, Clone, Debug)]
pub struct Wave { pub y: f64, pub amp: f64, pub freq: f64, pub phase: f64, pub width: f64, pub color: String, pub alpha: Option<f64>, pub glow: Option<bool> }
#[derive(Deserialize, Clone, Debug)]
pub struct FlatGrid { pub step: f64, pub alpha: f64, pub color: String }
#[derive(Deserialize, Clone, Debug)]
pub struct City { pub base: f64, pub hmin: f64, pub hmax: f64, pub wmin: f64, pub wmax: f64, pub lit: f64, pub seed: f64, pub color: String, pub light: String, pub back: Option<bool> }
#[derive(Deserialize, Clone, Debug)]
pub struct Dots { pub count: u32, pub x0: f64, pub x1: f64, pub y0: f64, pub y1: f64, pub rmin: f64, pub rmax: f64, pub alpha: f64, pub seed: f64, pub color: String, pub glow: Option<f64>, pub shape: Option<String>, pub motion: Option<String> }
#[derive(Deserialize, Clone, Debug)]
pub struct Streaks { pub count: u32, pub x0: f64, pub x1: f64, pub y0: f64, pub y1: f64, pub len: f64, pub angle: f64, pub width: f64, pub alpha: f64, pub seed: f64, pub color: String }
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
    /// Group shown in the background picker.
    #[serde(default)] pub category: Option<String>,
    #[serde(default)] pub ribbons: Vec<Ribbon>,
    #[serde(default)] pub shapes: Vec<Shape>,
    #[serde(default)] pub circles: Vec<Disc>,
    #[serde(default)] pub lines: Vec<Line>,
    #[serde(default)] pub waves: Vec<Wave>,
    #[serde(default)] pub flat_grid: Option<FlatGrid>,
    #[serde(default)] pub city: Vec<City>,
    #[serde(default)] pub dots: Vec<Dots>,
    #[serde(default)] pub streaks: Vec<Streaks>,
    /// Oscilloscope sweep: a bright vertical scan line in this colour.
    #[serde(default)] pub scan: Option<String>,
}
#[derive(Deserialize)]
struct File {
    presets: Vec<Preset>,
    scenes: Vec<Scene>,
    #[serde(default)]
    categories: Vec<String>,
}

/// Picker groups, in display order.
pub fn categories() -> Vec<String> {
    serde_json::from_str::<File>(SCENES_JSON).unwrap().categories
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
    // Sub-pixel glows trip tiny-skia's hairline rasterizer; one pixel is the smallest we draw.
    let r = r.max(1.0);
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

/// The whole scene (still picture + moving parts at rest): thumbnails and anywhere without animation.
pub fn render(scene: &Scene, w: u32, h: u32) -> Pixmap {
    render_with(scene, w, h, true)
}

/// Only the still picture; the moving parts come from `render_moving` on top of it.
pub fn render_still(scene: &Scene, w: u32, h: u32) -> Pixmap {
    render_with(scene, w, h, false)
}

/// The moving parts at animation time `t` (seconds), transparent elsewhere. `intensity` (0…1) fades in
/// the extras that only appear while focusing. Pixel-art scenes come back small: show them scaled up
/// without smoothing.
pub fn render_moving(scene: &Scene, t: f64, intensity: f64, w: u32, h: u32) -> Pixmap {
    let (mut w, mut h) = (w, h);
    if let Some(px) = scene.pixel.filter(|p| *p > 1) {
        let block = ((px as f64 * w as f64 / 1600.0).round() as u32).max(1);
        w = (w / block).max(1);
        h = (h / block).max(1);
    }
    let mut pm = Pixmap::new(w, h).unwrap();
    draw_moving(&mut pm, scene, t, intensity, w as f32, h as f32);
    pm
}

/// Floating light motes for photo backgrounds (no scene data), fading in with `intensity`.
pub fn render_motes(t: f64, intensity: f64, w: u32, h: u32) -> Pixmap {
    let mut pm = Pixmap::new(w, h).unwrap();
    draw_motes(&mut pm, t, intensity, w as f32, h as f32);
    pm
}

fn render_with(scene: &Scene, w: u32, h: u32, moving: bool) -> Pixmap {
    if let Some(px) = scene.pixel.filter(|p| *p > 1) {
        let block = ((px as f64 * w as f64 / 1600.0).round() as u32).max(1);
        let (sw, sh) = ((w / block).max(1), (h / block).max(1));
        let small = render_full(scene, sw, sh, moving);
        let mut pm = Pixmap::new(w, h).unwrap();
        let paint = PixmapPaint { quality: FilterQuality::Nearest, ..Default::default() };
        pm.draw_pixmap(0, 0, small.as_ref(), &paint, Transform::from_scale(w as f32 / sw as f32, h as f32 / sh as f32), None);
        return pm;
    }
    render_full(scene, w, h, moving)
}

fn render_full(scene: &Scene, w: u32, h: u32, moving: bool) -> Pixmap {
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
    if let Some(g) = &scene.grid { draw_grid(&mut pm, g, wf, hf, false); }
    if let Some(g) = &scene.flat_grid {
        let step = g.step as f32 * wf;
        let mut pb = PathBuilder::new();
        let mut x = 0.0;
        while x <= wf { pb.move_to(x, 0.0); pb.line_to(x, hf); x += step; }
        let mut y = 0.0;
        while y <= hf { pb.move_to(0.0, y); pb.line_to(wf, y); y += step; }
        stroke(&mut pm, pb.finish(), col(&g.color, g.alpha), (wf / 1200.0).max(1.0));
    }
    draw_layer(&mut pm, scene, true, wf, hf);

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
    draw_layer(&mut pm, scene, false, wf, hf);
    if moving {
        draw_moving(&mut pm, scene, 0.0, 0.0, wf, hf);
    }
    pm
}

// ---- Moving parts (same maths as macos/Sources/PomodoroCore/Scenes.swift)

fn frac(v: f64) -> f64 {
    v - v.floor()
}

fn hline_glow(pm: &mut Pixmap, x: f32, y: f32, len: f32, h: f32, color: &str, a: f64) {
    if let (Some(r), Some(g)) = (
        Rect::from_xywh(x, y, len.max(1.0), h),
        LinearGradient::new(Point::from_xy(x, 0.0), Point::from_xy(x + len.max(1.0), 0.0),
            vec![GradientStop::new(0.0, col(color, 0.0)), GradientStop::new(0.5, col(color, a)), GradientStop::new(1.0, col(color, 0.0))],
            SpreadMode::Pad, Transform::identity()),
    ) {
        pm.fill_rect(r, &Paint { shader: g, anti_alias: true, ..Default::default() }, Transform::identity(), None);
    }
}

/// Everything that moves while focusing, drawn at time `t`.
pub fn draw_moving(pm: &mut Pixmap, s: &Scene, t: f64, intensity: f64, wf: f32, hf: f32) {
    // Aurora curtains undulate, kept to the sky above the mountains.
    if !s.ribbons.is_empty() {
        let mut layer = Pixmap::new(pm.width(), pm.height()).unwrap();
        for r in &s.ribbons {
            let mut r2 = r.clone();
            r2.y += 0.01 * (t * 0.3).sin();
            r2.phase += t * 0.25;
            r2.alpha *= 0.85 + 0.15 * (t * 0.8 + r.phase).sin();
            draw_ribbon(&mut layer, &r2, wf, hf);
        }
        let mut mask = None;
        if !s.ridges.is_empty() {
            let mut pb = PathBuilder::new();
            pb.move_to(0.0, 0.0);
            for i in 0..=120 {
                let x = i as f64 / 120.0;
                let y = s.ridges.iter().map(|r| ridge_y(r, x)).fold(f64::MAX, f64::min);
                pb.line_to(x as f32 * wf, y as f32 * hf);
            }
            pb.line_to(wf, 0.0);
            pb.close();
            if let Some(p) = pb.finish() {
                let mut m = Mask::new(pm.width(), pm.height()).unwrap();
                m.fill_path(&p, FillRule::Winding, true, Transform::identity());
                mask = Some(m);
            }
        }
        pm.draw_pixmap(0, 0, layer.as_ref(), &PixmapPaint::default(), Transform::identity(), mask.as_ref());
    }
    // Nebulae and neon glows breathe and drift a little.
    for (i, nb) in s.nebulae.iter().enumerate() {
        let d = i as f64;
        let (x, y) = ((nb.x + 0.015 * (t * 0.12 + d).sin()) as f32 * wf, (nb.y + 0.01 * (t * 0.1 + d).cos()) as f32 * hf);
        radial(pm, x, y, nb.r as f32 * wf, vec![GradientStop::new(0.0, col(&nb.color, nb.alpha * 0.3 * (0.5 + 0.5 * (t * 0.5 + d * 1.7).sin()))),
            GradientStop::new(1.0, col(&nb.color, 0.0))], None);
    }
    // Shooting stars stream along their paths.
    for (i, m) in s.meteors.iter().enumerate() {
        let (a, d) = (m.angle.to_radians(), i as f64);
        let p = frac(hash(d, 61.0) + t * 0.22 * (0.7 + 0.6 * hash(d, 62.0)));
        let fade = (p * PI).sin();
        let travel = (p - 0.5) * 0.5;
        let m2 = Meteor { x: m.x + a.cos() * travel, y: m.y + a.sin() * travel * (wf / hf) as f64, len: m.len * (0.4 + 0.6 * fade),
            angle: m.angle, width: m.width, color: m.color.clone() };
        draw_meteor(pm, &m2, wf, hf, fade);
    }
    // Light rays sway.
    for (i, ray) in s.rays.iter().enumerate() {
        let sx = ray.x + 0.02 * (t * 0.4 + i as f64 * 1.3).sin();
        let (x0, x1, rw) = ((sx - ray.w / 2.0) as f32 * wf, (sx + ray.w / 2.0) as f32 * wf, ray.w as f32 * wf);
        if let Some(p) = poly(&[(x0, 0.0), (x1, 0.0), (x1 + rw, hf), (x0 - rw * 0.4, hf)]) {
            let a = ray.alpha * (0.75 + 0.25 * (t * 0.7 + i as f64).sin());
            let paint = Paint { shader: vgrad(0.0, hf, vec![GradientStop::new(0.0, col("#FFFFFF", a)), GradientStop::new(1.0, col("#FFFFFF", 0.0))]), anti_alias: true, ..Default::default() };
            pm.fill_path(&p, &paint, FillRule::Winding, Transform::identity(), None);
        }
    }
    // Retro floor lines scroll towards you.
    if let Some(g) = &s.grid {
        let hy = g.horizon as f32 * hf;
        let mut pb = PathBuilder::new();
        for k in 0..14 {
            let tt = ((k as f32 + frac(t * 0.6) as f32) / 14.0).powf(2.2);
            pb.move_to(0.0, hy + (hf - hy) * tt);
            pb.line_to(wf, hy + (hf - hy) * tt);
        }
        stroke(pm, pb.finish(), col(&g.color, g.alpha), (wf / 900.0).max(1.0));
    }
    if s.stars {
        let band = s.star_band.unwrap_or(0.55) as f32;
        for i in 0..s.star_count.unwrap_or(140).min(60) {
            let d = i as f64;
            let tw = 0.5 + 0.5 * (t * (1.1 + hash(d, 6.0)) + d * 2.3).sin();
            if tw <= 0.6 { continue; }
            let (x, y) = (hash(d, 1.0) as f32 * wf, hash(d, 2.0) as f32 * hf * band);
            let r = ((1.0 + hash(d, 3.0) * 1.2) as f32 * (wf / 1600.0)).max(0.6);
            radial(pm, x, y, r * 4.0, vec![GradientStop::new(0.0, col("#FFFFFF", (tw - 0.6) * 1.6)), GradientStop::new(1.0, col("#FFFFFF", 0.0))], None);
        }
        let k = (t / 7.0).floor();
        let local = t - k * 7.0;
        if t > 0.0 && local < 1.1 && s.meteors.is_empty() {
            let p = local / 1.1;
            let (hx, hy) = (0.15 + 0.7 * hash(k, 41.0), 0.08 + 0.3 * hash(k, 42.0));
            let (x1, y1) = ((hx + 0.18 * p) as f32 * wf, (hy + 0.10 * p) as f32 * hf);
            let (x0, y0) = (x1 - 0.09 * wf, y1 - 0.05 * hf);
            let a = (p * PI).sin();
            let mut pb = PathBuilder::new();
            pb.move_to(x0, y0);
            pb.line_to(x1, y1);
            if let (Some(path), Some(g)) = (pb.finish(), LinearGradient::new(Point::from_xy(x0, y0), Point::from_xy(x1, y1),
                vec![GradientStop::new(0.0, col("#FFFFFF", 0.0)), GradientStop::new(1.0, col("#FFFFFF", 0.8 * a))], SpreadMode::Pad, Transform::identity())) {
                let st = Stroke { width: (wf / 700.0).max(1.0), line_cap: LineCap::Round, ..Default::default() };
                pm.stroke_path(&path, &Paint { shader: g, anti_alias: true, ..Default::default() }, &st, Transform::identity(), None);
            }
        }
    }
    if let Some(sun) = &s.sun {
        let b = 0.5 + 0.5 * (t * 0.7).sin();
        radial(pm, sun.x as f32 * wf, sun.y as f32 * hf, sun.r as f32 * wf * 4.0,
            vec![GradientStop::new(0.0, col(&sun.color, sun.glow * 0.22 * b)), GradientStop::new(1.0, col(&sun.color, 0.0))], None);
    }
    for (mi, m) in s.mist.iter().enumerate() {
        for k in 0..3 {
            let dir = if (k + mi) % 2 == 0 { 1.0 } else { -1.0 };
            let x = frac(0.2 + 0.33 * k as f64 + mi as f64 * 0.17 + t * 0.006 * dir) * 1.4 - 0.2;
            let (cx, cy) = (x as f32 * wf, m.y as f32 * hf);
            let sy = (m.h / 0.5) as f32 * hf / wf;
            if let Some(g) = RadialGradient::new(Point::from_xy(0.0, 0.0), Point::from_xy(0.0, 0.0), 0.25 * wf,
                vec![GradientStop::new(0.0, col(&m.color, m.alpha * 0.35)), GradientStop::new(1.0, col(&m.color, 0.0))], SpreadMode::Pad,
                Transform::from_row(1.0, 0.0, 0.0, sy, cx, cy)) {
                if let Some(r) = Rect::from_xywh(cx - 0.25 * wf, cy - 0.25 * wf * sy, 0.5 * wf, 0.5 * wf * sy) {
                    pm.fill_rect(r, &Paint { shader: g, anti_alias: true, ..Default::default() }, Transform::identity(), None);
                }
            }
        }
    }
    if let Some(w) = &s.water {
        for i in 0..22 {
            let d = i as f64;
            let dir = if i % 2 == 0 { 1.0 } else { -1.0 };
            let x = frac(hash(d, 32.0) + t * 0.01 * (0.5 + hash(d, 34.0)) * dir) * 1.3 - 0.15;
            let y = w.y + (1.0 - w.y) * (0.05 + 0.9 * hash(d, 31.0));
            let len = 0.05 + 0.12 * hash(d, 33.0);
            let a = (0.10 + 0.12 * hash(d, 35.0)) * (0.65 + 0.35 * (t * 1.6 + d).sin());
            hline_glow(pm, x as f32 * wf, y as f32 * hf, len as f32 * wf, (hf / 500.0).max(1.5), "#D2EAF4", a);
        }
    }
    draw_moving_shapes(pm, s, t, wf, hf);
    for (i, c) in s.circles.iter().enumerate() {
        if c.moves() { continue; }
        let Some(g) = c.glow.filter(|g| *g > 0.0) else { continue };
        let a = c.alpha.unwrap_or(1.0) * 0.3 * (0.5 + 0.5 * (t * 2.2 + i as f64 * 1.3).sin());
        radial(pm, c.x as f32 * wf, c.y as f32 * hf, c.r as f32 * wf * g as f32,
            vec![GradientStop::new(0.0, col(&c.color, a)), GradientStop::new(1.0, col(&c.color, 0.0))], None);
    }
    for (i, c) in s.coins.iter().enumerate() {
        let r = c.r as f32 * wf;
        let (x, y) = (c.x as f32 * wf, (c.y + 0.012 * (t * 3.0 + i as f64).sin()) as f32 * hf);
        let sq = ((t * 2.5 + i as f64).cos().abs() as f32).max(0.05);
        fill(pm, oval(x - r * 0.7 * sq, y - r, r * 1.4 * sq, 2.0 * r), col(&c.color, 1.0));
        fill(pm, oval(x - r * 0.25 * sq, y - r * 0.6, r * 0.3 * sq, r), col("#FFFFFF", 0.45));
    }
    for f in &s.fish {
        let x = frac((f.x + 0.1) / 1.2 + t * 0.012 * if f.dir >= 0.0 { 1.0 } else { -1.0 }) * 1.2 - 0.1;
        let y = f.y + 0.008 * (t * 0.9 + f.x * 10.0).sin();
        draw_fish(pm, &Fish { x, y, s: f.s, color: f.color.clone(), dir: f.dir }, wf, hf);
    }
    for i in 0..s.bubbles.unwrap_or(0) {
        let d = i as f64;
        let r = (0.003 + 0.007 * hash(d, 21.0)) as f32 * wf;
        let yy = frac(hash(d, 23.0) - t * 0.03 * (0.6 + 0.8 * hash(d, 24.0)));
        let xx = hash(d, 22.0) + 0.006 * (t * 1.5 + d).sin();
        let (x, y) = (xx as f32 * wf, yy as f32 * hf);
        fill(pm, PathBuilder::from_circle(x, y, r), col("#FFFFFF", 0.16));
        stroke(pm, PathBuilder::from_circle(x, y, r), col("#FFFFFF", 0.45), (r * 0.18).max(1.0));
        fill(pm, oval(x - r * 0.5, y - r * 0.55, r * 0.4, r * 0.4), col("#FFFFFF", 0.7));
    }
    for (i, u) in s.ufos.iter().enumerate() {
        let u2 = Ufo { x: u.x + 0.01 * (t * 0.5 + i as f64).sin(), y: u.y + 0.012 * (t * 1.4 + i as f64).sin(), w: u.w, color: u.color.clone(), beam: u.beam };
        draw_ufo(pm, &u2, wf, hf, 0.75 + 0.25 * (t * 2.4).sin());
    }
    for (i, a) in s.aliens.iter().enumerate() {
        let a2 = Alien { x: a.x, y: a.y - (t * 2.0 + i as f64 * 1.7).sin().abs() * 0.01, s: a.s, color: a.color.clone() };
        draw_alien(pm, &a2, wf, hf);
    }
    if let Some(sc) = &s.scan {
        let x = frac(t * 0.12) as f32 * wf;
        if let (Some(r), Some(g)) = (Rect::from_xywh(x - 0.08 * wf, 0.0, 0.08 * wf, hf), LinearGradient::new(Point::from_xy(x - 0.08 * wf, 0.0), Point::from_xy(x, 0.0),
            vec![GradientStop::new(0.0, col(sc, 0.0)), GradientStop::new(1.0, col(sc, 0.22))], SpreadMode::Pad, Transform::identity())) {
            pm.fill_rect(r, &Paint { shader: g, ..Default::default() }, Transform::identity(), None);
        }
        if let Some(r) = Rect::from_xywh(x, 0.0, (wf / 800.0).max(1.0), hf) {
            fill(pm, Some(PathBuilder::from_rect(r)), col(sc, 0.55));
        }
    }
    for w in &s.waves {
        let mut w2 = w.clone();
        w2.phase -= t * 1.2;
        draw_wave(pm, &w2, wf, hf);
    }
    for d in &s.dots { draw_dots(pm, d, t, wf, hf); }
    for st in &s.streaks { draw_streaks(pm, st, t, wf, hf); }
    draw_motes(pm, t, intensity, wf, hf);
}

/// Shapes, lines and circles that move: train (slide), lighthouse beam (sweep), flames (flicker),
/// jellyfish (bob), bamboo (sway), and light pulses running along circuit traces (flow).
fn draw_moving_shapes(pm: &mut Pixmap, s: &Scene, t: f64, wf: f32, hf: f32) {
    let slide_dx = |v: f64| frac(0.5 + t * v) * 1.6 - 0.8;
    for (i, sh) in s.shapes.iter().enumerate() {
        if !sh.moves() || sh.points.len() < 3 { continue; }
        let d = i as f64;
        let mut pts: Vec<(f64, f64)> = sh.points.iter().map(|p| (p[0], p[1])).collect();
        if let Some(v) = sh.slide { let dx = slide_dx(v); for p in &mut pts { p.0 += dx; } }
        if let Some(b) = sh.bob { let dy = b * (t * 0.8 + sh.bob_phase.unwrap_or(sh.points[0][0] * 10.0)).sin(); for p in &mut pts { p.1 += dy; } }
        if let Some(sw) = sh.sweep {
            let (o, ang) = (pts[0], sw * (t * 0.5).sin());
            for p in &mut pts {
                let (dx, dy) = ((p.0 - o.0) * wf as f64, (p.1 - o.1) * hf as f64);
                *p = (o.0 + (dx * ang.cos() - dy * ang.sin()) / wf as f64, o.1 + (dx * ang.sin() + dy * ang.cos()) / hf as f64);
            }
        }
        if sh.flicker.unwrap_or(false) {
            let base = pts.iter().map(|p| p.1).fold(f64::MIN, f64::max);
            let k = 1.0 + 0.14 * (t * 9.0 + d).sin() + 0.06 * (t * 17.0 + d * 2.0).sin();
            for p in &mut pts { *p = (p.0 + 0.003 * (t * 7.0 + d).sin() * (base - p.1) * 10.0, base - (base - p.1) * k); }
        }
        let fp: Vec<(f32, f32)> = pts.iter().map(|p| (p.0 as f32 * wf, p.1 as f32 * hf)).collect();
        fill(pm, poly(&fp), col(&sh.color, sh.alpha.unwrap_or(1.0)));
    }
    for l in &s.lines {
        if l.points.len() < 2 { continue; }
        if l.moves() {
            let mut pts: Vec<(f64, f64)> = l.points.iter().map(|p| (p[0], p[1])).collect();
            if let Some(sw) = l.sway { let ph = t * 0.6 + l.points[0][0] * 7.0; for p in &mut pts { p.0 += sw * ph.sin() * (1.0 - p.1); } }
            if let Some(b) = l.bob {
                let dy = b * (t * 0.8 + l.bob_phase.unwrap_or(l.points[0][0] * 10.0)).sin();
                for (j, p) in pts.iter_mut().enumerate() { p.1 += dy; if j > 0 { p.0 += 0.003 * (t * 2.0 + j as f64).sin(); } }
            }
            let mut pb = PathBuilder::new();
            pb.move_to(pts[0].0 as f32 * wf, pts[0].1 as f32 * hf);
            for p in &pts[1..] { pb.line_to(p.0 as f32 * wf, p.1 as f32 * hf); }
            round_stroke(pm, pb.finish(), col(&l.color, l.alpha.unwrap_or(1.0)), (l.width as f32 * wf).max(1.0));
        }
        if l.flow.unwrap_or(false) {
            let segs: Vec<f64> = l.points.windows(2).map(|w| (((w[1][0] - w[0][0]) * wf as f64).powi(2) + ((w[1][1] - w[0][1]) * hf as f64).powi(2)).sqrt()).collect();
            let total: f64 = segs.iter().sum();
            if total <= 0.0 { continue; }
            let mut dist = frac(t * 0.25 + l.points[0][0] * 3.0) * total;
            for (j, len) in segs.iter().enumerate() {
                if dist <= *len {
                    let (a, b, f) = (l.points[j], l.points[j + 1], dist / len);
                    radial(pm, ((a[0] + (b[0] - a[0]) * f) as f32) * wf, ((a[1] + (b[1] - a[1]) * f) as f32) * hf, 0.012 * wf,
                        vec![GradientStop::new(0.0, col("#FFF0B0", 0.9)), GradientStop::new(1.0, col("#FFB040", 0.0))], None);
                    break;
                }
                dist -= len;
            }
        }
    }
    for c in s.circles.iter().filter(|c| c.moves()) {
        let (mut x, mut y) = (c.x, c.y);
        if let Some(v) = c.slide { x += slide_dx(v); }
        if let Some(b) = c.bob { y += b * (t * 0.8 + c.bob_phase.unwrap_or(c.x * 10.0)).sin(); }
        let (px, py, r, a) = (x as f32 * wf, y as f32 * hf, c.r as f32 * wf, c.alpha.unwrap_or(1.0));
        if let Some(g) = c.glow.filter(|g| *g > 0.0) {
            radial(pm, px, py, r * g as f32, vec![GradientStop::new(0.0, col(&c.color, a * 0.5)), GradientStop::new(1.0, col(&c.color, 0.0))], None);
        }
        if c.fill.unwrap_or(true) { fill(pm, PathBuilder::from_circle(px, py, r.max(0.1)), col(&c.color, a)); }
    }
}

/// Soft light motes rising while focusing (fade in/out with `intensity`).
fn draw_motes(pm: &mut Pixmap, t: f64, intensity: f64, wf: f32, hf: f32) {
    if intensity <= 0.01 { return; }
    for i in 0..34 {
        let d = i as f64;
        let y = frac(hash(d, 51.0) - t * 0.012 * (0.5 + hash(d, 52.0))) * 0.85;
        let x = hash(d, 53.0) + 0.02 * (t * 0.7 + d * 1.9).sin();
        let r = (0.0008 + 0.0016 * hash(d, 54.0)) as f32 * wf;
        let a = 0.45 * intensity * (0.45 + 0.55 * (t * 1.8 + d).sin());
        if a <= 0.0 { continue; }
        radial(pm, x as f32 * wf, y as f32 * hf, r * 3.2, vec![GradientStop::new(0.0, col("#D7F3FF", a)), GradientStop::new(1.0, col("#74D0F5", 0.0))], None);
    }
}

fn round_stroke(pm: &mut Pixmap, path: Option<Path>, color: Color, width: f32) {
    if let Some(p) = path {
        let paint = Paint { shader: Shader::SolidColor(color), anti_alias: true, ..Default::default() };
        let st = Stroke { width, line_cap: LineCap::Round, line_join: LineJoin::Round, ..Default::default() };
        pm.stroke_path(&p, &paint, &st, Transform::identity(), None);
    }
}

/// City, shapes, lines and circles, either the ones behind the ridges (`back`) or in front.
fn draw_layer(pm: &mut Pixmap, s: &Scene, back: bool, wf: f32, hf: f32) {
    for c in s.city.iter().filter(|c| c.back.unwrap_or(false) == back) { draw_city(pm, c, wf, hf); }
    for sh in s.shapes.iter().filter(|c| c.back.unwrap_or(false) == back && !c.moves()) {
        if sh.points.len() < 3 { continue; }
        let pts: Vec<(f32, f32)> = sh.points.iter().map(|p| (p[0] as f32 * wf, p[1] as f32 * hf)).collect();
        fill(pm, poly(&pts), col(&sh.color, sh.alpha.unwrap_or(1.0)));
    }
    for l in s.lines.iter().filter(|c| c.back.unwrap_or(false) == back && !c.moves()) {
        if l.points.len() < 2 { continue; }
        let mut pb = PathBuilder::new();
        pb.move_to(l.points[0][0] as f32 * wf, l.points[0][1] as f32 * hf);
        for p in &l.points[1..] { pb.line_to(p[0] as f32 * wf, p[1] as f32 * hf); }
        round_stroke(pm, pb.finish(), col(&l.color, l.alpha.unwrap_or(1.0)), (l.width as f32 * wf).max(1.0));
    }
    for c in s.circles.iter().filter(|c| c.back.unwrap_or(false) == back && !c.moves()) {
        let (x, y, r, a) = (c.x as f32 * wf, c.y as f32 * hf, c.r as f32 * wf, c.alpha.unwrap_or(1.0));
        if let Some(g) = c.glow.filter(|g| *g > 0.0) {
            radial(pm, x, y, r * g as f32, vec![GradientStop::new(0.0, col(&c.color, a * 0.5)), GradientStop::new(1.0, col(&c.color, 0.0))], None);
        }
        if c.fill.unwrap_or(true) { fill(pm, PathBuilder::from_circle(x, y, r.max(0.1)), col(&c.color, a)); }
        if let Some(st) = c.stroke.filter(|w| *w > 0.0) { stroke(pm, PathBuilder::from_circle(x, y, r.max(0.1)), col(&c.color, a), (st as f32 * wf).max(1.0)); }
    }
}

fn ribbon_wave(r: &Ribbon, x: f64) -> f64 {
    ((2.0 * PI * r.freq * x + r.phase).sin() + 0.4 * (2.0 * PI * r.freq * 2.3 * x + 1.7 * r.phase).sin()) / 1.4 * r.amp
}

/// Aurora curtain: a wavy band, brightest along its lower edge, fading upwards.
fn draw_ribbon(pm: &mut Pixmap, r: &Ribbon, wf: f32, hf: f32) {
    let mut pb = PathBuilder::new();
    for i in 0..=200 {
        let x = i as f64 / 200.0;
        let (px, py) = (x as f32 * wf, (r.y + ribbon_wave(r, x)) as f32 * hf);
        if i == 0 { pb.move_to(px, py) } else { pb.line_to(px, py) }
    }
    for i in (0..=200).rev() {
        let x = i as f64 / 200.0;
        pb.line_to(x as f32 * wf, (r.y - r.h + ribbon_wave(r, x) * 1.3) as f32 * hf);
    }
    pb.close();
    let c0 = r.colors.first().cloned().unwrap_or("#FFFFFF".into());
    let c1 = r.colors.last().cloned().unwrap_or(c0.clone());
    if let Some(p) = pb.finish() {
        let paint = Paint {
            shader: vgrad((r.y - r.h - r.amp) as f32 * hf, (r.y + r.amp) as f32 * hf, vec![
                GradientStop::new(0.0, col(&c1, 0.0)), GradientStop::new(0.55, col(&c1, r.alpha * 0.6)), GradientStop::new(1.0, col(&c0, r.alpha))]),
            anti_alias: true, ..Default::default()
        };
        pm.fill_path(&p, &paint, FillRule::Winding, Transform::identity(), None);
    }
}

fn draw_wave(pm: &mut Pixmap, w: &Wave, wf: f32, hf: f32) {
    let mut pb = PathBuilder::new();
    for i in 0..=320 {
        let x = i as f64 / 320.0;
        let (px, py) = (x as f32 * wf, (w.y + w.amp * (2.0 * PI * w.freq * x + w.phase).sin()) as f32 * hf);
        if i == 0 { pb.move_to(px, py) } else { pb.line_to(px, py) }
    }
    let Some(p) = pb.finish() else { return };
    let a = w.alpha.unwrap_or(1.0);
    let width = w.width as f32 * wf;
    if w.glow.unwrap_or(false) {
        round_stroke(pm, Some(p.clone()), col(&w.color, a * 0.15), width * 6.0);
        round_stroke(pm, Some(p.clone()), col(&w.color, a * 0.3), width * 2.5);
    }
    round_stroke(pm, Some(p), col(&w.color, a), width.max(1.0));
}

/// Buildings left to right with random widths/heights; a share (`lit`) of their windows glow.
fn draw_city(pm: &mut Pixmap, c: &City, wf: f32, hf: f32) {
    let (mut x, mut k) = (0.0f64, 0u32);
    while x < 1.0 && k < 300 {
        let d = k as f64;
        let w = c.wmin + (c.wmax - c.wmin) * hash(d, c.seed + 1.0);
        let h = c.hmin + (c.hmax - c.hmin) * hash(d, c.seed + 2.0);
        let top = c.base - h;
        if let Some(r) = Rect::from_xywh(x as f32 * wf, top as f32 * hf, w as f32 * wf + 1.0, hf - top as f32 * hf) {
            fill(pm, Some(PathBuilder::from_rect(r)), col(&c.color, 1.0));
        }
        let (mut j, mut row) = (0u32, top + 0.02);
        while row < c.base.min(1.0) - 0.015 {
            let mut colx = x + 0.006;
            while colx < x + w - 0.008 {
                if hash(d * 97.0 + j as f64, c.seed + 5.0) < c.lit {
                    if let Some(r) = Rect::from_xywh(colx as f32 * wf, row as f32 * hf, 0.005 * wf, 0.009 * hf) {
                        fill(pm, Some(PathBuilder::from_rect(r)), col(&c.light, 1.0));
                    }
                }
                j += 1;
                colx += 0.012;
            }
            row += 0.022;
        }
        x += w;
        k += 1;
    }
}

fn draw_dots(pm: &mut Pixmap, d: &Dots, t: f64, wf: f32, hf: f32) {
    let motion = d.motion.clone().unwrap_or_else(|| if d.glow.unwrap_or(0.0) > 0.0 { "float".into() } else { "still".into() });
    for i in 0..d.count {
        let n = i as f64;
        let (mut fx, mut fy, mut pulse) = (hash(n, d.seed + 1.0), hash(n, d.seed + 2.0), 1.0);
        match motion.as_str() {
            "fall" => {
                fy = frac(fy + t * 0.035 * (0.6 + 0.8 * hash(n, d.seed + 6.0)));
                fx += 0.012 * (t * 0.8 + n).sin() / (d.x1 - d.x0).max(0.05);
            }
            "rise" => {
                fy = frac(fy - t * 0.06 * (0.6 + 0.8 * hash(n, d.seed + 6.0)));
                fx += 0.03 * (t * 1.3 + n).sin() / (d.x1 - d.x0).max(0.05);
                pulse = 0.4 + 0.6 * fy;
            }
            "float" => {
                fx += 0.012 * (t * 0.3 + n * 1.7).sin() / (d.x1 - d.x0).max(0.05);
                fy += 0.010 * (t * 0.25 + n).cos() / (d.y1 - d.y0).max(0.05);
                pulse = 0.55 + 0.45 * (t * 1.5 + n * 2.1).sin();
            }
            _ => {}
        }
        let x = (d.x0 + (d.x1 - d.x0) * fx) as f32 * wf;
        let y = (d.y0 + (d.y1 - d.y0) * fy) as f32 * hf;
        let r = (d.rmin + (d.rmax - d.rmin) * hash(n, d.seed + 3.0)) as f32 * wf;
        let a = d.alpha * (0.5 + 0.5 * hash(n, d.seed + 4.0)) * pulse;
        if let Some(g) = d.glow.filter(|g| *g > 0.0) {
            radial(pm, x, y, r * g as f32, vec![GradientStop::new(0.0, col(&d.color, a * 0.55)), GradientStop::new(1.0, col(&d.color, 0.0))], None);
        }
        let path = match d.shape.as_deref() {
            Some("petal") => oval(x - r, y - r * 0.6, 2.0 * r, 1.2 * r),
            Some("square") => Rect::from_xywh(x - r, y - r, 2.0 * r, 2.0 * r).map(PathBuilder::from_rect),
            _ => PathBuilder::from_circle(x, y, r.max(0.1)),
        };
        fill(pm, path, col(&d.color, a));
    }
}

fn draw_streaks(pm: &mut Pixmap, s: &Streaks, t: f64, wf: f32, hf: f32) {
    let a = s.angle.to_radians();
    for i in 0..s.count {
        let n = i as f64;
        // Falls along its own direction; wraps to the top of its band.
        let fy0 = hash(n, s.seed + 2.0);
        let fy = frac(fy0 + t * 0.9 * (0.7 + 0.3 * hash(n, s.seed + 5.0)));
        let dy = (fy - fy0) * (s.y1 - s.y0) * hf as f64;
        let y = (s.y0 + (s.y1 - s.y0) * fy) * hf as f64;
        let x = (s.x0 + (s.x1 - s.x0) * hash(n, s.seed + 1.0)) * wf as f64 + dy * a.cos() / a.sin().max(0.2);
        let l = s.len * wf as f64 * (0.6 + 0.4 * hash(n, s.seed + 3.0));
        let mut pb = PathBuilder::new();
        pb.move_to(x as f32, y as f32);
        pb.line_to((x + a.cos() * l) as f32, (y + a.sin() * l) as f32);
        round_stroke(pm, pb.finish(), col(&s.color, s.alpha * (0.5 + 0.5 * hash(n, s.seed + 4.0))), (s.width as f32 * wf).max(1.0));
    }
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

fn draw_meteor(pm: &mut Pixmap, m: &Meteor, wf: f32, hf: f32, alpha: f64) {
    let (hx, hy) = (m.x as f32 * wf, m.y as f32 * hf);
    let a = m.angle.to_radians() as f32;
    let len = m.len as f32 * wf;
    let (tx, ty) = (hx - a.cos() * len, hy - a.sin() * len);
    let w = m.width as f32 * wf;
    let (nx, ny) = (-a.sin() * w / 2.0, a.cos() * w / 2.0);
    if let Some(p) = poly(&[(tx, ty), (hx + nx, hy + ny), (hx - nx, hy - ny)]) {
        if let Some(g) = LinearGradient::new(Point::from_xy(tx, ty), Point::from_xy(hx, hy),
            vec![GradientStop::new(0.0, col(&m.color, 0.0)), GradientStop::new(1.0, col(&m.color, 0.9 * alpha))], SpreadMode::Pad, Transform::identity()) {
            pm.fill_path(&p, &Paint { shader: g, anti_alias: true, ..Default::default() }, FillRule::Winding, Transform::identity(), None);
        }
    }
    radial(pm, hx, hy, w * 3.0, vec![GradientStop::new(0.0, col("#FFFFFF", 0.9 * alpha)), GradientStop::new(1.0, col(&m.color, 0.0))], None);
}

fn draw_grid(pm: &mut Pixmap, g: &Grid, wf: f32, hf: f32, horizontals: bool) {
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
    if horizontals {
        for k in 1..=14 {
            let t = (k as f32 / 14.0).powf(2.2);
            pb.move_to(0.0, hy + (hf - hy) * t);
            pb.line_to(wf, hy + (hf - hy) * t);
        }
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

fn draw_ufo(pm: &mut Pixmap, u: &Ufo, wf: f32, hf: f32, beam_alpha: f64) {
    let (x, y, w) = (u.x as f32 * wf, u.y as f32 * hf, u.w as f32 * wf);
    if u.beam {
        if let Some(p) = poly(&[(x - w * 0.22, y), (x + w * 0.22, y), (x + w * 0.75, hf), (x - w * 0.75, hf)]) {
            let paint = Paint { shader: vgrad(y, hf, vec![GradientStop::new(0.0, col("#D8FFB0", 0.45 * beam_alpha)), GradientStop::new(1.0, col("#D8FFB0", 0.04))]), anti_alias: true, ..Default::default() };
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
            // A frame 5 s into the animation: still picture with the moving layer on top.
            let mut still = render_still(&s, 800, 450);
            let mv = render_moving(&s, 5.0, 1.0, 800, 450);
            let sx = 800.0 / mv.width() as f32;
            still.draw_pixmap(0, 0, mv.as_ref(), &PixmapPaint { quality: FilterQuality::Nearest, ..Default::default() }, Transform::from_scale(sx, 450.0 / mv.height() as f32), None);
            if let Some(d) = &dir {
                image::save_buffer(format!("{d}/{}-t5.png", s.id), &to_rgba(&still), 800, 450, image::ExtendedColorType::Rgba8).unwrap();
            }
        }
    }
}
